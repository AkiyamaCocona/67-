extends RefCounted

## 反击表现调度（纯表现层，状态驱动，decisions/0045）：
## 只读权威状态公开的 counterattack_seq / counterattack_events[]（本局全量累积，seq == size）。
## 每条事件复用普攻命中表现（近战前冲 / ranged=true 红色弹道；命中帧红闪 + 飘伤害数字；
## damage<=0 / blocked 不飘字沿用 play_attack 现有口径），入队 kind="counterattack"、
## estimate 1.0（目标有金刚不坏时由普攻表现带上亮字延迟）。
## 目标被反击打死 / 反击者同批已死时，必须在 sync_board_units 之前先锁视图
## （main_state_sync.sync_all 先调本控制器，再同步棋盘单位）。
## 去重键 = 索引 + 事件内容（全量累积快照重投不重播）；seq 回退（重赛 / 新局）清计数。
## 客机不本地判定反击、不算伤害、不预测，只按公开事件回放；180° 视角由棋盘翻格位，不旋转文字。

const ESTIMATE := 1.0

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


## 由 main_state_sync.sync_all() 调用（本地/房主/客机同一路径）；seq 未增长即返回。
func check(state) -> void:
	if state == null:
		return
	var raw_seq = state.get("counterattack_seq")
	var seq := int(raw_seq) if raw_seq != null else 0
	if seq <= _last_seq:
		# 重赛 / 新局把 seq 归零：同步回退计数，下一局事件才不会被吞。
		if seq < _last_seq:
			reset()
		return
	_last_seq = seq
	var raw_events = state.get("counterattack_events")
	var events: Array = raw_events if typeof(raw_events) == TYPE_ARRAY else []
	for i in events.size():
		var event = events[i]
		if typeof(event) != TYPE_DICTIONARY:
			continue
		var data: Dictionary = event
		if str(data.get("type", "")) != "counterattack":
			continue
		var key := event_key(i, data)
		if _seen.has(key):
			continue
		_seen[key] = true
		on_event(data)


## 单条公开事件 → 先预锁视图（同步，先于棋盘单位同步）+ 入队一次普攻命中表现。
## 缺 attacker_id / target_id / target_hp（<0）或自反等非法事件直接跳过（不入队、不锁输入）。
func on_event(event: Dictionary) -> void:
	var attacker_id := str(event.get("attacker_id", ""))
	var target_id := str(event.get("target_id", ""))
	if attacker_id == "" or target_id == "" or attacker_id == target_id:
		return
	var target_hp := int(event.get("target_hp", -1))
	if target_hp < 0:
		return
	var combat = _m.get("_combat_visuals") if _m != null else null
	if combat == null or not combat.has_method("prepare_counterattack_attack"):
		return
	var damage := maxi(0, int(event.get("damage", 0)))
	var ranged := bool(event.get("ranged", false))
	var cells := parsed_cells(event)
	var target_cell: Vector2i = cells["target_cell"]
	var plan: Dictionary = combat.prepare_counterattack_attack(
		attacker_id, target_id, damage, ranged, target_hp, target_cell
	)
	var play: Callable = plan.get("play", Callable())
	if not play.is_valid():
		return
	var estimate := maxf(ESTIMATE, float(plan.get("estimate", ESTIMATE)))
	if _enqueue.is_valid():
		_enqueue.call("counterattack", play, estimate)


## 解析事件两格：cell = 反击者格，target_cell = 被反击者格；缺省回落棋盘单位当前格，
## 仍未知时为哨兵 Vector2i(-1, -1)。只读棋盘公开视图坐标，不改核心坐标 / 不随 180° 翻转。
func parsed_cells(event: Dictionary) -> Dictionary:
	var attacker_id := str(event.get("attacker_id", ""))
	var target_id := str(event.get("target_id", ""))
	var cell := public_cell(event.get("cell"))
	if cell == Vector2i(-1, -1):
		cell = _unit_cell(attacker_id)
	var target_cell := public_cell(event.get("target_cell"))
	if target_cell == Vector2i(-1, -1):
		target_cell = _unit_cell(target_id)
	return {"cell": cell, "target_cell": target_cell}


func _board():
	return _m._board if _m != null else null


func _unit_cell(unit_id: String) -> Vector2i:
	var board = _board()
	if is_instance_valid(board) and board.has_method("unit_cell"):
		return board.unit_cell(unit_id)
	return Vector2i(-1, -1)


## 去重键含索引与事件 12 字段内容、不含 seq：全量累积快照重投不会重播；
## 同局不同索引的相同内容（风怒两击 / 多段技能）仍各自播放。
static func event_key(index: int, event: Dictionary) -> String:
	return "%d|%s|%s|%s|%s|%s|%d|%d|%s|%d|%d|%s" % [
		index,
		str(event.get("attacker_id", "")),
		str(event.get("target_id", "")),
		str(event.get("trigger", "")),
		str(event.get("cell", "")),
		str(event.get("target_cell", "")),
		int(event.get("damage", 0)),
		int(event.get("hp_lost", 0)),
		str(bool(event.get("blocked", false))),
		int(event.get("target_hp", -1)),
		int(event.get("reflected", 0)),
		str(bool(event.get("ranged", false))),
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
