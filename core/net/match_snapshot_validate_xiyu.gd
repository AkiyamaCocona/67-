extends RefCounted

## 快照校验叶子（format 34 · 贝宁 / 犀玉）：召唤公开事件 summon_seq/summon_events、
## 三合排队 pending_merge_queue，以及 pending_merge 条目形状（与排队共用同一套校验）。
## 契约：
## - summon_seq / summon_events 成对（两者皆缺 = 旧 33 缺省兼容）；seq == events.size()；
##   上限 4096；每条恰好 8 字段（type 固定 "summon"、4 个非空字符串 <=64、star 整数 1..3、
##   side ∈ player/enemy、cell {col,row} 均为整数 0..7）；未知额外字段前向容忍。
## - pending_merge_queue：缺失 = 旧 33 兼容；存在须为 Array、长度 <= 32、每项为非空
##   pending_merge 形状对象（允许空数组）。
## 只校验形状与取值，不执行规则 / 不本地判定 / 不掷骰 / 不预测。

const FORMAT := preload("res://core/net/match_snapshot_format.gd")
const XFORMAT := preload("res://core/net/match_snapshot_format_xiyu.gd")
const XiaoxueValidateScript := preload("res://core/net/match_snapshot_validate_xiaoxue.gd")
const StealthRulesScript := preload("res://core/rules/stealth_rules.gd")


## 顶层 format 34 新增字段总校验（summon 事件对 + pending_merge_queue）。
## 不变量（G1）：pending_merge_queue 非空 ⇒ 顶层 pending_merge 必须为非空对象
## （队列仅在 head 存在时才有意义；阻止客机 is_pending_merge()==true 但
## pending_merge_side()=="" 的软锁快照）。
static func is_valid(snapshot: Dictionary) -> bool:
	if not is_valid_summon_block(snapshot):
		return false
	if not is_valid_queue(snapshot):
		return false
	var queue_value = snapshot.get("pending_merge_queue", [])
	if typeof(queue_value) == TYPE_ARRAY and not (queue_value as Array).is_empty():
		var head = snapshot.get("pending_merge", {})
		if typeof(head) != TYPE_DICTIONARY or (head as Dictionary).is_empty():
			return false
	return true


## summon_seq / summon_events：成对存在；两者皆缺 → 旧 33 兼容通过。
static func is_valid_summon_block(snapshot: Dictionary) -> bool:
	var has_seq := snapshot.has("summon_seq")
	var has_events := snapshot.has("summon_events")
	if not has_seq and not has_events:
		return true
	if not has_seq or not has_events:
		return false
	var seq = snapshot.get("summon_seq")
	if not _is_number(seq) or float(seq) != floor(float(seq)) or int(seq) < 0:
		return false
	var events = snapshot.get("summon_events")
	if not is_valid_summon_events(events):
		return false
	return int(seq) == (events as Array).size()


static func is_valid_summon_events(value: Variant) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	var list: Array = value
	if list.size() > XFORMAT.SUMMON_EVENTS_MAX:
		return false
	for raw in list:
		if typeof(raw) != TYPE_DICTIONARY:
			return false
		if not is_valid_summon_event(raw):
			return false
	return true


## 召唤公开事件：按顺序校验（恰好 8 个必填字段；未知额外字段容忍）。
static func is_valid_summon_event(info: Dictionary) -> bool:
	for field in XFORMAT.SUMMON_EVENT_FIELDS:
		if not info.has(field):
			return false
	if typeof(info.get("type", null)) != TYPE_STRING \
		or str(info.get("type", "")) != XFORMAT.SUMMON_EVENT_TYPE:
		return false
	for field in XFORMAT.SUMMON_STRING_FIELDS:
		if not _is_non_empty_id(info.get(field, null)):
			return false
	var star = info.get("star", null)
	if typeof(star) != TYPE_INT:
		return false
	if int(star) < XFORMAT.STAR_MIN or int(star) > XFORMAT.STAR_MAX:
		return false
	var side = info.get("side", null)
	if typeof(side) != TYPE_STRING or not FORMAT.SIDES.has(str(side)):
		return false
	if not _is_public_cell(info.get("cell", null)):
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
		if int(amount) < 0 or int(amount) > XFORMAT.CELL_MAX:
			return false
	return true


## pending_merge_queue：缺失 → 旧 33 兼容；存在须为 Array <= 32 项，每项为非空 pending_merge 形状。
static func is_valid_queue(snapshot: Dictionary) -> bool:
	if not snapshot.has("pending_merge_queue"):
		return true
	var value = snapshot.get("pending_merge_queue")
	if typeof(value) != TYPE_ARRAY:
		return false
	var list: Array = value
	if list.size() > XFORMAT.PENDING_MERGE_QUEUE_MAX:
		return false
	for raw in list:
		if typeof(raw) != TYPE_DICTIONARY:
			return false
		var entry: Dictionary = raw
		if entry.is_empty():
			return false
		if not is_valid_pending_merge(entry):
			return false
	return true


## pending_merge / pending_merge_queue 条目共用的形状校验（空字典 = 无待三合，仅顶层允许）。
static func is_valid_pending_merge(value: Variant) -> bool:
	if typeof(value) != TYPE_DICTIONARY:
		return false
	var pending: Dictionary = value
	if pending.is_empty():
		return true
	if typeof(pending.get("side", null)) != TYPE_STRING \
		or not FORMAT.SIDES.has(str(pending.get("side", ""))):
		return false
	if typeof(pending.get("piece_id", null)) != TYPE_STRING \
		or str(pending.get("piece_id", "")) == "":
		return false
	if not _is_number(pending.get("star", null)):
		return false
	if not _is_bonuses(pending.get("bonuses", {})):
		return false
	if pending.has("enhancements") and not _is_enhancements(pending.get("enhancements")):
		return false
	if pending.has("stealth") and not _is_stealth(pending.get("stealth")):
		return false
	if pending.has("keywords") and not _is_keyword_stacks(pending.get("keywords")):
		return false
	if pending.has("treasure_id") and not _is_treasure_id(pending.get("treasure_id")):
		return false
	if pending.has("enhancement_origins") \
		and not _is_enhancement_origins(pending.get("enhancement_origins")):
		return false
	if pending.has("haomao_spent") \
		and typeof(pending.get("haomao_spent")) != TYPE_BOOL:
		return false
	if pending.has("unit_id"):
		var pending_unit_id = pending.get("unit_id")
		if not _is_non_empty_id(pending_unit_id):
			return false
	# 限定技已用列表（format 32）：可选字符串数组（≤16 项、每项非空 ≤64）。
	if not XiaoxueValidateScript.is_valid_optional_limited_used(pending):
		return false
	return true


static func _is_non_empty_id(value: Variant) -> bool:
	return typeof(value) == TYPE_STRING and str(value) != "" \
		and str(value).length() <= XFORMAT.ID_MAX_LEN


static func _is_bonuses(value: Variant) -> bool:
	if typeof(value) != TYPE_DICTIONARY:
		return false
	for key in value:
		var amount = value[key]
		if typeof(amount) != TYPE_INT and typeof(amount) != TYPE_FLOAT:
			return false
	return true


static func _is_enhancements(value: Variant) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	var seen: Dictionary = {}
	for item in value:
		if typeof(item) != TYPE_STRING or str(item) == "":
			return false
		if seen.has(str(item)):
			return false
		seen[str(item)] = true
		if seen.size() > 32:
			return false
	return true


static func _is_stealth(value: Variant) -> bool:
	if not _is_number(value):
		return false
	return int(value) >= 0 and int(value) <= StealthRulesScript.MAX_TURNS


static func _is_keyword_stacks(value: Variant) -> bool:
	if typeof(value) != TYPE_DICTIONARY:
		return false
	var entries: Dictionary = value
	if entries.size() > 16:
		return false
	for key in entries:
		if typeof(key) != TYPE_STRING and typeof(key) != TYPE_STRING_NAME:
			return false
		if not _is_number(entries[key]):
			return false
		var amount := int(entries[key])
		if amount < 1 or amount > 99:
			return false
	return true


static func _is_treasure_id(value: Variant) -> bool:
	return typeof(value) == TYPE_STRING and str(value).length() <= XFORMAT.ID_MAX_LEN


static func _is_enhancement_origins(value: Variant) -> bool:
	if typeof(value) != TYPE_DICTIONARY:
		return false
	var entries: Dictionary = value
	if entries.size() > 32:
		return false
	for key in entries:
		if typeof(key) != TYPE_STRING and typeof(key) != TYPE_STRING_NAME:
			return false
		if str(key).length() > XFORMAT.ID_MAX_LEN:
			return false
		if typeof(entries[key]) != TYPE_STRING or str(entries[key]).length() > XFORMAT.ID_MAX_LEN:
			return false
	return true


static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT
