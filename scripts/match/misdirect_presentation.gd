extends RefCounted

## 被动「误打误撞」表现调度（纯表现层，状态/事件驱动，格式 32）：
## 只读权威状态公开的 misdirect_events（全量累积；seq == size），按数组长度切片消费；
## 数组变短 / 换 state → reset（幂等，全量快照重投不重播）。
## 每条 misdirect_attack：先入队朱红准星游走（原目标 → 敌方棋子间 3 跳 → 实际目标，~0.88s），
## 入队 kind="misdirect"、estimate 0.9（队列 1s 超时兜底 + 全锁由既有队列负责）。
## 必须在本次攻击动画之前入队（房主/本地在 on_unit_attacked、客机在 online_turn_snapshot
## apply 后 emit 前调用 check_xiaoxue_before_events）；sync_all 兜底幂等。
## 客机不本地判定/掷骰/预测，只按公开事件回放；180° 只用 board.*_global_center（逻辑→屏幕自动翻）。

const CROSSHAIR_FX := preload("res://scripts/board/misdirect_crosshair_fx.gd")
const ESTIMATE := 0.9

var _m = null
var _enqueue: Callable
var _state_ref = null
var _consumed := 0


func setup(main, enqueue: Callable) -> void:
	_m = main
	_enqueue = enqueue


func reset() -> void:
	_state_ref = null
	_consumed = 0


## 当前 state 已消费到的事件下标（换 state 视为 0）；供本地/房主解析本次新增事件。
func consumed_count(state) -> int:
	if state == null or state != _state_ref:
		return 0
	return _consumed


## 由 main_combat_visuals.check_xiaoxue / check_xiaoxue_events 调用；未增长即返回。
func check(state) -> void:
	if state == null:
		return
	if state != _state_ref:
		# 换 state（重赛 / 新局）：清空游标后从新状态的事件重算。
		_state_ref = state
		_consumed = 0
	var raw_events = state.get("misdirect_events")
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
		if str(event.get("type", "")) == "misdirect_attack":
			on_event(event)


## 单条公开事件 → 入队一次准星游走动画（事件字段：attacker_id / chosen_cell / actual_target_id / actual_cell）。
func on_event(event: Dictionary) -> void:
	var board = _board()
	if not is_instance_valid(board):
		return
	var attacker_id := str(event.get("attacker_id", ""))
	var chosen_id := str(event.get("chosen_target_id", ""))
	var actual_id := str(event.get("actual_target_id", ""))
	var chosen := public_cell(event.get("chosen_cell"))
	var actual := public_cell(event.get("actual_cell"))
	if chosen == Vector2i(-1, -1):
		chosen = _unit_cell(board, chosen_id)
	if actual == Vector2i(-1, -1):
		actual = _unit_cell(board, actual_id)
	if chosen == Vector2i(-1, -1) and actual == Vector2i(-1, -1):
		return
	if chosen == Vector2i(-1, -1):
		chosen = actual
	if actual == Vector2i(-1, -1):
		actual = chosen
	var from_global: Vector2 = board.cell_global_center(chosen)
	var to_global := Vector2.ZERO
	if actual_id != "" and board.has_method("unit_global_center"):
		to_global = board.unit_global_center(actual_id)
	if to_global == Vector2.ZERO:
		to_global = board.cell_global_center(actual)
	var state = _current_state()
	var hops := hop_points(board, state, _foe_side(state, attacker_id, actual_id), actual_id)
	var cell_size := _cell_size(board, actual)
	var play := func() -> float:
		return _play(from_global, hops, to_global, cell_size)
	if _enqueue.is_valid():
		_enqueue.call("misdirect", play, ESTIMATE)


## 落点：实际目标单位存活时取单位中心（多格单位同中心），否则事件实际格心。
func _play(from_global: Vector2, hops: Array, to_global: Vector2, cell_size: float) -> float:
	var b = _board()
	if not is_instance_valid(b):
		return 0.0
	var fx = CROSSHAIR_FX.new()
	b.add_fx(fx)
	fx.play(b, from_global, hops, to_global, cell_size)
	return fx.duration()


## 敌方存活单位中心（相对攻击方；确定性按 units_by_entry 顺序；最多 3 跳，缺视图跳过）。
## 不足 3 个时循环补足；没有可用单位返回空数组（FX 平滑滑向实际目标）。
func hop_points(board, state, foe_side: String, exclude_id: String) -> Array:
	if foe_side == "" or not board.has_method("unit_global_center"):
		return []
	var units: Array = []
	if state != null and state.has_method("units_by_entry"):
		units = state.units_by_entry()
	elif state != null and state.has_method("get_units"):
		units = state.get_units()
	var found: Array = []
	for unit in units:
		if unit == null or not bool(unit.is_alive()):
			continue
		if str(unit.side) != foe_side:
			continue
		var uid := str(unit.battle_unit_id)
		if uid == "" or uid == exclude_id:
			continue
		var center: Vector2 = board.unit_global_center(uid)
		if center == Vector2.ZERO:
			continue
		found.append(center)
		if found.size() >= 3:
			break
	if found.is_empty():
		return []
	var hops: Array = []
	for i in range(3):
		hops.append(found[i % found.size()])
	return hops


func _foe_side(state, attacker_id: String, actual_id: String) -> String:
	var attacker = _find_unit(state, attacker_id)
	if attacker != null:
		return _other_side(str(attacker.side))
	var actual = _find_unit(state, actual_id)
	if actual != null:
		return str(actual.side)
	return ""


func _find_unit(state, unit_id: String):
	if state == null or unit_id == "" or not state.has_method("find_unit"):
		return null
	return state.find_unit(unit_id)


func _other_side(side: String) -> String:
	if side == "player":
		return "enemy"
	if side == "enemy":
		return "player"
	return ""


func _current_state():
	if _m != null and _m.has_method("_current_match_state"):
		return _m._current_match_state()
	return null


func _board():
	return _m._board if _m != null else null


func _unit_cell(board, unit_id: String) -> Vector2i:
	if board == null or unit_id == "" or not board.has_method("unit_cell"):
		return Vector2i(-1, -1)
	return board.unit_cell(unit_id)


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
