class_name ThreePointRules
extends RefCounted

## 哲宇·炎之男「三分出手」/「落后追分」/「炎之三分」（decisions/0055 §2）：
## - 数据驱动：按单位当前 abilities 的 effect 类型判定，不按棋子 id 分支。
## - 独立 three_point_rng（BattleRNG，由 shop_pool_seed 派生，房主权威，确定性）；
##   客机不本地掷骰 / 不预测 / 不回滚。
## - 仅玩家主动 attack_unit 普攻判定命中（AttackRules.apply_attack 在目标全部合法性
##   校验之后、伤害计算之前调用 resolve_shot）；命中进入既有伤害管线，打铁算一次攻击尝试。
## - 3★ 免费主动「炎之三分」每己方回合 1 次，覆盖「本回合的下一次普攻」为固定 90% / ×3.0；
##   击杀造成敌方棋盘单位 pending_death 时自冻 remaining_turns=2。
## - 公开事件全量累积 three_point_events / three_point_seq（17 字段，seq == size）。
## 纯逻辑：不碰场景树、输入、网络、文件 IO。

const DataScript := preload("res://core/rules/three_point_rules_data.gd")
const BattleRNGScript := preload("res://core/rng/battle_rng.gd")
const ActionRulesScript := preload("res://core/rules/action_rules.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const FreezeRulesScript := preload("res://core/rules/freeze_rules.gd")
const EventsScript := preload("res://core/rules/three_point_events_rules.gd")

const ERR_NO_MATCH := "ERR_NO_MATCH"
const ERR_PHASE := "ERR_PHASE"
const ERR_NOT_YOUR_TURN := "ERR_NOT_YOUR_TURN"
const ERR_NO_CASTER := "ERR_NO_CASTER"
const ERR_NO_EFFECT := "ERR_NO_EFFECT"
const ERR_CANNOT_ACT := "ERR_CANNOT_ACT"
const ERR_ALREADY_USED := "ERR_ALREADY_USED"
const ERR_NOT_ENOUGH_GOLD := "ERR_NOT_ENOUGH_GOLD"
const ERR_CONDITION_NOT_MET := "ERR_CONDITION_NOT_MET"
const ERR_PENDING_MERGE := "ERR_PENDING_MERGE"
const ERR_PENDING_CHEST := "ERR_PENDING_CHEST"


## 独立 RNG：优先显式注入；否则由对局种子派生并缓存在 state meta。
static func rng_for(state, injected = null):
	if injected != null:
		return injected
	if state == null:
		return null
	if state.has_meta(DataScript.RNG_META):
		return state.get_meta(DataScript.RNG_META)
	var base := int(state.get("shop_pool_seed"))
	var seed_value := (base if base != 0 else 1) ^ DataScript.SEED_SALT
	var rng := BattleRNGScript.new(seed_value)
	state.set_meta(DataScript.RNG_META, rng)
	state.set_meta(DataScript.SEED_META, seed_value)
	return rng


static func reset_rng(state) -> void:
	if state == null:
		return
	if state.has_meta(DataScript.RNG_META):
		state.remove_meta(DataScript.RNG_META)
	if state.has_meta(DataScript.SEED_META):
		state.remove_meta(DataScript.SEED_META)


## 快照公开字段 units[].next_shot_buff：本回合下一次普攻是否处于 3★ 覆盖。
static func next_shot_buff(unit) -> bool:
	return unit != null and bool(unit.three_point_buff_active)


## 本回合结束未出手即失效（不跨回合）。
static func clear_turn_buffs(state, side: String) -> void:
	if state == null:
		return
	for unit in state.units_by_entry(side):
		if unit != null:
			unit.three_point_buff_active = false


static func consume_buff(unit) -> bool:
	if not next_shot_buff(unit):
		return false
	unit.three_point_buff_active = false
	return true


static func shot_effect(attacker, abilities: Dictionary) -> Dictionary:
	return DataScript.matching_passive_effect(
		attacker, abilities, DataScript.EFFECT_SHOT
	)


static func chase_effect(attacker, abilities: Dictionary) -> Dictionary:
	return DataScript.matching_passive_effect(
		attacker, abilities, DataScript.EFFECT_CHASE
	)


static func is_active_ability(ability: Dictionary) -> bool:
	if ability.is_empty() or str(ability.get("type", "")) != "active":
		return false
	if str(ability.get("action_cost", "")) != "none":
		return false
	for effect_type in [
		DataScript.EFFECT_NEXT_SHOT_BUFF,
		DataScript.EFFECT_STRIKE,
		DataScript.EFFECT_FREEZE_ON_KILL,
	]:
		if DataScript.find_effect(ability, effect_type).is_empty():
			return false
	return true


static func active_ability_for(unit, abilities: Dictionary) -> Dictionary:
	if unit == null or abilities.is_empty():
		return {}
	var ids = unit.abilities
	if typeof(ids) != TYPE_ARRAY and typeof(ids) != TYPE_PACKED_STRING_ARRAY:
		return {}
	for raw_id in ids:
		var ability = abilities.get(str(raw_id), null)
		if typeof(ability) == TYPE_DICTIONARY \
			and is_active_ability(ability as Dictionary):
			return ability as Dictionary
	return {}


## 3★ 免费主动施放前置校验；失败零副作用。
static func can_cast(state, caster, ability: Dictionary) -> String:
	if state == null:
		return ERR_NO_MATCH
	if not is_active_ability(ability):
		return ERR_NO_EFFECT
	if state.is_match_over() or state.phase != MatchFlowScript.PHASE_TURN_ACTIONS:
		return ERR_PHASE
	if caster == null or not caster.is_alive():
		return ERR_NO_CASTER
	if caster.side != state.active_side:
		return ERR_NOT_YOUR_TURN
	if state.is_pending_merge():
		return ERR_PENDING_MERGE
	if state.is_pending_chest():
		return ERR_PENDING_CHEST
	if ActionRulesScript.is_frozen(caster):
		return ERR_CANNOT_ACT
	var ability_id := str(ability.get("id", ""))
	if ability_id == "" or not caster.abilities.has(ability_id):
		return ERR_NO_EFFECT
	if caster.has_free_ability_used(ability_id):
		return ERR_ALREADY_USED
	var player = state.get_player(caster.side)
	if player == null:
		return ERR_NOT_YOUR_TURN
	var buff := DataScript.find_effect(ability, DataScript.EFFECT_NEXT_SHOT_BUFF)
	if int(player.gold) < maxi(0, int(buff.get("gold_cost", ability.get("gold_cost", 0)))):
		return ERR_NOT_ENOUGH_GOLD
	if not _cast_condition_met(state, caster, buff):
		return ERR_CONDITION_NOT_MET
	return ""


static func _cast_condition_met(state, caster, buff: Dictionary) -> bool:
	var hero = state.get_hero(caster.side)
	var hero_hp_limit := maxi(0, int(buff.get("own_hero_hp_lte", 15)))
	if hero != null and int(hero.hp) <= hero_hp_limit:
		return true
	var self_limit := maxf(0.0, float(buff.get("self_hp_percent_lte", 25.0)))
	return float(caster.hp) * 100.0 <= self_limit * float(maxi(1, int(caster.max_hp)))


## 施放「炎之三分」：扣 3 金、记本回合已用、挂 next_shot_buff 并写公开 cast 事件。
static func apply_cast(state, caster_id: String, ability: Dictionary) -> Dictionary:
	var err := can_cast(state, state.find_unit(caster_id) if state != null else null, ability)
	if err != "":
		return {"ok": false, "error_code": err, "events": []}
	var caster = state.find_unit(caster_id)
	var player = state.get_player(caster.side)
	var buff := DataScript.find_effect(ability, DataScript.EFFECT_NEXT_SHOT_BUFF)
	var gold_cost := maxi(0, int(buff.get("gold_cost", ability.get("gold_cost", 0))))
	player.gold = maxi(0, int(player.gold) - gold_cost)
	caster.mark_free_ability_used(str(ability.get("id", "")))
	caster.three_point_buff_active = true
	var event := build_cast_event(caster, ability, gold_cost)
	record_events(state, [event])
	return {
		"ok": true,
		"error_code": "",
		"caster_id": caster_id,
		"ability_id": str(ability.get("id", "")),
		"gold_cost": gold_cost,
		"buffed": true,
		"three_point_event": event,
		"events": [event],
	}


## 用统一 17 字段形状；cast 的 hit/chance/damage 等字段不参与命中语义。
static func build_cast_event(caster, ability: Dictionary, gold_cost: int) -> Dictionary:
	return EventsScript.build_cast_event(caster, ability, gold_cost)


## 一次主动普攻的三分球判定：命中率 + 倍率 + 掷骰 + 消耗 buff。
## 返回 {} 表示该单位没有三分球被动；否则返回判定明细供 AttackRules 编排。
static func resolve_shot(
	state, attacker, target, abilities: Dictionary, injected_rng = null
) -> Dictionary:
	var shot_def := shot_effect(attacker, abilities)
	if shot_def.is_empty():
		return {}
	var buffed := consume_buff(attacker)
	var chase := _chase_qualifies(state, attacker, chase_effect(attacker, abilities))
	var active := active_ability_for(attacker, abilities)
	var chance := _chance_percent(attacker, shot_def, chase, buffed, active)
	var multiplier := _multiplier(chase, buffed, shot_def, active)
	var rng = rng_for(state, injected_rng)
	var roll := 0.0
	if rng != null:
		roll = clampf(float(rng.randf()) * 100.0, 0.0, 100.0)
	var freeze_turns := 0
	if buffed:
		var freeze_def := DataScript.find_effect(active, DataScript.EFFECT_FREEZE_ON_KILL)
		freeze_turns = maxi(1, int(freeze_def.get("remaining_turns", 2)))
	return {
		"hit": roll < chance,
		"chance": clampf(chance, 0.0, 100.0),
		"roll": roll,
		"multiplier": multiplier,
		"buffed": buffed,
		"chase": chase,
		"freeze_turns": freeze_turns,
		"target_id": str(target.battle_unit_id) if target != null else "",
	}


static func _band_chance(attacker, shot_def: Dictionary) -> float:
	var bands = shot_def.get("chance_bands", [])
	if typeof(bands) != TYPE_ARRAY:
		return 0.0
	var hp_scaled := float(maxi(0, int(attacker.hp))) * 100.0
	var max_scaled := float(maxi(1, int(attacker.max_hp)))
	var fallback := 0.0
	for raw in bands:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var band: Dictionary = raw
		fallback = clampf(float(band.get("chance", 0.0)) * 100.0, 0.0, 100.0)
		if hp_scaled > float(band.get("hp_gt_percent", 0)) * max_scaled:
			return fallback
	return fallback


static func _chance_percent(
	attacker, shot_def: Dictionary, chase: bool, buffed: bool, active: Dictionary
) -> float:
	var strike := DataScript.find_effect(active, DataScript.EFFECT_STRIKE)
	if buffed and not strike.is_empty():
		# 命中率权威字段是 next_shot_buff.chance（0..1）；three_point_strike 只带
		# chance_min/chance_max，旧实现从它取 chance 恒得代码兜底 0.9（假权威）。
		var buff := DataScript.find_effect(active, DataScript.EFFECT_NEXT_SHOT_BUFF)
		return clampf(_buffed_chance_ratio(buff) * 100.0, 0.0, 100.0)
	var chance := _band_chance(attacker, shot_def)
	if chase:
		chance += float(shot_def.get("extra_chance_when_hero_behind", 0.0)) * 100.0
	return clampf(chance, 0.0, 100.0)


## 3★ 覆盖命中率比率 next_shot_buff.chance（数据口径 0..1）；
## 缺 effect / 缺字段 / 非数值 / 越界一律回退决策默认 0.9，保持旧快照与夹具兼容。
static func _buffed_chance_ratio(buff: Dictionary) -> float:
	if not buff.is_empty():
		var raw = buff.get("chance", null)
		if typeof(raw) == TYPE_INT or typeof(raw) == TYPE_FLOAT:
			var value := float(raw)
			if value >= 0.0 and value <= 1.0:
				return value
	return 0.9


static func _multiplier(
	chase: bool, buffed: bool, shot_def: Dictionary, active: Dictionary
) -> float:
	if buffed:
		var buff := DataScript.find_effect(active, DataScript.EFFECT_NEXT_SHOT_BUFF)
		return maxf(1.0, float(buff.get("damage_multiplier", 3.0)))
	if chase:
		return maxf(
			1.0, float(shot_def.get("damage_multiplier_when_hero_behind", 1.5))
		)
	return 1.0


## 2★ 落后追分：己方全部英雄当前 HP 均 < 对方全部英雄当前 HP（当前各 1 英雄）。
static func _chase_qualifies(state, attacker, chase_def: Dictionary) -> bool:
	if chase_def.is_empty() \
		or str(chase_def.get("condition", "")) != DataScript.CONDITION_HERO_BEHIND:
		return false
	if state == null:
		return false
	var own_hps: Array[int] = []
	var enemy_hps: Array[int] = []
	for unit in state.get_units():
		if unit == null or not unit.is_hero or not unit.is_alive():
			continue
		if str(unit.side) == str(attacker.side):
			own_hps.append(int(unit.hp))
		else:
			enemy_hps.append(int(unit.hp))
	if own_hps.is_empty() or enemy_hps.is_empty():
		return false
	return _max_of(own_hps) < _min_of(enemy_hps)


static func _max_of(values: Array[int]) -> int:
	var result := values[0]
	for value in values:
		result = maxi(result, value)
	return result


static func _min_of(values: Array[int]) -> int:
	var result := values[0]
	for value in values:
		result = mini(result, value)
	return result


## 被覆盖普攻造成敌方棋盘存活单位实际 pending_death → 自冻 remaining_turns=2。
## 必须在目标 pending_death 之后、统一 DEATH_CHECK 之前调用；is_match_over 后不触发。
static func maybe_self_freeze(state, attacker, target, shot: Dictionary) -> Dictionary:
	if not bool(shot.get("buffed", false)):
		return {}
	if state == null or state.is_match_over():
		return {}
	if attacker == null or target == null or not attacker.is_alive() or attacker.pending_death:
		return {}
	if state.find_unit(str(attacker.battle_unit_id)) == null:
		return {}
	if str(attacker.side) == str(target.side) or not bool(target.pending_death):
		return {}
	var event := FreezeRulesScript.apply(
		state, attacker, int(shot.get("freeze_turns", 2)),
		"three_point_kill", str(attacker.battle_unit_id)
	)
	return event


## 公开事件读写委托给事件叶子（保持统一调用入口）。
static func build_shot_event(
	attacker, target, shot: Dictionary, damage: int, hp_lost: int,
	target_hp: int, dodged: bool, immune: bool, frozen_turns: int
) -> Dictionary:
	return EventsScript.build_shot_event(
		attacker, target, shot, damage, hp_lost, target_hp, dodged, immune, frozen_turns
	)


static func record_events(state, events: Array) -> void:
	EventsScript.record_events(state, events)


static func recorded_events(state) -> Array:
	return EventsScript.recorded_events(state)


static func recorded_seq(state) -> int:
	return EventsScript.recorded_seq(state)


static func clear_events(state) -> void:
	EventsScript.clear_events(state)


static func finish_miss(state, attacker, target, target_id: String, event_cell: Vector2i,
	chosen_target_id: String, chosen_target_cell: Vector2i,
	misdirected: bool, shot: Dictionary
) -> Dictionary:
	return EventsScript.finish_miss(
		state, attacker, target, target_id, event_cell,
		chosen_target_id, chosen_target_cell, misdirected, shot
	)
