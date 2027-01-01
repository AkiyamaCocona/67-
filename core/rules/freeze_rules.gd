class_name FreezeRules
extends RefCounted

## 通用「冻结」控制状态（Q13 B 全面修订，2026-12-31，decisions/0055 §6）：
## - 冻结 = 什么都不能动；英雄与普通棋子同一套，一律禁移动 / 普攻 / 耗行动技能 /
##   免费技能（action_cost:"none"）/ 英雄技能 / 三头六臂额度动作；自动消耗本回合行动。
## - 默认 remaining_turns=1（拥有者相对完整回合）；哲宇 3★ 自冻显式 remaining_turns=2。
## - 与 DurationRules 的区别：冻结在「拥有者自己的回合结束」-1（owner_side == ending_side），
##   2 → 1 覆盖对手整个回合，下个自己回合结束 1 → 0；不走 DurationRules 的对手回合倒计。
## - 只锁棋子行动，不锁商店 / 部署 / 备战席 / 三合落点 / 宝箱；与召唤失调 / 定身术 /
##   画地为牢护罩并存互不顶替；被冻结仍可被攻击选中、不免伤；七十二变按当前形态判定。
## - 定身术（immobilize）保留独立状态、连续限制与 format 22 字段，不合并。
## - 公开事件全量累积 state.freeze_events / freeze_seq（seq == events.size()，上限 4096）。
## 纯逻辑：不碰场景树、输入、网络、文件 IO。

const ActionRulesScript := preload("res://core/rules/action_rules.gd")

const EFFECT_KIND := "freeze"
const DEFAULT_TURNS := 1
const MAX_TURNS := 12
const ALL_BLOCKED_ACTIONS: Array = ActionRulesScript.FREEZE_BLOCKED_ACTIONS
const EVENTS_MAX := 4096
const EVENTS_META := "freeze_events"
const SEQ_META := "freeze_seq"
const EVENT_APPLIED := "freeze_applied"
const EVENT_EXPIRED := "freeze_expired"
const EVENT_CLEARED := "freeze_cleared"
const EVENT_FIELDS := [
	"type", "caster_id", "unit_id", "side", "owner_side",
	"reason", "remaining_turns", "cell", "effect_id",
]


## 单位当前形态是否处于冻结（七十二变按当前形态判定）。
static func is_frozen(unit) -> bool:
	return ActionRulesScript.is_frozen(unit)


## 冻结剩余回合数（供快照 units[].frozen_turns 公开，无冻结返回 0）。
static func frozen_turns(unit) -> int:
	if not is_frozen(unit):
		return 0
	var effect: Dictionary = unit.get_timed_effect(EFFECT_KIND)
	return maxi(0, int(effect.get("remaining_turns", 0)))


static func freeze_effect(unit) -> Dictionary:
	if not is_frozen(unit):
		return {}
	return unit.get_timed_effect(EFFECT_KIND)


## 是否被冻结封锁某一行动类别；冻结全禁，故只要冻结即为 true。
static func blocks(unit, _category := "") -> bool:
	return is_frozen(unit)


## 施加 / 刷新冻结；默认 remaining_turns=1，owner_side = 单位所属方。
## 返回公开事件（或空字典，单位无效 / turns<=0）。
static func apply(
	state, unit, turns := DEFAULT_TURNS, reason := "", caster_id := ""
) -> Dictionary:
	if state == null or unit == null or not unit.is_alive():
		return {}
	var count := clampi(int(turns), 1, MAX_TURNS)
	var existing := freeze_effect(unit)
	if not existing.is_empty():
		# 刷新只取较大剩余回合，不叠加；与召唤失调 / 定身 / 护罩互不顶替。
		var current := maxi(0, int(existing.get("remaining_turns", 0)))
		if current >= count:
			return {}
		existing["remaining_turns"] = count
		existing["payload"] = _payload(reason, caster_id)
		var refreshed := build_event(EVENT_APPLIED, unit, existing, reason, caster_id)
		if not refreshed.is_empty():
			record_events(state, [refreshed])
		return refreshed
	var effect: Dictionary = unit.add_timed_effect(
		EFFECT_KIND, str(unit.side), count, _payload(reason, caster_id)
	)
	var event := build_event(EVENT_APPLIED, unit, effect, reason, caster_id)
	if not event.is_empty():
		record_events(state, [event])
	return event


static func _payload(reason: String, caster_id: String) -> Dictionary:
	return {"reason": reason, "caster_id": caster_id}


static func build_event(
	event_type: String, unit, effect: Dictionary, reason: String, caster_id: String
) -> Dictionary:
	if unit == null:
		return {}
	var source_id := caster_id
	if source_id == "" and typeof(effect.get("payload", {})) == TYPE_DICTIONARY:
		source_id = str(effect.get("payload", {}).get("caster_id", ""))
	var cell: Vector2i = unit.pos
	return {
		"type": event_type,
		"caster_id": source_id,
		"unit_id": str(unit.battle_unit_id),
		"side": str(unit.side),
		"owner_side": str(effect.get("owner_side", unit.side)),
		"reason": reason,
		"remaining_turns": maxi(0, int(effect.get("remaining_turns", 0))),
		"cell": {"col": int(cell.x), "row": int(cell.y)},
		"effect_id": int(effect.get("id", -1)),
	}


## 清除某单位上的冻结（三合 / 出售 / 死亡 / 救命毫毛救回）；返回公开事件列表。
static func clear_on_unit(state, unit, reason: String) -> Array:
	var events: Array = []
	if state == null or unit == null:
		return events
	for effect in unit.timed_effects:
		if str(effect.get("kind", "")) != EFFECT_KIND:
			continue
		events.append(build_event(EVENT_CLEARED, unit, effect, reason, ""))
		unit.remove_timed_effect_by_id(int(effect.get("id", -1)))
	if not events.is_empty():
		record_events(state, events)
	return events


## 拥有者自己的回合结束 -1；死亡 / 离场即时清理。
## 返回本步产生的公开事件（expired / cleared）。
static func tick_turn_end(state, ending_side: String) -> Array:
	var events: Array = []
	if state == null:
		return events
	for unit in state.units_by_entry():
		if unit == null:
			continue
		var expired: Array = []
		for effect in unit.timed_effects:
			if str(effect.get("kind", "")) != EFFECT_KIND:
				continue
			var invalid := _invalid_reason(state, unit)
			if invalid != "":
				expired.append({"effect": effect, "reason": invalid, "type": EVENT_CLEARED})
				continue
			if str(effect.get("owner_side", unit.side)) != ending_side:
				continue
			effect["remaining_turns"] = maxi(0, int(effect.get("remaining_turns", 0))) - 1
			if int(effect.get("remaining_turns", 0)) <= 0:
				expired.append({"effect": effect, "reason": "expired", "type": EVENT_EXPIRED})
		for item in expired:
			var effect: Dictionary = item["effect"]
			var reason := str(item.get("reason", "expired"))
			var event_type := str(item.get("type", EVENT_EXPIRED))
			unit.remove_timed_effect_by_id(int(effect.get("id", -1)))
			events.append(build_event(event_type, unit, effect, reason, ""))
	if not events.is_empty():
		record_events(state, events)
	return events


static func _invalid_reason(state, unit) -> String:
	if unit == null or not unit.is_alive():
		return "target_died"
	if state == null or state.board == null:
		return ""
	if state.board.unit_at(unit.pos) != str(unit.battle_unit_id):
		return "removed"
	return ""


## 公开事件全量累积（真实属性优先、meta 兜底；seq == events.size()，上限 EVENTS_MAX）。
static func record_events(state, events: Array) -> void:
	if state == null or events.is_empty():
		return
	var all := recorded_events(state).duplicate(true)
	for raw in events:
		if typeof(raw) == TYPE_DICTIONARY and not (raw as Dictionary).is_empty():
			all.append((raw as Dictionary).duplicate(true))
	while all.size() > EVENTS_MAX:
		all.pop_front()
	_write_events(state, all)


static func recorded_events(state) -> Array:
	if state == null:
		return []
	var raw = null
	if EVENTS_META in state:
		raw = state.get(EVENTS_META)
		if raw is Array:
			return raw
	if state.has_meta(EVENTS_META):
		raw = state.get_meta(EVENTS_META)
	return raw if raw is Array else []


static func recorded_seq(state) -> int:
	if state == null:
		return 0
	if SEQ_META in state:
		return maxi(0, int(state.get(SEQ_META)))
	if state.has_meta(SEQ_META):
		return maxi(0, int(state.get_meta(SEQ_META)))
	return 0


static func clear_events(state) -> void:
	if state == null:
		return
	_write_events(state, [])


static func _write_events(state, events: Array) -> void:
	if state == null:
		return
	var copy := events.duplicate(true)
	if EVENTS_META in state:
		state.set(EVENTS_META, copy)
	if SEQ_META in state:
		state.set(SEQ_META, copy.size())
	state.set_meta(EVENTS_META, copy)
	state.set_meta(SEQ_META, copy.size())
