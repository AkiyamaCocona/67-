extends RefCounted

## 快照校验叶子（format 32 · 小雪）：三组公开事件（误打误撞 / 雪中迷途 / 闪避）、
## players[].confusion_turns、limited_used（units / bench / pending_merge）。
## 三组成对存在、seq == events.size()、上限 4096、逐事件必填字段 / 类型 / 枚举 /
## 数值 >= 0 / 格 0..7；未知额外字段前向容忍；旧 format 31 缺省整段跳过仍合法。
## 只校验形状与取值，不执行规则 / 不本地判定 / 不掷骰 / 不预测。

const XFORMAT := preload("res://core/net/match_snapshot_format_xiaoxue.gd")


## 顶层三组事件校验（任一组成对缺失 = 旧 31 缺省兼容；只出现其一或长度不一致拒绝）。
static func is_valid_events(snapshot: Dictionary) -> bool:
	if not _check_pair(snapshot, "misdirect_seq", "misdirect_events", "misdirect"):
		return false
	if not _check_pair(snapshot, "confusion_seq", "confusion_events", "confusion"):
		return false
	return _check_pair(snapshot, "dodge_seq", "dodge_events", "dodge")


static func _check_pair(
	snapshot: Dictionary, seq_key: String, events_key: String, kind: String
) -> bool:
	var has_seq := snapshot.has(seq_key)
	var has_events := snapshot.has(events_key)
	if not has_seq and not has_events:
		return true
	if not has_seq or not has_events:
		return false
	var seq = snapshot.get(seq_key)
	if not _is_number(seq) or int(seq) < 0:
		return false
	var events = snapshot.get(events_key)
	if not is_valid_events_of(events, kind):
		return false
	return int(seq) == (events as Array).size()


static func is_valid_events_of(value: Variant, kind: String) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	var list: Array = value
	if list.size() > XFORMAT.EVENTS_MAX:
		return false
	for raw in list:
		if typeof(raw) != TYPE_DICTIONARY:
			return false
		var info: Dictionary = raw
		match kind:
			"misdirect":
				if not is_valid_misdirect_event(info):
					return false
			"confusion":
				if not is_valid_confusion_event(info):
					return false
			"dodge":
				if not is_valid_dodge_event(info):
					return false
			_:
				return false
	return true


## 误打误撞（misdirect_attack，恰好 15 字段）。
static func is_valid_misdirect_event(info: Dictionary) -> bool:
	for field in XFORMAT.MISDIRECT_EVENT_FIELDS:
		if not info.has(field):
			return false
	if str(info.get("type", "")) != XFORMAT.MISDIRECT_EVENT_TYPE:
		return false
	for field in ["attacker_id", "chosen_target_id", "actual_target_id"]:
		if not _is_non_empty_id(info.get(field, null)):
			return false
	if not _is_optional_id(info.get("attack_fx", null)):
		return false
	for field in XFORMAT.MISDIRECT_CELL_FIELDS:
		if not is_valid_cell(info.get(field, null)):
			return false
	for field in XFORMAT.MISDIRECT_NUMERIC_FIELDS:
		var amount = info.get(field, null)
		if not _is_number(amount) or int(amount) < 0:
			return false
	for field in XFORMAT.MISDIRECT_BOOL_FIELDS:
		if typeof(info.get(field, null)) != TYPE_BOOL:
			return false
	return true


## 雪中迷途三种事件：cast(6) / redirect(9) / expired(4)。
static func is_valid_confusion_event(info: Dictionary) -> bool:
	var event_type := str(info.get("type", ""))
	if not XFORMAT.CONFUSION_EVENT_TYPES.has(event_type):
		return false
	var fields: Array = XFORMAT.CONFUSION_EVENT_FIELDS.get(event_type, [])
	for field in fields:
		if not info.has(field):
			return false
	if event_type == XFORMAT.CONFUSION_EVENT_CAST:
		return _valid_confusion_cast(info)
	if event_type == XFORMAT.CONFUSION_EVENT_REDIRECT:
		return _valid_confusion_redirect(info)
	return _valid_confusion_expired(info)


static func _valid_confusion_cast(info: Dictionary) -> bool:
	if not _is_non_empty_id(info.get("caster_id", null)):
		return false
	for field in ["caster_side", "target_side"]:
		var side = info.get(field, null)
		if typeof(side) != TYPE_STRING or not ["player", "enemy"].has(str(side)):
			return false
	if not is_valid_cell(info.get("cell", null)):
		return false
	var turns = info.get("remaining_turns", null)
	return _is_number(turns) and int(turns) >= 1


static func _valid_confusion_redirect(info: Dictionary) -> bool:
	for field in ["actor_id", "chosen_target_id", "actual_target_id"]:
		if not _is_non_empty_id(info.get(field, null)):
			return false
	var actor_side = info.get("actor_side", null)
	if typeof(actor_side) != TYPE_STRING or not ["player", "enemy"].has(str(actor_side)):
		return false
	if not XFORMAT.CONFUSION_ACTIONS.has(str(info.get("action", ""))):
		return false
	if not _is_optional_id(info.get("ability_id", null)):
		return false
	for field in ["chosen_cell", "actual_cell"]:
		if not is_valid_cell(info.get(field, null)):
			return false
	return true


static func _valid_confusion_expired(info: Dictionary) -> bool:
	for field in ["target_side", "owner_side"]:
		var side = info.get(field, null)
		if typeof(side) != TYPE_STRING or not ["player", "enemy"].has(str(side)):
			return false
	return XFORMAT.CONFUSION_EXPIRED_REASONS.has(str(info.get("reason", "")))


## 闪避（dodge，恰好 5 字段）。
static func is_valid_dodge_event(info: Dictionary) -> bool:
	for field in XFORMAT.DODGE_EVENT_FIELDS:
		if not info.has(field):
			return false
	if str(info.get("type", "")) != XFORMAT.DODGE_EVENT_TYPE:
		return false
	if not _is_non_empty_id(info.get("unit_id", null)):
		return false
	if not _is_optional_id(info.get("source_id", null)):
		return false
	if not XFORMAT.DODGE_SOURCE_KINDS.has(str(info.get("source_kind", ""))):
		return false
	return is_valid_cell(info.get("cell", null))


## players[side].confusion_turns 可选 int 0..12。
static func is_valid_player_info(player_info: Dictionary) -> bool:
	if not player_info.has("confusion_turns"):
		return true
	var turns = player_info.get("confusion_turns")
	if not _is_number(turns):
		return false
	var value := int(turns)
	return value >= 0 and value <= XFORMAT.CONFUSION_TURNS_MAX


## limited_used：Array ≤ 16 项、每项非空 String ≤ 64。
static func is_valid_limited_used(value: Variant) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	var list: Array = value
	if list.size() > XFORMAT.LIMITED_USED_MAX:
		return false
	for item in list:
		if typeof(item) != TYPE_STRING:
			return false
		var ability_id := str(item)
		if ability_id == "" or ability_id.length() > XFORMAT.LIMITED_USED_ID_MAX_LEN:
			return false
	return true


## 可选 limited_used（units[] / bench[] / pending_merge 共用）。
static func is_valid_optional_limited_used(entry: Dictionary) -> bool:
	if not entry.has("limited_used"):
		return true
	return is_valid_limited_used(entry.get("limited_used"))


## 格：Vector2i 或 {col,row}，必须在 8×8 棋盘内。
static func is_valid_cell(value: Variant) -> bool:
	if typeof(value) == TYPE_VECTOR2I:
		var vec: Vector2i = value
		return vec.x >= 0 and vec.y >= 0 \
			and vec.x <= XFORMAT.CELL_MAX and vec.y <= XFORMAT.CELL_MAX
	if typeof(value) != TYPE_DICTIONARY:
		return false
	var cell: Dictionary = value
	for axis in ["col", "row"]:
		if not _is_number(cell.get(axis, null)):
			return false
		var amount := int(cell.get(axis, -1))
		if amount < 0 or amount > XFORMAT.CELL_MAX:
			return false
	return true


static func _is_non_empty_id(value: Variant) -> bool:
	return typeof(value) == TYPE_STRING and str(value) != "" \
		and str(value).length() <= XFORMAT.ID_MAX_LEN


static func _is_optional_id(value: Variant) -> bool:
	return typeof(value) == TYPE_STRING and str(value).length() <= XFORMAT.ID_MAX_LEN


static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT
