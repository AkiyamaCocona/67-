class_name CoinFlipRules
extends RefCounted

## 卵神两被动的抛硬币结算（2026-12-22 用户定稿，唯一口径）：
## - 数据驱动：只认 trigger + condition + 效果 type/direction，无 piece_id 分支。
## - 独立随机流 coin_flip_rng：由对局种子派生、与 effect_rng 不同 salt；房主持有并掷，
##   客机不本地掷（客机只由 coder-net 按公开事件回放）。同批按命令时序消费，确定性。
## 公开事件全量累积到 state 属性（coinflip_events / coinflip_seq，缺属性时回落 meta 同名键），
## 供快照 capture / 客机回放读取；无隐藏信息。
## 公开事件字段严格 10 个（decisions/0044 §8）：
##   type / caster_id / source_id / target_id / result /
##   multiplier_num / multiplier_den / damage_before / damage_after / cell{col,row}。
## 纯逻辑：不碰场景树、输入、网络、文件 IO。

const DataScript := preload("res://core/rules/coin_flip_rules_data.gd")
const BattleRNGScript := preload("res://core/rng/battle_rng.gd")

## 独立 RNG 的派生 salt（与 effect_rng / shop_rng 的 salt 不同）。
const COIN_FLIP_SEED_SALT := 0x5A17C01F
const RNG_META := "coin_flip_rng"
const SEED_META := "coin_flip_seed"
## 公开事件键与 decisions/0044 §8 / format 29 契约逐字一致，供 capture / coder-net 读取。
const EVENTS_META := "coinflip_events"
const SEQ_META := "coinflip_seq"
const EVENT_TYPE_OUT := "coin_flip_out"
const EVENT_TYPE_IN := "coin_flip_in"


## 攻击方「以石击卵？」：owner=攻击者，other=目标（敌方普通棋子）。
static func outgoing(attacker, target, abilities: Dictionary) -> Dictionary:
	return _find(attacker, target, abilities, DataScript.DIRECTION_OUT, DataScript.TRIGGER_OUT)


## 受击方「以卵击石？」：owner=受击者，other=攻击者（敌方普通棋子）。
static func incoming(target, attacker, abilities: Dictionary) -> Dictionary:
	return _find(target, attacker, abilities, DataScript.DIRECTION_IN, DataScript.TRIGGER_IN)


## 在 owner 的 abilities 里找 match 的被动；条件不满足返回空字典。
static func _find(owner, other, abilities: Dictionary, direction: String, trigger: String) -> Dictionary:
	if owner == null or abilities.is_empty():
		return {}
	for ability_id in owner.abilities:
		var raw = abilities.get(str(ability_id), {})
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var ability: Dictionary = raw
		if str(ability.get("type", "")) != "passive":
			continue
		if str(ability.get("trigger", "")) != trigger:
			continue
		var effect := DataScript.effect_for(ability, direction)
		if effect.is_empty():
			continue
		if not DataScript.condition_met(str(ability.get("condition", "")), owner, other):
			continue
		return {"ability": ability, "effect": effect}
	return {}


## 抛硬币：1=正面，2=反面。rng 为空时固定正面（确定性回退，仅旁路测试会走到）。
static func flip(rng) -> String:
	var roll := 1
	if rng != null:
		roll = int(rng.randi_range(1, 2))
	return DataScript.RESULT_HEADS if roll <= 1 else DataScript.RESULT_TAILS


## 结算一次倍率：返回 {damage, event}。event 的 cell 用 {col,row} 字典避免序列化歧义。
## 公开事件只含 0044 §8 的 10 个字段（内部能力 id / direction 不进公开事件）。
static func resolve_modifier(
	raw: int, found: Dictionary, rng,
	caster_id: String, source_id: String, target_id: String, cell: Vector2i
) -> Dictionary:
	var effect: Dictionary = found.get("effect", {})
	var result := flip(rng)
	var mult := DataScript.multiplier_for(effect, result)
	var before := maxi(0, int(raw))
	var num := int(mult.get("num", 1))
	var den := int(mult.get("den", 1))
	var after := DataScript.apply_multiplier(before, num, den, DataScript.rounding_of(effect))
	var direction := str(effect.get("direction", ""))
	var event_type := EVENT_TYPE_IN if direction == DataScript.DIRECTION_IN else EVENT_TYPE_OUT
	var event := {
		"type": event_type,
		"caster_id": caster_id,
		"source_id": source_id,
		"target_id": target_id,
		"result": result,
		"multiplier_num": num,
		"multiplier_den": den,
		"damage_before": before,
		"damage_after": after,
		"cell": {"col": cell.x, "row": cell.y},
	}
	return {"damage": after, "event": event}


## 取房主的独立 RNG：优先用显式注入（单测/未来接线）；否则从对局种子派生并缓存在 state meta。
static func rng_for(state, injected = null):
	if injected != null:
		return injected
	if state == null:
		return null
	if state.has_meta(RNG_META):
		return state.get_meta(RNG_META)
	var base := int(state.get("shop_pool_seed"))
	var flip_seed := (base if base != 0 else 1) ^ COIN_FLIP_SEED_SALT
	var rng := BattleRNGScript.new(flip_seed)
	state.set_meta(RNG_META, rng)
	state.set_meta(SEED_META, flip_seed)
	return rng


## 清掉独立 RNG 缓存（开局 / 重赛 / 返回时调用，下一局从当前对局种子重新派生）。
static func reset_rng(state) -> void:
	if state == null:
		return
	if state.has_meta(RNG_META):
		state.remove_meta(RNG_META)
	if state.has_meta(SEED_META):
		state.remove_meta(SEED_META)


## 清空公开事件（属性与 meta 同步清空）：开局 / 重赛 / 返回时调用，防止旧事件残留累积。
static func clear_events(state) -> void:
	if state == null:
		return
	if "coinflip_events" in state:
		state.set("coinflip_events", [])
	if "coinflip_seq" in state:
		state.set("coinflip_seq", 0)
	state.set_meta(EVENTS_META, [])
	state.set_meta(SEQ_META, 0)


## 硬币事件全量累积写入 state 属性与 meta（seq = 事件长度），供 capture 读取；旧快照缺省 seq 0。
static func record_events(state, events: Array) -> void:
	if state == null or events.is_empty():
		return
	var all := recorded_events(state)
	all.append_array(events)
	var copy := all.duplicate(true)
	# 真实属性存在时同时写属性（表现层从 state 读）与 meta（快照 capture 读），保持一致。
	if "coinflip_events" in state:
		state.set("coinflip_events", copy)
	if "coinflip_seq" in state:
		state.set("coinflip_seq", copy.size())
	state.set_meta(EVENTS_META, copy)
	state.set_meta(SEQ_META, copy.size())


## 统一读取入口：真实属性优先、meta 兜底（与快照 format 的 coinflip_events_of 同优先级）。
static func recorded_events(state) -> Array:
	if state == null:
		return []
	var raw = null
	if "coinflip_events" in state:
		raw = state.get("coinflip_events")
	elif state.has_meta(EVENTS_META):
		raw = state.get_meta(EVENTS_META)
	return raw if raw is Array else []


## 统一读取入口：真实属性优先、meta 兜底（与快照 format 的 coinflip_seq_of 同优先级）。
static func recorded_seq(state) -> int:
	if state == null:
		return 0
	var raw = null
	if "coinflip_seq" in state:
		raw = state.get("coinflip_seq")
	elif state.has_meta(SEQ_META):
		raw = state.get_meta(SEQ_META)
	return maxi(0, int(raw)) if raw != null else 0


static func recorded_seed(state) -> int:
	if state == null or not state.has_meta(SEED_META):
		return 0
	return int(state.get_meta(SEED_META))
