extends RefCounted

## 贝宁「唤犀」召唤表现调度（纯表现层，状态驱动；快照 format 34 公开顶层
## summon_seq / summon_events[]（8 字段），无新命令 / 无新 signal / 无隐藏信息，客机不本地执行）：
## 只读权威状态公开的 summon_seq / summon_events[]（本局全量累积，seq == size）。
## 每条 type=="summon" 事件在目标格入队一次小型召唤表现（kind="summon"、estimate 0.40s；
## 水墨涟漪 + 玉色光点汇聚，不晃屏、不闪屏、无音效），与战斗表现队列串行 + 全锁 + 1s 超时兜底。
## 去重键 = 索引 + 事件 8 字段内容（全量累积快照重投不重播）；seq 回退（重赛 / 新局）清计数。
## 由 main_state_sync.sync_all 在 sync_board_units 之前调用（本地 / 房主 / 客机同一路径）；
## 客机不本地执行规则、不预测，只按公开事件回放；180° 只看棋盘翻格位后的屏幕坐标，不旋转文字/贴图。

const SUMMON_FX := preload("res://scripts/board/summon_fx.gd")
const ESTIMATE := 0.40
const BOARD_MAX := 7

var _m = null
var _enqueue: Callable
var _last_seq := 0
var _seen: Dictionary = {}


func setup(main, enqueue: Callable) -> void:
	_m = main
	_enqueue = enqueue


func reset() -> void:
	_last_seq = 0
	_seen.clear()


## 由 main_combat_visuals.check_summon（sync_all）调用；seq 未增长即返回。
func check(state) -> void:
	if state == null:
		return
	var raw_seq = state.get("summon_seq")
	var seq := int(raw_seq) if raw_seq != null else 0
	if seq <= _last_seq:
		# 重赛 / 新局把 seq 归零：同步回退计数，下一局事件才不会被吞。
		if seq < _last_seq:
			reset()
		return
	_last_seq = seq
	var raw_events = state.get("summon_events")
	var events: Array = raw_events if typeof(raw_events) == TYPE_ARRAY else []
	for i in events.size():
		var event = events[i]
		if typeof(event) != TYPE_DICTIONARY:
			continue
		var data: Dictionary = event
		if str(data.get("type", "")) != "summon":
			continue
		var key := event_key(i, data)
		if _seen.has(key):
			continue
		_seen[key] = true
		on_event(data)


## 单条公开事件 → 目标格入队一次召唤表现；缺格 / 非法格 / 缺 def_id 安全跳过。
func on_event(event: Dictionary) -> void:
	var board = _board()
	if not is_instance_valid(board):
		return
	var cell := public_cell(event.get("cell"))
	if cell.x < 0 or cell.x > BOARD_MAX or cell.y < 0 or cell.y > BOARD_MAX:
		return
	if not board.has_method("cell_global_center") or not board.has_method("cell_global_rect"):
		return
	var rect: Rect2 = board.cell_global_rect(cell)
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var center: Vector2 = board.cell_global_center(cell)
	var cell_size := minf(rect.size.x, rect.size.y)
	var play := func() -> float:
		return _play(center, cell_size)
	if _enqueue.is_valid():
		_enqueue.call("summon", play, ESTIMATE)


func _play(center: Vector2, cell_size: float) -> float:
	var b = _board()
	if not is_instance_valid(b) or not b.has_method("add_fx"):
		return 0.0
	var fx = SUMMON_FX.new()
	b.add_fx(fx)
	fx.play(b, center, cell_size)
	return fx.duration()


func _board():
	return _m._board if _m != null else null


## 去重键含索引与事件 8 字段内容、不含 seq：全量累积快照重投不会重播。
static func event_key(index: int, event: Dictionary) -> String:
	return "%d|%s|%s|%s|%s|%s|%d|%s|%s" % [
		index,
		str(event.get("type", "")),
		str(event.get("caster_id", "")),
		str(event.get("ability_id", "")),
		str(event.get("unit_id", "")),
		str(event.get("def_id", "")),
		int(event.get("star", 1)),
		str(event.get("side", "")),
		str(event.get("cell", "")),
	]


## 公开格子：本地 Vector2i / 快照 [col,row] / {col,row}；哨兵 (-1,-1) 表示未指定。
static func public_cell(raw) -> Vector2i:
	if typeof(raw) == TYPE_VECTOR2I:
		return raw
	if raw is Array and (raw as Array).size() >= 2:
		return Vector2i(int(raw[0]), int(raw[1]))
	if typeof(raw) == TYPE_DICTIONARY:
		return Vector2i(int(raw.get("col", -1)), int(raw.get("row", -1)))
	return Vector2i(-1, -1)
