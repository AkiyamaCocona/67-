class_name AbilityRules
extends RefCounted

## 主动技能规则（F4）。
##
## 2026-12-11 已确认：
## - 墨将「墨锋」：2 金 + 行动；1C 内敌方非英雄；伤害 = ceil(目标最大生命 × 50%)，
##   直接扣 HP，不套 ATK/暴击/减伤管线。
## - 玉主「玉鸣」：3 金 + 行动；3C（切比雪夫 3）内敌方非英雄，不需要视线；
##   固定伤害（普通伤害管线，可吃未来的加成）；若伤害后 HP 恰好为 0，
##   该技能永久伤害 +1（整局累积、无上限、重赛重置）。
##
## 纯逻辑：不读输入、不碰视图、不执行网络。

const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const ActionRulesScript := preload("res://core/rules/action_rules.gd")
const UnitDamageScript := preload("res://core/rules/unit_damage.gd")
const CloudRulesScript := preload("res://core/rules/cloud_rules.gd")
const StealthRulesScript := preload("res://core/rules/stealth_rules.gd")
const HuoyanRulesScript := preload("res://core/rules/huoyan_rules.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")
const ImmobilizeRulesScript := preload("res://core/rules/immobilize_rules.gd")
const CombatResolutionScript := preload("res://core/rules/combat_resolution.gd")
const KeywordRulesScript := preload("res://core/rules/keyword_rules.gd")
const DodgeRulesScript := preload("res://core/rules/dodge_rules.gd")
const AbilityDamageRulesScript := preload("res://core/rules/ability_damage_rules.gd")
const TargetConfusionRulesScript := preload("res://core/rules/target_confusion_rules.gd")
const TargetConfusionRulesDataScript := preload("res://core/rules/target_confusion_rules_data.gd")
const HealUnitRulesScript := preload("res://core/rules/heal_unit_rules.gd")

const ERR_NO_MATCH := "ERR_NO_MATCH"
const ERR_PHASE := "ERR_PHASE"
const ERR_NOT_YOUR_TURN := "ERR_NOT_YOUR_TURN"
const ERR_NO_CASTER := "ERR_NO_CASTER"
const ERR_CANNOT_ACT := "ERR_CANNOT_ACT"
const ERR_NO_TARGET := "ERR_NO_TARGET"
const ERR_INVALID_TARGET := "ERR_INVALID_TARGET"
const ERR_NO_ABILITY := "ERR_NO_ABILITY"
const ERR_NO_EFFECT := "ERR_NO_EFFECT"
const ERR_NOT_ENOUGH_GOLD := "ERR_NOT_ENOUGH_GOLD"


## 数据声明为「不消耗行动」的技能（action_cost == "none"）。
## 免费技能不占每回合的一种行动，行动用完后仍可能可释放。
static func is_free_action(ability: Dictionary) -> bool:
	return str(ability.get("action_cost", "")) == "none"


## 免费技能此刻是否可释放：按效果类型分发到对应规则。
## 新增免费技能效果时在这里接分支，不按技能 id 判断。
static func can_use_free(state, caster, ability: Dictionary) -> bool:
	if caster == null or not is_free_action(ability):
		return false
	# 不占行动：召唤失调也允许；只保留回合/存活/阵营等通用条件。
	if not _can_use_free_now(state, caster):
		return false
	var effects = ability.get("effects", [])
	if typeof(effects) != TYPE_ARRAY:
		return false
	for effect in effects:
		if typeof(effect) != TYPE_DICTIONARY:
			continue
		match str(effect.get("type", "")):
			"cloud_move":
				return CloudRulesScript.check(state, caster, ability) == ""
			"mark":
				return HuoyanRulesScript.can_use(state, caster, ability)
			"heal_unit":
				return HealUnitRulesScript.can_use(state, caster, ability)
	return false


## 技能射程内的所有格子（不含施法者自身）。
static func target_cells(state, caster, ability: Dictionary) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if state == null or caster == null or ability.is_empty():
		return result
	if not _can_act_now(state, caster):
		return result
	var target_data := _target_data(ability)
	var radius := maxi(1, int(target_data.get("range", 1)))
	var chebyshev := str(target_data.get("pattern", "chebyshev")) != "orthogonal"
	for dx in range(-radius, radius + 1):
		for dy in range(-radius, radius + 1):
			if dx == 0 and dy == 0:
				continue
			var in_range := maxi(absi(dx), absi(dy)) <= radius if chebyshev \
				else absi(dx) + absi(dy) <= radius
			if not in_range:
				continue
			var cell: Vector2i = caster.pos + Vector2i(dx, dy)
			if state.board.is_inside(cell):
				result.append(cell)
	return result


## 当前合法目标：cell -> unit_id。
static func targets(state, caster, ability: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for cell in target_cells(state, caster, ability):
		var target_id: String = state.board.unit_at(cell)
		if target_id == "":
			continue
		var target = state.find_unit(target_id)
		if can_target(state, caster, target, ability):
			result[cell] = target_id
	return result


## 目标是否合法（阵营 / 非英雄 / 射程 / 可行动）。
static func can_target(state, caster, target, ability: Dictionary) -> bool:
	if state == null or caster == null or target == null or ability.is_empty():
		return false
	# Q13 B 冻结：英雄与普通棋子同一套，全禁行动（含英雄技能与免费技能）。
	if ActionRulesScript.is_frozen(caster):
		return false
	# 定身术独立状态：按 payload.blocks 判定。
	if ImmobilizeRulesScript.blocks(caster, "action_skill"):
		return false
	if not _can_act_now(state, caster):
		return false
	if not target.is_alive() or caster.side == target.side:
		return false
	# 画地为牢等保护罩：罩内单位不能被任何技能选中（真视等不穿透）。
	if ProtectionShieldRulesScript.blocks_targeting(target):
		return false
	# 隐身法：不能被敌方技能直接指向；己方技能、火眼金睛 truesight 例外。
	if StealthRulesScript.blocks_targeting(caster.side, target, caster):
		return false
	var selector := str(_target_data(ability).get("selector", ""))
	if selector == "enemy_non_hero" and bool(target.is_hero):
		return false
	return _in_range(caster, target.pos, ability)


## 执行技能。返回 ok / error_code / damage / target_hp / events。
static func apply_ability(
	state,
	caster_id: String,
	target_id: String,
	ability: Dictionary,
	treasures: Dictionary = {},
	abilities: Dictionary = {},
	rng = null
) -> Dictionary:
	var cast := _check_cast(state, caster_id, target_id, ability)
	if not bool(cast.get("ok", false)):
		return _fail(str(cast.get("error_code", "")))

	var caster = cast["caster"]
	var target = cast["target"]
	var player = cast["player"]
	# 先按原目标算伤害：<=0 直接失败（不掷骰不产事件，零副作用）。
	var damage := AbilityDamageRulesScript.effect_damage(caster, target, ability)
	if damage <= 0:
		return _fail(ERR_NO_EFFECT)
	# 3★ 雪中迷途：技能目标重定向（_check_cast 通过之后、伤害结算前；绕过 can_target）。
	# commit=false：先掷骰返回，确认新目标仍产生有效伤害后再把 redirect 事件入账，避免孤儿事件。
	var redirect := TargetConfusionRulesScript.maybe_redirect(
		state, caster, TargetConfusionRulesDataScript.ACTION_ABILITY,
		str(ability.get("id", "")), target_id, Vector2i(target.pos), false
	)
	if bool(redirect.get("redirected", false)):
		var actual = redirect.get("actual_target", null)
		if actual == null or not actual.is_alive():
			return _fail(ERR_INVALID_TARGET)
		target = actual
		target_id = str(target.battle_unit_id)
		damage = AbilityDamageRulesScript.effect_damage(caster, target, ability)
		if damage <= 0:
			return _fail(ERR_NO_EFFECT)
		var redirect_event = redirect.get("event", {})
		if typeof(redirect_event) == TYPE_DICTIONARY and not (redirect_event as Dictionary).is_empty():
			TargetConfusionRulesScript.record_events(state, [redirect_event])

	var target_cell: Vector2i = target.pos
	var hp_before: int = target.hp
	# 护罩 / 圣盾优先不掷闪避；否则掷闪避（source_kind=skill），成功则伤害实例完全无效。
	var hit: Dictionary = _apply_skill_damage(state, target, caster, damage, abilities)
	var blocked := bool(hit.get("blocked", false))
	# 技能伤害同样吃目标「金刚不坏」减半：用 UnitDamage.apply 的结算值（旧数据回退 damage）。
	var applied: int = 0 if blocked else int(hit.get("applied", damage))
	# 荣誉击杀：伤害结算后 HP 恰好为 0（过量伤害不算；护盾吸收后 HP 恰好为 0 也算）。
	var honorable := _is_honorable_kill(hp_before, target.hp)
	# 反击（decisions/0045）：实际掉血 > 0 时受击者若拥有 counterattack 反击施法者。
	var counterattack_events: Array = _counterattack_after_skill(
		state, target, caster, hit, abilities, treasures)
	player.gold = maxi(0, int(player.gold) - int(cast["gold_cost"]))
	caster.mark_action_skill_used()

	var ability_id := str(ability.get("id", ""))
	var bonus_before: int = caster.ability_bonus(ability_id)
	var bonus_after: int = bonus_before
	if honorable:
		bonus_after = caster.add_ability_bonus(
			ability_id, AbilityDamageRulesScript.honorable_kill_bonus(ability)
		)
	var bonus_delta := bonus_after - bonus_before

	var event := {
		"type": "ability_used",
		"caster_id": caster_id,
		"ability_id": ability_id,
		"target_id": target_id,
		"target_cell": target_cell,
		"damage": applied,
		"target_hp": maxi(0, int(target.hp)),
		"hp_before": hp_before,
		"honorable": honorable,
		"damage_bonus_after": bonus_after,
		"damage_bonus_delta": bonus_delta,
	}
	state.ability_events = [event]
	state.ability_seq = int(state.ability_seq) + 1
	return _finish_event(state, event, abilities, treasures, rng, counterattack_events)


## 技能伤害实例：护罩 / 圣盾优先（不掷骰，交给 UnitDamage 挡 / 破盾）；
## 否则掷闪避（source_kind=skill）：成功 → 伤害 0、不破盾、不触发反击/金刚/毫毛。
static func _apply_skill_damage(state, target, caster, damage: int, abilities: Dictionary = {}) -> Dictionary:
	if not ProtectionShieldRulesScript.blocks_damage(target) \
		and not KeywordRulesScript.has_divine_shield(target) \
		and DodgeRulesScript.roll(state, target, caster, DodgeRulesScript.SOURCE_SKILL):
		return {
			"blocked": false, "hp_lost": 0, "applied": 0, "dodged": true,
			"immune": false, "shield_broken": false, "halved": false,
		}
	return UnitDamageScript.apply(target, damage, state, abilities)


## 技能掉血 > 0 → 受击者反击施法者（trigger=skill，无链）；嵌套荆棘写 state.thorns_events。
## 返回公开反击事件数组（无触发为空）。
static func _counterattack_after_skill(
	state, target, caster, hit: Dictionary, abilities: Dictionary, treasures: Dictionary
) -> Array:
	var counterattack_events: Array = []
	if int(hit.get("hp_lost", 0)) <= 0:
		return counterattack_events
	var counter: Dictionary = CombatResolutionScript.try_counterattack(
		state, target, caster, "skill", abilities, treasures
	)
	if counter.is_empty():
		return counterattack_events
	counterattack_events.append(counter.get("public_event", {}))
	var batch: Array = CombatResolutionScript.public_thorns_events(
		counter.get("events", []), target
	)
	if not batch.is_empty():
		state.thorns_events = batch
		state.thorns_seq = int(state.thorns_seq) + 1
	return counterattack_events


## 施法前置校验；成功时返回 caster / target / player / gold_cost。
static func _check_cast(
	state, caster_id: String, target_id: String, ability: Dictionary
) -> Dictionary:
	if state == null:
		return {"ok": false, "error_code": ERR_NO_MATCH}
	if state.is_match_over() or state.phase != MatchFlowScript.PHASE_TURN_ACTIONS:
		return {"ok": false, "error_code": ERR_PHASE}
	var caster = state.find_unit(caster_id)
	if caster == null:
		return {"ok": false, "error_code": ERR_NO_CASTER}
	if caster.side != state.active_side:
		return {"ok": false, "error_code": ERR_NOT_YOUR_TURN}
	if ImmobilizeRulesScript.blocks(caster, "action_skill"):
		return {"ok": false, "error_code": ERR_CANNOT_ACT}
	if not ActionRulesScript.can_use_action_skill(caster):
		return {"ok": false, "error_code": ERR_CANNOT_ACT}
	var target = state.find_unit(target_id)
	if target == null:
		return {"ok": false, "error_code": ERR_NO_TARGET}
	if not can_target(state, caster, target, ability):
		return {"ok": false, "error_code": ERR_INVALID_TARGET}
	var player = state.get_player(caster.side)
	if player == null:
		return {"ok": false, "error_code": ERR_NOT_YOUR_TURN}
	var gold_cost := maxi(0, int(ability.get("gold_cost", 0)))
	if int(player.gold) < gold_cost:
		return {"ok": false, "error_code": ERR_NOT_ENOUGH_GOLD}
	return {
		"ok": true,
		"error_code": "",
		"caster": caster,
		"target": target,
		"player": player,
		"gold_cost": gold_cost,
	}


## 事件入账后检查英雄胜负，并组装命令结果。
static func _finish_event(
	state,
	event: Dictionary,
	abilities: Dictionary = {},
	treasures: Dictionary = {},
	rng = null,
	counterattack_events: Array = []
) -> Dictionary:
	var winner: String = MatchFlowScript.check_match_end(state, abilities, treasures, rng)
	var events: Array = [event]
	if winner != "":
		events.append({"type": "match_end", "winner": winner})
	return {
		"ok": true,
		"error_code": "",
		"caster_id": str(event.get("caster_id", "")),
		"ability_id": str(event.get("ability_id", "")),
		"target_id": str(event.get("target_id", "")),
		"target_cell": event.get("target_cell", Vector2i.ZERO),
		"damage": int(event.get("damage", 0)),
		"target_hp": int(event.get("target_hp", 0)),
		"honorable": bool(event.get("honorable", false)),
		"damage_bonus_after": int(event.get("damage_bonus_after", 0)),
		"damage_bonus_delta": int(event.get("damage_bonus_delta", 0)),
		"winner": winner,
		"events": events,
		"counterattack_events": counterattack_events,
	}


static func _target_data(ability: Dictionary) -> Dictionary:
	var value = ability.get("target", {})
	return value if typeof(value) == TYPE_DICTIONARY else {}


static func _in_range(caster, cell: Vector2i, ability: Dictionary) -> bool:
	var target_data := _target_data(ability)
	var radius := maxi(1, int(target_data.get("range", 1)))
	var delta: Vector2i = cell - caster.pos
	if str(target_data.get("pattern", "chebyshev")) == "orthogonal":
		return absi(delta.x) + absi(delta.y) <= radius
	return maxi(absi(delta.x), absi(delta.y)) <= radius


## 技能面板预览：flat 伤害 + 该技能的永久加值（不含目标相关修正）。
static func flat_damage_preview(caster, ability: Dictionary) -> int:
	return AbilityDamageRulesScript.flat_damage_preview(caster, ability)


## 恰好击杀：伤害结算后 HP 正好为 0；过量伤害（HP < 0）不算。
static func _is_honorable_kill(hp_before: int, hp_after: int) -> bool:
	return hp_before > 0 and hp_after == 0


## 免费技能（action_cost none）：召唤失调不拦，但仍要求自己的回合、存活、在棋盘。
static func _can_use_free_now(state, unit) -> bool:
	if state == null or unit == null:
		return false
	if state.is_match_over() or state.phase != MatchFlowScript.PHASE_TURN_ACTIONS:
		return false
	if not unit.is_alive() or unit.side != state.active_side:
		return false
	# Q13 B 冻结：冻结中英雄与普通棋子同禁全部行动（含免费技能）。
	if ActionRulesScript.is_frozen(unit):
		return false
	# 定身术独立状态：定身期间免费技能也被禁（覆盖“免费技能无视召唤失调”通用规则）。
	if ImmobilizeRulesScript.blocks(unit, "free_skill"):
		return false
	return true


static func _can_act_now(state, unit) -> bool:
	if state == null or unit == null:
		return false
	if state.is_match_over() or state.phase != MatchFlowScript.PHASE_TURN_ACTIONS:
		return false
	if unit.side != state.active_side:
		return false
	if ActionRulesScript.is_frozen(unit):
		return false
	if ImmobilizeRulesScript.blocks(unit, "action_skill"):
		return false
	return ActionRulesScript.can_use_action_skill(unit)


static func _fail(error_code: String) -> Dictionary:
	return {
		"ok": false,
		"error_code": error_code,
		"events": [],
	}
