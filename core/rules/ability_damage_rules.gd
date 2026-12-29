class_name AbilityDamageRules
extends RefCounted

## 主动技能伤害计算（2026-12-29 从 AbilityRules 等价抽取，控制核心文件行数）：
## - damage_max_hp_percent：按目标最大生命百分比（墨锋，直接扣 HP）；
## - damage：flat + power × 施法者 ATK，走 DamagePipeline（可吃 damage_bonus /
##   damage_reduction / 易伤），再加该技能的永久伤害加值；
## - flat_damage_preview：技能面板预览；honorable_kill_bonus：恰好击杀永久 +N。
## 纯函数：不碰场景树、输入、网络、随机。

const DamagePipelineScript := preload("res://core/rules/damage_pipeline.gd")


static func effect_damage(caster, target, ability: Dictionary) -> int:
	var effects = ability.get("effects", [])
	if typeof(effects) != TYPE_ARRAY:
		return 0
	var ability_id := str(ability.get("id", ""))
	var permanent: int = caster.ability_bonus(ability_id) if caster != null else 0
	var total := 0
	for effect in effects:
		if typeof(effect) != TYPE_DICTIONARY:
			continue
		var effect_type := str(effect.get("type", ""))
		if effect_type == "damage_max_hp_percent":
			var percent := float(effect.get("percent", 0.0))
			if percent <= 0.0:
				continue
			var raw := float(target.max_hp) * percent
			var amount := ceili(raw) if str(effect.get("rounding", "ceil")) == "ceil" \
				else int(floor(raw))
			total += maxi(0, amount)
		elif effect_type == "damage":
			var flat: int = maxi(0, int(effect.get("flat", 0))) + permanent
			total += DamagePipelineScript.compute_damage(
				caster,
				target,
				float(effect.get("power", 0.0)),
				flat,
				str(effect.get("damage_type", "magic")),
				false
			)
	return total


## 技能面板预览：flat 伤害 + 该技能的永久加值（不含目标相关修正）。
static func flat_damage_preview(caster, ability: Dictionary) -> int:
	var effects = ability.get("effects", [])
	if typeof(effects) != TYPE_ARRAY:
		return 0
	var ability_id := str(ability.get("id", ""))
	var permanent: int = caster.ability_bonus(ability_id) if caster != null else 0
	var total := 0
	for effect in effects:
		if typeof(effect) != TYPE_DICTIONARY:
			continue
		if str(effect.get("type", "")) == "damage":
			total += maxi(0, int(effect.get("flat", 0))) + permanent
	return total


## 技能数据里声明的「恰好击杀 → 永久伤害 +N」。
static func honorable_kill_bonus(ability: Dictionary) -> int:
	var effects = ability.get("effects", [])
	if typeof(effects) != TYPE_ARRAY:
		return 0
	var total := 0
	for effect in effects:
		if typeof(effect) != TYPE_DICTIONARY:
			continue
		if str(effect.get("type", "")) != "ability_damage_bonus":
			continue
		if str(effect.get("condition", "")) != "honorable_kill":
			continue
		total += maxi(0, int(effect.get("amount", 0)))
	return total
