class_name TargetConfusionRulesData
extends RefCounted

## 3★ 限定技能「雪中迷途」target_confusion 的数据读取 / 常量 / 事件构造叶子模块。
## 不 preload 其它规则，不碰场景树 / 输入 / 网络；公共 API 由 TargetConfusionRules 暴露。

const EFFECT_KIND := "target_confusion"
const EVENT_CAST := "confusion_cast"
const EVENT_REDIRECT := "confusion_redirect"
const EVENT_EXPIRED := "confusion_expired"
const ACTION_ATTACK := "attack"
const ACTION_ABILITY := "ability"
const ACTION_ENHANCEMENT := "enhancement"
const ACTIONS := [ACTION_ATTACK, ACTION_ABILITY, ACTION_ENHANCEMENT]
const PHASE_TURN_ACTIONS := "TURN_ACTIONS"
const ACTION_COST_ACTION := "action"
const EVENTS_META := "confusion_events"
const SEQ_META := "confusion_seq"
const DEFAULT_CHANCE := 0.5
const DEFAULT_TURNS := 1
const MAX_TURNS := 12

const ERR_NO_MATCH := "ERR_NO_MATCH"
const ERR_PHASE := "ERR_PHASE"
const ERR_NOT_YOUR_TURN := "ERR_NOT_YOUR_TURN"
const ERR_NO_CASTER := "ERR_NO_CASTER"
const ERR_NO_EFFECT := "ERR_NO_EFFECT"
const ERR_CANNOT_ACT := "ERR_CANNOT_ACT"
const ERR_NOT_ENOUGH_GOLD := "ERR_NOT_ENOUGH_GOLD"
const ERR_LIMITED_USED := "ERR_LIMITED_USED"
const ERR_PENDING_MERGE := "ERR_PENDING_MERGE"
const ERR_PENDING_CHEST := "ERR_PENDING_CHEST"
const ERR_NO_TARGET := "ERR_NO_TARGET"

## 事件字段（恰好）：cast 6 / redirect 9 / expired 4。
const CAST_EVENT_FIELDS := [
	"type", "caster_id", "caster_side", "target_side", "cell", "remaining_turns",
]
const REDIRECT_EVENT_FIELDS := [
	"type", "actor_id", "actor_side", "action", "ability_id",
	"chosen_target_id", "chosen_cell", "actual_target_id", "actual_cell",
]
const EXPIRED_EVENT_FIELDS := ["type", "target_side", "owner_side", "reason"]


## 数据里是否有 target_confusion 效果；带则返回效果字典，否则空。
static func confusion_effect(ability: Dictionary) -> Dictionary:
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


static func is_target_confusion_ability(ability: Dictionary) -> bool:
	return not confusion_effect(ability).is_empty()


static func chance_of(ability: Dictionary) -> float:
	var effect := confusion_effect(ability)
	if effect.is_empty():
		return 0.0
	return clampf(float(effect.get("chance", DEFAULT_CHANCE)), 0.0, 1.0)


static func turns_for(ability: Dictionary) -> int:
	var effect := confusion_effect(ability)
	if effect.is_empty():
		return 0
	return clampi(int(effect.get("duration_turns", DEFAULT_TURNS)), 1, MAX_TURNS)


static func once_per_game(ability: Dictionary) -> bool:
	var effect := confusion_effect(ability)
	if effect.is_empty():
		return false
	return bool(effect.get("once_per_game", false))


static func build_cast_event(
	caster_id: String, caster_side: String, target_side: String,
	cell: Vector2i, remaining_turns: int
) -> Dictionary:
	return {
		"type": EVENT_CAST,
		"caster_id": caster_id,
		"caster_side": caster_side,
		"target_side": target_side,
		"cell": cell,
		"remaining_turns": maxi(0, int(remaining_turns)),
	}


static func build_redirect_event(
	actor_id: String, actor_side: String, action: String, ability_id: String,
	chosen_target_id: String, chosen_cell: Vector2i,
	actual_target_id: String, actual_cell: Vector2i
) -> Dictionary:
	return {
		"type": EVENT_REDIRECT,
		"actor_id": actor_id,
		"actor_side": actor_side,
		"action": action,
		"ability_id": ability_id,
		"chosen_target_id": chosen_target_id,
		"chosen_cell": chosen_cell,
		"actual_target_id": actual_target_id,
		"actual_cell": actual_cell,
	}
