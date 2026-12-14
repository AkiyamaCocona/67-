class_name UnitDamage
extends RefCounted

## 单次伤害实例的统一入口：先过圣盾，再扣 HP，并报告实际掉血。
## 不处理死亡移除、反伤、吸血；那些由 CombatResolution 在批次内编排。
## 纯逻辑：不碰场景树、输入、网络、文件。

const KeywordRulesScript := preload("res://core/rules/keyword_rules.gd")


## 返回 {blocked, hp_lost, shield_broken}。
## 圣盾全额挡下一次伤害并破碎；hp_lost 是目标实际失去的生命（过量伤害不算）。
static func apply(target, amount: int) -> Dictionary:
	var result := {"blocked": false, "hp_lost": 0, "shield_broken": false}
	if target == null or amount <= 0:
		return result
	if KeywordRulesScript.has_divine_shield(target):
		KeywordRulesScript.break_divine_shield(target)
		result["blocked"] = true
		result["shield_broken"] = true
		return result
	var before := maxi(0, int(target.hp))
	target.take_damage(amount)
	result["hp_lost"] = maxi(0, before - maxi(0, int(target.hp)))
	return result
