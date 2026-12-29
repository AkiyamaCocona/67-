extends RefCounted

## 关键词「闪避」表现调度（纯表现层，状态/事件驱动，格式 32）：
## 只读权威状态公开的 dodge_events（全量累积；seq == size），按数组长度切片消费；
## 数组变短 / 换 state → reset（幂等，全量快照重投不重播）。
## 每条 dodge：在闪避者格入队淡青「闪避」飘字 + 白雾残影 0.5s（kind="dodge"、estimate 0.5），
## 不飘伤害数字、不红闪、不改 HP；与攻击/技能同一队列串行 + 全锁 + 1s 超时兜底。
## 由 main_state_sync.sync_all（check_xiaoxue）在 sync_board_units 之前兜底消费；
## 客机不本地掷骰/预测，只按公开事件回放；180° 只用 board 的屏幕坐标（自动翻格位）。

const DODGE_FX := preload("res://scripts/board/dodge_fx.gd")
const ESTIMATE := 0.5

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


func check(state) -> void:
	if state == null:
		return
	if state != _state_ref:
		_state_ref = state
		_consumed = 0
	var raw_events = state.get("dodge_events")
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
		if str(event.get("type", "")) == "dodge":
			on_event(event)


func on_event(event: Dictionary) -> void:
	var board = _board()
	if not is_instance_valid(board):
		return
	var unit_id := str(event.get("unit_id", ""))
	var cell := public_cell(event.get("cell"))
	if cell == Vector2i(-1, -1) and unit_id != "" and board.has_method("unit_cell"):
		cell = board.unit_cell(unit_id)
	if cell == Vector2i(-1, -1):
		return
	var center := Vector2.ZERO
	if unit_id != "" and board.has_method("unit_global_center"):
		center = board.unit_global_center(unit_id)
	if center == Vector2.ZERO:
		center = board.cell_global_center(cell)
	var cell_size := _cell_size(board, cell)
	var play := func() -> float:
		return _play(center, cell_size)
	if _enqueue.is_valid():
		_enqueue.call("dodge", play, ESTIMATE)


func _play(center: Vector2, cell_size: float) -> float:
	var b = _board()
	if not is_instance_valid(b):
		return 0.0
	var fx = DODGE_FX.new()
	b.add_fx(fx)
	fx.play(b, center, cell_size)
	return fx.duration()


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
