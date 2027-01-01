class_name HuoyanRules
extends RefCounted

## 猴哥 1★ 强化「火眼金睛」（2026-12-13 用户确认）。
##
## 被动：猴哥无视敌方隐身，可直接攻击/用技能指定隐身目标；只影响直接指向，
##       不解除隐身、不让队友打、普攻命中也不破隐。
## 主动：1 金、不占行动、每己方回合 1 次；全图标记一个敌方单位（含英雄），
##       若目标隐身则立刻显形（清除当前隐身，之后可重新隐身）。
##       标记持续 3 回合 = 3 己方 + 3 敌方（6 个半回合），或直到猴哥下一次
##       普攻该目标；先到者为准。下一次普攻该目标最终伤害 +2（只对普通棋子）。
##       重复标记同一目标会刷新标记/再次显形，不叠层。
##
## 纯逻辑：不碰场景树、输入、网络、文件 IO。

const StealthRulesScript := preload("res://core/rules/stealth_rules.gd")
const DurationRulesScript := preload("res://core/rules/duration_rules.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")
const ImmobilizeRulesScript := preload("res://core/rules/immobilize_rules.gd")
const TargetConfusionRulesScript := preload("res://core/rules/target_confusion_rules.gd")
const TargetConfusionRulesDataScript := preload("res://core/rules/target_confusion_rules_data.gd")
const ActionRulesScript := preload("res://core/rules/action_rules.gd")
const PHASE_TURN_ACTIONS := "TURN_ACTIONS"

## 3 回合（拥有者相对，完整回合数；含施放当回合）。
const MARK_TURNS := 3
const MAX_MARK_TURNS := 12
const BONUS_DAMAGE := 2

const ERR_NO_MATCH := "ERR_NO_MATCH"
const ERR_PHASE := "ERR_PHASE"
const ERR_NOT_YOUR_TURN := "ERR_NOT_YOUR_TURN"
const ERR_NO_CASTER := "ERR_NO_CASTER"
const ERR_CANNOT_ACT := "ERR_CANNOT_ACT"
const ERR_NO_EFFECT := "ERR_NO_EFFECT"
const ERR_ALREADY_USED := "ERR_ALREADY_USED"
const ERR_NOT_ENOUGH_GOLD := "ERR_NOT_ENOUGH_GOLD"
const ERR_NO_TARGET := "ERR_NO_TARGET"
const ERR_INVALID_TARGET := "ERR_INVALID_TARGET"
const ERR_PENDING_MERGE := "ERR_PENDING_MERGE"
const ERR_PENDING_CHEST := "ERR_PENDING_CHEST"


## 数据里是否有 mark 效果；带则返回效果字典，否则空。
static func mark_effect(ability: Dictionary) -> Dictionary:
	if ability.is_empty() or str(ability.get("type", "")) != "enhancement":
		return {}
	var effects = ability.get("effects", [])
	if not (effects is Array):
		return {}
	for effect in effects:
		if typeof(effect) == TYPE_DICTIONARY \
			and str(effect.get("type", "")) == "mark":
			return effect
	return {}


static func is_mark_ability(ability: Dictionary) -> bool:
	return not mark_effect(ability).is_empty()


## 标记持续完整回合数：优先 duration_turns；旧字段 own_turns/enemy_turns 兼容换算；缺省 3。
static func turns_for(ability: Dictionary) -> int:
	var effect := mark_effect(ability)
	if effect.is_empty():
		return 0
	var turns := DurationRulesScript.turns_for_effect(effect)
	if turns <= 0:
		turns = MARK_TURNS
	return mini(turns, MAX_MARK_TURNS)


static func bonus_damage_for(ability: Dictionary) -> int:
	var effect := mark_effect(ability)
	if effect.is_empty():
		return 0
	return maxi(0, int(effect.get("bonus_damage", BONUS_DAMAGE)))


## 施法者自身能否使用（不要求目标）；召唤失调允许，冻结实现后在这里拒绝。
static func check_caster(state, caster, ability: Dictionary) -> String:
	if state == null:
		return ERR_NO_MATCH
	if not is_mark_ability(ability):
		return ERR_NO_EFFECT
	if state.is_match_over() or state.phase != PHASE_TURN_ACTIONS:
		return ERR_PHASE
	if state.is_pending_merge():
		return ERR_PENDING_MERGE
	if state.is_pending_chest():
		return ERR_PENDING_CHEST
	if caster == null or not caster.is_alive():
		return ERR_NO_CASTER
	if caster.side != state.active_side:
		return ERR_NOT_YOUR_TURN
	# 不占行动：召唤失调也允许；Q13 B 冻结全禁（含免费技能）；被动真视不受影响。
	if ActionRulesScript.is_frozen(caster):
		return ERR_CANNOT_ACT
	# 定身术独立状态：定身期间免费技能也被禁（只挡主动标记）。
	if ImmobilizeRulesScript.blocks(caster, "free_skill"):
		return ERR_CANNOT_ACT
	if bool(caster.huoyan_used_this_turn):
		return ERR_ALREADY_USED
	var player = state.get_player(caster.side)
	if player == null:
		return ERR_NOT_YOUR_TURN
	if int(player.gold) < maxi(0, int(ability.get("gold_cost", 0))):
		return ERR_NOT_ENOUGH_GOLD
	return ""


## 目标是否合法：棋盘上的敌方单位，全图、不需要视线；含英雄/隐身目标。
static func can_target(state, caster, target, ability: Dictionary) -> bool:
	if state == null or caster == null or target == null or not target.is_alive():
		return false
	if check_caster(state, caster, ability) != "":
		return false
	if caster.side == target.side:
		return false
	if state.board == null or state.board.unit_at(target.pos) != target.battle_unit_id:
		return false
	# 画地为牢等保护罩：罩内单位不能被任何技能选中（含火眼金睛/truesight）。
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
	if check_caster(state, caster, ability) != "":
		return result
	for unit in state.get_units():
		if unit != null and can_target(state, caster, unit, ability):
			result[unit.pos] = unit.battle_unit_id
	return result


## 此刻是否有至少一个合法目标。
static func can_use(state, caster, ability: Dictionary) -> bool:
	return check_caster(state, caster, ability) == "" and not targets(state, caster, ability).is_empty()


## 带目标的完整校验；返回 "" 或错误码。
static func check(state, caster, ability: Dictionary, target_id: String) -> String:
	var code := check_caster(state, caster, ability)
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


## 施放火眼金睛：扣金、挂标记、若隐身则清除隐身；不消耗行动。
static func apply(state, caster_id: String, target_id: String, ability: Dictionary) -> Dictionary:
	if state == null:
		return fail(ERR_NO_MATCH)
	var caster = state.find_unit(caster_id)
	var code := check(state, caster, ability, target_id)
	if code != "":
		return fail(code)

	var target = state.find_unit(target_id)
	# 3★ 雪中迷途：目标重定向（check 通过之后；绕过原目标侧限制，仅要求存活 + 在棋盘）。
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
	var revealed: bool = target.is_stealthed()
	player.gold = maxi(0, int(player.gold) - gold_cost)
	if revealed:
		target.break_stealth()

	var turns := turns_for(ability)
	caster.begin_mark(target_id, turns)
	caster.huoyan_used_this_turn = true

	var event := {
		"type": "huoyan_used",
		"caster_id": caster_id,
		"enhancement_id": str(ability.get("id", "")),
		"target_id": target_id,
		"target_cell": target.pos,
		"revealed": revealed,
		"mark_turns": turns,
		"target_is_hero": bool(target.is_hero),
	}
	state.huoyan_events = [event]
	state.huoyan_seq = int(state.huoyan_seq) + 1
	return {
		"ok": true,
		"error_code": "",
		"caster_id": caster_id,
		"enhancement_id": str(ability.get("id", "")),
		"target_id": target_id,
		"target_cell": target.pos,
		"revealed": revealed,
		"mark_turns": turns,
		"target_is_hero": bool(target.is_hero),
		"events": [event],
	}


## 猴哥对目标的下一次普攻额外伤害：只对普通棋子，且必须是标记目标。
static func bonus_for(attacker, target) -> int:
	if attacker == null or target == null:
		return 0
	if bool(attacker.is_hero) or bool(target.is_hero):
		return 0
	if not attacker.has_mark() or attacker.mark_target_id() != str(target.battle_unit_id):
		return 0
	return BONUS_DAMAGE


## 普攻命中标记目标后消耗标记；目标是否是英雄都消耗（英雄不加伤害）。
## 只消耗当前形态的标记；被变身挂起的原身标记不因复制体普攻而消耗。
static func consume_mark(attacker, target) -> void:
	if attacker == null or target == null:
		return
	if attacker.mark_target_id() == str(target.battle_unit_id):
		attacker.clear_mark(false)


static func fail(error_code: String) -> Dictionary:
	return {
		"ok": false,
		"error_code": error_code,
		"events": [],
	}
