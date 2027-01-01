class_name ThreePointEventsRules
extends RefCounted

## 三分球公开事件累积与打铁编排叶子（decisions/0055 §2）：
## 全量累积 state.three_point_events / three_point_seq（统一 17 字段，seq == size，
## 上限 4096）；打铁算一次攻击尝试但零伤害联动，由 AttackRules 委托本叶子收尾。
## 纯逻辑：不碰场景树、输入、网络、文件 IO。

const DataScript := preload("res://core/rules/three_point_rules_data.gd")
const HuoyanRulesScript := preload("res://core/rules/huoyan_rules.gd")
const MisTargetRulesScript := preload("res://core/rules/mis_target_rules.gd")
const MisTargetRulesDataScript := preload("res://core/rules/mis_target_rules_data.gd")
const ATTACK_EVENTS_META := "attack_events"
const ATTACK_SEQ_META := "attack_seq"


## 统一 17 字段形状；cast 的 hit/chance/damage 等字段不参与命中语义。
static func build_cast_event(caster, ability: Dictionary, gold_cost: int) -> Dictionary:
	return DataScript.build_event(
		DataScript.EVENT_TYPE_CAST,
		str(caster.battle_unit_id) if caster != null else "",
		"", caster, null, false, 0.0, 0.0, 1.0,
		true, false, gold_cost, 0, 0, false, false, 0
	)


static func build_shot_event(
	attacker, target, shot: Dictionary, damage: int, hp_lost: int,
	target_hp: int, dodged: bool, immune: bool, frozen_turns: int
) -> Dictionary:
	var target_id := ""
	if target != null:
		target_id = str(target.battle_unit_id)
	return DataScript.build_event(
		DataScript.EVENT_TYPE_SHOT,
		str(attacker.battle_unit_id) if attacker != null else "",
		target_id, attacker, target,
		bool(shot.get("hit", false)), float(shot.get("chance", 0.0)),
		float(shot.get("roll", 0.0)), float(shot.get("multiplier", 1.0)),
		bool(shot.get("buffed", false)), bool(shot.get("chase", false)),
		damage, hp_lost, target_hp, dodged, immune, frozen_turns
	)


## 三分球打铁：算一次攻击尝试（耗行动 / 风怒 / 额度、破隐、耗火眼标记、写公开事件），
## 不进伤害管线、不触发任何伤害联动、不改目标 HP、不调死亡检查。
static func finish_miss(
	state, attacker, target, target_id: String, event_cell: Vector2i,
	chosen_target_id: String, chosen_target_cell: Vector2i,
	misdirected: bool, shot: Dictionary
) -> Dictionary:
	var event := build_shot_event(
		attacker, target, shot, 0, 0, maxi(0, int(target.hp)), false, false, 0
	)
	record_events(state, [event])
	var events: Array[Dictionary] = [{
		"type": "three_point_miss",
		"attacker_id": str(attacker.battle_unit_id),
		"target_id": target_id,
		"target_cell": Vector2i(event_cell),
		"chance": float(shot.get("chance", 0.0)),
		"roll": float(shot.get("roll", 0.0)),
		"damage": 0,
	}]
	var misdirect_event: Dictionary = {}
	if misdirected:
		misdirect_event = MisTargetRulesDataScript.build_event(
			str(attacker.battle_unit_id), chosen_target_id, chosen_target_cell,
			target_id, Vector2i(target.pos), 0, 0,
			maxi(0, int(target.hp)), int(attacker.rng) > 1, false, 0, "", false, false
		)
		MisTargetRulesScript.record_event(state, misdirect_event)
	HuoyanRulesScript.consume_mark(attacker, target)
	attacker.break_stealth()
	attacker.mark_attack()
	state.set_meta(ATTACK_EVENTS_META, [{
		"attacker_id": str(attacker.battle_unit_id),
		"target_id": target_id,
		"target_cell": Vector2i(event_cell),
	}])
	state.set_meta(ATTACK_SEQ_META, maxi(0, int(state.get_meta(ATTACK_SEQ_META, 0))) + 1)
	return _miss_result(
		attacker, target, target_id, event_cell, chosen_target_id,
		chosen_target_cell, misdirected, misdirect_event, events, event
	)


static func _miss_result(
	attacker, target, target_id: String, event_cell: Vector2i,
	chosen_target_id: String, chosen_target_cell: Vector2i,
	misdirected: bool, misdirect_event: Dictionary,
	events: Array, event: Dictionary
) -> Dictionary:
	return {
		"ok": true, "error_code": "",
		"attacker_id": str(attacker.battle_unit_id),
		"target_id": target_id,
		"target_cell": Vector2i(event_cell),
		"chosen_target_id": chosen_target_id,
		"chosen_target_cell": Vector2i(chosen_target_cell),
		"misdirected": misdirected, "misdirect_event": misdirect_event,
		"damage": 0, "hp_lost": 0, "blocked": false, "immune": false,
		"dodged": false, "damage_cut": 0, "reflected": 0, "healed": 0,
		"target_hp": maxi(0, int(target.hp)),
		"ranged": int(attacker.rng) > 1, "true_damage": false, "huoyan_bonus": 0,
		"winner": "", "events": events, "counterattack_events": [],
		"three_point_hit": false, "three_point_event": event,
	}


## 公开事件全量累积（属性优先、meta 兜底；seq == events.size()，上限 EVENTS_MAX）。
static func record_events(state, events: Array) -> void:
	if state == null or events.is_empty():
		return
	var all := recorded_events(state).duplicate(true)
	for raw in events:
		if typeof(raw) == TYPE_DICTIONARY and not (raw as Dictionary).is_empty():
			all.append((raw as Dictionary).duplicate(true))
	while all.size() > DataScript.EVENTS_MAX:
		all.pop_front()
	_write_events(state, all)


static func recorded_events(state) -> Array:
	if state == null:
		return []
	var raw = null
	if DataScript.EVENTS_META in state:
		raw = state.get(DataScript.EVENTS_META)
		if raw is Array:
			return raw
	if state.has_meta(DataScript.EVENTS_META):
		raw = state.get_meta(DataScript.EVENTS_META)
	return raw if raw is Array else []


static func recorded_seq(state) -> int:
	if state == null:
		return 0
	if DataScript.SEQ_META in state:
		return maxi(0, int(state.get(DataScript.SEQ_META)))
	if state.has_meta(DataScript.SEQ_META):
		return maxi(0, int(state.get_meta(DataScript.SEQ_META)))
	return 0


static func clear_events(state) -> void:
	if state == null:
		return
	_write_events(state, [])


static func _write_events(state, events: Array) -> void:
	if state == null:
		return
	var copy := events.duplicate(true)
	if DataScript.EVENTS_META in state:
		state.set(DataScript.EVENTS_META, copy)
	if DataScript.SEQ_META in state:
		state.set(DataScript.SEQ_META, copy.size())
	state.set_meta(DataScript.EVENTS_META, copy)
	state.set_meta(DataScript.SEQ_META, copy.size())
