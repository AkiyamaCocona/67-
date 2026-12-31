extends RefCounted

## 峰哥「援盾」表现调度（纯表现层，状态驱动；快照 format 36 公开顶层
## divine_shield_seq / divine_shield_events[]（恰好 8 字段），无新命令 / 无新同步 signal / 无隐藏信息）：
## 只读权威状态公开事件；每条 type=="divine_shield_echo" 在获得圣盾者所在格
## 播放一次轻金色盾纹 + 圣盾「盾」印（TileEffects 层内，不进入战斗表现队列、
## 不额外锁输入、不打断既有队列；客机按公开事件回放，不本地判定规则 / 不预测 / 不回滚）。
## 按 [before:after] 新切片回放、索引 + 全事件字段去重、seq 回退 reset()；
## 旧 format 35 缺字段安全跳过；180° 只用棋盘格→屏幕坐标换算（只翻格位）。

const DivineShieldEchoFx := preload("res://scripts/board/divine_shield_echo_fx.gd")

const EVENT_TYPE := "divine_shield_echo"
const BOARD_MAX := 7

var _m = null
var _last_seq := 0
var _seen: Dictionary = {}


func setup(main, _enqueue: Callable = Callable()) -> void:
	_m = main


func reset() -> void:
	_last_seq = 0
	_seen.clear()


## 由 main_combat_visuals.check_divine_shield_echo（sync_all）调用；seq 未增长即返回。
func check(state) -> void:
	if state == null:
		return
	var raw_seq = state.get("divine_shield_seq")
	var seq := int(raw_seq) if raw_seq != null else 0
	if seq < _last_seq:
		reset()
	if seq <= _last_seq:
		return
	var raw_events = state.get("divine_shield_events")
	var events: Array = raw_events if typeof(raw_events) == TYPE_ARRAY else []
	var start := maxi(0, _last_seq)
	var end := mini(seq, events.size())
	_last_seq = seq
	for i in range(start, end):
		var event = events[i]
		if typeof(event) != TYPE_DICTIONARY:
			continue
		var data: Dictionary = event
		if str(data.get("type", "")) != EVENT_TYPE:
			continue
		var key := event_key(i, data)
		if _seen.has(key):
			continue
		_seen[key] = true
		on_event(data)


## 单条公开事件 → 获得圣盾者格上入一次轻金盾纹；缺格 / 非法格安全跳过。
func on_event(event: Dictionary) -> void:
	var board = _board()
	if not is_instance_valid(board):
		return
	var cell := public_cell(event.get("caster_cell"))
	if cell.x < 0 or cell.x > BOARD_MAX or cell.y < 0 or cell.y > BOARD_MAX:
		return
	if not board.has_method("cell_global_center") or not board.has_method("cell_global_rect"):
		return
	var rect: Rect2 = board.cell_global_rect(cell)
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var center: Vector2 = board.cell_global_center(cell)
	var cell_size := minf(rect.size.x, rect.size.y)
	var fx := DivineShieldEchoFx.new()
	board.add_fx(fx)
	fx.play(board, center, cell_size)


func _board():
	return _m._board if _m != null else null


## 去重键含索引与事件 8 字段内容、不含 seq：全量累积快照重投不会重播。
static func event_key(index: int, event: Dictionary) -> String:
	return "%d|%s|%s|%s|%s|%s|%s|%s|%s" % [
		index,
		str(event.get("type", "")),
		str(event.get("caster_id", "")),
		str(event.get("caster_side", "")),
		str(event.get("broken_unit_id", "")),
		str(event.get("broken_side", "")),
		str(event.get("broken_cell", "")),
		str(event.get("caster_cell", "")),
		str(event.get("ability_id", "")),
	]


## 公开格子：本地 Vector2i / 快照 [col,row] / {col,row}；缺字段返回 (-1,-1)。
static func public_cell(raw) -> Vector2i:
	if typeof(raw) == TYPE_VECTOR2I:
		return raw
	if raw is Array and (raw as Array).size() >= 2:
		return Vector2i(int(raw[0]), int(raw[1]))
	if typeof(raw) == TYPE_DICTIONARY:
		return Vector2i(int(raw.get("col", -1)), int(raw.get("row", -1)))
	return Vector2i(-1, -1)
