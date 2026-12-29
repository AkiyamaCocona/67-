class_name QishierRules
extends RefCounted

## 猴哥 1★ 强化「七十二变」（2026-12-15 规则确认）。
##
## - 主动；3 金 + 本回合行动；每己方回合最多 1 次（行动耗尽即不能再用）；
##   变身期间不能再次释放；变回后无额外冷却。
## - 召唤失调 / 冻结不能放（ActionWindow 校验；冻结实现后普通棋子冻结不能放）。
## - 目标：棋盘上除自己外任意普通棋子（双方均可，含其他猴哥）；不含英雄 / 备战席；
##   变身中的棋子不可选；全图不需要射程 / 视线；敌方隐身目标需要火眼金睛真视。
## - 成功才扣 3 金并 mark_acted；取消 / 非法目标不扣。
## - 变为施放瞬间目标的当前状态（HP = 目标当前 HP）；不复制火眼金睛标记与本回合状态。
## - 自身强化挂起（计时照常倒计），变回恢复；变身期间获得的变化变回时丢弃。
## - 持续 3 个完整回合（DurationRules，拥有者相对，对手回合结束扣 1）；
##   目标死亡 / 离场不影响；变身中死亡直接移除（不走变回）。
## - 不算入场 / 落盘：不改 unit_id / entry_seq，不触发召唤失调 / 三合 / 宝箱。
## - 纯逻辑：不碰场景树、输入、网络、文件 IO。

const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const ActionRulesScript := preload("res://core/rules/action_rules.gd")
const StealthRulesScript := preload("res://core/rules/stealth_rules.gd")
const DurationRulesScript := preload("res://core/rules/duration_rules.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")
const FatianRulesScript := preload("res://core/rules/fatian_rules.gd")
const FatianRulesDataScript := preload("res://core/rules/fatian_rules_data.gd")
const TargetConfusionRulesScript := preload("res://core/rules/target_confusion_rules.gd")
const TargetConfusionRulesDataScript := preload("res://core/rules/target_confusion_rules_data.gd")

const EFFECT_TRANSFORM := "transform"
const DEFAULT_TURNS := 3

const ERR_NO_MATCH := "ERR_NO_MATCH"
const ERR_PHASE := "ERR_PHASE"
const ERR_NOT_YOUR_TURN := "ERR_NOT_YOUR_TURN"
const ERR_PENDING_MERGE := "ERR_PENDING_MERGE"
const ERR_PENDING_CHEST := "ERR_PENDING_CHEST"
const ERR_NO_CASTER := "ERR_NO_CASTER"
const ERR_NO_EFFECT := "ERR_NO_EFFECT"
const ERR_ALREADY_TRANSFORMED := "ERR_ALREADY_TRANSFORMED"
const ERR_CANNOT_ACT := "ERR_CANNOT_ACT"
const ERR_NOT_ENOUGH_GOLD := "ERR_NOT_ENOUGH_GOLD"
const ERR_NO_TARGET := "ERR_NO_TARGET"
const ERR_INVALID_TARGET := "ERR_INVALID_TARGET"


static func transform_effect(ability: Dictionary) -> Dictionary:
	if ability.is_empty() or str(ability.get("type", "")) != "enhancement":
		return {}
	var effects = ability.get("effects", [])
	if not (effects is Array):
		return {}
	for effect in effects:
		if typeof(effect) == TYPE_DICTIONARY \
			and str(effect.get("type", "")) == EFFECT_TRANSFORM:
			return effect
	return {}


static func is_transform_ability(ability: Dictionary) -> bool:
	return not transform_effect(ability).is_empty()


static func turns_for(ability: Dictionary) -> int:
	var effect := transform_effect(ability)
	if effect.is_empty():
		return 0
	var turns := DurationRulesScript.turns_for_effect(effect)
	if turns <= 0:
		turns = DEFAULT_TURNS
	return mini(turns, DurationRulesScript.MAX_TURNS)


## 施法者自身能否准备释放（不要求目标）。返回 "" 或错误码。
static func check(state, caster, ability: Dictionary) -> String:
	if state == null:
		return ERR_NO_MATCH
	if not is_transform_ability(ability):
		return ERR_NO_EFFECT
	if state.is_match_over() or state.phase != MatchFlowScript.PHASE_TURN_ACTIONS:
		return ERR_PHASE
	if state.is_pending_merge():
		return ERR_PENDING_MERGE
	if state.is_pending_chest():
		return ERR_PENDING_CHEST
	if caster == null or not caster.is_alive():
		return ERR_NO_CASTER
	if caster.is_hero:
		return ERR_NO_CASTER
	if caster.side != state.active_side:
		return ERR_NOT_YOUR_TURN
	var enhancement_id := str(ability.get("id", ""))
	if enhancement_id != "" and not caster.has_enhancement(enhancement_id):
		return ERR_NO_EFFECT
	if caster.is_transformed():
		return ERR_ALREADY_TRANSFORMED
	# 消耗行动技能：召唤失调 / 行动或技能额度已用由 ActionRules 拒绝；冻结实现后在 ActionRules 预留。
	if not ActionRulesScript.can_use_action_skill(caster):
		return ERR_CANNOT_ACT
	var player = state.get_player(caster.side)
	if player == null:
		return ERR_NOT_YOUR_TURN
	if int(player.gold) < maxi(0, int(ability.get("gold_cost", 0))):
		return ERR_NOT_ENOUGH_GOLD
	return ""


static func can_cast(state, caster, ability: Dictionary) -> bool:
	return check(state, caster, ability) == ""


## 目标是否合法（不要求 check_caster 之外的重复目标检查）。
static func can_target(state, caster, target, ability: Dictionary) -> bool:
	if state == null or caster == null or target == null or not target.is_alive():
		return false
	if check(state, caster, ability) != "":
		return false
	if target == caster:
		return false
	if bool(target.is_hero) or target.is_transformed():
		return false
	# 临时召唤物（如身外化身分身）按 data.flags.copyable=false 不可被复制。
	if not bool(target.copyable):
		return false
	# 七十二变互斥②：法天象地单位不可作为七十二变目标（定稿 §2）。
	if FatianRulesDataScript.is_active(target):
		return false
	if state.board == null or state.board.unit_at(target.pos) != target.battle_unit_id:
		return false
	# 画地为牢等保护罩：罩内单位不能被任何技能选中（敌我双方均不可选）。
	if ProtectionShieldRulesScript.blocks_targeting(target):
		return false
	if StealthRulesScript.blocks_targeting(caster.side, target, caster):
		return false
	return true


## 当前合法目标：cell -> unit_id。
static func targets(state, caster, ability: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	if state == null or caster == null or state.board == null:
		return result
	if check(state, caster, ability) != "":
		return result
	for unit in state.get_units():
		if unit != null and can_target(state, caster, unit, ability):
			result[unit.pos] = unit.battle_unit_id
	return result


static func can_use(state, caster, ability: Dictionary) -> bool:
	return check(state, caster, ability) == "" and not targets(state, caster, ability).is_empty()


## 带目标的完整校验；返回 "" 或错误码。
static func check_target(
	state, caster, ability: Dictionary, target_id: String
) -> String:
	var code := check(state, caster, ability)
	if code != "":
		return code
	if target_id == "":
		return ERR_NO_TARGET
	var target = state.find_unit(target_id)
	if target == null:
		return ERR_NO_TARGET
	if not can_target(state, caster, target, ability):
		return ERR_INVALID_TARGET
	return ""


## 施放七十二变：扣金、消耗行动、挂起自身强化、复制目标当前形态、注册 transform 持续效果。
static func apply(
	state, caster_id: String, target_id: String, ability: Dictionary
) -> Dictionary:
	if state == null:
		return fail(ERR_NO_MATCH)
	var caster = state.find_unit(caster_id)
	var code := check_target(state, caster, ability, target_id)
	if code != "":
		return fail(code)
	var target = state.find_unit(target_id)
	# 3★ 雪中迷途：目标重定向（check_target 通过之后；绕过原目标侧限制，仅要求存活 + 在棋盘）。
	var redirect := TargetConfusionRulesScript.maybe_redirect(
		state, caster, TargetConfusionRulesDataScript.ACTION_ENHANCEMENT,
		str(ability.get("id", "")), target_id, Vector2i(target.pos)
	)
	if bool(redirect.get("redirected", false)):
		target = redirect.get("actual_target", null)
		if target == null or not target.is_alive():
			return fail(ERR_INVALID_TARGET)
		target_id = str(target.battle_unit_id)
	var player = state.get_player(caster.side)
	var gold_cost := maxi(0, int(ability.get("gold_cost", 0)))
	var turns := turns_for(ability)

	# 七十二变互斥③：法天象地期间放七十二变 → 放大层立即撤销（撤层回 1×1、释放 9 格），
	# 非同回合硬锁，靠行动次数自然约束（定稿 §2 / Q8）。
	FatianRulesScript.cancel_for_transform(state, caster)
	# 1) 记录原身完整快照（之后变回按它恢复；伤害只带回变身期间新受的）。
	var base_snapshot: Dictionary = caster.snapshot_form()
	# 2) 挂起自己的隐身 / 火眼金睛标记（计时仍由 DurationRules 照常倒计）。
	caster.suspend_effects_for_transform()
	# 3) 复制目标当前形态（值拷贝）。
	var target_snapshot: Dictionary = target.snapshot_form()
	caster.apply_form_snapshot(target_snapshot)
	# 4) 复制目标当前生效的隐身（不复制火眼金睛标记与本回合行动状态）。
	var copied_stealth := 0
	var target_stealth: Dictionary = target.get_timed_effect("stealth")
	if not target_stealth.is_empty():
		copied_stealth = int(target_stealth.get("remaining_turns", 0))
		if copied_stealth > 0:
			caster.add_timed_effect("stealth", caster.side, copied_stealth)
	# 5) 注册变身持续效果；owner_side = 猴哥方。
	var payload := {
		"base_snapshot": base_snapshot,
		"target_unit_id": str(target.battle_unit_id),
		"target_def_id": str(target.def_id),
		"target_side": str(target.side),
		"damage_taken": 0,
		"copied_stealth": copied_stealth,
	}
	caster.add_timed_effect("transform", caster.side, turns, payload)

	player.gold = maxi(0, int(player.gold) - gold_cost)
	caster.mark_action_skill_used()
	var event := {
		"type": "transform_used",
		"caster_id": caster_id,
		"target_id": target_id,
		"target_cell": target.pos,
		"target_def_id": str(target.def_id),
		"target_star": int(target.star),
		"target_rarity": int(target.rarity),
		"remaining_turns": turns,
		"copied_stealth": copied_stealth,
	}
	state.transform_events = [event]
	state.transform_seq = int(state.transform_seq) + 1
	return {
		"ok": true,
		"error_code": "",
		"caster_id": caster_id,
		"enhancement_id": str(ability.get("id", "")),
		"target_id": target_id,
		"target_cell": target.pos,
		"target_def_id": str(target.def_id),
		"remaining_turns": turns,
		"copied_stealth": copied_stealth,
		"events": [event],
	}


static func fail(error_code: String) -> Dictionary:
	return {
		"ok": false,
		"error_code": error_code,
		"events": [],
	}
