class_name DivineShieldEchoRules
extends RefCounted

## 峰哥 `feng_ge` 被动「援盾」`feng_ge_yundun` 的通用规则叶子（2026-12-31 用户确认 F1–F20）。
##
## 严格由数据驱动：任意单位只要当前形态的 abilities 含声明了
## `gain_keyword_on_ally_keyword_lost` + `on_ally_divine_shield_lost` 的被动即触发；
## 不按棋子 / 技能 id 分支、无随机、不耗行动 / 额度、不置 acted / moved / attacks_made。
##
## 触发点：UnitDamage.apply(target, amount, state, abilities) 内
## KeywordRules.break_divine_shield(target) 实际成功后立即调用 resolve_after_break。
## 护罩免疫 / 闪避成功 / 非伤害自伤 / 三合 / 出售 / 死亡 / 毫毛救回 / 已有盾再被加
## 都不经过 break_divine_shield，故不触发。
## 本钩子不写 attack_events、不触发荆棘 / 反击 / 死亡检查，也不构成新的失盾。
##
## 公开事件 `divine_shield_echo` 恰好 8 字段，全量累积到 state.divine_shield_events，
## state.divine_shield_seq == events.size()，上限 4096；无新隐藏信息。

const KeywordRulesScript := preload("res://core/rules/keyword_rules.gd")

const EFFECT_TYPE := "gain_keyword_on_ally_keyword_lost"
const TRIGGER := "on_ally_divine_shield_lost"
const EVENT_TYPE := "divine_shield_echo"
const KEYWORD := "divine_shield"
const EVENT_FIELDS := [
	"type", "caster_id", "caster_side", "broken_unit_id", "broken_side",
	"broken_cell", "caster_cell", "ability_id",
]
const EVENTS_MAX := 4096
const EVENTS_META := "divine_shield_events"
const SEQ_META := "divine_shield_seq"


## 取该技能声明的援盾效果；没有返回空字典。
static func effect_for(ability: Dictionary) -> Dictionary:
	var raw = ability.get("effects", [])
	if typeof(raw) != TYPE_ARRAY:
		return {}
	for item in raw:
		if typeof(item) == TYPE_DICTIONARY \
			and str((item as Dictionary).get("type", "")) == EFFECT_TYPE:
			return item as Dictionary
	return {}


## 是否为援盾被动（类型 + 触发器 + 效果类型三者齐全）。
static func is_echo_passive(ability: Dictionary) -> bool:
	return str(ability.get("type", "")) == "passive" \
		and str(ability.get("trigger", "")) == TRIGGER \
		and not effect_for(ability).is_empty()


## 构造公开事件（核心内部 cell 用 {col,row}，net capture 层归一）。
static func build_event(caster, broken_unit, ability_id: String) -> Dictionary:
	return {
		"type": EVENT_TYPE,
		"caster_id": str(caster.battle_unit_id),
		"caster_side": str(caster.side),
		"broken_unit_id": str(broken_unit.battle_unit_id),
		"broken_side": str(broken_unit.side),
		"broken_cell": _cell_dict(broken_unit),
		"caster_cell": _cell_dict(caster),
		"ability_id": ability_id,
	}


static func _cell_dict(unit) -> Dictionary:
	if unit == null:
		return {"col": -1, "row": -1}
	var cell: Vector2i = unit.pos
	return {"col": int(cell.x), "row": int(cell.y)}


## 破盾后按 state.units_by_entry(side) 的 entry_seq 顺序逐个判定援盾单位；
## 每次独立调 add_keyword（已有盾则无变化、不写事件），返回本次新增的公开事件。
## abilities 缺省时尝试从 state.abilities 读取（与 FatianRulesData.abilities_of 同口径）。
static func resolve_after_break(state, broken_unit, abilities: Dictionary = {}) -> Array:
	var events: Array = []
	if state == null or broken_unit == null:
		return events
	var catalog := abilities
	if catalog.is_empty():
		catalog = _abilities_of(state)
	if catalog.is_empty():
		return events
	var broken_side := str(broken_unit.side)
	for raw in state.units_by_entry(broken_side):
		var caster = raw
		if caster == null or caster == broken_unit or not caster.is_alive():
			continue
		var matched := _matching_effect(caster, catalog, broken_side, broken_unit)
		if matched.is_empty():
			continue
		var keyword_id := str(matched.get("keyword", KEYWORD))
		var amount := maxi(1, int(matched.get("amount", 1)))
		var result: Dictionary = KeywordRulesScript.add_keyword(caster, keyword_id, amount)
		if not bool(result.get("added", false)):
			continue
		events.append(
			build_event(caster, broken_unit, str(matched.get("ability_id", "")))
		)
	if not events.is_empty():
		record_events(state, events)
	return events


## 单位当前形态是否拥有生效的援盾效果，且效果字段允许本次触发。
static func _matching_effect(
	caster, catalog: Dictionary, broken_side: String, broken_unit
) -> Dictionary:
	var ability_ids = _prop(caster, "abilities", [])
	if typeof(ability_ids) != TYPE_ARRAY \
		and typeof(ability_ids) != TYPE_PACKED_STRING_ARRAY:
		return {}
	for raw_id in ability_ids:
		var ability_id := str(raw_id)
		var ability = catalog.get(ability_id, null)
		if typeof(ability) != TYPE_DICTIONARY:
			continue
		var ability_dict: Dictionary = ability
		if not is_echo_passive(ability_dict):
			continue
		var effect := effect_for(ability_dict)
		if bool(effect.get("exclude_self", true)) and caster == broken_unit:
			continue
		if str(effect.get("side", "ally")) != "ally" or str(caster.side) != broken_side:
			continue
		if str(effect.get("location", "board")) != "board":
			continue
		if not bool(effect.get("include_hero", true)) \
			and bool(_prop(caster, "is_hero", false)):
			continue
		if str(effect.get("keyword", "")) != KEYWORD:
			continue
		if int(effect.get("amount", 0)) <= 0:
			continue
		var matched := effect.duplicate(true)
		matched["ability_id"] = ability_id
		return matched
	return {}


## 安全读属性：BattleUnit 自带 get(key)，不能用 Object.get(key, default) 双参形式。
static func _prop(target, key: String, fallback = null):
	if target == null:
		return fallback
	if typeof(target) == TYPE_DICTIONARY:
		return (target as Dictionary).get(key, fallback)
	if key in target:
		return target.get(key)
	return fallback


static func _abilities_of(state) -> Dictionary:
	if state == null:
		return {}
	var value = null
	if typeof(state) == TYPE_DICTIONARY:
		value = (state as Dictionary).get("abilities", {})
	elif "abilities" in state:
		value = state.get("abilities")
	return value if typeof(value) == TYPE_DICTIONARY else {}


## 公开事件全量累积（属性优先、meta 兜底；seq == events.size()，上限 EVENTS_MAX）。
static func record_events(state, events: Array) -> void:
	if state == null or events.is_empty():
		return
	var all := recorded_events(state).duplicate(true)
	for raw in events:
		if typeof(raw) == TYPE_DICTIONARY:
			all.append((raw as Dictionary).duplicate(true))
	while all.size() > EVENTS_MAX:
		all.pop_front()
	_write_events(state, all)


static func recorded_events(state) -> Array:
	if state == null:
		return []
	var raw = null
	if typeof(state) == TYPE_DICTIONARY:
		raw = (state as Dictionary).get(EVENTS_META, [])
	elif EVENTS_META in state:
		raw = state.get(EVENTS_META)
	elif state.has_meta(EVENTS_META):
		raw = state.get_meta(EVENTS_META)
	return raw if raw is Array else []


static func recorded_seq(state) -> int:
	if state == null:
		return 0
	var raw = null
	if typeof(state) == TYPE_DICTIONARY:
		raw = (state as Dictionary).get(SEQ_META, 0)
	elif SEQ_META in state:
		raw = state.get(SEQ_META)
	elif state.has_meta(SEQ_META):
		raw = state.get_meta(SEQ_META)
	return maxi(0, int(raw)) if raw != null else 0


static func clear_events(state) -> void:
	if state == null:
		return
	_write_events(state, [])


static func _write_events(state, events: Array) -> void:
	if state == null:
		return
	var copy := events.duplicate(true)
	if typeof(state) == TYPE_DICTIONARY:
		(state as Dictionary)[EVENTS_META] = copy
		(state as Dictionary)[SEQ_META] = copy.size()
		return
	if EVENTS_META in state:
		state.set(EVENTS_META, copy)
	if SEQ_META in state:
		state.set(SEQ_META, copy.size())
	state.set_meta(EVENTS_META, copy)
	state.set_meta(SEQ_META, copy.size())
