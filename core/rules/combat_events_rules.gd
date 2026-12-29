class_name CombatEventsRules
extends RefCounted

## 战斗公开事件叶子模块（2026-12-29 从 CombatResolution 等价抽取，控制核心文件行数）：
## - 荆棘公开批次映射（thorns_triggered → 8 字段公开事件）；
## - 反击公开事件构造（恰好 12 字段）与全量累积读写（属性优先、meta 兜底）。
## 纯逻辑：不碰场景树、输入、网络、文件 IO。

const TreasureRulesScript := preload("res://core/rules/treasure_rules.gd")

const COUNTERATTACK_EVENTS_META := "counterattack_events"
const COUNTERATTACK_SEQ_META := "counterattack_seq"


## 反击公开事件：恰好 12 个字段（decisions/0045 §3.3），不加 ability_id / direction 等额外字段。
static func counterattack_event(
	victim, source, trigger: String, res: Dictionary, treasures: Dictionary
) -> Dictionary:
	var profile: Dictionary = TreasureRulesScript.effective_attack(victim, treasures)
	return {
		"type": "counterattack",
		"attacker_id": str(victim.battle_unit_id),
		"target_id": str(source.battle_unit_id),
		"trigger": trigger,
		"cell": Vector2i(victim.pos),
		"target_cell": Vector2i(source.pos),
		"damage": int(res.get("reported_damage", 0)),
		"hp_lost": int(res.get("damage", 0)),
		"blocked": bool(res.get("blocked", false)),
		"target_hp": maxi(0, int(source.hp)),
		"reflected": int(res.get("reflected", 0)),
		"ranged": int(profile.get("rng", victim.rng)) > 1,
	}


## 把一次 resolution 的 events 里的荆棘事件映射为公开 thorns 批次（cell 取自带的
## 荆棘承受者格；缺省回落 fallback 所在格）。公开事件仍为 8 字段、形状不变。
static func public_thorns_events(events: Array, fallback) -> Array:
	var batch: Array = []
	for raw in events:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var event: Dictionary = raw
		if str(event.get("type", "")) != "thorns_triggered":
			continue
		batch.append({
			"source_id": str(event.get("source_id", "")),
			"target_id": str(event.get("target_id", "")),
			"value": int(event.get("value", 0)),
			"damage": int(event.get("damage", 0)),
			"jingang_halved": bool(event.get("jingang_halved", false)),
			"blocked": bool(event.get("blocked", false)),
			"hp_lost": int(event.get("hp_lost", 0)),
			"cell": public_cell(event.get("cell", null), fallback),
		})
	return batch


static func public_cell(raw, fallback) -> Dictionary:
	if typeof(raw) == TYPE_VECTOR2I:
		var cell: Vector2i = raw
		return {"col": cell.x, "row": cell.y}
	if typeof(raw) == TYPE_DICTIONARY:
		var dict: Dictionary = raw
		return {"col": int(dict.get("col", 0)), "row": int(dict.get("row", 0))}
	if fallback != null:
		return {"col": int(fallback.pos.x), "row": int(fallback.pos.y)}
	return {"col": 0, "row": 0}


## 反击公开事件全量累积（属性优先、meta 兜底；seq == events.size()）。
static func record_counterattack_event(state, event: Dictionary) -> void:
	if state == null or event.is_empty():
		return
	var all := recorded_counterattack_events(state).duplicate(true)
	all.append(event.duplicate(true))
	if "counterattack_events" in state:
		state.set("counterattack_events", all)
	if "counterattack_seq" in state:
		state.set("counterattack_seq", all.size())
	state.set_meta(COUNTERATTACK_EVENTS_META, all)
	state.set_meta(COUNTERATTACK_SEQ_META, all.size())


static func recorded_counterattack_events(state) -> Array:
	if state == null:
		return []
	var raw = null
	if "counterattack_events" in state:
		raw = state.get("counterattack_events")
	elif state.has_meta(COUNTERATTACK_EVENTS_META):
		raw = state.get_meta(COUNTERATTACK_EVENTS_META)
	return raw if raw is Array else []


## 清空反击公开事件（属性与 meta 同步清成 [] / 0，两边一致；开局 / 重赛调用）。
static func clear_counterattack_events(state) -> void:
	if state == null:
		return
	if "counterattack_events" in state:
		state.set("counterattack_events", [])
	if "counterattack_seq" in state:
		state.set("counterattack_seq", 0)
	state.set_meta(COUNTERATTACK_EVENTS_META, [])
	state.set_meta(COUNTERATTACK_SEQ_META, 0)
