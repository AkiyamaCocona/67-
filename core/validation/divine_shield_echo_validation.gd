class_name DivineShieldEchoValidation
extends RefCounted

## 峰哥「援盾」相关数据的校验叶子（ConfigDB 只接线，错误文案同 ConfigDB 风格）。
## 必须 type=="passive"、trigger=="on_ally_divine_shield_lost"、effects 恰好 1 条
## gain_keyword_on_ally_keyword_lost；keyword=="divine_shield"、amount 整数 1..99，
## exclude_self / include_hero 为 bool，side=="ally"，location=="board"。
## 仅对声明了该效果或该触发器的技能校验，其它技能不受影响。

const EFFECT_TYPE := "gain_keyword_on_ally_keyword_lost"
const TRIGGER := "on_ally_divine_shield_lost"
const KEYWORD := "divine_shield"
const SIDE_ALLY := "ally"
const LOCATION_BOARD := "board"
const AMOUNT_MIN := 1
const AMOUNT_MAX := 99


static func validate(ability: Dictionary, label: String) -> Array[String]:
	var errors: Array[String] = []
	var raw_effects = ability.get("effects", [])
	var effects: Array = raw_effects if typeof(raw_effects) == TYPE_ARRAY else []
	var matching: Array = []
	for item in effects:
		if typeof(item) == TYPE_DICTIONARY \
			and str((item as Dictionary).get("type", "")) == EFFECT_TYPE:
			matching.append(item)
	var trigger := str(ability.get("trigger", ""))
	if matching.is_empty() and trigger != TRIGGER:
		return errors
	if str(ability.get("type", "")) != "passive":
		errors.append("%s: %s requires type 'passive'" % [label, EFFECT_TYPE])
	if trigger != TRIGGER:
		errors.append("%s: %s requires trigger '%s'" % [label, EFFECT_TYPE, TRIGGER])
	if effects.size() != 1 or matching.size() != 1:
		errors.append("%s: %s requires exactly one %s effect" % [label, EFFECT_TYPE, EFFECT_TYPE])
		return errors
	var effect: Dictionary = matching[0]
	var keyword = effect.get("keyword", null)
	if typeof(keyword) != TYPE_STRING or str(keyword) != KEYWORD:
		errors.append("%s: %s.keyword must be '%s'" % [label, EFFECT_TYPE, KEYWORD])
	var amount = effect.get("amount", null)
	if not _is_int_in_range(amount, AMOUNT_MIN, AMOUNT_MAX):
		errors.append(
			"%s: %s.amount must be integer %d..%d"
			% [label, EFFECT_TYPE, AMOUNT_MIN, AMOUNT_MAX]
		)
	for flag in ["exclude_self", "include_hero"]:
		if typeof(effect.get(flag, null)) != TYPE_BOOL:
			errors.append("%s: %s.%s must be bool" % [label, EFFECT_TYPE, flag])
	if str(effect.get("side", "")) != SIDE_ALLY:
		errors.append("%s: %s.side must be '%s'" % [label, EFFECT_TYPE, SIDE_ALLY])
	if str(effect.get("location", "")) != LOCATION_BOARD:
		errors.append("%s: %s.location must be '%s'" % [label, EFFECT_TYPE, LOCATION_BOARD])
	return errors


static func _is_int_in_range(value: Variant, minimum: int, maximum: int) -> bool:
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return false
	if float(value) != floor(float(value)):
		return false
	return int(value) >= minimum and int(value) <= maximum
