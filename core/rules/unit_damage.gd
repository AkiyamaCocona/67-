class_name UnitDamage
extends RefCounted

## 单次伤害实例的统一入口：先过圣盾/保护罩，再吃目标「金刚不坏」减半，最后扣 HP 并报告实际掉血。
## 不处理死亡移除、荆棘、吸血；那些由 CombatResolution 在批次内编排。
## 纯逻辑：不碰场景树、输入、网络、文件。
##
## 管线顺序（用户已确认 2026-12-19）：
##   画地为牢护罩（免疫，伤害 0） → 圣盾（全额挡并破盾） → [上游 damage_cut 减 N]
##   → 金刚不坏 max(1, ceil(amount/2)) → take_damage 致命判定（救命毫毛在此之后）
##   → 荆棘/吸血按 hp_lost（减半后）结算。
## damage_cut 由 CombatResolution 在调用本函数之前处理；这里只做减半与扣血。

const KeywordRulesScript := preload("res://core/rules/keyword_rules.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")
const JingangRulesDataScript := preload("res://core/rules/jingang_rules_data.gd")
const DivineShieldEchoRulesScript := preload("res://core/rules/divine_shield_echo_rules.gd")


## 返回 {blocked, hp_lost, shield_broken, immune, applied, halved, echo_events}。
## 圣盾全额挡下一次伤害并破碎；hp_lost 是目标实际失去的生命（过量伤害不算）。
## applied = 减半后交给 take_damage 的结算值（护盾挡下时为 0）；halved = 本次是否触发减半。
## 通用保护罩（画地为牢等）：优先于圣盾，完全免疫伤害且不消耗圣盾/减伤
## （读取 payload.immune_to_damage，缺省 true）。
## 圣盾实际破碎后立即触发援盾钩子（state != null 时）；echo_events 为本次新增公开事件。
static func apply(target, amount: int, state = null, abilities: Dictionary = {}) -> Dictionary:
	var result := {
		"blocked": false,
		"hp_lost": 0,
		"shield_broken": false,
		"immune": false,
		"applied": 0,
		"halved": false,
		"echo_events": [],
	}
	if target == null or amount <= 0:
		return result
	if ProtectionShieldRulesScript.blocks_damage(target):
		result["blocked"] = true
		result["immune"] = true
		return result
	if KeywordRulesScript.has_divine_shield(target):
		if KeywordRulesScript.break_divine_shield(target) and state != null:
			result["echo_events"] = DivineShieldEchoRulesScript.resolve_after_break(
				state, target, abilities
			)
		result["blocked"] = true
		result["shield_broken"] = true
		return result
	# 金刚不坏：先减半再判致命（救命毫毛门槛随之变高）；护罩/圣盾已在上面早退。
	var applied := maxi(0, int(amount))
	if JingangRulesDataScript.has_jingang(target):
		applied = JingangRulesDataScript.halve(applied)
		result["halved"] = true
	result["applied"] = applied
	var before := maxi(0, int(target.hp))
	target.take_damage(applied)
	result["hp_lost"] = maxi(0, before - maxi(0, int(target.hp)))
	return result
