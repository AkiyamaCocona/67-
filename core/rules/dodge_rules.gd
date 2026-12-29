class_name DodgeRules
extends RefCounted

## 通用关键词「闪避」dodge 的判定与公开事件（2★ 解锁）。
##
## 规则（按 spec 推荐默认）：
## - 只在「来源阵营 != 受击者阵营」的伤害实例上判定（source != null 且 source.side != target.side）；
##   同阵营误伤 / 无来源伤害不掷骰。
## - 顺序：画地为牢护罩 / 圣盾优先（不掷骰、不破盾）；调用方先判完再调用 roll。
## - 独立 RNG dodge_rng：seed = (shop_pool_seed != 0 ? shop_pool_seed : 1) ^ DODGE_SEED_SALT，
##   缓存 state meta；房主权威，客机不掷（客机按公开 dodge_events 回放）。
## - 公开事件全量累积 state.dodge_events / dodge_seq（seq == size），恰好 5 字段：
##   type / unit_id / source_id / source_kind / cell。
## 纯逻辑：不碰场景树、输入、网络、文件 IO。

const KeywordRulesScript := preload("res://core/rules/keyword_rules.gd")
const BattleRNGScript := preload("res://core/rng/battle_rng.gd")

const DODGE_SEED_SALT := 0x444F4447
const RNG_META := "dodge_rng"
const SEED_META := "dodge_seed"
const EVENTS_META := "dodge_events"
const SEQ_META := "dodge_seq"
const EVENT_TYPE := "dodge"
const SOURCE_ATTACK := "attack"
const SOURCE_COUNTERATTACK := "counterattack"
const SOURCE_THORNS := "thorns"
const SOURCE_SKILL := "skill"
const SOURCE_KINDS := [SOURCE_ATTACK, SOURCE_COUNTERATTACK, SOURCE_THORNS, SOURCE_SKILL]
const EVENT_FIELDS := ["type", "unit_id", "source_id", "source_kind", "cell"]


## 独立 RNG：优先显式注入；否则由对局种子派生并缓存在 state meta。
static func rng_for(state, injected = null):
	if injected != null:
		return injected
	if state == null:
		return null
	if state.has_meta(RNG_META):
		return state.get_meta(RNG_META)
	var base := int(state.get("shop_pool_seed"))
	var dodge_seed := (base if base != 0 else 1) ^ DODGE_SEED_SALT
	var rng := BattleRNGScript.new(dodge_seed)
	state.set_meta(RNG_META, rng)
	state.set_meta(SEED_META, dodge_seed)
	return rng


static func reset_rng(state) -> void:
	if state == null:
		return
	if state.has_meta(RNG_META):
		state.remove_meta(RNG_META)
	if state.has_meta(SEED_META):
		state.remove_meta(SEED_META)


## 该伤害实例是否具备闪避判定资格（不看概率，不掷骰）。
static func eligible(target, source) -> bool:
	if target == null or source == null:
		return false
	if str(source.side) == str(target.side):
		return false
	return KeywordRulesScript.dodge_chance(target) > 0


## 掷一次闪避：成功产公开事件并写 state，返回 true；不成功或不合格返回 false。
## source_kind ∈ {"attack", "counterattack", "thorns", "skill"}（缺省/未知回落 attack）。
static func roll(state, target, source, source_kind := SOURCE_ATTACK, injected = null) -> bool:
	if not eligible(target, source):
		return false
	var kind := str(source_kind) if SOURCE_KINDS.has(str(source_kind)) else SOURCE_ATTACK
	var chance := KeywordRulesScript.dodge_chance(target)
	var rng = rng_for(state, injected)
	if rng == null:
		return false
	if float(rng.randf()) * 100.0 >= float(chance):
		return false
	record_event(state, build_event(target, source, kind))
	return true


static func build_event(target, source, source_kind: String) -> Dictionary:
	return {
		"type": EVENT_TYPE,
		"unit_id": str(target.battle_unit_id),
		"source_id": str(source.battle_unit_id) if source != null else "",
		"source_kind": source_kind,
		"cell": Vector2i(target.pos),
	}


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
	if "dodge_events" in state:
		state.set("dodge_events", all)
	if "dodge_seq" in state:
		state.set("dodge_seq", all.size())
	state.set_meta(EVENTS_META, all)
	state.set_meta(SEQ_META, all.size())


## 读取入口：真实属性优先、meta 兜底。
static func recorded_events(state) -> Array:
	if state == null:
		return []
	var raw = null
	if "dodge_events" in state:
		raw = state.get("dodge_events")
		if raw is Array:
			return raw
	if state.has_meta(EVENTS_META):
		raw = state.get_meta(EVENTS_META)
	return raw if raw is Array else []


static func recorded_seq(state) -> int:
	if state == null:
		return 0
	if "dodge_seq" in state:
		return maxi(0, int(state.get("dodge_seq")))
	if state.has_meta(SEQ_META):
		return maxi(0, int(state.get_meta(SEQ_META)))
	return 0


## 清空（属性与 meta 同步 [] / 0）；开局 / 重赛调用。
static func clear_events(state) -> void:
	if state == null:
		return
	if "dodge_events" in state:
		state.set("dodge_events", [])
	if "dodge_seq" in state:
		state.set("dodge_seq", 0)
	state.set_meta(EVENTS_META, [])
	state.set_meta(SEQ_META, 0)
