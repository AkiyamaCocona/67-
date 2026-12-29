extends RefCounted

## 3★ 限定技「雪中迷途」表现调度（纯表现层，状态/事件驱动，格式 32）：
## 只读权威状态公开的 confusion_events（全量累积；seq == size），按数组长度切片消费；
## 数组变短 / 换 state → reset（幂等，全量快照重投不重播）：
##   - confusion_cast      → 0.6s 雪雾飘字（施法者「雪中迷途」+ 敌方英雄「迷途」）kind="confusion_cast"
##   - confusion_redirect  → 0.6s 短准星 chosen→actual + 「目标错乱」 kind="confusion_redirect"
##   - confusion_expired   → 0.3s 英雄令牌旁「迷」印淡出 kind="confusion_expired"
## 持续标识：sync_status(state) 按 TargetConfusionRules.confusion_turns(state, side) 对账
## 敌方英雄令牌右上角小「迷」印（confusion_status_view；180° 只随格位，不转字）。
## 必须在被重定向动作的正常表现之前入队（房主/本地表现入口前、客机 emit 前由
## main.check_xiaoxue_before_events 预入队）；sync_all 兜底幂等。客机不本地判定/预测。

const CONFUSION_FX := preload("res://scripts/board/confusion_fx.gd")
const STATUS_VIEW := preload("res://scripts/board/confusion_status_view.gd")
const TargetConfusionRulesScript := preload("res://core/rules/target_confusion_rules.gd")

const EST_CAST := 0.6
const EST_REDIRECT := 0.6
const EST_EXPIRED := 0.3
const SIDES := ["player", "enemy"]

var _m = null
var _enqueue: Callable
var _state_ref = null
var _consumed := 0
var _status_view = null


func setup(main, enqueue: Callable) -> void:
	_m = main
	_enqueue = enqueue


func reset() -> void:
	_state_ref = null
	_consumed = 0
	if is_instance_valid(_status_view) and _status_view.has_method("reset"):
		_status_view.reset()


## 当前 state 已消费到的事件下标（换 state 视为 0）；供本地/房主解析本次新增事件。
func consumed_count(state) -> int:
	if state == null or state != _state_ref:
		return 0
	return _consumed


## 由 main_combat_visuals.check_xiaoxue_events / main_state_sync 调用；未增长即返回。
func check(state) -> void:
	if state == null:
		return
	if state != _state_ref:
		_state_ref = state
		_consumed = 0
	var raw_events = state.get("confusion_events")
	var events: Array = raw_events if typeof(raw_events) == TYPE_ARRAY else []
	if events.size() < _consumed:
		_consumed = 0
	if events.size() == _consumed:
		return
	var start := _consumed
	_consumed = events.size()
	for i in range(start, events.size()):
		var raw = events[i]
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var event: Dictionary = raw
		match str(event.get("type", "")):
			"confusion_cast":
				_on_cast(event)
			"confusion_redirect":
				_on_redirect(event)
			"confusion_expired":
				_on_expired(event)


## 持续标识对账：每方英雄的 target_confusion 剩余完整回合 > 0 时显示「迷」印。
func sync_status(state) -> void:
	var view = _ensure_status_view()
	if view == null:
		return
	for side in SIDES:
		var turns: int = TargetConfusionRulesScript.confusion_turns(state, side) \
			if state != null else 0
		view.set_turns(str(side), turns)
	view.queue_redraw()


func status_view():
	return _status_view


func _on_cast(event: Dictionary) -> void:
	var board = _board()
	if not is_instance_valid(board):
		return
	var caster_id := str(event.get("caster_id", ""))
	var target_side := str(event.get("target_side", ""))
	var cell := public_cell(event.get("cell"))
	var caster_global := Vector2.ZERO
	if caster_id != "" and board.has_method("unit_global_center"):
		caster_global = board.unit_global_center(caster_id)
	if caster_global == Vector2.ZERO and cell != Vector2i(-1, -1):
		caster_global = board.cell_global_center(cell)
	var hero_cell: Vector2i = board.hero_cell(target_side) \
		if board.has_method("hero_cell") else Vector2i(-1, -1)
	var hero_global := Vector2.ZERO
	if target_side != "" and board.has_method("unit_global_center"):
		hero_global = board.unit_global_center("%s_hero" % target_side)
	if hero_global == Vector2.ZERO and hero_cell != Vector2i(-1, -1):
		hero_global = board.cell_global_center(hero_cell)
	var cell_size := _cell_size(board, hero_cell if hero_cell != Vector2i(-1, -1) else cell)
	var play := func() -> float:
		return _play_cast(caster_global, hero_global, cell_size)
	if _enqueue.is_valid():
		_enqueue.call("confusion_cast", play, EST_CAST)


func _on_redirect(event: Dictionary) -> void:
	var board = _board()
	if not is_instance_valid(board):
		return
	var chosen_id := str(event.get("chosen_target_id", ""))
	var actual_id := str(event.get("actual_target_id", ""))
	var chosen := public_cell(event.get("chosen_cell"))
	var actual := public_cell(event.get("actual_cell"))
	if chosen == Vector2i(-1, -1) and chosen_id != "" and board.has_method("unit_cell"):
		chosen = board.unit_cell(chosen_id)
	if actual == Vector2i(-1, -1) and actual_id != "" and board.has_method("unit_cell"):
		actual = board.unit_cell(actual_id)
	if chosen == Vector2i(-1, -1) and actual == Vector2i(-1, -1):
		return
	if chosen == Vector2i(-1, -1):
		chosen = actual
	if actual == Vector2i(-1, -1):
		actual = chosen
	var chosen_global: Vector2 = board.cell_global_center(chosen)
	var actual_global := Vector2.ZERO
	if actual_id != "" and board.has_method("unit_global_center"):
		actual_global = board.unit_global_center(actual_id)
	if actual_global == Vector2.ZERO:
		actual_global = board.cell_global_center(actual)
	var cell_size := _cell_size(board, chosen)
	var play := func() -> float:
		return _play_redirect(chosen_global, actual_global, cell_size)
	if _enqueue.is_valid():
		_enqueue.call("confusion_redirect", play, EST_REDIRECT)


func _on_expired(event: Dictionary) -> void:
	var board = _board()
	if not is_instance_valid(board):
		return
	var side := str(event.get("target_side", ""))
	var hero_cell: Vector2i = board.hero_cell(side) if side != "" and board.has_method("hero_cell") \
		else Vector2i(-1, -1)
	if hero_cell == Vector2i(-1, -1):
		return
	var rect: Rect2 = board.cell_global_rect(hero_cell)
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var mark_global := rect.position + Vector2(rect.size.x * 0.80, rect.size.y * 0.17)
	var cell_size := minf(rect.size.x, rect.size.y)
	var play := func() -> float:
		return _play_expire(mark_global, cell_size)
	if _enqueue.is_valid():
		_enqueue.call("confusion_expired", play, EST_EXPIRED)


func _play_cast(caster_global: Vector2, hero_global: Vector2, cell_size: float) -> float:
	var b = _board()
	if not is_instance_valid(b):
		return 0.0
	var fx = CONFUSION_FX.new()
	b.add_fx(fx)
	fx.play_cast(b, caster_global, hero_global, cell_size)
	return fx.duration()


func _play_redirect(chosen_global: Vector2, actual_global: Vector2, cell_size: float) -> float:
	var b = _board()
	if not is_instance_valid(b):
		return 0.0
	var fx = CONFUSION_FX.new()
	b.add_fx(fx)
	fx.play_redirect(b, chosen_global, actual_global, cell_size)
	return fx.duration()


func _play_expire(mark_global: Vector2, cell_size: float) -> float:
	var b = _board()
	if not is_instance_valid(b):
		return 0.0
	var fx = CONFUSION_FX.new()
	b.add_fx(fx)
	fx.play_expire(b, mark_global, cell_size)
	return fx.duration()


func _ensure_status_view():
	var board = _board()
	if not is_instance_valid(board) or not board.has_method("add_fx"):
		return null
	if is_instance_valid(_status_view):
		if _status_view.get_parent() == null:
			board.add_fx(_status_view)
		return _status_view
	_status_view = STATUS_VIEW.new()
	_status_view.name = "ConfusionStatusView"
	board.add_fx(_status_view)
	_status_view.setup(board)
	return _status_view


func _board():
	return _m._board if _m != null else null


func _cell_size(board, cell: Vector2i) -> float:
	if board != null and board.has_method("cell_global_rect"):
		var rect: Rect2 = board.cell_global_rect(cell)
		if rect.size.x > 0.0:
			return minf(rect.size.x, rect.size.y)
	return 72.0


## 公开格子：本地 Vector2i / 快照 [col,row] / {col,row}；哨兵 (-1,-1) 表示未指定。
static func public_cell(raw) -> Vector2i:
	if typeof(raw) == TYPE_VECTOR2I:
		return raw
	if raw is Array and (raw as Array).size() >= 2:
		return Vector2i(int(raw[0]), int(raw[1]))
	if typeof(raw) == TYPE_DICTIONARY:
		return Vector2i(int(raw.get("col", -1)), int(raw.get("row", -1)))
	return Vector2i(-1, -1)
