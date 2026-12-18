class_name EnhancementRules
extends RefCounted

## 强化（筋斗云获得的技能）的通用词条/规则挂接。
##
## 强化数据可以在 effects 里声明通用词条/效果；获得强化时把它们写到单位上，
## 规则层只认挂接结果，不按强化 id 判断。当前支持：
## - 火眼金睛的 `truesight` 词条；
## - 通用 `action_quota` 效果（如三头六臂）：把 quotas 声明的独立行动额度类别
##   （move / attack / action_skill）写入 unit.action_quotas，每回合各类别分别可用 1 次。

const ActionRulesScript := preload("res://core/rules/action_rules.gd")

const TRUESIGHT := "truesight"
const EFFECT_ACTION_QUOTA := "action_quota"


## 强化数据是否带某个通用词条/效果类型。
static func has_effect(ability: Dictionary, effect_type: String) -> bool:
	if ability.is_empty() or effect_type == "":
		return false
	var effects = ability.get("effects", [])
	if not (effects is Array):
		return false
	for effect in effects:
		if typeof(effect) == TYPE_DICTIONARY \
			and str(effect.get("type", "")) == effect_type:
			return true
	return false


## 强化数据里的 action_quota 效果；没有返回空字典。
static func action_quota_effect(ability: Dictionary) -> Dictionary:
	if ability.is_empty():
		return {}
	var effects = ability.get("effects", [])
	if not (effects is Array):
		return {}
	for effect in effects:
		if typeof(effect) == TYPE_DICTIONARY \
			and str(effect.get("type", "")) == EFFECT_ACTION_QUOTA:
			return effect
	return {}


static func is_action_quota_ability(ability: Dictionary) -> bool:
	return not action_quota_effect(ability).is_empty()


## 强化声明的独立行动额度类别（仅保留 move / attack / action_skill；去重保序）。
static func action_quota_categories(ability: Dictionary) -> Array[String]:
	var result: Array[String] = []
	var effect := action_quota_effect(ability)
	if effect.is_empty():
		return result
	var raw = effect.get("quotas", [])
	if not (raw is Array):
		return result
	for value in raw:
		var category := str(value)
		if ActionRulesScript.ACTION_CATEGORIES.has(category) and not result.has(category):
			result.append(category)
	return result


## 把强化声明的通用词条/规则效果追加到单位；重复/未知强化跳过。
static func apply_traits(unit, enhancements: Array, abilities: Dictionary) -> void:
	if unit == null:
		return
	for value in enhancements:
		var enhancement_id := str(value)
		if enhancement_id == "":
			continue
		var ability: Dictionary = abilities.get(enhancement_id, {})
		if typeof(ability) != TYPE_DICTIONARY or ability.is_empty():
			continue
		if has_effect(ability, TRUESIGHT):
			unit.add_trait(TRUESIGHT)
		if has_effect(ability, EFFECT_ACTION_QUOTA):
			var categories := action_quota_categories(ability)
			if not categories.is_empty():
				unit.enable_action_categories(categories)
