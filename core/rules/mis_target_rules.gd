class_name MisTargetRules
extends RefCounted

## 被动「误打误撞」attack_misdirect（仅玩家主动普攻指令 AttackRules.apply_attack 触发）：
## - 原目标合法性校验通过后、伤害计算前：先 3★ 迷途重定向（TargetConfusionRules），再本被动。
## - 概率读数据 effect.chance；独立 RNG mis_target_rng 与迷途共用同一流（房主权威）。
## - 候选 = 敌方（side != attacker.side）全部存活棋盘单位（含英雄/分身/隐身/护罩/法天象地），
##   排除当前目标；空候选不掷骰、不产事件；掷骰失败不产事件。
## - 成功时返回实际目标；公开事件 misdirect_attack（15 字段）由 AttackRules 在结算后构造记录。
## 纯逻辑：不碰场景树、输入、网络、文件 IO。

const DataScript := preload("res://core/rules/mis_target_rules_data.gd")
const BattleRNGScript := preload("res://core/rng/battle_rng.gd")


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


static func chance_for(attacker, abilities: Dictionary) -> float:
	return DataScript.misdirect_chance(attacker, abilities)


## 候选：敌方全部存活单位（按 units_by_entry 顺序），排除当前目标。
static func candidates(state, attacker, exclude_id: String = "") -> Array:
	var result: Array = []
	if state == null or attacker == null:
		return result
	for unit in state.units_by_entry():
		if unit == null or not unit.is_alive():
			continue
		if str(unit.side) == str(attacker.side):
			continue
		if exclude_id != "" and str(unit.battle_unit_id) == exclude_id:
			continue
		result.append(unit)
	return result


## 掷一次误打：返回 {}（未触发/空候选/无概率）或 {triggered: true, target: 单位}。
static func resolve(
	state, attacker, current_target, abilities: Dictionary = {}, injected = null
) -> Dictionary:
	var chance := DataScript.misdirect_chance(attacker, abilities)
	if chance <= 0.0:
		return {}
	var exclude_id := str(current_target.battle_unit_id) if current_target != null else ""
	var pool := candidates(state, attacker, exclude_id)
	if pool.is_empty():
		return {}
	var rng = rng_for(state, injected)
	if rng == null:
		return {}
	if float(rng.randf()) >= chance:
		return {}
	var index := int(rng.randi_range(0, pool.size() - 1))
	return {"triggered": true, "target": pool[index]}


static func record_event(state, event: Dictionary) -> void:
	if state == null or event.is_empty():
		return
	record_events(state, [event])


## 全量累积写入 state 属性与 meta（seq = 事件长度）。
static func record_events(state, events: Array) -> void:
	if state == null or events.is_empty():
		return
	var all := recorded_events(state).duplicate(true)
	all.append_array(events.duplicate(true))
	if "misdirect_events" in state:
		state.set("misdirect_events", all)
	if "misdirect_seq" in state:
		state.set("misdirect_seq", all.size())
	state.set_meta(DataScript.EVENTS_META, all)
	state.set_meta(DataScript.SEQ_META, all.size())


static func recorded_events(state) -> Array:
	if state == null:
		return []
	var raw = null
	if "misdirect_events" in state:
		raw = state.get("misdirect_events")
		if raw is Array:
			return raw
	if state.has_meta(DataScript.EVENTS_META):
		raw = state.get_meta(DataScript.EVENTS_META)
	return raw if raw is Array else []


static func recorded_seq(state) -> int:
	if state == null:
		return 0
	if "misdirect_seq" in state:
		return maxi(0, int(state.get("misdirect_seq")))
	if state.has_meta(DataScript.SEQ_META):
		return maxi(0, int(state.get_meta(DataScript.SEQ_META)))
	return 0


static func clear_events(state) -> void:
	if state == null:
		return
	if "misdirect_events" in state:
		state.set("misdirect_events", [])
	if "misdirect_seq" in state:
		state.set("misdirect_seq", 0)
	state.set_meta(DataScript.EVENTS_META, [])
	state.set_meta(DataScript.SEQ_META, 0)
