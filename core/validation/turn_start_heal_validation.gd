class_name TurnStartHealValidation
extends RefCounted

## 胖子 / 奶茶妹相关数据校验叶子（ConfigDB 只做最小接线，错误文案同 ConfigDB 风格）：
## - self_damage_temp_gold（胖子被动「减肥」）：仅 type=="passive" + trigger=="on_turn_start"，
##   effects 至多 1 条；hp_cost_by_star / gold_by_star 键恰 1/2/3（int/str 键兼容、不允许重复），
##   值整数 1..99；
## - hp_threshold_move（胖子被动「减肥」）：passive，effects 至多 1 条；
##   hp_percent 整数 1..100、mov 整数 1..9；
## - heal_unit（奶茶妹主动「续杯」）：type=="active"、gold_cost == 0（免费技能）、
##   action_cost == "none"、target.selector == "ally_board_any"、effects 至多 1 条、
##   once_per_turn 必须为 true；heal_by_star / hero_heal_by_star 键恰 1/2/3、值整数 0..999；
##   full_heal_by_star / allow_hero_by_star 键恰 1/2/3、值 bool。

const EFFECT_SELF_DAMAGE_TEMP_GOLD := "self_damage_temp_gold"
const EFFECT_HP_THRESHOLD_MOVE := "hp_threshold_move"
const EFFECT_HEAL_UNIT := "heal_unit"
const TARGET_SELECTOR_ALLY_BOARD_ANY := "ally_board_any"
const STAR_KEYS := ["1", "2", "3"]


static func _collect_effects(ability: Dictionary, effect_type: String) -> Array:
	var raw = ability.get("effects", [])
	var found: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return found
	for item in raw:
		if typeof(item) == TYPE_DICTIONARY \
			and str((item as Dictionary).get("type", "")) == effect_type:
			found.append(item)
	return found


static func _is_int_in_range(value: Variant, minimum: int, maximum: int) -> bool:
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return false
	if float(value) != floor(float(value)):
		return false
	return int(value) >= minimum and int(value) <= maximum


## 星级整数映射：必须对象、键恰 1/2/3（str/int 键兼容、不允许归一化重复键）、值整数区间内。
static func _validate_star_int_map(
	effect: Dictionary, field: String, min_value: int, max_value: int,
	context: String, label: String, errors: Array[String]
) -> void:
	if not effect.has(field):
		errors.append("%s: %s.%s missing" % [label, context, field])
		return
	var raw = effect.get(field)
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("%s: %s.%s must be an object" % [label, context, field])
		return
	var table: Dictionary = raw
	var seen: Dictionary = {}
	for key in table:
		var star_text := str(key)
		if not STAR_KEYS.has(star_text):
			errors.append(
				"%s: %s.%s key '%s' must be 1/2/3" % [label, context, field, star_text]
			)
			continue
		if seen.has(star_text):
			errors.append(
				"%s: %s.%s duplicate star %s" % [label, context, field, star_text]
			)
			continue
		seen[star_text] = true
		if not _is_int_in_range(table[key], min_value, max_value):
			errors.append(
				"%s: %s.%s.%s must be integer %d..%d"
				% [label, context, field, star_text, min_value, max_value]
			)
	for star_key in STAR_KEYS:
		if not seen.has(star_key):
			errors.append(
				"%s: %s.%s missing star %s" % [label, context, field, star_key]
			)


## 星级布尔映射：必须对象、键恰 1/2/3、值 bool。
static func _validate_star_bool_map(
	effect: Dictionary, field: String, context: String, label: String,
	errors: Array[String]
) -> void:
	if not effect.has(field):
		errors.append("%s: %s.%s missing" % [label, context, field])
		return
	var raw = effect.get(field)
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("%s: %s.%s must be an object" % [label, context, field])
		return
	var table: Dictionary = raw
	var seen: Dictionary = {}
	for key in table:
		var star_text := str(key)
		if not STAR_KEYS.has(star_text):
			errors.append(
				"%s: %s.%s key '%s' must be 1/2/3" % [label, context, field, star_text]
			)
			continue
		if seen.has(star_text):
			errors.append(
				"%s: %s.%s duplicate star %s" % [label, context, field, star_text]
			)
			continue
		seen[star_text] = true
		if typeof(table[key]) != TYPE_BOOL:
			errors.append(
				"%s: %s.%s.%s must be bool" % [label, context, field, star_text]
			)
	for star_key in STAR_KEYS:
		if not seen.has(star_key):
			errors.append(
				"%s: %s.%s missing star %s" % [label, context, field, star_key]
			)


static func validate_self_damage_temp_gold_effects(
	ability: Dictionary, label: String
) -> Array[String]:
	var errors: Array[String] = []
	var found := _collect_effects(ability, EFFECT_SELF_DAMAGE_TEMP_GOLD)
	if found.is_empty():
		return errors
	if str(ability.get("type", "")) != "passive":
		errors.append("%s: self_damage_temp_gold ability must be passive" % label)
	if str(ability.get("trigger", "")) != "on_turn_start":
		errors.append("%s: self_damage_temp_gold trigger must be on_turn_start" % label)
	if found.size() > 1:
		errors.append("%s: at most one self_damage_temp_gold effect" % label)
	var effect: Dictionary = found[0]
	_validate_star_int_map(
		effect, "hp_cost_by_star", 1, 99, "self_damage_temp_gold", label, errors
	)
	_validate_star_int_map(
		effect, "gold_by_star", 1, 99, "self_damage_temp_gold", label, errors
	)
	return errors


static func validate_hp_threshold_move_effects(
	ability: Dictionary, label: String
) -> Array[String]:
	var errors: Array[String] = []
	var found := _collect_effects(ability, EFFECT_HP_THRESHOLD_MOVE)
	if found.is_empty():
		return errors
	if str(ability.get("type", "")) != "passive":
		errors.append("%s: hp_threshold_move ability must be passive" % label)
	if found.size() > 1:
		errors.append("%s: at most one hp_threshold_move effect" % label)
	var effect: Dictionary = found[0]
	if not _is_int_in_range(effect.get("hp_percent", null), 1, 100):
		errors.append("%s: hp_threshold_move.hp_percent must be integer 1..100" % label)
	if not _is_int_in_range(effect.get("mov", null), 1, 9):
		errors.append("%s: hp_threshold_move.mov must be integer 1..9" % label)
	return errors


static func validate_heal_unit_effects(
	ability: Dictionary, label: String
) -> Array[String]:
	var errors: Array[String] = []
	var found := _collect_effects(ability, EFFECT_HEAL_UNIT)
	if found.is_empty():
		return errors
	if str(ability.get("type", "")) != "active":
		errors.append("%s: heal_unit ability must be active" % label)
	if str(ability.get("action_cost", "")) != "none":
		errors.append("%s: heal_unit action_cost must be 'none'" % label)
	if not ability.has("gold_cost"):
		errors.append("%s: heal_unit ability missing gold_cost" % label)
	elif not _is_int_in_range(ability.get("gold_cost"), 0, 0):
		errors.append("%s: heal_unit gold_cost must be 0 (free skill)" % label)
	_validate_heal_target(ability, label, errors)
	if found.size() > 1:
		errors.append("%s: at most one heal_unit effect" % label)
	_validate_heal_effect(found[0] as Dictionary, label, errors)
	return errors


static func _validate_heal_target(
	ability: Dictionary, label: String, errors: Array[String]
) -> void:
	var raw = ability.get("target", null)
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("%s: heal_unit target must be an object" % label)
		return
	if str((raw as Dictionary).get("selector", "")) != TARGET_SELECTOR_ALLY_BOARD_ANY:
		errors.append(
			"%s: heal_unit target.selector must be 'ally_board_any'" % label
		)


static func _validate_heal_effect(
	effect: Dictionary, label: String, errors: Array[String]
) -> void:
	if not effect.has("once_per_turn") \
		or typeof(effect.get("once_per_turn")) != TYPE_BOOL \
		or not bool(effect.get("once_per_turn")):
		errors.append("%s: heal_unit.once_per_turn must be true" % label)
	_validate_star_int_map(effect, "heal_by_star", 0, 999, "heal_unit", label, errors)
	_validate_star_int_map(
		effect, "hero_heal_by_star", 0, 999, "heal_unit", label, errors
	)
	_validate_star_bool_map(
		effect, "full_heal_by_star", "heal_unit", label, errors
	)
	_validate_star_bool_map(
		effect, "allow_hero_by_star", "heal_unit", label, errors
	)
