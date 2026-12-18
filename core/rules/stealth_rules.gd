class_name StealthRules
extends RefCounted

## 隐身法（猴哥 1★ 强化，2026-12-13 用户确认）：
## - 技能栏激活：消耗 1 金 + 本回合行动；每个己方回合最多 1 次（行动即限制）。
## - 隐身 3 回合 = 3 个己方回合 + 3 个对方回合，施放当回合算己方①。
##   用「半回合」计数：施放时 6，每进入任意一方的回合 -1，
##   在下一个己方回合开始时（计数归 0）解除。
## - 隐身期间不能被敌方攻击/技能直接指向（己方技能、非指向效果不受影响）。
## - 猴哥普攻或使用筋斗云立即破隐；移动不破。
## - 三合保留剩余半回合数（取合并来源的最大值）。
##
## 纯逻辑：不读输入、不碰视图、不执行网络。

const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const ActionRulesScript := preload("res://core/rules/action_rules.gd")
const EnhancementRulesScript := preload("res://core/rules/enhancement_rules.gd")

const DurationRulesScript := preload("res://core/rules/duration_rules.gd")

## 3 回合（拥有者相对，完整回合数）；旧数据 own_turns/enemy_turns 兼容换算。
const STEALTH_TURNS := 3
const MAX_TURNS := 12

## 被动触发：棋子部署上阵时自动隐身（墨刀客「隐锋」）。
const TRIGGER_ON_DEPLOY := "on_deploy"

const ERR_NO_MATCH := "ERR_NO_MATCH"
const ERR_PHASE := "ERR_PHASE"
const ERR_NOT_YOUR_TURN := "ERR_NOT_YOUR_TURN"
const ERR_NO_CASTER := "ERR_NO_CASTER"
const ERR_CANNOT_ACT := "ERR_CANNOT_ACT"
const ERR_NO_EFFECT := "ERR_NO_EFFECT"
const ERR_ALREADY_STEALTHED := "ERR_ALREADY_STEALTHED"
const ERR_NOT_ENOUGH_GOLD := "ERR_NOT_ENOUGH_GOLD"


## 技能数据是否带隐身效果；带则返回效果字典，否则空。
static func stealth_effect(ability: Dictionary) -> Dictionary:
	var effects = ability.get("effects", [])
	if typeof(effects) != TYPE_ARRAY:
		return {}
	for effect in effects:
		if typeof(effect) != TYPE_DICTIONARY:
			continue
		if str(effect.get("type", "")) == "stealth":
			return effect
	return {}


static func has_stealth_effect(ability: Dictionary) -> bool:
	return not stealth_effect(ability).is_empty()


## 效果声明的完整回合数；优先 duration_turns，旧字段 own_turns/enemy_turns 兼容换算。
static func turns_for(ability: Dictionary) -> int:
	var effect := stealth_effect(ability)
	if effect.is_empty():
		return 0
	var turns := DurationRulesScript.turns_for_effect(effect)
	if turns <= 0:
		turns = STEALTH_TURNS
	return mini(turns, MAX_TURNS)


## 上阵时自动隐身的被动：type passive + trigger on_deploy + stealth 效果。
static func on_deploy_stealth_effect(ability: Dictionary) -> Dictionary:
	if str(ability.get("type", "")) != "passive":
		return {}
	if str(ability.get("trigger", "")) != TRIGGER_ON_DEPLOY:
		return {}
	return stealth_effect(ability)


## 部署上阵时结算自带技能的 on_deploy 隐身；不消耗行动、不扣金。
## 已有更长的隐身（如三合保留）时 begin_stealth 取较大值，不会被缩短。
## 返回 {triggered, ability_id, stealth_turns}；没有触发返回 {}。
static func apply_on_deploy(unit, abilities: Dictionary) -> Dictionary:
	if unit == null or abilities.is_empty():
		return {}
	var applied: Dictionary = {}
	for ability_id in unit.abilities:
		var ability = abilities.get(str(ability_id), {})
		if typeof(ability) != TYPE_DICTIONARY:
			continue
		if on_deploy_stealth_effect(ability).is_empty():
			continue
		var turns := turns_for(ability)
		if turns <= 0:
			continue
		unit.begin_stealth(turns)
		if turns > int(applied.get("stealth_turns", 0)):
			applied = {
				"triggered": true,
				"ability_id": str(ability_id),
				"stealth_turns": turns,
			}
	return applied


## 此刻能否施放；返回 "" 或错误码。
static func check(state, unit, ability: Dictionary) -> String:
	if state == null:
		return ERR_NO_MATCH
	if state.is_match_over() or state.phase != MatchFlowScript.PHASE_TURN_ACTIONS:
		return ERR_PHASE
	if unit == null:
		return ERR_NO_CASTER
	if unit.side != state.active_side:
		return ERR_NOT_YOUR_TURN
	if not has_stealth_effect(ability):
		return ERR_NO_EFFECT
	# 隐身期间不能续放；到期/破隐后新回合可再放。
	if unit.is_stealthed():
		return ERR_ALREADY_STEALTHED
	# 消耗行动技能：默认“已行动不可再放”；独立额度（三头六臂）下用技能额度。
	if not ActionRulesScript.can_use_action_skill(unit):
		return ERR_CANNOT_ACT
	var player = state.get_player(unit.side)
	if player == null:
		return ERR_NOT_YOUR_TURN
	if int(player.gold) < maxi(0, int(ability.get("gold_cost", 0))):
		return ERR_NOT_ENOUGH_GOLD
	return ""


static func can_cast(state, unit, ability: Dictionary) -> bool:
	return check(state, unit, ability) == ""


## 施放隐身法：扣金、消耗行动、开始隐身倒计时。
static func apply(state, unit_id: String, ability: Dictionary) -> Dictionary:
	var unit = state.find_unit(unit_id) if state != null else null
	var code := check(state, unit, ability)
	if code != "":
		return fail(code)

	var player = state.get_player(unit.side)
	var gold_cost := maxi(0, int(ability.get("gold_cost", 0)))
	player.gold = maxi(0, int(player.gold) - gold_cost)

	var turns := turns_for(ability)
	unit.begin_stealth(turns)
	unit.mark_action_skill_used()
	return {
		"ok": true,
		"error_code": "",
		"unit_id": unit_id,
		"enhancement_id": str(ability.get("id", "")),
		"gold_cost": gold_cost,
		"stealth_turns": turns,
	}


## 隐身是否挡住这次直接指向：只挡敌方，己方技能不受影响。
## caster 带 truesight（火眼金睛被动）时无视敌方隐身；只影响可指向性。
static func blocks_targeting(caster_side: String, target, caster = null) -> bool:
	if target == null or caster_side == target.side:
		return false
	if caster != null and caster.has_trait(EnhancementRulesScript.TRUESIGHT):
		return false
	return target.is_stealthed()


static func fail(error_code: String) -> Dictionary:
	return {
		"ok": false,
		"error_code": error_code,
		"events": [],
	}
