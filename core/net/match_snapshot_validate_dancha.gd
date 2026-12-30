extends RefCounted

## 快照校验叶子（format 35 · 胖子 / 奶茶妹）：
## - turn_start_seq / turn_start_events 成对（两者皆缺 = 旧 34 缺省兼容）；seq == events.size()；
##   上限 4096；每条恰好 13 字段（type 固定 "self_damage_gold"、side ∈ player/enemy、
##   unit_id/ability_id 非空 <=64、star 整数 1..3、hp_cost 1..99、hp_before 1..999999、
##   hp_after -9999..999999（自伤致死记录实际值可 <=0）、gold_gain 1..99、gold_after >=0 整数
##   （无上限，与 players[].gold 同口径）、temp_gold_after 0..999、
##   cell {col,row} 严格整数 0..7、died bool）；未知额外字段前向容忍。
## - heal_seq / heal_events 成对（两者皆缺 = 旧 34 缺省兼容）；每条恰好 11 字段
##   （type 固定 "heal_unit"、caster_id/ability_id/target_id 非空 <=64、target_cell 严格 0..7、
##   star 1..3、hp_before/hp_after/max_hp/healed 0..999999、target_is_hero bool）。
## - players[].temp_turn_gold：可选，存在须严格 int 0..999（拒 float/string/bool/null/负/超界）。
## - units[].free_ability_used：可选，须为 Dictionary、<=16 项、键非空 String <=64、值严格 true。
## 只校验形状与取值，不执行规则 / 不本地判定 / 不掷骰 / 不预测。

const FORMAT := preload("res://core/net/match_snapshot_format.gd")
const DANCHA_FORMAT := preload("res://core/net/match_snapshot_format_dancha.gd")


## 顶层 format 35 新增事件对总校验（turn_start 对 + heal 对）。
static func is_valid(snapshot: Dictionary) -> bool:
	if not is_valid_turn_start_block(snapshot):
		return false
	return is_valid_heal_block(snapshot)


## turn_start_seq / turn_start_events：成对存在；两者皆缺 → 旧 34 兼容通过。
static func is_valid_turn_start_block(snapshot: Dictionary) -> bool:
	var has_seq := snapshot.has("turn_start_seq")
	var has_events := snapshot.has("turn_start_events")
	if not has_seq and not has_events:
		return true
	if not has_seq or not has_events:
		return false
	var seq = snapshot.get("turn_start_seq")
	if not _is_seq_value(seq):
		return false
	var events = snapshot.get("turn_start_events")
	if not is_valid_turn_start_events(events):
		return false
	return int(seq) == (events as Array).size()


## heal_seq / heal_events：成对存在；两者皆缺 → 旧 34 兼容通过。
static func is_valid_heal_block(snapshot: Dictionary) -> bool:
	var has_seq := snapshot.has("heal_seq")
	var has_events := snapshot.has("heal_events")
	if not has_seq and not has_events:
		return true
	if not has_seq or not has_events:
		return false
	var seq = snapshot.get("heal_seq")
	if not _is_seq_value(seq):
		return false
	var events = snapshot.get("heal_events")
	if not is_valid_heal_events(events):
		return false
	return int(seq) == (events as Array).size()


static func is_valid_turn_start_events(value: Variant) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	var list: Array = value
	if list.size() > DANCHA_FORMAT.EVENTS_MAX:
		return false
	for raw in list:
		if typeof(raw) != TYPE_DICTIONARY:
			return false
		if not is_valid_turn_start_event(raw):
			return false
	return true


## 回合开始被动公开事件：按顺序校验（恰好 13 个必填字段；未知额外字段容忍）。
static func is_valid_turn_start_event(info: Dictionary) -> bool:
	for field in DANCHA_FORMAT.TURN_START_EVENT_FIELDS:
		if not info.has(field):
			return false
	if typeof(info.get("type", null)) != TYPE_STRING \
		or str(info.get("type", "")) != DANCHA_FORMAT.TURN_START_EVENT_TYPE:
		return false
	var side = info.get("side", null)
	if typeof(side) != TYPE_STRING or not FORMAT.SIDES.has(str(side)):
		return false
	for field in DANCHA_FORMAT.TURN_START_STRING_FIELDS:
		if not _is_non_empty_id(info.get(field, null)):
			return false
	if not _is_strict_int_in(info.get("star", null), DANCHA_FORMAT.STAR_MIN, DANCHA_FORMAT.STAR_MAX):
		return false
	if not _is_strict_int_in(
		info.get("hp_cost", null), DANCHA_FORMAT.HP_COST_MIN, DANCHA_FORMAT.HP_COST_MAX
	):
		return false
	if not _is_strict_int_in(
		info.get("hp_before", null), DANCHA_FORMAT.HP_BEFORE_MIN, DANCHA_FORMAT.HP_MAX
	):
		return false
	if not _is_strict_int_in(
		info.get("hp_after", null), DANCHA_FORMAT.HP_AFTER_MIN, DANCHA_FORMAT.HP_MAX
	):
		return false
	if not _is_strict_int_in(
		info.get("gold_gain", null), DANCHA_FORMAT.GOLD_GAIN_MIN, DANCHA_FORMAT.GOLD_GAIN_MAX
	):
		return false
	if not _is_strict_int_min(info.get("gold_after", null), DANCHA_FORMAT.GOLD_AFTER_MIN):
		return false
	if not _is_strict_int_in(
		info.get("temp_gold_after", null),
		DANCHA_FORMAT.TEMP_GOLD_AFTER_MIN, DANCHA_FORMAT.TEMP_GOLD_AFTER_MAX
	):
		return false
	if not _is_public_cell(info.get("cell", null)):
		return false
	if typeof(info.get("died", null)) != TYPE_BOOL:
		return false
	return true


static func is_valid_heal_events(value: Variant) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	var list: Array = value
	if list.size() > DANCHA_FORMAT.EVENTS_MAX:
		return false
	for raw in list:
		if typeof(raw) != TYPE_DICTIONARY:
			return false
		if not is_valid_heal_event(raw):
			return false
	return true


## 主动治疗公开事件：按顺序校验（恰好 11 个必填字段；未知额外字段容忍）。
static func is_valid_heal_event(info: Dictionary) -> bool:
	for field in DANCHA_FORMAT.HEAL_EVENT_FIELDS:
		if not info.has(field):
			return false
	if typeof(info.get("type", null)) != TYPE_STRING \
		or str(info.get("type", "")) != DANCHA_FORMAT.HEAL_EVENT_TYPE:
		return false
	for field in DANCHA_FORMAT.HEAL_STRING_FIELDS:
		if not _is_non_empty_id(info.get(field, null)):
			return false
	if not _is_strict_int_in(info.get("star", null), DANCHA_FORMAT.STAR_MIN, DANCHA_FORMAT.STAR_MAX):
		return false
	for field in ["hp_before", "hp_after", "max_hp", "healed"]:
		if not _is_strict_int_in(info.get(field, null), 0, DANCHA_FORMAT.HP_MAX):
			return false
	if not _is_public_cell(info.get("target_cell", null)):
		return false
	if typeof(info.get("target_is_hero", null)) != TYPE_BOOL:
		return false
	return true


## players[].temp_turn_gold：可选；存在须严格 int 0..999（旧 34 缺失通过）。
static func is_valid_player_info(player_info: Dictionary) -> bool:
	if not player_info.has(DANCHA_FORMAT.TEMP_TURN_GOLD_FIELD):
		return true
	var value = player_info.get(DANCHA_FORMAT.TEMP_TURN_GOLD_FIELD)
	if typeof(value) != TYPE_INT:
		return false
	return int(value) >= 0 and int(value) <= DANCHA_FORMAT.TEMP_TURN_GOLD_MAX


## units[].free_ability_used：可选；须为 Dictionary、<=16 项、键非空 <=64、值严格 true。
static func is_valid_free_ability_used(entry: Dictionary) -> bool:
	if not entry.has(DANCHA_FORMAT.FREE_ABILITY_USED_FIELD):
		return true
	var value = entry.get(DANCHA_FORMAT.FREE_ABILITY_USED_FIELD)
	if typeof(value) != TYPE_DICTIONARY:
		return false
	var entries: Dictionary = value
	if entries.size() > DANCHA_FORMAT.FREE_ABILITY_USED_MAX:
		return false
	for key in entries:
		if typeof(key) != TYPE_STRING and typeof(key) != TYPE_STRING_NAME:
			return false
		var ability_id := str(key)
		if ability_id == "" or ability_id.length() > DANCHA_FORMAT.ID_MAX_LEN:
			return false
		if typeof(entries[key]) != TYPE_BOOL or not bool(entries[key]):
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
		if int(amount) < 0 or int(amount) > DANCHA_FORMAT.CELL_MAX:
			return false
	return true


static func _is_non_empty_id(value: Variant) -> bool:
	return typeof(value) == TYPE_STRING and str(value) != "" \
		and str(value).length() <= DANCHA_FORMAT.ID_MAX_LEN


## 事件数值字段严格整数（拒 float / string / bool / null）。
static func _is_strict_int_in(value: Variant, minimum: int, maximum: int) -> bool:
	if typeof(value) != TYPE_INT:
		return false
	return int(value) >= minimum and int(value) <= maximum


## 仅下界校验（gold_after 无上限；仍严格 int）。
static func _is_strict_int_min(value: Variant, minimum: int) -> bool:
	if typeof(value) != TYPE_INT:
		return false
	return int(value) >= minimum


static func _is_seq_value(value: Variant) -> bool:
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return false
	if float(value) != floor(float(value)):
		return false
	return int(value) >= 0
