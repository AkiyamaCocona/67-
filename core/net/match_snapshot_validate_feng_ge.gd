extends RefCounted

## 快照校验叶子（format 36 · 峰哥「援盾」）：
## - divine_shield_seq / divine_shield_events 成对（两者皆缺 = 旧 35 缺省兼容）；
##   seq == events.size()、上限 4096；每条恰好 8 字段（type 固定 "divine_shield_echo"、
##   caster_id / broken_unit_id / ability_id 非空 <=64、caster_side / broken_side ∈ SIDES、
##   broken_cell / caster_cell 严格 {col:int,row:int} 0..7）；未知额外字段前向容忍。
## 只校验形状与取值，不执行规则 / 不本地判定 / 不掷骰 / 不预测。

const FORMAT := preload("res://core/net/match_snapshot_format.gd")
const FENG_GE_FORMAT := preload("res://core/net/match_snapshot_format_feng_ge.gd")


static func is_valid(snapshot: Dictionary) -> bool:
	var has_seq := snapshot.has("divine_shield_seq")
	var has_events := snapshot.has("divine_shield_events")
	if not has_seq and not has_events:
		return true
	if not has_seq or not has_events:
		return false
	var seq = snapshot.get("divine_shield_seq")
	if not _is_seq_value(seq):
		return false
	var events = snapshot.get("divine_shield_events")
	if not is_valid_divine_shield_events(events):
		return false
	return int(seq) == (events as Array).size()


static func is_valid_divine_shield_events(value: Variant) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	var list: Array = value
	if list.size() > FENG_GE_FORMAT.DIVINE_SHIELD_EVENTS_MAX:
		return false
	for raw in list:
		if typeof(raw) != TYPE_DICTIONARY:
			return false
		if not is_valid_divine_shield_event(raw):
			return false
	return true


## 破盾回盾公开事件：按顺序校验（恰好 8 个必填字段；未知额外字段容忍）。
static func is_valid_divine_shield_event(info: Dictionary) -> bool:
	for field in FENG_GE_FORMAT.DIVINE_SHIELD_EVENT_FIELDS:
		if not info.has(field):
			return false
	if typeof(info.get("type", null)) != TYPE_STRING \
		or str(info.get("type", "")) != FENG_GE_FORMAT.DIVINE_SHIELD_EVENT_TYPE:
		return false
	for field in ["caster_id", "broken_unit_id", "ability_id"]:
		if not _is_non_empty_id(info.get(field, null)):
			return false
	for field in ["caster_side", "broken_side"]:
		var side = info.get(field, null)
		if typeof(side) != TYPE_STRING or not FORMAT.SIDES.has(str(side)):
			return false
	for field in FENG_GE_FORMAT.DIVINE_SHIELD_CELL_FIELDS:
		if not _is_public_cell(info.get(field, null)):
			return false
	return true


## 公开格：严格 {col: int, row: int}，均在 0..7；缺键 / float / 越界 / 非字典均拒绝。
static func _is_public_cell(value: Variant) -> bool:
	if typeof(value) != TYPE_DICTIONARY:
		return false
	var cell: Dictionary = value
	if not cell.has("col") or not cell.has("row"):
		return false
	for axis in ["col", "row"]:
		var amount = cell.get(axis, null)
		if typeof(amount) != TYPE_INT:
			return false
		if int(amount) < 0 or int(amount) > FENG_GE_FORMAT.CELL_MAX:
			return false
	return true


static func _is_non_empty_id(value: Variant) -> bool:
	return typeof(value) == TYPE_STRING and str(value) != "" \
		and str(value).length() <= FENG_GE_FORMAT.ID_MAX_LEN


static func _is_seq_value(value: Variant) -> bool:
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return false
	if float(value) != floor(float(value)):
		return false
	return int(value) >= 0
