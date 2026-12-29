class_name TargetConfusionRules
extends RefCounted

## 3★ 限定主动技能「雪中迷途」target_confusion（数据驱动，不按 id 判断）：
## - 主动、4 金 + 本回合行动、无目标自施放；成功后 `limited_used` 记入技能 id（整局一次）。
## - 效果挂在敌方英雄 timed_effects（kind=target_confusion，owner_side=施法方，
##   1 个完整回合）：走统一 DurationRules，敌方下一个完整回合结束到期并产 confusion_expired；
##   施法者死亡/出售/三合/变身不结束效果；重复施放移除旧效果后重挂（刷新、不叠概率）。
## - 重定向（maybe_redirect）：仅在行动者所在方英雄有活跃 target_confusion、且原命令先通过
##   正常全部合法性校验之后调用；先掷概率，触发后从候选池等概率选（共用 mis_target_rng）。
## - 公开事件全量累积：state.confusion_events / confusion_seq（seq == size）。
## 纯逻辑：不碰场景树、输入、网络、文件 IO。

const DataScript := preload("res://core/rules/target_confusion_rules_data.gd")
const ActionRulesScript := preload("res://core/rules/action_rules.gd")
const ImmobilizeRulesScript := preload("res://core/rules/immobilize_rules.gd")
const LimitedSkillRulesScript := preload("res://core/rules/limited_skill_rules.gd")
const MisTargetRulesScript := preload("res://core/rules/mis_target_rules.gd")
const FatianRulesDataScript := preload("res://core/rules/fatian_rules_data.gd")

const EFFECT_KIND := DataScript.EFFECT_KIND
const EVENTS_META := DataScript.EVENTS_META
const SEQ_META := DataScript.SEQ_META


static func confusion_effect(ability: Dictionary) -> Dictionary:
	return DataScript.confusion_effect(ability)


static func is_target_confusion_ability(ability: Dictionary) -> bool:
	return DataScript.is_target_confusion_ability(ability)


static func chance_for(ability: Dictionary) -> float:
	return DataScript.chance_of(ability)


static func turns_for(ability: Dictionary) -> int:
	return DataScript.turns_for(ability)


## 当前行动方施放前置校验；返回 "" 或错误码。失败零副作用。
static func check(state, caster, ability: Dictionary) -> String:
	if state == null:
		return DataScript.ERR_NO_MATCH
	if not is_target_confusion_ability(ability):
		return DataScript.ERR_NO_EFFECT
	if str(ability.get("type", "")) != "active":
		return DataScript.ERR_NO_EFFECT
	if str(ability.get("action_cost", DataScript.ACTION_COST_ACTION)) \
		!= DataScript.ACTION_COST_ACTION:
		return DataScript.ERR_NO_EFFECT
	if state.is_match_over() or state.phase != DataScript.PHASE_TURN_ACTIONS:
		return DataScript.ERR_PHASE
	if state.is_pending_merge():
		return DataScript.ERR_PENDING_MERGE
	if state.is_pending_chest():
		return DataScript.ERR_PENDING_CHEST
	if caster == null or not caster.is_alive() or bool(caster.is_hero):
		return DataScript.ERR_NO_CASTER
	if state.board == null or state.board.unit_at(caster.pos) != caster.battle_unit_id:
		return DataScript.ERR_NO_CASTER
	if str(caster.side) != str(state.active_side):
		return DataScript.ERR_NOT_YOUR_TURN
	var ability_id := str(ability.get("id", ""))
	if ability_id == "" or not caster.abilities.has(ability_id):
		return DataScript.ERR_NO_EFFECT
	if ImmobilizeRulesScript.blocks(caster, "action_skill") \
		or not ActionRulesScript.can_use_action_skill(caster):
		return DataScript.ERR_CANNOT_ACT
	var player = state.get_player(str(caster.side))
	if player == null:
		return DataScript.ERR_NOT_YOUR_TURN
	if int(player.gold) < maxi(0, int(ability.get("gold_cost", 0))):
		return DataScript.ERR_NOT_ENOUGH_GOLD
	if DataScript.once_per_game(ability) \
		and LimitedSkillRulesScript.is_used(caster, ability_id):
		return DataScript.ERR_LIMITED_USED
	return ""


static func can_cast(state, caster, ability: Dictionary) -> bool:
	return check(state, caster, ability) == ""


## 施放雪中迷途（无目标自施放）。成功扣金 + 耗行动 + 记 limited_used + 挂敌方英雄效果 + 记事件。
static func apply(state, caster_id: String, ability: Dictionary) -> Dictionary:
	if state == null:
		return fail(DataScript.ERR_NO_MATCH)
	var caster = state.find_unit(caster_id)
	var code := check(state, caster, ability)
	if code != "":
		return fail(code)
	var enemy_side := _other_side(str(caster.side))
	var hero = state.get_hero(enemy_side) if state.has_method("get_hero") else null
	if hero == null:
		return fail(DataScript.ERR_NO_TARGET)
	var ability_id := str(ability.get("id", ""))
	var chance := DataScript.chance_of(ability)
	var turns := DataScript.turns_for(ability)
	hero.remove_timed_effects(EFFECT_KIND)
	hero.add_timed_effect(EFFECT_KIND, str(caster.side), turns, {
		"caster_id": caster_id,
		"caster_side": str(caster.side),
		"chance": chance,
		"ability_id": ability_id,
	})
	var player = state.get_player(str(caster.side))
	player.gold = maxi(0, int(player.gold) - maxi(0, int(ability.get("gold_cost", 0))))
	caster.mark_action_skill_used()
	if DataScript.once_per_game(ability):
		LimitedSkillRulesScript.mark_used(caster, ability_id)
	var event: Dictionary = DataScript.build_cast_event(
		caster_id, str(caster.side), str(hero.side), Vector2i(hero.pos), turns
	)
	record_events(state, [event])
	return {
		"ok": true,
		"error_code": "",
		"caster_id": caster_id,
		"ability_id": ability_id,
		"target_side": str(hero.side),
		"remaining_turns": turns,
		"events": [event],
	}


## 某方英雄当前活跃的 target_confusion；没有返回 {}。
## 返回 {remaining_turns, chance, caster_id, caster_side, ability_id}。
static func active_confusion(state, side: String) -> Dictionary:
	if state == null or side == "" or not state.has_method("get_hero"):
		return {}
	var hero = state.get_hero(side)
	if hero == null or not hero.has_method("get_timed_effect"):
		return {}
	var effect = hero.get_timed_effect(EFFECT_KIND)
	if typeof(effect) != TYPE_DICTIONARY or (effect as Dictionary).is_empty():
		return {}
	var payload_raw = (effect as Dictionary).get("payload", {})
	var payload: Dictionary = payload_raw if typeof(payload_raw) == TYPE_DICTIONARY else {}
	return {
		"remaining_turns": maxi(0, int((effect as Dictionary).get("remaining_turns", 0))),
		"chance": clampf(float(payload.get("chance", DataScript.DEFAULT_CHANCE)), 0.0, 1.0),
		"caster_id": str(payload.get("caster_id", "")),
		"caster_side": str(payload.get("caster_side", "")),
		"ability_id": str(payload.get("ability_id", "")),
	}


static func confusion_turns(state, side: String) -> int:
	return int(active_confusion(state, side).get("remaining_turns", 0))


## 重定向判定（在正常合法性校验通过之后、执行效果之前调用）：
## 返回 {}（未触发/不适用/候选空/掷骰失败）或
## {redirected: true, actual_target_id, actual_target, actual_cell, event}。
## commit=false 时只掷骰并返回结果（不写 confusion_events），由调用方确认可执行后
## 自行 record_events([event])，避免失败路径留孤儿事件（英雄技能使用）。
static func maybe_redirect(
	state, actor, action: String, ability_id: String,
	chosen_target_id: String, chosen_cell := Vector2i(-1, -1), commit := true
) -> Dictionary:
	if state == null or actor == null or not DataScript.ACTIONS.has(action):
		return {}
	var active := active_confusion(state, str(actor.side))
	if active.is_empty():
		return {}
	var chance := float(active.get("chance", 0.0))
	if chance <= 0.0:
		return {}
	var pool := _candidates(state, actor, action, chosen_target_id)
	if pool.is_empty():
		return {}
	var rng = MisTargetRulesScript.rng_for(state)
	if rng == null:
		return {}
	if float(rng.randf()) >= chance:
		return {}
	var actual = pool[int(rng.randi_range(0, pool.size() - 1))]
	var resolved_chosen_cell := _resolved_chosen_cell(state, chosen_target_id, chosen_cell)
	var event: Dictionary = DataScript.build_redirect_event(
		str(actor.battle_unit_id), str(actor.side), action, ability_id,
		chosen_target_id, resolved_chosen_cell,
		str(actual.battle_unit_id), Vector2i(actual.pos)
	)
	if commit:
		record_events(state, [event])
	return {
		"redirected": true,
		"actual_target_id": str(actual.battle_unit_id),
		"actual_target": actual,
		"actual_cell": Vector2i(actual.pos),
		"event": event,
	}


## 候选池（按 units_by_entry 顺序，等概率）：
## - attack：双方全部存活单位（含英雄/分身/隐身/护罩/法天象地/变身中）；
## - ability：双方全部存活、非英雄、copyable != false（排除分身等召唤物）；
## - enhancement：同 ability，且对齐 72变/画地目标规则再排除变身中与法天象地单位；
## 均排除行动者自身与当前目标。
static func _candidates(state, actor, action: String, chosen_target_id: String) -> Array:
	var result: Array = []
	if state == null or actor == null or not state.has_method("units_by_entry"):
		return result
	var actor_id := str(actor.battle_unit_id)
	for unit in state.units_by_entry():
		if unit == null or not unit.is_alive():
			continue
		var unit_id := str(unit.battle_unit_id)
		if unit_id == actor_id or (chosen_target_id != "" and unit_id == chosen_target_id):
			continue
		if action != DataScript.ACTION_ATTACK:
			if bool(unit.is_hero) or not bool(unit.copyable):
				continue
			if action == DataScript.ACTION_ENHANCEMENT:
				if bool(unit.is_transformed()) or FatianRulesDataScript.is_active(unit):
					continue
		result.append(unit)
	return result


static func _resolved_chosen_cell(state, chosen_target_id: String, chosen_cell: Vector2i) -> Vector2i:
	if chosen_cell != Vector2i(-1, -1):
		return chosen_cell
	if state != null and chosen_target_id != "" and state.has_method("find_unit"):
		var chosen = state.find_unit(chosen_target_id)
		if chosen != null:
			return Vector2i(chosen.pos)
	return Vector2i.ZERO


static func _other_side(side: String) -> String:
	return "enemy" if side == "player" else "player"


static func record_events(state, events: Array) -> void:
	if state == null or events.is_empty():
		return
	var all := recorded_events(state).duplicate(true)
	all.append_array(events.duplicate(true))
	if "confusion_events" in state:
		state.set("confusion_events", all)
	if "confusion_seq" in state:
		state.set("confusion_seq", all.size())
	state.set_meta(EVENTS_META, all)
	state.set_meta(SEQ_META, all.size())


static func recorded_events(state) -> Array:
	if state == null:
		return []
	var raw = null
	if "confusion_events" in state:
		raw = state.get("confusion_events")
		if raw is Array:
			return raw
	if state.has_meta(EVENTS_META):
		raw = state.get_meta(EVENTS_META)
	return raw if raw is Array else []


static func recorded_seq(state) -> int:
	if state == null:
		return 0
	if "confusion_seq" in state:
		return maxi(0, int(state.get("confusion_seq")))
	if state.has_meta(SEQ_META):
		return maxi(0, int(state.get_meta(SEQ_META)))
	return 0


static func clear_events(state) -> void:
	if state == null:
		return
	if "confusion_events" in state:
		state.set("confusion_events", [])
	if "confusion_seq" in state:
		state.set("confusion_seq", 0)
	state.set_meta(EVENTS_META, [])
	state.set_meta(SEQ_META, 0)


static func fail(error_code: String) -> Dictionary:
	return {"ok": false, "error_code": error_code, "events": []}
