class_name SummonHpAuraValidation
extends RefCounted

## 贝宁 / 犀玉相关数据校验叶子（ConfigDB 只做最小接线，错误文案同 ConfigDB 风格）：
## - summon_unit（贝宁「唤犀」）：active、无 target、action_cost "action"、
##   gold_cost 整数 0..99、effects 至多 1 条；piece_id 非空 string、star 1..3、
##   count == 1、placement == "adjacent_right"、require_friendly_zone bool；
## - friendly_stat_buff（犀玉「玉润」）：passive、trigger 缺省或 on_turn_end、
##   effects 至多 1 条；stat == "max_hp"、amount_by_star / radius_by_star 键恰 1/2/3、
##   amount 整数 1..99、radius 整数 1..7、pattern == "chebyshev"、
##   exclude_self bool、target == "friendly_normal"；
## - gold_cost_by_star（任意 ability 可选，唤犀按星级费用）：Dictionary、键仅 "1"/"2"/"3"
##   （兼容 int 键归一、允许仅配置部分星级、缺省回退 gold_cost）、值整数 0..99
##   （拒非整数 float / string / bool / null / 负 / 超界）。

const EFFECT_SUMMON_UNIT := "summon_unit"
const EFFECT_FRIENDLY_STAT_BUFF := "friendly_stat_buff"
const SUPPORTED_PLACEMENT := "adjacent_right"
const SUPPORTED_STAT := "max_hp"
const SUPPORTED_PATTERN := "chebyshev"
const SUPPORTED_TARGET := "friendly_normal"
const TRIGGER_TURN_END := "on_turn_end"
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


static func validate_summon_unit_effects(ability: Dictionary, label: String) -> Array[String]:
	var errors: Array[String] = []
	var found := _collect_effects(ability, EFFECT_SUMMON_UNIT)
	if found.is_empty():
		return errors
	if str(ability.get("type", "")) != "active":
		errors.append("%s: summon_unit ability must be active" % label)
	if ability.has("target"):
		errors.append("%s: summon_unit ability must not declare target" % label)
	if str(ability.get("action_cost", "")) != "action":
		errors.append("%s: summon_unit action_cost must be 'action'" % label)
	if not ability.has("gold_cost"):
		errors.append("%s: summon_unit ability missing gold_cost" % label)
	elif not _is_int_in_range(ability.get("gold_cost"), 0, 99):
		errors.append("%s: summon_unit gold_cost must be integer 0..99" % label)
	if found.size() > 1:
		errors.append("%s: at most one summon_unit effect" % label)
	_validate_summon_effect(found[0] as Dictionary, label, errors)
	return errors


static func _validate_summon_effect(
	effect: Dictionary, label: String, errors: Array[String]
) -> void:
	var piece_id = effect.get("piece_id", null)
	if typeof(piece_id) != TYPE_STRING or str(piece_id) == "":
		errors.append("%s: summon_unit.piece_id must be a non-empty string" % label)
	if not _is_int_in_range(effect.get("star", null), 1, 3):
		errors.append("%s: summon_unit.star must be integer 1..3" % label)
	if not _is_int_in_range(effect.get("count", null), 1, 1):
		errors.append("%s: summon_unit.count must be 1" % label)
	if str(effect.get("placement", "")) != SUPPORTED_PLACEMENT:
		errors.append("%s: summon_unit.placement must be 'adjacent_right'" % label)
	if not effect.has("require_friendly_zone") \
		or typeof(effect.get("require_friendly_zone")) != TYPE_BOOL:
		errors.append("%s: summon_unit.require_friendly_zone must be bool" % label)


static func validate_friendly_stat_buff_effects(
	ability: Dictionary, label: String
) -> Array[String]:
	var errors: Array[String] = []
	var found := _collect_effects(ability, EFFECT_FRIENDLY_STAT_BUFF)
	if found.is_empty():
		return errors
	if str(ability.get("type", "")) != "passive":
		errors.append("%s: friendly_stat_buff ability must be passive" % label)
	var trigger := str(ability.get("trigger", TRIGGER_TURN_END))
	if trigger != TRIGGER_TURN_END:
		errors.append("%s: friendly_stat_buff trigger must be on_turn_end" % label)
	if found.size() > 1:
		errors.append("%s: at most one friendly_stat_buff effect" % label)
	_validate_stat_buff_effect(found[0] as Dictionary, label, errors)
	return errors


static func _validate_stat_buff_effect(
	effect: Dictionary, label: String, errors: Array[String]
) -> void:
	if str(effect.get("stat", "")) != SUPPORTED_STAT:
		errors.append("%s: friendly_stat_buff.stat must be 'max_hp'" % label)
	if str(effect.get("pattern", "")) != SUPPORTED_PATTERN:
		errors.append("%s: friendly_stat_buff.pattern must be 'chebyshev'" % label)
	if str(effect.get("target", "")) != SUPPORTED_TARGET:
		errors.append("%s: friendly_stat_buff.target must be 'friendly_normal'" % label)
	if not effect.has("exclude_self") or typeof(effect.get("exclude_self")) != TYPE_BOOL:
		errors.append("%s: friendly_stat_buff.exclude_self must be bool" % label)
	_validate_star_map(effect, "amount_by_star", 1, 99, label, errors)
	_validate_star_map(effect, "radius_by_star", 1, 7, label, errors)


## 任意 ability 可选字段 gold_cost_by_star（按星级金币费用）：
## 须为 Dictionary；键仅 "1"/"2"/"3"（兼容 int 键归一）；允许子集（缺省回退 gold_cost）；
## 值为整数 0..99（Godot JSON 整数为 float，故按数值整值判定；拒非整数 float / string /
## bool / null / 负 / 超界）。
static func validate_gold_cost_by_star(ability: Dictionary, label: String) -> Array[String]:
	var errors: Array[String] = []
	if typeof(ability) != TYPE_DICTIONARY or not ability.has("gold_cost_by_star"):
		return errors
	var raw = ability.get("gold_cost_by_star")
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("%s: gold_cost_by_star must be an object" % label)
		return errors
	var table: Dictionary = raw
	var seen: Dictionary = {}
	for key in table:
		var star_text := str(key)
		if not STAR_KEYS.has(star_text):
			errors.append(
				"%s: gold_cost_by_star key '%s' must be 1/2/3" % [label, star_text]
			)
			continue
		if seen.has(star_text):
			errors.append(
				"%s: gold_cost_by_star duplicate star %s" % [label, star_text]
			)
			continue
		seen[star_text] = true
		if not _is_int_in_range(table[key], 0, 99):
			errors.append(
				"%s: gold_cost_by_star.%s must be integer 0..99" % [label, star_text]
			)
	return errors


## 星级映射：必须对象、键恰 1/2/3（str 或 int 键兼容）、值为区间内整数。
static func _validate_star_map(
	effect: Dictionary, field: String, min_value: int, max_value: int,
	label: String, errors: Array[String]
) -> void:
	if not effect.has(field):
		errors.append("%s: friendly_stat_buff.%s missing" % [label, field])
		return
	var raw = effect.get(field)
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("%s: friendly_stat_buff.%s must be an object" % [label, field])
		return
	var table: Dictionary = raw
	var seen: Dictionary = {}
	for key in table:
		var star_text := str(key)
		if not STAR_KEYS.has(star_text):
			errors.append(
				"%s: friendly_stat_buff.%s key '%s' must be 1/2/3"
				% [label, field, star_text]
			)
			continue
		if seen.has(star_text):
			errors.append(
				"%s: friendly_stat_buff.%s duplicate star %s" % [label, field, star_text]
			)
			continue
		seen[star_text] = true
		if not _is_int_in_range(table[key], min_value, max_value):
			errors.append(
				"%s: friendly_stat_buff.%s.%s must be integer %d..%d"
				% [label, field, star_text, min_value, max_value]
			)
	for star_key in STAR_KEYS:
		if not seen.has(star_key):
			errors.append(
				"%s: friendly_stat_buff.%s missing star %s" % [label, field, star_key]
			)
