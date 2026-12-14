class_name EnhancementRules
extends RefCounted

## 强化（筋斗云获得的技能）的通用词条挂接。
##
## 强化数据可以在 effects 里声明通用词条；获得强化时把词条写到单位 traits，
## 规则层只认词条，不按强化 id 判断。当前只有火眼金睛的 "truesight"。

const TRUESIGHT := "truesight"


## 强化数据是否带某个通用词条。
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


## 把强化声明的通用词条追加到单位；重复/未知强化跳过。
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
