class_name ProtectionShieldRulesData
extends RefCounted

## 通用保护罩数据读取叶子（2026-12-29 从 ProtectionShieldRules 等价抽取，控制核心文件行数）。
## 不 preload 其它规则，不碰场景树 / 输入 / 网络；公共 API 仍由 ProtectionShieldRules 转发。

const EFFECT_KIND := "protection_shield"
const ACTION_COST_ACTION := "action"
const TARGET_SELECTOR_FRIENDLY_BOARD_ANY := "friendly_board_any"
const DEFAULT_TURNS := 5
const DEFAULT_HERO_TURNS := 2
const DEFAULT_MAX_PER_SIDE := 1
const DEFAULT_CASTS_PER_TURN := 1
const MAX_TURNS := 12


## 数据里是否有 protection_shield 效果；带则返回效果字典，否则空。
static func shield_effect(ability: Dictionary) -> Dictionary:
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


static func is_shield_ability(ability: Dictionary) -> bool:
	return not shield_effect(ability).is_empty()


## 目标对应的护罩完整回合数：普通棋子 duration_turns（默认 5）；
## 英雄 hero_duration_turns（默认 2）。
static func turns_for(ability: Dictionary, target = null) -> int:
	var effect := shield_effect(ability)
	if effect.is_empty():
		return 0
	var is_hero := target != null and bool(target.is_hero)
	var turns := DEFAULT_HERO_TURNS if is_hero else DEFAULT_TURNS
	if is_hero:
		if effect.has("hero_duration_turns"):
			turns = int(effect.get("hero_duration_turns", DEFAULT_HERO_TURNS))
	else:
		if effect.has("duration_turns"):
			turns = int(effect.get("duration_turns", DEFAULT_TURNS))
	return clampi(turns, 1, MAX_TURNS)


## 每方同时最多护罩数（默认 1）。
static func max_per_side(ability: Dictionary) -> int:
	var effect := shield_effect(ability)
	if effect.is_empty():
		return 0
	return maxi(1, int(effect.get("max_per_side", DEFAULT_MAX_PER_SIDE)))


## 每方每回合最多施放次数（默认 1）。
static func casts_per_turn(ability: Dictionary) -> int:
	var effect := shield_effect(ability)
	if effect.is_empty():
		return 0
	return maxi(1, int(effect.get("casts_per_turn", DEFAULT_CASTS_PER_TURN)))


## 数据里的 action_cost（缺省按 "action" 兼容旧/最小数据）；仅支持 "action"。
static func action_cost_for(ability: Dictionary) -> String:
	var raw := str(ability.get("action_cost", ACTION_COST_ACTION))
	return ACTION_COST_ACTION if raw == "" else raw


static func is_supported_action_cost(ability: Dictionary) -> bool:
	return action_cost_for(ability) == ACTION_COST_ACTION


## 数据里的目标配置：selector / global / exclude_self。
static func _target_config(ability: Dictionary) -> Dictionary:
	var value = ability.get("target", {})
	return value if typeof(value) == TYPE_DICTIONARY else {}


## 目标选择器（缺省 "friendly_board_any" 兼容旧/最小数据）。
static func target_selector(ability: Dictionary) -> String:
	var selector := str(_target_config(ability).get("selector", ""))
	return TARGET_SELECTOR_FRIENDLY_BOARD_ANY if selector == "" else selector


## 是否全图（当前仅支持全图，无射程/视线；缺省 true）。
static func is_global_target(ability: Dictionary) -> bool:
	return bool(_target_config(ability).get("global", true))


## 是否排除施法者自己（缺省 true）。
static func excludes_self(ability: Dictionary) -> bool:
	return bool(_target_config(ability).get("exclude_self", true))


## 读取数据/效果/护罩 payload 中的布尔字段；缺省返回 default_value（旧数据/恢复默认 true）。
static func flag_value(data: Variant, key: String, default_value := true) -> bool:
	if typeof(data) != TYPE_DICTIONARY:
		return default_value
	var dict: Dictionary = data
	if not dict.has(key):
		return default_value
	var value = dict[key]
	if typeof(value) == TYPE_BOOL:
		return bool(value)
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		return int(value) != 0
	return default_value
