extends RefCounted

## 奶茶妹「续杯」治疗表现调度（纯表现层，状态驱动；快照 format 35 公开顶层
## heal_seq / heal_events[]（11 字段），无新命令 / 无新 signal / 无隐藏信息，客机不本地执行规则）：
## 只读权威状态公开的 heal_seq / heal_events[]（全量累积，seq == size）。
## 每条 type=="heal_unit" 事件在目标格入队一次治疗表现：
## healed>0 → 淡绿回血光环 + 绿色 +N 飘字（kind="heal"、estimate 0.55s）；
## healed==0（满血）→ 不出数字，仅 0.25s 轻光环反馈（estimate 0.25s）；
## 与战斗表现队列串行 + 全锁 + 1s 超时兜底；去重键 = 索引 + 事件 11 字段内容；
## seq 回退（重赛 / 新局）清计数；由 main_state_sync.sync_all 在 sync_board_units 之前调用；
## 180° 只用棋盘格→屏幕坐标换算（只翻格位），不旋转文字 / 贴图。

const FloatTextPopup := preload("res://scripts/match/float_text_popup.gd")
const HealFx := preload("res://scripts/board/heal_fx.gd")

const EVENT_TYPE := "heal_unit"
const ESTIMATE := 0.55
const ESTIMATE_ZERO := 0.25
const BOARD_MAX := 7
const HEAL_COLOR := Color("#8fe08a")
const HEAL_OUTLINE := Color(0.05, 0.12, 0.05, 0.95)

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


## 由 main_combat_visuals.check_heal（sync_all）调用；seq 未增长即返回。
func check(state) -> void:
	if state == null:
		return
	var raw_seq = state.get("heal_seq")
	var seq := int(raw_seq) if raw_seq != null else 0
	if seq <= _last_seq:
		if seq < _last_seq:
			reset()
		return
	_last_seq = seq
	var raw_events = state.get("heal_events")
	var events: Array = raw_events if typeof(raw_events) == TYPE_ARRAY else []
	for i in events.size():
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


## 单条公开事件 → 目标格入队一次治疗表现；缺格 / 非法格安全跳过。
func on_event(event: Dictionary) -> void:
	var board = _board()
	if not is_instance_valid(board):
		return
	var cell := public_cell(event.get("target_cell"))
	if cell.x < 0 or cell.x > BOARD_MAX or cell.y < 0 or cell.y > BOARD_MAX:
		return
	if not board.has_method("cell_global_center") or not board.has_method("cell_global_rect"):
		return
	var rect: Rect2 = board.cell_global_rect(cell)
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var center: Vector2 = board.cell_global_center(cell)
	var cell_size := minf(rect.size.x, rect.size.y)
	var healed := maxi(0, int(event.get("healed", 0)))
	var estimate := ESTIMATE if healed > 0 else ESTIMATE_ZERO
	var play := func() -> float:
		return _play(center, cell_size, healed)
	if _enqueue.is_valid():
		_enqueue.call("heal", play, estimate)


func _play(center: Vector2, cell_size: float, healed: int) -> float:
	var b = _board()
	if not is_instance_valid(b) or not b.has_method("add_fx"):
		return 0.0
	var duration := HealFx.HEAL_DURATION if healed > 0 else HealFx.ZERO_DURATION
	var fx = HealFx.new()
	b.add_fx(fx)
	fx.play(
		b, center, cell_size, duration,
		HealFx.HEAL_TONE, HealFx.HEAL_BRIGHT, "HealFX"
	)
	if healed > 0:
		FloatTextPopup.spawn(
			b, center + Vector2(0.0, -cell_size * 0.18),
			"+%d" % healed, HEAL_COLOR, HEAL_OUTLINE,
			cell_size, 0.50, 0.0, "HealNumber"
		)
	return duration


func _board():
	return _m._board if _m != null else null


## 去重键含索引与事件 11 字段内容、不含 seq：全量累积快照重投不会重播。
static func event_key(index: int, event: Dictionary) -> String:
	return "%d|%s|%s|%s|%s|%s|%d|%d|%d|%d|%d|%s" % [
		index,
		str(event.get("type", "")),
		str(event.get("caster_id", "")),
		str(event.get("ability_id", "")),
		str(event.get("target_id", "")),
		str(event.get("target_cell", "")),
		int(event.get("star", 0)),
		int(event.get("hp_before", 0)),
		int(event.get("hp_after", 0)),
		int(event.get("max_hp", 0)),
		int(event.get("healed", 0)),
		str(event.get("target_is_hero", false)),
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
