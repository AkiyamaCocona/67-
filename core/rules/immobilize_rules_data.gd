class_name ImmobilizeRulesData
extends RefCounted

## 定身术数据读取 / 事件构造叶子模块（2026-12-18 reviewer 拆分建议）。
##
## 纯静态工具：常量与字段语义的唯一来源，供 ImmobilizeRules 与 ConfigDB 复用。
## 不 preload 其它规则模块，不碰场景树 / 输入 / 网络 / 随机 / 文件 IO。
## 公共 API 仍由 ImmobilizeRules 暴露，本模块只做无副作用的读取与构造。

const EFFECT_KIND := "immobilize"
const PHASE_TURN_ACTIONS := "TURN_ACTIONS"
const ACTION_COST_ACTION := "action"
const TARGET_SELECTOR_ENEMY_BOARD_ANY := "enemy_board_any"
const DEFAULT_BLOCKS := ["move", "attack", "action_skill", "free_skill"]

const DEFAULT_TURNS := 1
const MAX_TURNS := 12

const ERR_NO_MATCH := "ERR_NO_MATCH"
const ERR_PHASE := "ERR_PHASE"
const ERR_NOT_YOUR_TURN := "ERR_NOT_YOUR_TURN"
const ERR_PENDING_MERGE := "ERR_PENDING_MERGE"
const ERR_PENDING_CHEST := "ERR_PENDING_CHEST"
const ERR_NO_CASTER := "ERR_NO_CASTER"
const ERR_NO_EFFECT := "ERR_NO_EFFECT"
const ERR_CANNOT_ACT := "ERR_CANNOT_ACT"
const ERR_NOT_ENOUGH_GOLD := "ERR_NOT_ENOUGH_GOLD"
const ERR_ALREADY_USED := "ERR_ALREADY_USED"
const ERR_CONSECUTIVE_TARGET := "ERR_CONSECUTIVE_TARGET"
const ERR_NO_TARGET := "ERR_NO_TARGET"
const ERR_INVALID_TARGET := "ERR_INVALID_TARGET"


## 数据里是否有 immobilize 效果；带则返回效果字典，否则空。
static func immobilize_effect(ability: Dictionary) -> Dictionary:
	if ability.is_empty() or typeof(ability) != TYPE_DICTIONARY:
		return {}
	var effects = ability.get("effects", [])
	if typeof(effects) != TYPE_ARRAY:
		return {}
	for effect in effects:
		if typeof(effect) == TYPE_DICTIONARY \
			and str((effect as Dictionary).get("type", "")) == EFFECT_KIND:
			return effect
	return {}


static func is_immobilize_ability(ability: Dictionary) -> bool:
	return not immobilize_effect(ability).is_empty()


## 完整回合数（数据 duration_turns，缺省 1，上限 MAX_TURNS）。
## 兼容旧 own_turns / enemy_turns：取较大者作为完整回合数。
static func turns_for(ability: Dictionary) -> int:
	var effect := immobilize_effect(ability)
	if effect.is_empty():
		return 0
	var turns := DEFAULT_TURNS
	if effect.has("duration_turns"):
		turns = int(effect.get("duration_turns", 0))
	else:
		var own := maxi(0, int(effect.get("own_turns", 0)))
		var enemy := maxi(0, int(effect.get("enemy_turns", 0)))
		turns = maxi(own, enemy)
	if turns <= 0:
		turns = DEFAULT_TURNS
	return clampi(turns, 1, MAX_TURNS)


## 数据里的 action_cost（缺省按 "action" 兼容最小数据）；仅支持 "action"。
static func action_cost_for(ability: Dictionary) -> String:
	var raw := str(ability.get("action_cost", ACTION_COST_ACTION))
	return ACTION_COST_ACTION if raw == "" else raw


static func is_supported_action_cost(ability: Dictionary) -> bool:
	return action_cost_for(ability) == ACTION_COST_ACTION


static func _target_config(ability: Dictionary) -> Dictionary:
	var value = ability.get("target", {})
	return value if typeof(value) == TYPE_DICTIONARY else {}


## 目标选择器（缺省 "enemy_board_any"）。
static func target_selector(ability: Dictionary) -> String:
	var selector := str(_target_config(ability).get("selector", ""))
	return TARGET_SELECTOR_ENEMY_BOARD_ANY if selector == "" else selector


## 是否全图（当前仅支持全图，无射程 / 视线；缺省 true）。
static func is_global_target(ability: Dictionary) -> bool:
	return bool(_target_config(ability).get("global", true))


## 目标是否含英雄（缺省 true）。
static func include_hero(ability: Dictionary) -> bool:
	return bool(_target_config(ability).get("include_hero", true))


## 数据声明的封锁类别（缺省全封锁；旧数据 / 恢复缺省兼容）。
static func blocks_for(data: Variant) -> Array:
	if typeof(data) != TYPE_DICTIONARY:
		return DEFAULT_BLOCKS.duplicate()
	var raw = (data as Dictionary).get("blocks", null)
	if typeof(raw) != TYPE_ARRAY:
		return DEFAULT_BLOCKS.duplicate()
	var result: Array = []
	for value in raw:
		var category := str(value)
		if category != "" and not result.has(category):
			result.append(category)
	return result


## 连续限制跨度（己方回合数，缺省 1，ConfigDB 已校验 1..MAX_TURNS）。
static func consecutive_turns_for(effect: Dictionary) -> int:
	if effect.is_empty():
		return 1
	return clampi(int(effect.get("consecutive_turns", 1)), 1, MAX_TURNS)


## 施放时写入目标 timed_effects 的 payload（全部字段由数据 / 当前状态派生）。
static func build_payload(
	caster, target, ability: Dictionary, turns: int
) -> Dictionary:
	var effect_data := immobilize_effect(ability)
	return {
		"caster_id": str(caster.battle_unit_id),
		"caster_side": str(caster.side),
		"enhancement_id": str(ability.get("id", "")),
		"target_id": str(target.battle_unit_id),
		"target_side": str(target.side),
		"is_hero": bool(target.is_hero),
		"max_turns": turns,
		"blocks": blocks_for(effect_data),
		"consecutive_turns": consecutive_turns_for(effect_data),
	}


## 公开施放事件；enhancement_id / is_hero 从刚写入的 payload 读取，避免二次传参。
static func build_cast_event(caster, target, effect_id: int, turns: int) -> Dictionary:
	var side := str(caster.side)
	var effect = target.get_timed_effect(EFFECT_KIND) if target.has_method("get_timed_effect") else {}
	var payload: Dictionary = effect.get("payload", {}) \
		if typeof(effect) == TYPE_DICTIONARY else {}
	return {
		"type": "immobilize_cast",
		"caster_id": str(caster.battle_unit_id),
		"caster_side": side,
		"enhancement_id": str(payload.get("enhancement_id", "")),
		"target_id": str(target.battle_unit_id),
		"target_side": str(target.side),
		"target_cell": target.pos,
		"owner_side": side,
		"remaining_turns": turns,
		"max_turns": turns,
		"effect_id": effect_id,
		"is_hero": bool(payload.get("is_hero", target.is_hero)),
	}


## 定身结束事件（DurationRules 到期 / 各清理入口共用）。
static func end_event(unit, effect: Dictionary, reason: String) -> Dictionary:
	var payload_raw = effect.get("payload", {})
	var payload: Dictionary = payload_raw if typeof(payload_raw) == TYPE_DICTIONARY else {}
	var owner_side := str(effect.get("owner_side", payload.get("caster_side", "")))
	return {
		"type": "immobilize_cleared",
		"unit_id": str(unit.battle_unit_id) if unit != null else "",
		"side": str(unit.side) if unit != null else "",
		"owner_side": owner_side,
		"reason": reason,
		"effect_id": int(effect.get("id", -1)),
	}


## 快照恢复 payload：公开字段驱动，缺省回退与施放一致（全封锁 / 跨度 1）。
static func restore_payload(info: Dictionary, target) -> Dictionary:
	var owner_side := str(info.get("owner_side", info.get("caster_side", "")))
	var target_id := str(info.get("target_id", info.get("unit_id", target.battle_unit_id)))
	var remaining := clampi(int(info.get("remaining_turns", DEFAULT_TURNS)), 1, MAX_TURNS)
	return {
		"caster_id": str(info.get("caster_id", "")),
		"caster_side": owner_side,
		"enhancement_id": str(info.get("enhancement_id", "")),
		"target_id": target_id,
		"target_side": str(info.get("target_side", target.side)),
		"is_hero": bool(info.get("is_hero", target.is_hero)),
		"max_turns": maxi(remaining, int(info.get("max_turns", remaining))),
		"blocks": blocks_for(info),
		"consecutive_turns": maxi(1, int(info.get("consecutive_turns", 1))),
	}
