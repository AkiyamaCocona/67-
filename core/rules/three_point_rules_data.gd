class_name ThreePointRulesData
extends RefCounted

## 哲宇·炎之男三分球规则的纯数据 / 常量叶子（decisions/0055 §2）：
## 不执行玩法判定、不碰场景树 / 随机 / 文件 IO；由 ThreePointRules 与校验层复用。

const TRIGGER_BASIC_ATTACK := "on_basic_attack"
const EFFECT_SHOT := "three_point_shot"
const EFFECT_CHASE := "three_point_chase"
const EFFECT_NEXT_SHOT_BUFF := "next_shot_buff"
const EFFECT_STRIKE := "three_point_strike"
const EFFECT_FREEZE_ON_KILL := "freeze_on_kill"
const CONDITION_HERO_BEHIND := "own_hero_hp_lt_enemy_hero_hp"

## 独立随机流：由 shop_pool_seed 派生、房主权威；客机不本地掷骰。
const SEED_SALT := 0x54505052  # "TPTR"
const RNG_META := "three_point_rng"
const SEED_META := "three_point_seed"

## 顶层公开全量累积事件（供 format 37 捕获；seq == events.size()）。
const EVENT_TYPE_CAST := "three_point_cast"
const EVENT_TYPE_SHOT := "three_point_shot"
const EVENTS_META := "three_point_events"
const SEQ_META := "three_point_seq"
const EVENTS_MAX := 4096
const EVENT_FIELDS := [
	"type", "caster_id", "target_id", "cell", "target_cell",
	"hit", "chance", "roll", "multiplier", "buffed", "chase",
	"damage", "hp_lost", "target_hp", "dodged", "immune", "frozen_turns",
]


static func effects_of(ability: Dictionary) -> Array:
	var raw = ability.get("effects", [])
	return raw if typeof(raw) == TYPE_ARRAY else []


static func find_effect(ability: Dictionary, effect_type: String) -> Dictionary:
	for raw in effects_of(ability):
		if typeof(raw) == TYPE_DICTIONARY \
			and str((raw as Dictionary).get("type", "")) == effect_type:
			return raw as Dictionary
	return {}


static func matching_passive_effect(unit, abilities: Dictionary, effect_type: String) -> Dictionary:
	if unit == null or abilities.is_empty():
		return {}
	var ids = unit.abilities
	if typeof(ids) != TYPE_ARRAY and typeof(ids) != TYPE_PACKED_STRING_ARRAY:
		return {}
	for raw_id in ids:
		var ability = abilities.get(str(raw_id), null)
		if typeof(ability) != TYPE_DICTIONARY:
			continue
		var ability_dict: Dictionary = ability
		if str(ability_dict.get("type", "")) != "passive":
			continue
		var trigger := str(ability_dict.get("trigger", ""))
		if trigger != "" and trigger != TRIGGER_BASIC_ATTACK:
			continue
		var found := find_effect(ability_dict, effect_type)
		if not found.is_empty():
			return found
	return {}


static func cell_dict(unit) -> Dictionary:
	if unit == null:
		return {"col": -1, "row": -1}
	var cell: Vector2i = unit.pos
	return {"col": int(cell.x), "row": int(cell.y)}


## 构造统一形状的公开事件（17 字段；cast 与 shot 共用同一形状便于校验）。
static func build_event(
	event_type: String, caster_id: String, target_id: String,
	caster, target, hit: bool, chance: float, roll: float, multiplier: float,
	buffed: bool, chase: bool, damage: int, hp_lost: int,
	target_hp: int, dodged: bool, immune: bool, frozen_turns: int
) -> Dictionary:
	return {
		"type": event_type,
		"caster_id": caster_id,
		"target_id": target_id,
		"cell": cell_dict(caster),
		"target_cell": cell_dict(target),
		"hit": bool(hit),
		"chance": clampf(chance, 0.0, 100.0),
		"roll": clampf(roll, 0.0, 100.0),
		"multiplier": maxf(0.0, multiplier),
		"buffed": bool(buffed),
		"chase": bool(chase),
		"damage": maxi(0, int(damage)),
		"hp_lost": maxi(0, int(hp_lost)),
		"target_hp": maxi(0, int(target_hp)),
		"dodged": bool(dodged),
		"immune": bool(immune),
		"frozen_turns": maxi(0, int(frozen_turns)),
	}
