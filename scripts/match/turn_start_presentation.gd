extends RefCounted

## 胖子「减肥」回合开始表现调度（纯表现层，状态驱动；快照 format 35 公开顶层
## turn_start_seq / turn_start_events[]（13 字段），无新命令 / 无新 signal / 无隐藏信息，
## 客机不本地执行规则）：
## 只读权威状态公开的 turn_start_seq / turn_start_events[]（全量累积，seq == size）。
## 每条 type=="self_damage_gold" 事件在单位格入队一次回合开始表现：
## 红色 -hp_cost 伤害飘字 + 金色「临 时 +N」飘字 + 暖金柔光环（kind="turn_start"、estimate 0.60s）；
## 即使 died==true（单位已移除）仍按事件格心播金币飘字；不晃屏、不闪屏、无音效；
## 与战斗表现队列串行 + 全锁 + 1s 超时兜底。
## 去重键 = 索引 + 事件 13 字段内容（全量累积快照重投不重播）；seq 回退（重赛 / 新局）清计数。
## 由 main_state_sync.sync_all 在 sync_gold 之前调用（本地 / 房主 / 客机同一路径）；
## 180° 只用棋盘格→屏幕坐标换算（只翻格位），不旋转文字 / 贴图。

const FloatTextPopup := preload("res://scripts/match/float_text_popup.gd")
const HealFx := preload("res://scripts/board/heal_fx.gd")

const EVENT_TYPE := "self_damage_gold"
const ESTIMATE := 0.60
const BOARD_MAX := 7
const PLAY_SECONDS := 0.55
const GOLD_COLOR := Color("#e8c878")
const GOLD_OUTLINE := Color(0.08, 0.06, 0.03, 0.95)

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


## 由 main_combat_visuals.check_turn_start（sync_all）调用；seq 未增长即返回。
func check(state) -> void:
	if state == null:
		return
	var raw_seq = state.get("turn_start_seq")
	var seq := int(raw_seq) if raw_seq != null else 0
	if seq <= _last_seq:
		# 重赛 / 新局把 seq 归零：同步回退计数，下一局事件才不会被吞。
		if seq < _last_seq:
			reset()
		return
	_last_seq = seq
	var raw_events = state.get("turn_start_events")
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


## 单条公开事件 → 单位格入队一次回合开始表现；缺格 / 非法格安全跳过。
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
	var hp_cost := maxi(0, int(event.get("hp_cost", 0)))
	var gold_gain := maxi(0, int(event.get("gold_gain", 0)))
	var play := func() -> float:
		return _play(center, cell_size, hp_cost, gold_gain)
	if _enqueue.is_valid():
		_enqueue.call("turn_start", play, ESTIMATE)


func _play(center: Vector2, cell_size: float, hp_cost: int, gold_gain: int) -> float:
	var b = _board()
	if not is_instance_valid(b) or not b.has_method("add_fx"):
		return 0.0
	var fx = HealFx.new()
	b.add_fx(fx)
	fx.play(
		b, center, cell_size, HealFx.GOLD_DURATION,
		HealFx.GOLD_TONE, HealFx.GOLD_BRIGHT, "TurnStartFx"
	)
	if hp_cost > 0 and b.has_method("spawn_damage_number_at"):
		b.spawn_damage_number_at(center, hp_cost, maxf(48.0, cell_size))
	# 金币飘字：即使单位因扣血死亡（token 已移除）仍按格心播放。
	if gold_gain > 0:
		FloatTextPopup.spawn(
			b, center + Vector2(0.0, -cell_size * 0.22),
			"临 时 +%d" % gold_gain, GOLD_COLOR, GOLD_OUTLINE,
			cell_size, 0.62, 0.10, "TurnStartTempGold"
		)
	return PLAY_SECONDS


func _board():
	return _m._board if _m != null else null


## 去重键含索引与事件 13 字段内容、不含 seq：全量累积快照重投不会重播。
static func event_key(index: int, event: Dictionary) -> String:
	return "%d|%s|%s|%s|%s|%d|%d|%d|%d|%d|%d|%d|%s|%s" % [
		index,
		str(event.get("type", "")),
		str(event.get("side", "")),
		str(event.get("unit_id", "")),
		str(event.get("ability_id", "")),
		int(event.get("star", 0)),
		int(event.get("hp_cost", 0)),
		int(event.get("hp_before", 0)),
		int(event.get("hp_after", 0)),
		int(event.get("gold_gain", 0)),
		int(event.get("gold_after", 0)),
		int(event.get("temp_gold_after", 0)),
		str(event.get("cell", "")),
		str(event.get("died", false)),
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
