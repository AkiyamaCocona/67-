extends RefCounted

## 快照捕获叶子（format 32 · 小雪）：误打误撞 / 雪中迷途 / 闪避公开事件、
## players[].confusion_turns、units / bench / pending_merge 的 limited_used。
## 全部是公开信息（棋盘坐标 / 单位 id / 结算数值 / 限定技已用），无隐藏信息；
## 捕获只读权威状态，不执行规则、不掷骰。

const XFORMAT := preload("res://core/net/match_snapshot_format_xiaoxue.gd")
const TargetConfusionRulesScript := preload("res://core/rules/target_confusion_rules.gd")

## 公开事件 block（顶层 6 个字段；seq 按捕获后数组长度写，契约 seq == events.size()）。
static func capture_event_block(state) -> Dictionary:
	var misdirect_events := capture_misdirect_events(state)
	var confusion_events := capture_confusion_events(state)
	var dodge_events := capture_dodge_events(state)
	return {
		"misdirect_seq": misdirect_events.size(),
		"misdirect_events": misdirect_events,
		"confusion_seq": confusion_events.size(),
		"confusion_events": confusion_events,
		"dodge_seq": dodge_events.size(),
		"dodge_events": dodge_events,
	}


## 误打误撞公开事件（format 32）：白名单恰好 15 字段；两个格 Vector2i → 公开 {col,row}。
static func capture_misdirect_events(state) -> Array:
	var out: Array = []
	for raw in XFORMAT.misdirect_events_of(state):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = raw
		var event_type := str(info.get("type", ""))
		if not XFORMAT.MISDIRECT_EVENT_TYPES.has(event_type):
			continue
		var captured: Dictionary = {"type": event_type}
		for field in XFORMAT.MISDIRECT_STRING_FIELDS:
			if field != "type":
				captured[field] = str(info.get(field, ""))
		for field in XFORMAT.MISDIRECT_NUMERIC_FIELDS:
			captured[field] = int(info.get(field, 0))
		for field in XFORMAT.MISDIRECT_BOOL_FIELDS:
			captured[field] = bool(info.get(field, false))
		for field in XFORMAT.MISDIRECT_CELL_FIELDS:
			captured[field] = XFORMAT.cell_to_public(info.get(field, null))
		out.append(captured)
	return out


## 雪中迷途公开事件（format 32）：cast 6 / redirect 9 / expired 4 字段按 type 白名单。
static func capture_confusion_events(state) -> Array:
	var out: Array = []
	for raw in XFORMAT.confusion_events_of(state):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = raw
		var event_type := str(info.get("type", ""))
		if not XFORMAT.CONFUSION_EVENT_TYPES.has(event_type):
			continue
		var captured: Dictionary = {"type": event_type}
		if event_type == XFORMAT.CONFUSION_EVENT_CAST:
			captured["caster_id"] = str(info.get("caster_id", ""))
			captured["caster_side"] = str(info.get("caster_side", ""))
			captured["target_side"] = str(info.get("target_side", ""))
			captured["cell"] = XFORMAT.cell_to_public(info.get("cell", null))
			captured["remaining_turns"] = int(info.get("remaining_turns", 0))
		elif event_type == XFORMAT.CONFUSION_EVENT_REDIRECT:
			captured["actor_id"] = str(info.get("actor_id", ""))
			captured["actor_side"] = str(info.get("actor_side", ""))
			captured["action"] = str(info.get("action", ""))
			captured["ability_id"] = str(info.get("ability_id", ""))
			captured["chosen_target_id"] = str(info.get("chosen_target_id", ""))
			captured["chosen_cell"] = XFORMAT.cell_to_public(info.get("chosen_cell", null))
			captured["actual_target_id"] = str(info.get("actual_target_id", ""))
			captured["actual_cell"] = XFORMAT.cell_to_public(info.get("actual_cell", null))
		else:
			captured["target_side"] = str(info.get("target_side", ""))
			captured["owner_side"] = str(info.get("owner_side", ""))
			captured["reason"] = str(info.get("reason", ""))
		out.append(captured)
	return out


## 闪避公开事件（format 32）：恰好 5 字段；cell Vector2i → 公开 {col,row}。
static func capture_dodge_events(state) -> Array:
	var out: Array = []
	for raw in XFORMAT.dodge_events_of(state):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = raw
		var event_type := str(info.get("type", ""))
		if not XFORMAT.DODGE_EVENT_TYPES.has(event_type):
			continue
		out.append({
			"type": event_type,
			"unit_id": str(info.get("unit_id", "")),
			"source_id": str(info.get("source_id", "")),
			"source_kind": str(info.get("source_kind", "")),
			"cell": XFORMAT.cell_to_public(info.get("cell", null)),
		})
	return out


## 该方英雄当前活跃 target_confusion 剩余完整回合数（0..12）；缺省 0。
static func confusion_turns_for(state, side: String) -> int:
	if state == null:
		return 0
	return clampi(
		int(TargetConfusionRulesScript.confusion_turns(state, side)),
		0,
		XFORMAT.CONFUSION_TURNS_MAX
	)


## 限定技已用列表公开化：保序去重、去空、限长 ≤16 项。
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


## units[] 条目：limited_used 非空才带。
static func add_unit_limited_used(info: Dictionary, unit) -> void:
	if unit == null:
		return
	var used := limited_used_public(unit.get("limited_used"))
	if not used.is_empty():
		info["limited_used"] = used


## bench[] 棋子条目：limited_used 非空才带。
static func add_bench_limited_used(piece_entry: Dictionary, entry: Dictionary) -> void:
	var used := limited_used_public(entry.get("limited_used", []))
	if not used.is_empty():
		piece_entry["limited_used"] = used


## pending_merge 公开化：limited_used 规范化；空则移除字段（旧 31 形状兼容）。
static func pending_merge_public(pending: Dictionary) -> Dictionary:
	var out: Dictionary = pending.duplicate(true)
	if out.is_empty():
		return out
	var used := limited_used_public(out.get("limited_used", []))
	if used.is_empty():
		out.erase("limited_used")
	else:
		out["limited_used"] = used
	return out
