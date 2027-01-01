extends RefCounted

## 通用「冻结」表现调度（Q13 B，纯表现层）：
## - 常驻冰蓝霜框 + 小「冻」印：由公开 units[].frozen_turns 同步到棋盘单位/英雄视图
##   （board.sync_frozen_units，随快照幂等对账，三合/出售/死亡/救回清除自动反映）；
## - 一次性冰封 FX：只读公开 freeze_seq / freeze_events[]，按新切片入队 0.50s 冰棱定格
##   （与 freeze_fx.gd 的 FX.DURATION 及 zheyu_presentation.FREEZE_ESTIMATE 同源），
##   cast 事件不重复播，seq 回退清计数；客机不本地判定冻结 / 不预测 / 不回滚。

const FX := preload("res://scripts/board/freeze_fx.gd")
const FORMAT := preload("res://core/net/match_snapshot_format_zheyu.gd")

var _m = null
var _enqueue: Callable
var _last_seq := 0
var _seen: Dictionary = {}
## 现行唯一权威表现路径：本地/房主/客机统一由 main_state_sync.sync_all →
## main_combat_visuals.check_freeze → 本调度.check 入队一次性冰封 FX
## （main_state_sync.gd:69-70、main_combat_visuals.gd:883-885）；常驻霜框/小「冻」印另由
## board.sync_frozen_units 随快照对账，不经本调度。online_turn_snapshot 另持的 zheyu_presentation
## 只推进/回放游标，其 _enqueue 检测到 check_three_point / check_freeze 即让位、自身不入队
## （避免双播，见 zheyu_presentation.gd:170-182）。此开关仅为单元测试缝，生产代码零调用、恒为 true。
var _enqueue_fx := true


func set_enqueue_fx(enabled: bool) -> void:
	_enqueue_fx = enabled


func setup(main, enqueue: Callable) -> void:
	_m = main
	_enqueue = enqueue


## 真实 MatchState 走公开 format 37 读取器（属性 + meta 双写兼容）；字典测试夹具直接读键。
static func seq_of(state) -> int:
	if state is Dictionary:
		return maxi(0, int((state as Dictionary).get("freeze_seq", 0)))
	return FORMAT.freeze_seq_of(state)


static func events_of(state) -> Array:
	if state is Dictionary:
		var raw = (state as Dictionary).get("freeze_events", [])
		return raw if typeof(raw) == TYPE_ARRAY else []
	return FORMAT.freeze_events_of(state)


func reset() -> void:
	_last_seq = 0
	_seen.clear()
	if is_instance_valid(_m) and is_instance_valid(_m._board) \
		and _m._board.has_method("clear_freeze_state"):
		_m._board.clear_freeze_state()


func check(state) -> void:
	if state == null:
		return
	if state is Dictionary:
		_sync_frozen_units((state as Dictionary).get("units", []))
	elif state.has_method("get_units"):
		_sync_frozen_units(state.get_units())
	var seq := seq_of(state)
	if seq <= _last_seq:
		if seq < _last_seq:
			reset()
		return
	_last_seq = seq
	var events: Array = events_of(state)
	for i in events.size():
		var event = events[i]
		if typeof(event) != TYPE_DICTIONARY:
			continue
		if str(event.get("type", "")) not in ["freeze_applied", "freeze_expired", "freeze_cleared"]:
			continue
		var key := _event_key(i, event)
		if _seen.has(key):
			continue
		_seen[key] = true
		if str(event.get("type", "")) == "freeze_applied" and _enqueue_fx:
			on_applied(event)


func _sync_frozen_units(units) -> void:
	if not is_instance_valid(_m) or not is_instance_valid(_m._board):
		return
	if _m._board.has_method("sync_frozen_units"):
		_m._board.sync_frozen_units(units)


func on_applied(event: Dictionary) -> void:
	if not is_instance_valid(_m) or not is_instance_valid(_m._board):
		return
	if not _enqueue.is_valid():
		return
	var cell := _public_cell(event.get("cell"))
	var unit_id := str(event.get("unit_id", ""))
	if cell == Vector2i(-1, -1):
		cell = _m._board.unit_cell(unit_id)
	if cell == Vector2i(-1, -1):
		return
	var play := func() -> float:
		return _play_impact(cell)
	_enqueue.call("freeze", play, FX.DURATION)


func _play_impact(cell: Vector2i) -> float:
	var b = _m._board
	if not is_instance_valid(b):
		return 0.0
	var global_center: Vector2 = b.cell_global_center(cell)
	var rect: Rect2 = b.cell_global_rect(cell)
	var size := rect.size.x if rect.size.x > 0.0 else 64.0
	var fx = FX.new()
	b.add_fx(fx)
	fx.play(b, global_center, size, true)
	return fx.duration()


func _event_key(index: int, event: Dictionary) -> String:
	return "%d|%s|%s|%s|%s|%d|%s" % [
		index,
		str(event.get("type", "")),
		str(event.get("unit_id", "")),
		str(event.get("reason", "")),
		str(event.get("cell")),
		int(event.get("remaining_turns", 0)),
		str(event.get("effect_id", "")),
	]


func _public_cell(raw) -> Vector2i:
	if typeof(raw) == TYPE_VECTOR2I:
		return raw
	if raw is Array and (raw as Array).size() >= 2:
		return Vector2i(int(raw[0]), int(raw[1]))
	if typeof(raw) == TYPE_DICTIONARY:
		return Vector2i(int(raw.get("col", -1)), int(raw.get("row", -1)))
	return Vector2i(-1, -1)
