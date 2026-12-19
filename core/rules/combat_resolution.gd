class_name CombatResolution
extends RefCounted

## 一次普攻的战斗批次（2026-12-14 用户确认；2026-12-17 接入减伤关键词与真伤管线）：
##   伤害（圣盾判定 / 减伤或真伤跳过减伤 / 金刚不坏减半） → 反伤 → 吸血 → （调用方）死亡检查。
##
## - 圣盾优先：目标有圣盾时先全额挡掉并破盾（最终伤害 0），不进入减伤；真伤也不绕圣盾。
## - 金刚不坏（猴哥 3★）：圣盾 / 保护罩之后、致命判定之前，所有来源伤害 max(1, ceil(x/2))；
##   反伤数值同样吃减半（UnitDamage.apply 统一处理），反伤 / 吸血按减半后 hp_lost。
## - 真伤 true_damage：跳过 damage_cut 关键词减伤（effective = raw，damage_cut = 0）；
##   通用 damage_reduction 已在 DamagePipeline 里按 damage_type="true" 跳过，易伤照常生效。
## - 减伤 damage_cut：无圣盾且非真伤时，目标普通棋子的减伤关键词使本次普攻伤害减 N，最低到 1；
##   只减普通攻击，反伤/吸血随之按减伤后的链路结算。
## - 反伤只在「实际掉血 > 0」且伤害来源是普攻时触发；防守者被这一击打死也照样触发。
##   反伤本身是固定数值，不走减伤；反伤对英雄 = min(反伤棋子稀有度 M, 反伤值 N)；普通攻击者按 N。
## - 吸血按实际掉血（减伤/真伤后的 hp_lost）回复：打普通棋子回攻击者，打英雄回己方英雄。
## - 反伤不再是普攻，所以不会连锁；反伤伤害不触发吸血。
## - 吸血在死亡检查之前结算，因此可以把攻击者从致死反伤里救回来（用户选 A）。
##
## 纯逻辑：不碰场景树、输入、网络、文件。

const KeywordRulesScript := preload("res://core/rules/keyword_rules.gd")
const UnitDamageScript := preload("res://core/rules/unit_damage.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")


static func resolve_basic_attack(
	state, attacker, target, raw_damage: int, true_damage := false
) -> Dictionary:
	var events: Array = []
	var raw := maxi(0, int(raw_damage))
	var damage_cut := 0
	var effective_damage := raw
	var target_immune: bool = target != null \
		and ProtectionShieldRulesScript.blocks_damage(target)
	# 圣盾/保护罩优先：直接交给 UnitDamage 全额挡掉，不触发减伤。
	if target != null and raw > 0 and not target_immune \
		and not KeywordRulesScript.has_divine_shield(target):
		# 真伤（定海神针持有者的普攻）跳过关键词减伤；非真伤按目标减伤值减 N。
		if not true_damage:
			effective_damage = KeywordRulesScript.reduce_basic_attack_damage(target, raw)
			damage_cut = raw - effective_damage
	var hit: Dictionary = UnitDamageScript.apply(target, effective_damage)
	var blocked := bool(hit.get("blocked", false))
	var hp_lost := int(hit.get("hp_lost", 0))
	# 实际展示/结算的伤害值：圣盾完全挡住为 0，否则为减伤/真伤后再吃金刚不坏减半的
	# 最终结算值（UnitDamage.apply 的 applied；旧数据/旁路回退 effective_damage）。
	var reported := 0 if blocked else int(hit.get("applied", effective_damage))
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
				# damage = 减半后结算值（旧数据回退 raw）；hp_lost = 实际掉血。
				"damage": int(reflect_hit.get("applied", reflected_value)),
				"jingang_halved": bool(reflect_hit.get("halved", false)),
				"blocked": bool(reflect_hit.get("blocked", false)),
				"hp_lost": reflected,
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
		"reported_damage": reported,
		"raw_damage": raw,
		"damage_cut": damage_cut,
		"true_damage": true_damage,
		"blocked": blocked,
		"immune": bool(hit.get("immune", false)),
		"shield_broken": bool(hit.get("shield_broken", false)),
		"reflected": reflected,
		"reflected_value": reflected_value,
		"healed": healed,
		"events": events,
	}
