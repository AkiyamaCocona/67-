class_name MisTargetRulesData
extends RefCounted

## 被动「误打误撞」attack_misdirect 的数据读取 / 常量 / 事件构造叶子模块。
## 不 preload 其它规则，不碰场景树 / 输入 / 网络；公共 API 由 MisTargetRules 暴露。

const SEED_SALT := 0x4D495354
const RNG_META := "mis_target_rng"
const SEED_META := "mis_target_seed"
const EVENTS_META := "misdirect_events"
const SEQ_META := "misdirect_seq"
const EVENT_TYPE := "misdirect_attack"
const EFFECT_TYPE := "attack_misdirect"
const DEFAULT_CHANCE := 0.5
## 公开事件恰好 15 字段（顺序固定）。
const EVENT_FIELDS := [
	"type", "attacker_id", "chosen_target_id", "chosen_cell",
	"actual_target_id", "actual_cell", "damage", "hp_lost", "target_hp",
	"ranged", "true_damage", "huoyan_bonus", "attack_fx", "dodged", "immune",
]


## 攻击者 skills（abilities 定义表）中第一个 attack_misdirect 效果的概率；没有返回 0。
static func misdirect_chance(attacker, abilities: Dictionary) -> float:
	if attacker == null or abilities.is_empty():
		return 0.0
	var ability_ids = attacker.abilities
	if not (ability_ids is Array):
		return 0.0
	for raw_id in ability_ids:
		var raw = abilities.get(str(raw_id), {})
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var effects = (raw as Dictionary).get("effects", [])
		if not (effects is Array):
			continue
		for effect in effects:
			if typeof(effect) != TYPE_DICTIONARY:
				continue
			if str((effect as Dictionary).get("type", "")) != EFFECT_TYPE:
				continue
			var chance := float((effect as Dictionary).get("chance", DEFAULT_CHANCE))
			return clampf(chance, 0.0, 1.0)
	return 0.0


## 公开事件构造（恰好 15 字段；cell 为 Vector2i，快照 capture 转 {col,row}）。
static func build_event(
	attacker_id: String,
	chosen_target_id: String,
	chosen_cell: Vector2i,
	actual_target_id: String,
	actual_cell: Vector2i,
	damage: int,
	hp_lost: int,
	target_hp: int,
	ranged: bool,
	true_damage: bool,
	huoyan_bonus: int,
	attack_fx: String,
	dodged: bool,
	immune: bool
) -> Dictionary:
	return {
		"type": EVENT_TYPE,
		"attacker_id": attacker_id,
		"chosen_target_id": chosen_target_id,
		"chosen_cell": chosen_cell,
		"actual_target_id": actual_target_id,
		"actual_cell": actual_cell,
		"damage": maxi(0, int(damage)),
		"hp_lost": maxi(0, int(hp_lost)),
		"target_hp": maxi(0, int(target_hp)),
		"ranged": ranged,
		"true_damage": true_damage,
		"huoyan_bonus": maxi(0, int(huoyan_bonus)),
		"attack_fx": attack_fx,
		"dodged": dodged,
		"immune": immune,
	}
