extends RefCounted

## 快照校验叶子（format 37 · 哲宇·炎之男 + 通用冻结）：
## - three_point_seq / three_point_events 成对（两者皆缺 = 旧 36 缺省兼容）；
##   seq == events.size()、上限 4096；每条恰好 17 字段（type ∈ three_point_cast /
##   three_point_shot、caster_id/target_id 非空字符串 <=64、cell/target_cell 严格
##   {col:int,row:int} 0..7、hit/buffed/chase/dodged/immune 严格 bool、
##   chance/roll 0..100 与 multiplier >=0 数值、damage/hp_lost/target_hp/frozen_turns
##   严格非负整数）；未知额外字段前向容忍。
## - freeze_seq / freeze_events 成对；每条恰好 9 字段（type ∈ freeze_applied /
##   freeze_expired / freeze_cleared、reason ∈ FREEZE_REASONS、side/owner_side ∈ SIDES、
##   unit_id 非空 <=64、remaining_turns 0..12、effect_id >= -1、cell 严格 0..7）。
## - units[].next_shot_buff 可选严格 bool、units[].frozen_turns 可选严格 int 0..12。
## 只校验形状与取值，不执行规则 / 不本地判定 / 不掷骰 / 不预测。

const FORMAT := preload("res://core/net/match_snapshot_format.gd")
const ZHEYU_FORMAT := preload("res://core/net/match_snapshot_format_zheyu.gd")


static func is_valid(snapshot: Dictionary) -> bool:
	if not is_valid_three_point_block(snapshot):
		return false
	if not is_valid_freeze_block(snapshot):
		return false
	return true


static func is_valid_three_point_block(snapshot: Dictionary) -> bool:
	var has_seq := snapshot.has("three_point_seq")
	var has_events := snapshot.has("three_point_events")
	if not has_seq and not has_events:
		return true
	if not has_seq or not has_events:
		return false
	var seq = snapshot.get("three_point_seq")
	if not _is_seq_value(seq):
		return false
	var events = snapshot.get("three_point_events")
	if not is_valid_three_point_events(events):
		return false
	return int(seq) == (events as Array).size()


static func is_valid_freeze_block(snapshot: Dictionary) -> bool:
	var has_seq := snapshot.has("freeze_seq")
	var has_events := snapshot.has("freeze_events")
	if not has_seq and not has_events:
		return true
	if not has_seq or not has_events:
		return false
	var seq = snapshot.get("freeze_seq")
	if not _is_seq_value(seq):
		return false
	var events = snapshot.get("freeze_events")
	if not is_valid_freeze_events(events):
		return false
	return int(seq) == (events as Array).size()


static func is_valid_three_point_events(value: Variant) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	var list: Array = value
	if list.size() > ZHEYU_FORMAT.THREE_POINT_EVENTS_MAX:
		return false
	for raw in list:
		if typeof(raw) != TYPE_DICTIONARY:
			return false
		if not is_valid_three_point_event(raw):
			return false
	return true


## 三分球公开事件 17 字段必填；未知额外字段容忍。
static func is_valid_three_point_event(info: Dictionary) -> bool:
	for field in ZHEYU_FORMAT.THREE_POINT_EVENT_FIELDS:
		if not info.has(field):
			return false
	var event_type = info.get("type", null)
	if typeof(event_type) != TYPE_STRING \
		or not ZHEYU_FORMAT.THREE_POINT_EVENT_TYPES.has(str(event_type)):
		return false
	for field in ZHEYU_FORMAT.THREE_POINT_STRING_FIELDS:
		if typeof(info.get(field, null)) != TYPE_STRING \
			or str(info.get(field, "")).length() > ZHEYU_FORMAT.ID_MAX_LEN:
			return false
	if not _is_public_cell(info.get("cell", null)):
		return false
	# cast 无目标：target_cell 可为 (-1,-1) 哨兵；shot 必须严格 0..7。
	var target_sentinel := str(event_type) == "three_point_cast"
	if not _is_public_cell(info.get("target_cell", null), target_sentinel):
		return false
	for field in ZHEYU_FORMAT.THREE_POINT_BOOL_FIELDS:
		if typeof(info.get(field, null)) != TYPE_BOOL:
			return false
	for field in ["chance", "roll"]:
		if not _is_float_in(info.get(field, null), 0.0, ZHEYU_FORMAT.CHANCE_MAX):
			return false
	if not _is_float_min(info.get("multiplier", null), 0.0):
		return false
	for field in ["damage", "hp_lost", "target_hp"]:
		if not _is_strict_int_min(info.get(field, null), 0):
			return false
	if not _is_strict_int_in(
		info.get("frozen_turns", null), 0, ZHEYU_FORMAT.FROZEN_TURNS_MAX
	):
		return false
	return true


static func is_valid_freeze_events(value: Variant) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	var list: Array = value
	if list.size() > ZHEYU_FORMAT.FREEZE_EVENTS_MAX:
		return false
	for raw in list:
		if typeof(raw) != TYPE_DICTIONARY:
			return false
		if not is_valid_freeze_event(raw):
			return false
	return true


## 冻结公开事件 9 字段必填；未知额外字段容忍。
static func is_valid_freeze_event(info: Dictionary) -> bool:
	for field in ZHEYU_FORMAT.FREEZE_EVENT_FIELDS:
		if not info.has(field):
			return false
	var event_type = info.get("type", null)
	if typeof(event_type) != TYPE_STRING \
		or not ZHEYU_FORMAT.FREEZE_EVENT_TYPES.has(str(event_type)):
		return false
	for field in ["caster_id", "unit_id"]:
		if typeof(info.get(field, null)) != TYPE_STRING \
			or str(info.get(field, "")).length() > ZHEYU_FORMAT.ID_MAX_LEN:
			return false
	if str(info.get("unit_id", "")) == "":
		return false
	for field in ["side", "owner_side"]:
		var side = info.get(field, null)
		if typeof(side) != TYPE_STRING or not FORMAT.SIDES.has(str(side)):
			return false
	var reason = info.get("reason", null)
	if typeof(reason) != TYPE_STRING \
		or not ZHEYU_FORMAT.FREEZE_REASONS.has(str(reason)):
		return false
	if not _is_strict_int_in(
		info.get("remaining_turns", null), 0, ZHEYU_FORMAT.FROZEN_TURNS_MAX
	):
		return false
	if not _is_strict_int_min(info.get("effect_id", null), ZHEYU_FORMAT.EFFECT_ID_MIN):
		return false
	return _is_public_cell(info.get("cell", null))


## units[] 可选公开字段：next_shot_buff 严格 bool；frozen_turns 严格 int 0..12。
static func is_valid_unit_fields(entry: Dictionary) -> bool:
	if entry.has(ZHEYU_FORMAT.UNIT_NEXT_SHOT_BUFF) \
		and typeof(entry.get(ZHEYU_FORMAT.UNIT_NEXT_SHOT_BUFF)) != TYPE_BOOL:
		return false
	if entry.has(ZHEYU_FORMAT.UNIT_FROZEN_TURNS) \
		and not _is_strict_int_in(
			entry.get(ZHEYU_FORMAT.UNIT_FROZEN_TURNS), 0, ZHEYU_FORMAT.FROZEN_TURNS_MAX
		):
		return false
	return true


## 公开格：严格 {col: int, row: int}，均在 0..7；缺键 / float / 越界 / 非字典均拒绝。
## allow_sentinel 仅用于 cast 的无目标 (-1,-1)；其余组合即使允许哨兵仍拒绝。
static func _is_public_cell(value: Variant, allow_sentinel := false) -> bool:
	if typeof(value) != TYPE_DICTIONARY:
		return false
	var cell: Dictionary = value
	if not cell.has("col") or not cell.has("row"):
		return false
	for axis in ["col", "row"]:
		var amount = cell.get(axis, null)
		if typeof(amount) != TYPE_INT:
			return false
		if allow_sentinel and int(amount) == -1:
			continue
		if int(amount) < 0 or int(amount) > ZHEYU_FORMAT.CELL_MAX:
			return false
	if allow_sentinel and int(cell["col"]) == -1 and int(cell["row"]) != -1:
		return false
	if allow_sentinel and int(cell["row"]) == -1 and int(cell["col"]) != -1:
		return false
	return true


static func _is_strict_int_in(value: Variant, minimum: int, maximum: int) -> bool:
	if typeof(value) != TYPE_INT:
		return false
	return int(value) >= minimum and int(value) <= maximum


static func _is_strict_int_min(value: Variant, minimum: int) -> bool:
	if typeof(value) != TYPE_INT:
		return false
	return int(value) >= minimum


static func _is_float_in(value: Variant, minimum: float, maximum: float) -> bool:
	if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
		return false
	var number := float(value)
	return number >= minimum and number <= maximum


static func _is_float_min(value: Variant, minimum: float) -> bool:
	if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
		return false
	return float(value) >= minimum


static func _is_seq_value(value: Variant) -> bool:
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return false
	if float(value) != floor(float(value)):
		return false
	return int(value) >= 0
