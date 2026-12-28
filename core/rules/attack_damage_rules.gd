class_name AttackDamageRules
extends RefCounted

## 普攻原始伤害（raw）计算（2026-12-28 从 AttackRules.damage_for 抽出，decisions/0045）：
## - 英雄 → 敌方英雄/普通棋子：当前商店等级点数（左上角展示星级 = 当前商店等级）。
## - 普通棋子 → 敌方英雄：攻击者 rarity 点数（恒定不看星级）。
## - 普通棋子 → 普通棋子：DamagePipeline（以 ATK 为基础）+ 宝器真伤类型 + 火眼金睛 +2。
## 独立叶子：供 AttackRules（命令普攻）与 CombatResolution（反击普攻）共用，
## 避免 combat_resolution ↔ attack_rules 循环 preload。
## 纯逻辑：不碰场景树、输入、网络、文件 IO。

const DamagePipelineScript := preload("res://core/rules/damage_pipeline.gd")
const HuoyanRulesScript := preload("res://core/rules/huoyan_rules.gd")
const TreasureRulesScript := preload("res://core/rules/treasure_rules.gd")


static func attack_damage_for(state, attacker, target, treasures: Dictionary = {}) -> int:
	if attacker == null or target == null:
		return 0
	if attacker.is_hero:
		return hero_damage_for(state, attacker)
	if target.is_hero:
		return maxi(0, int(attacker.rarity))
	var damage_type: String = TreasureRulesScript.attack_damage_type(attacker, treasures)
	return DamagePipelineScript.compute_damage(attacker, target, 1.0, 0, damage_type) \
		+ HuoyanRulesScript.bonus_for(attacker, target)


static func hero_damage_for(state, attacker) -> int:
	if state == null or attacker == null:
		return 0
	var player = state.get_player(attacker.side)
	if player == null:
		return 0
	return maxi(0, int(player.shop_level))
