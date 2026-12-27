class_name CombatResolution
extends RefCounted

## 一次普攻的战斗批次（2026-12-14 用户确认；2026-12-17 接入减伤关键词与真伤管线；
## 2026-12-22 接入卵神双被动抛硬币倍率，decisions/0044 §4）：
##   伤害（圣盾判定 / 抛硬币被动1 / 减伤或真伤跳过减伤 / 抛硬币被动2 / 金刚不坏减半）
##   → 反伤 → 吸血 → （调用方）死亡检查。
##
## - 圣盾优先：目标有圣盾时先全额挡掉并破盾（最终伤害 0），不进入减伤 / 不掷骰。
## - 画地为牢护罩：罩内单位免疫伤害（最终 0），同样不掷骰、不产事件（前置早退）。
## - 金刚不坏（猴哥 3★）：圣盾 / 保护罩之后、致命判定之前，所有来源伤害 max(1, ceil(x/2))；
##   反伤数值同样吃减半（UnitDamage.apply 统一处理），反伤 / 吸血按减半后 hp_lost。
## - 真伤 true_damage：跳过 damage_cut 关键词减伤（damage_cut = 0）；
##   通用 damage_reduction 已在 DamagePipeline 里按 damage_type="true" 跳过，易伤照常生效。
##   真伤普攻照常吃被动1（out）倍率、不触发被动2（in）（decisions/0044 §5.1 / §5.2）。
## - 卵神双被动固定插入点（decisions/0044 §4）：
##     final=raw 之后、damage_cut 之前 → 被动1（out，攻击方）；
##     damage_cut 之后、UnitDamage.apply 之前 → 被动2（in，受击方）。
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
const CoinFlipRulesScript := preload("res://core/rules/coin_flip_rules.gd")


## 卵神双被动（decisions/0044 §4，严格固定）：
##   被动1(out) 在 §9.2 final=raw 之后、damage_cut 之前；
##   damage_cut（目涅）之后；被动2(in) 在 damage_cut 之后、UnitDamage.apply 之前。
## 护罩 / 圣盾挡下时不掷骰、不产事件（前置早退）；真伤跳过 damage_cut 且不触发被动2。
static func _damage_modifiers(
	state, attacker, target, raw: int, true_damage: bool,
	abilities: Dictionary, coin_flip_rng
) -> Dictionary:
	var effective := raw
	var cut := 0
	var flip_events: Array = []
	var can_modify: bool = raw > 0 and target != null \
		and not ProtectionShieldRulesScript.blocks_damage(target) \
		and not KeywordRulesScript.has_divine_shield(target)
	if not can_modify:
		return {"damage": effective, "cut": cut, "events": flip_events}
	# 8. 被动1 以石击卵？：final=raw 之后、damage_cut 之前。
	var out_passive := CoinFlipRulesScript.outgoing(attacker, target, abilities)
	if not out_passive.is_empty():
		var out_flip := _resolve_flip(
			state, out_passive, coin_flip_rng, effective, attacker, attacker, target
		)
		effective = int(out_flip.get("damage", effective))
		flip_events.append(out_flip.get("event", {}))
	# 9. 目涅减伤：被动1 之后、被动2 之前；真伤跳过。
	if not true_damage:
		var cut_base := effective
		effective = KeywordRulesScript.reduce_basic_attack_damage(target, cut_base)
		cut = cut_base - effective
		# 10. 被动2 以卵击石？：damage_cut 之后、UnitDamage.apply 之前；真伤不触发。
		var in_passive := CoinFlipRulesScript.incoming(target, attacker, abilities)
		if not in_passive.is_empty():
			var in_flip := _resolve_flip(
				state, in_passive, coin_flip_rng, effective, target, attacker, target
			)
			effective = int(in_flip.get("damage", effective))
			flip_events.append(in_flip.get("event", {}))
	return {"damage": effective, "cut": cut, "events": flip_events}


## 掷一次硬币并产出公开事件；cell 取被动拥有者（caster）所在格。
static func _resolve_flip(
	state, found: Dictionary, coin_flip_rng, amount: int,
	caster, source, target
) -> Dictionary:
	var caster_cell := Vector2i(caster.pos) if caster != null else Vector2i.ZERO
	return CoinFlipRulesScript.resolve_modifier(
		amount, found, CoinFlipRulesScript.rng_for(state, coin_flip_rng),
		str(caster.battle_unit_id) if caster != null else "",
		str(source.battle_unit_id) if source != null else "",
		str(target.battle_unit_id) if target != null else "",
		caster_cell
	)


static func resolve_basic_attack(
	state, attacker, target, raw_damage: int, true_damage := false,
	abilities: Dictionary = {}, coin_flip_rng = null
) -> Dictionary:
	var events: Array = []
	var raw := maxi(0, int(raw_damage))
	var mods := _damage_modifiers(
		state, attacker, target, raw, true_damage, abilities, coin_flip_rng
	)
	var damage_cut := int(mods.get("cut", 0))
	var effective_damage := int(mods.get("damage", raw))
	var flip_events: Array = mods.get("events", [])
	if not flip_events.is_empty():
		CoinFlipRulesScript.record_events(state, flip_events)
		events.append_array(flip_events)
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
		"coin_flip_events": flip_events,
		"events": events,
	}
