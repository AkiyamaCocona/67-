class_name CombatResolution
extends RefCounted

## 一次普攻的战斗批次（2026-12-14 用户确认；2026-12-17 接入减伤关键词与真伤管线；
## 2026-12-22 接入卵神双被动抛硬币倍率，decisions/0044 §4；
## 2026-12-28 接入通用关键词「反击」counterattack，decisions/0045）：
##   伤害（圣盾判定 / 抛硬币被动1 / 减伤或真伤跳过减伤 / 抛硬币被动2 / 金刚不坏减半）
##   → 荆棘（实际掉血 → 被荆棘命中的单位若拥有反击则立即反击原目标 trigger=thorns）
##   → 吸血 → 受击者若拥有反击则反击攻击者 trigger=attack
##   → （调用方）死亡检查。
##
## - 圣盾优先：目标有圣盾时先全额挡掉并破盾（最终伤害 0），不进入减伤 / 不掷骰。
## - 画地为牢护罩：罩内单位免疫伤害（最终 0），同样不掷骰、不产事件（前置早退）。
## - 金刚不坏（猴哥 3★）：圣盾 / 保护罩之后、致命判定之前，所有来源伤害 max(1, ceil(x/2))；
##   荆棘数值同样吃减半（UnitDamage.apply 统一处理），荆棘 / 吸血按减半后 hp_lost。
## - 真伤 true_damage：跳过 damage_cut 关键词减伤（damage_cut = 0）；
##   通用 damage_reduction 已在 DamagePipeline 里按 damage_type="true" 跳过，易伤照常生效。
##   真伤普攻照常吃被动1（out）倍率、不触发被动2（in）（decisions/0044 §5.1 / §5.2）。
## - 卵神双被动固定插入点（decisions/0044 §4）：
##     final=raw 之后、damage_cut 之前 → 被动1（out，攻击方）；
##     damage_cut 之后、UnitDamage.apply 之前 → 被动2（in，受击方）。
## - 减伤 damage_cut：无圣盾且非真伤时，目标普通棋子的减伤关键词使本次普攻伤害减 N，最低到 1；
##   只减普通攻击，荆棘/吸血随之按减伤后的链路结算。
## - 荆棘只在「实际掉血 > 0」且伤害来源是普攻时触发；防守者被这一击打死也照样触发。
##   荆棘本身是固定数值，不走减伤；荆棘对英雄 = min(荆棘棋子稀有度 M, 荆棘值 N)；普通攻击者按 N。
## - 吸血按实际掉血（减伤/真伤后的 hp_lost）回复：打普通棋子回攻击者，打英雄回己方英雄。
## - 荆棘不再是普攻，所以不会连锁；荆棘伤害不触发吸血。
## - 吸血在死亡检查之前结算，因此可以把攻击者从致死荆棘里救回来（用户选 A）。
## - 反击（counterattack）：实际掉血（hp_lost > 0）才触发；来源须为仍在本方棋盘上的敌方单位
##   （pending_death 仍可被反击）；来源在画地为牢护罩内不反击；无视射程/嘲讽/隐身/active_side；
##   不消耗行动/额度、不受召唤失调与定身限制；反击本体走同一普攻管线但 allow_counterattack=false
##   （嵌套深度 ≤1，不产生反击链）；反击命中火眼标记目标同样消耗标记（与普攻一致）；
##   公开事件全量累积到 state.counterattack_events，
##   counterattack_seq == counterattack_events.size()（decisions/0045 §3.3 恰好 12 字段）。
## - thorns_events 一批最多两条（外层荆棘 + 嵌套反击内荆棘，各自自带正确 cell，字段形状不变 8 字段）。
## - 闪避 dodge（2026-12-29 按 spec 推荐默认）：严格在 护罩 / 圣盾 之后、上游修正（卵神/减伤）之前；
##   护罩或圣盾在场时不掷骰；闪避成功整个伤害实例无效（hp_lost 0、不触发减伤/金刚/毫毛/卵神币/
##   荆棘/吸血/反击），dodge 公开事件由 DodgeRules 记录（source_kind attack/counterattack/thorns）。
##
## 纯逻辑：不碰场景树、输入、网络、文件。

const KeywordRulesScript := preload("res://core/rules/keyword_rules.gd")
const UnitDamageScript := preload("res://core/rules/unit_damage.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")
const CoinFlipRulesScript := preload("res://core/rules/coin_flip_rules.gd")
const AttackDamageRulesScript := preload("res://core/rules/attack_damage_rules.gd")
const TreasureRulesScript := preload("res://core/rules/treasure_rules.gd")
const HuoyanRulesScript := preload("res://core/rules/huoyan_rules.gd")
const DodgeRulesScript := preload("res://core/rules/dodge_rules.gd")
const CombatEventsRulesScript := preload("res://core/rules/combat_events_rules.gd")

## 反击公开事件存储键（与快照 format 30 / MatchState 字段同名）。
const COUNTERATTACK_EVENTS_META := CombatEventsRulesScript.COUNTERATTACK_EVENTS_META
const COUNTERATTACK_SEQ_META := CombatEventsRulesScript.COUNTERATTACK_SEQ_META
const COUNTERATTACK_TRIGGERS := ["attack", "skill", "thorns"]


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


## 一次普攻批次。allow_counterattack=true 时按固定插入点触发反击（嵌套调用传 false）；
## treasures 透传给反击 raw 计算与 ranged 判定；source_kind ∈ attack/counterattack（闪避来源类型）。
## 返回含 counterattack_events / dodged。
static func resolve_basic_attack(
	state, attacker, target, raw_damage: int, true_damage := false,
	abilities: Dictionary = {}, coin_flip_rng = null,
	allow_counterattack := true, treasures: Dictionary = {},
	source_kind := DodgeRulesScript.SOURCE_ATTACK
) -> Dictionary:
	var events: Array = []
	var counterattack_events: Array = []
	var raw := maxi(0, int(raw_damage))
	# 闪避：护罩 / 圣盾优先（不掷不破盾）；成功则整个伤害实例无效（不掷卵神币、不走减伤/金刚/毫毛）。
	if raw > 0 and _dodge_blocks_damage(state, target, attacker, source_kind):
		return {
			"damage": 0, "reported_damage": 0, "raw_damage": raw, "damage_cut": 0,
			"true_damage": true_damage, "blocked": false, "immune": false,
			"shield_broken": false, "reflected": 0, "reflected_value": 0, "healed": 0,
			"coin_flip_events": [], "echo_events": [], "events": events,
			"counterattack_events": counterattack_events, "dodged": true,
		}
	var mods := _damage_modifiers(
		state, attacker, target, raw, true_damage, abilities, coin_flip_rng
	)
	var damage_cut := int(mods.get("cut", 0))
	var effective_damage := int(mods.get("damage", raw))
	var flip_events: Array = mods.get("events", [])
	if not flip_events.is_empty():
		CoinFlipRulesScript.record_events(state, flip_events)
		events.append_array(flip_events)
	var hit: Dictionary = UnitDamageScript.apply(target, effective_damage, state, abilities)
	var echo_events: Array = hit.get("echo_events", [])
	events.append_array(echo_events)
	var blocked := bool(hit.get("blocked", false))
	var hp_lost := int(hit.get("hp_lost", 0))
	# 实际展示/结算的伤害值：圣盾完全挡住为 0，否则为减伤/真伤后再吃金刚不坏减半的
	# 最终结算值（UnitDamage.apply 的 applied；旧数据/旁路回退 effective_damage）。
	var reported := 0 if blocked else int(hit.get("applied", effective_damage))
	var post := {"reflected_value": 0, "reflected": 0, "healed": 0}
	if hp_lost > 0:
		post = _apply_post_damage_effects(
			state, attacker, target, hp_lost, allow_counterattack,
			abilities, treasures, events, counterattack_events
		)
	return {
		"damage": hp_lost,
		"reported_damage": reported,
		"raw_damage": raw,
		"damage_cut": damage_cut,
		"true_damage": true_damage,
		"blocked": blocked,
		"immune": bool(hit.get("immune", false)),
		"shield_broken": bool(hit.get("shield_broken", false)),
		"reflected": int(post.get("reflected", 0)),
		"reflected_value": int(post.get("reflected_value", 0)),
		"healed": int(post.get("healed", 0)),
		"coin_flip_events": flip_events,
		"echo_events": echo_events,
		"events": events,
		"counterattack_events": counterattack_events,
		"dodged": false,
	}


## 闪避判定唯一入口：护罩（免疫）或圣盾先手 → 不掷骰；否则由 DodgeRules 掷骰并记录事件。
static func _dodge_blocks_damage(state, target, source, source_kind: String) -> bool:
	if target == null or source == null:
		return false
	if ProtectionShieldRulesScript.blocks_damage(target) \
		or KeywordRulesScript.has_divine_shield(target):
		return false
	return DodgeRulesScript.roll(state, target, source, source_kind)


## 实际掉血后的固定顺序：荆棘（含被荆棘命中者反击 trigger=thorns）→ 吸血 → 受击者反击（trigger=attack）。
static func _apply_post_damage_effects(
	state, attacker, target, hp_lost: int, allow_counterattack: bool,
	abilities: Dictionary, treasures: Dictionary,
	events: Array, counterattack_events: Array
) -> Dictionary:
	var thorns_res := _apply_thorns_reflect(
		state, attacker, target, allow_counterattack,
		abilities, treasures, events, counterattack_events
	)
	var healed := _apply_lifesteal(state, attacker, target, hp_lost, events)
	if allow_counterattack:
		_append_counterattack(
			state, target, attacker, "attack", abilities, treasures,
			counterattack_events, events
		)
	return {
		"reflected_value": int(thorns_res.get("value", 0)),
		"reflected": int(thorns_res.get("reflected", 0)),
		"healed": healed,
	}


## 荆棘块（hp_lost > 0 时）：固定数值伤害 → 反射实际掉血 > 0 且允许时立刻反击原目标
## （trigger=thorns，嵌套 allow_counterattack=false）。返回 {value: 原始荆棘, reflected: 实际掉血}。
static func _apply_thorns_reflect(
	state, attacker, target, allow_counterattack: bool,
	abilities: Dictionary, treasures: Dictionary,
	events: Array, counterattack_events: Array
) -> Dictionary:
	var thorns := KeywordRulesScript.thorns_value(target)
	if thorns <= 0 or attacker == null:
		return {"value": 0, "reflected": 0}
	var reflected_value := thorns
	if attacker.is_hero:
		var source_rarity := int(target.rarity)
		if source_rarity <= 0:
			source_rarity = thorns
		reflected_value = mini(source_rarity, thorns)
	# 荆棘伤害可被闪避（来源 = 荆棘拥有者 target；护罩 / 圣盾优先不掷）；成功则不产后续反击。
	if _dodge_blocks_damage(state, attacker, target, DodgeRulesScript.SOURCE_THORNS):
		events.append({
			"type": "thorns_triggered",
			"source_id": target.battle_unit_id,
			"target_id": attacker.battle_unit_id,
			"value": reflected_value,
			"damage": 0,
			"jingang_halved": false,
			"blocked": false,
			"hp_lost": 0,
			"cell": Vector2i(attacker.pos),
			"dodged": true,
		})
		return {"value": reflected_value, "reflected": 0}
	var reflect_hit: Dictionary = UnitDamageScript.apply(attacker, reflected_value, state, abilities)
	events.append_array(reflect_hit.get("echo_events", []))
	var reflected := int(reflect_hit.get("hp_lost", 0))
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
		# 荆棘承受者（本层 attacker）所在格；嵌套反击里即反击者格，供公开事件取格。
		"cell": Vector2i(attacker.pos),
	})
	if reflected > 0 and allow_counterattack:
		_append_counterattack(
			state, attacker, target, "thorns", abilities, treasures,
			counterattack_events, events
		)
	return {"value": reflected_value, "reflected": reflected}


## 吸血块：只对普攻；按实际掉血。目标死亡也照常结算。
static func _apply_lifesteal(state, attacker, target, hp_lost: int, events: Array) -> int:
	if attacker == null or not KeywordRulesScript.has_lifesteal(attacker):
		return 0
	var healed := 0
	if target.is_hero:
		var hero = state.get_hero(attacker.side) if state != null else null
		if hero != null:
			healed = int(hero.heal(hp_lost))
	else:
		healed = int(attacker.heal(hp_lost))
	events.append({
		"type": "lifesteal_triggered",
		"unit_id": attacker.battle_unit_id,
		"heal": healed,
		"to_hero": bool(target.is_hero),
	})
	return healed


## 触发一次反击：victim（拥有 counterattack 的受击者）攻击一次 source（伤害来源）。
## 返回 {}（未触发）或 {public_event: 12 字段事件, events: 嵌套 resolution 的事件（含荆棘/吸血）}。
static func try_counterattack(
	state, victim, source, trigger: String,
	abilities: Dictionary = {}, treasures: Dictionary = {}
) -> Dictionary:
	if not _counterattack_ready(state, victim, source, trigger):
		return {}
	var raw := AttackDamageRulesScript.attack_damage_for(state, victim, source, treasures)
	var true_damage := str(
		TreasureRulesScript.attack_damage_type(victim, treasures)
	) == "true"
	# 嵌套 allow_counterattack=false：反击本体及其引发的荆棘不再触发任何反击（无链、深度 ≤1）。
	# source_kind = counterattack（闪避事件的来源类型）；被闪避时事件照写 damage 0 / hp_lost 0。
	var res := resolve_basic_attack(
		state, victim, source, raw, true_damage, abilities, null, false, treasures,
		DodgeRulesScript.SOURCE_COUNTERATTACK
	)
	# 反击是一次攻击：攻击后立即破隐；命中火眼标记目标同样消耗标记（与普攻一致，
	# 避免同一标记在反击 + 下一次普攻各 +2 却只消耗一次）；不调 mark_attack / 不写 attack_events。
	victim.break_stealth()
	HuoyanRulesScript.consume_mark(victim, source)
	var event := CombatEventsRulesScript.counterattack_event(victim, source, trigger, res, treasures)
	record_counterattack_event(state, event)
	return {"public_event": event, "events": res.get("events", [])}


## 反击资格检查（任一不满足返回 false，不写状态、不产事件）。
static func _counterattack_ready(state, victim, source, trigger: String) -> bool:
	if state == null or victim == null or source == null:
		return false
	if not COUNTERATTACK_TRIGGERS.has(trigger):
		return false
	if state.has_method("is_match_over") and state.is_match_over():
		return false
	if not KeywordRulesScript.has_counterattack(victim):
		return false
	if not _unit_present(state, victim):
		return false
	if str(source.side) == str(victim.side):
		return false
	if not _unit_present(state, source):
		return false
	# 来源在画地为牢护罩内 → 不反击（护罩内单位不能被任何普攻/技能选中）。
	if ProtectionShieldRulesScript.blocks_targeting(source):
		return false
	return true


## 在场判定：alive 且仍挂在 MatchState 的单位表里；hp<=0 待死亡检查（pending_death）仍算在场。
static func _unit_present(state, unit) -> bool:
	if unit == null or not bool(unit.alive):
		return false
	return state.find_unit(str(unit.battle_unit_id)) == unit


## 触发并把结果并入外层：public_event 进 counterattack_events，嵌套事件进 events。
static func _append_counterattack(
	state, victim, source, trigger: String, abilities: Dictionary,
	treasures: Dictionary, out_events: Array, out_resolution_events: Array
) -> void:
	var result := try_counterattack(state, victim, source, trigger, abilities, treasures)
	if result.is_empty():
		return
	out_events.append(result.get("public_event", {}))
	out_resolution_events.append_array(result.get("events", []))


## 反击公开事件全量累积（属性优先、meta 兜底；seq == events.size()）。
static func record_counterattack_event(state, event: Dictionary) -> void:
	CombatEventsRulesScript.record_counterattack_event(state, event)


static func recorded_counterattack_events(state) -> Array:
	return CombatEventsRulesScript.recorded_counterattack_events(state)


## 清空反击公开事件（属性与 meta 同步清成 [] / 0，两边一致；开局 / 重赛调用）。
static func clear_counterattack_events(state) -> void:
	CombatEventsRulesScript.clear_counterattack_events(state)


## 把一次 resolution 的 events 里的荆棘事件映射为公开 thorns 批次（cell 取事件自带的
## 荆棘承受者格；缺省回落 fallback 所在格）。供 AttackRules / ShenwaiRules / AbilityRules 共用。
static func public_thorns_events(events: Array, fallback) -> Array:
	return CombatEventsRulesScript.public_thorns_events(events, fallback)
