extends RefCounted

## 快照应用叶子（format 32 · 小雪）：三组公开事件镜像、players[].confusion_turns 恢复、
## units[].limited_used 恢复。客机只做镜像回放，不本地掷骰 / 不预测 / 不回滚 / 不执行规则；
## 旧 format 31 缺字段 → 0 / [] 清残留；事件格公开 {col,row} → 内部 Vector2i（与房主状态同形）。

const XFORMAT := preload("res://core/net/match_snapshot_format_xiaoxue.gd")
const LimitedSkillRulesScript := preload("res://core/rules/limited_skill_rules.gd")


## 应用入口：apply.gd 在单位 / 保护罩恢复完成后调用。
static func apply(state, snapshot: Dictionary) -> void:
	if state == null:
		return
	apply_event_streams(state, snapshot)
	apply_confusion_turns(state, snapshot)
	apply_unit_limited_used(state, snapshot)


## 三组公开事件镜像（缺失字段 → seq 0 / 空事件，覆盖即清残留）。
static func apply_event_streams(state, snapshot: Dictionary) -> void:
	var misdirect_raw = snapshot.get("misdirect_events", [])
	XFORMAT.set_misdirect_events(
		state,
		maxi(0, int(snapshot.get("misdirect_seq", 0))),
		convert_events(misdirect_raw if typeof(misdirect_raw) == TYPE_ARRAY else [], "misdirect")
	)
	var confusion_raw = snapshot.get("confusion_events", [])
	XFORMAT.set_confusion_events(
		state,
		maxi(0, int(snapshot.get("confusion_seq", 0))),
		convert_events(confusion_raw if typeof(confusion_raw) == TYPE_ARRAY else [], "confusion")
	)
	var dodge_raw = snapshot.get("dodge_events", [])
	XFORMAT.set_dodge_events(
		state,
		maxi(0, int(snapshot.get("dodge_seq", 0))),
		convert_events(dodge_raw if typeof(dodge_raw) == TYPE_ARRAY else [], "dodge")
	)


## 公开事件白名单转回内部形态（格 {col,row} → Vector2i）；未知类型 / 非法条目跳过。
static func convert_events(events: Array, kind: String) -> Array:
	var out: Array = []
	for raw in events:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = raw
		var event_type := str(info.get("type", ""))
		if kind == "misdirect":
			if event_type != XFORMAT.MISDIRECT_EVENT_TYPE:
				continue
			var event: Dictionary = {"type": event_type}
			for field in XFORMAT.MISDIRECT_STRING_FIELDS:
				if field != "type":
					event[field] = str(info.get(field, ""))
			for field in XFORMAT.MISDIRECT_NUMERIC_FIELDS:
				event[field] = int(info.get(field, 0))
			for field in XFORMAT.MISDIRECT_BOOL_FIELDS:
				event[field] = bool(info.get(field, false))
			for field in XFORMAT.MISDIRECT_CELL_FIELDS:
				event[field] = XFORMAT.cell_to_vec(info.get(field, null))
			out.append(event)
		elif kind == "confusion":
			var converted := _convert_confusion(info, event_type)
			if not converted.is_empty():
				out.append(converted)
		elif kind == "dodge":
			if event_type != XFORMAT.DODGE_EVENT_TYPE:
				continue
			out.append({
				"type": event_type,
				"unit_id": str(info.get("unit_id", "")),
				"source_id": str(info.get("source_id", "")),
				"source_kind": str(info.get("source_kind", "")),
				"cell": XFORMAT.cell_to_vec(info.get("cell", null)),
			})
	return out


static func _convert_confusion(info: Dictionary, event_type: String) -> Dictionary:
	if event_type == XFORMAT.CONFUSION_EVENT_CAST:
		return {
			"type": event_type,
			"caster_id": str(info.get("caster_id", "")),
			"caster_side": str(info.get("caster_side", "")),
			"target_side": str(info.get("target_side", "")),
			"cell": XFORMAT.cell_to_vec(info.get("cell", null)),
			"remaining_turns": int(info.get("remaining_turns", 0)),
		}
	if event_type == XFORMAT.CONFUSION_EVENT_REDIRECT:
		return {
			"type": event_type,
			"actor_id": str(info.get("actor_id", "")),
			"actor_side": str(info.get("actor_side", "")),
			"action": str(info.get("action", "")),
			"ability_id": str(info.get("ability_id", "")),
			"chosen_target_id": str(info.get("chosen_target_id", "")),
			"chosen_cell": XFORMAT.cell_to_vec(info.get("chosen_cell", null)),
			"actual_target_id": str(info.get("actual_target_id", "")),
			"actual_cell": XFORMAT.cell_to_vec(info.get("actual_cell", null)),
		}
	if event_type == XFORMAT.CONFUSION_EVENT_EXPIRED:
		return {
			"type": event_type,
			"target_side": str(info.get("target_side", "")),
			"owner_side": str(info.get("owner_side", "")),
			"reason": str(info.get("reason", "")),
		}
	return {}


## players[side].confusion_turns → 清两英雄旧 target_confusion，再按值挂回（owner = 对方侧）。
## 缺字段（旧 31）按 0 处理：两英雄旧效果一并清理。
static func apply_confusion_turns(state, snapshot: Dictionary) -> void:
	for side in ["player", "enemy"]:
		_clear_confusion(state, side)
	var players = snapshot.get("players", {})
	if typeof(players) != TYPE_DICTIONARY:
		return
	for side in ["player", "enemy"]:
		var raw_info = (players as Dictionary).get(side, {})
		if typeof(raw_info) != TYPE_DICTIONARY:
			continue
		var turns := clampi(
			int((raw_info as Dictionary).get("confusion_turns", 0)),
			0,
			XFORMAT.CONFUSION_TURNS_MAX
		)
		if turns <= 0:
			continue
		var hero = state.get_hero(side)
		if hero == null:
			continue
		var other := "enemy" if side == "player" else "player"
		var caster = state.get_hero(other)
		hero.add_timed_effect(XFORMAT.CONFUSION_EFFECT_KIND, other, turns, {
			"caster_id": str(caster.battle_unit_id) if caster != null else "",
			"caster_side": other,
			"chance": XFORMAT.CONFUSION_DEFAULT_CHANCE,
			"ability_id": "",
		})


static func _clear_confusion(state, side: String) -> void:
	var hero = state.get_hero(side)
	if hero == null or not hero.has_method("remove_timed_effects"):
		return
	hero.remove_timed_effects(XFORMAT.CONFUSION_EFFECT_KIND)


## units[].limited_used 恢复：先清所有镜像单位旧值，再按快照写回（缺省清空；客机不执行规则）。
static func apply_unit_limited_used(state, snapshot: Dictionary) -> void:
	for unit in state.get_units():
		if unit != null:
			LimitedSkillRulesScript.set_used(unit, [])
	var units = snapshot.get("units", [])
	if typeof(units) != TYPE_ARRAY:
		return
	for raw in units:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = raw
		var unit = state.find_unit(str(info.get("id", "")))
		if unit == null:
			continue
		LimitedSkillRulesScript.set_used(unit, info.get("limited_used", []))


## bench[] 恢复用：limited_used 规范化为纯字符串数组（供 set_bench_piece 尾参）。
static func limited_used_public(raw) -> Array:
	var out: Array = []
	if not (raw is Array):
		return out
	for item in raw:
		var ability_id := str(item)
		if ability_id == "" or ability_id.length() > XFORMAT.LIMITED_USED_ID_MAX_LEN:
			continue
		if out.has(ability_id):
			continue
		out.append(ability_id)
		if out.size() >= XFORMAT.LIMITED_USED_MAX:
			break
	return out
