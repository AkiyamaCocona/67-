class_name CombatResolution
extends RefCounted

## 一次普攻的战斗批次（2026-12-14 用户确认）：
##   伤害 → 反伤 → 吸血 → （调用方）死亡检查。
##
## - 反伤只在「实际掉血 > 0」且伤害来源是普攻时触发；防守者被这一击打死也照样触发。
## - 反伤对英雄 = min(反伤棋子稀有度 M, 反伤值 N)；普通攻击者按 N。
## - 吸血按实际掉血回复：打普通棋子回攻击者，打英雄回己方英雄。
## - 反伤不再是普攻，所以不会连锁；反伤伤害不触发吸血。
## - 吸血在死亡检查之前结算，因此可以把攻击者从致死反伤里救回来（用户选 A）。
##
## 纯逻辑：不碰场景树、输入、网络、文件。

const KeywordRulesScript := preload("res://core/rules/keyword_rules.gd")
const UnitDamageScript := preload("res://core/rules/unit_damage.gd")


static func resolve_basic_attack(state, attacker, target, raw_damage: int) -> Dictionary:
	var events: Array = []
	var hit: Dictionary = UnitDamageScript.apply(target, raw_damage)
	var hp_lost := int(hit.get("hp_lost", 0))
	var reflected_value := 0
	var reflected := 0
	var healed := 0

	if hp_lost > 0:
		# 反伤：只对普攻来源；防守者即使被这一击打死也会触发（同批次）。
		var thorns := KeywordRulesScript.thorns_value(target)
		if thorns > 0 and attacker != null:
			reflected_value = thorns
			if attacker.is_hero:
				var source_rarity := int(target.rarity)
				if source_rarity <= 0:
					source_rarity = thorns
				reflected_value = mini(source_rarity, thorns)
			var reflect_hit: Dictionary = UnitDamageScript.apply(attacker, reflected_value)
			reflected = int(reflect_hit.get("hp_lost", 0))
			events.append({
				"type": "thorns_triggered",
				"source_id": target.battle_unit_id,
				"target_id": attacker.battle_unit_id,
				"value": reflected_value,
				"damage": reflected,
				"blocked": bool(reflect_hit.get("blocked", false)),
			})

		# 吸血：只对普攻；按实际掉血。目标死亡也照常结算。
		if attacker != null and KeywordRulesScript.has_lifesteal(attacker):
			var amount := hp_lost
			if target.is_hero:
				var hero = state.get_hero(attacker.side) if state != null else null
				if hero != null:
					healed = int(hero.heal(amount))
			else:
				healed = int(attacker.heal(amount))
			events.append({
				"type": "lifesteal_triggered",
				"unit_id": attacker.battle_unit_id,
				"heal": healed,
				"to_hero": bool(target.is_hero),
			})

	return {
		"damage": hp_lost,
		"blocked": bool(hit.get("blocked", false)),
		"shield_broken": bool(hit.get("shield_broken", false)),
		"reflected": reflected,
		"reflected_value": reflected_value,
		"healed": healed,
		"events": events,
	}
