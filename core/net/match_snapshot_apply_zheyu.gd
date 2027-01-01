extends RefCounted

## 快照应用叶子（format 37 · 哲宇·炎之男 + 通用冻结）：
## - 顶层 three_point_seq/events 与 freeze_seq/events 镜像（缺字段的旧 36 → 0 / [] 清残留）；
## - units[].next_shot_buff / frozen_turns 先清后恢复（客机不本地掷骰 / 不预测 / 不回滚）。
## 事件格在房主核心与快照公开形态都是 {col,row} 字典，客机镜像同形直传。

const ZHEYU_FORMAT := preload("res://core/net/match_snapshot_format_zheyu.gd")


static func apply(state, snapshot: Dictionary) -> void:
	if state == null:
		return
	var three_point_raw = snapshot.get("three_point_events", [])
	ZHEYU_FORMAT.set_three_point_events(
		state,
		maxi(0, int(snapshot.get("three_point_seq", 0))),
		convert_three_point_events(three_point_raw if typeof(three_point_raw) == TYPE_ARRAY else [])
	)
	var freeze_raw = snapshot.get("freeze_events", [])
	ZHEYU_FORMAT.set_freeze_events(
		state,
		maxi(0, int(snapshot.get("freeze_seq", 0))),
		convert_freeze_events(freeze_raw if typeof(freeze_raw) == TYPE_ARRAY else [])
	)


## units[].next_shot_buff (bool) 与 frozen_turns (int 0..12)：先清后按公开字段恢复。
## 冻结效果仅在客机镜像供状态显示，不执行任何规则 / 不 tick 到期。
static func apply_unit_fields(unit, info: Dictionary, state = null) -> void:
	if unit == null:
		return
	unit.three_point_buff_active = bool(info.get(ZHEYU_FORMAT.UNIT_NEXT_SHOT_BUFF, false))
	unit.remove_timed_effects("freeze")
	var turns := clampi(
		int(info.get(ZHEYU_FORMAT.UNIT_FROZEN_TURNS, 0)),
		0, ZHEYU_FORMAT.FROZEN_TURNS_MAX
	)
	if turns <= 0:
		return
	var payload := _freeze_payload(unit.battle_unit_id, state)
	unit.add_timed_effect("freeze", str(unit.side), turns, payload)


## 仅从公开 freeze_applied 事件取最近一次 reason / caster_id 供本地显示；缺失回落缺省。
static func _freeze_payload(unit_id: String, state) -> Dictionary:
	if state == null:
		return {}
	var reason := ""
	var caster_id := ""
	for raw in ZHEYU_FORMAT.freeze_events_of(state):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var event: Dictionary = raw
		if str(event.get("type", "")) != "freeze_applied":
			continue
		if str(event.get("unit_id", "")) != unit_id:
			continue
		reason = str(event.get("reason", ""))
		caster_id = str(event.get("caster_id", ""))
	return {"reason": reason, "caster_id": caster_id}


## 三分球公开事件白名单镜像（恰好 17 字段；格保持公开 {col,row} 字典直传）。
static func convert_three_point_events(events: Array) -> Array:
	var out: Array = []
	for raw in events:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = raw
		var event_type := str(info.get("type", ""))
		if not ZHEYU_FORMAT.THREE_POINT_EVENT_TYPES.has(event_type):
			continue
		out.append({
			"type": event_type,
			"caster_id": str(info.get("caster_id", "")),
			"target_id": str(info.get("target_id", "")),
			"cell": ZHEYU_FORMAT.cell_to_public(info.get("cell", null)),
			"target_cell": ZHEYU_FORMAT.cell_to_public(info.get("target_cell", null)),
			"hit": bool(info.get("hit", false)),
			"chance": clampf(float(info.get("chance", 0.0)), 0.0, ZHEYU_FORMAT.CHANCE_MAX),
			"roll": clampf(float(info.get("roll", 0.0)), 0.0, ZHEYU_FORMAT.CHANCE_MAX),
			"multiplier": maxf(0.0, float(info.get("multiplier", 0.0))),
			"buffed": bool(info.get("buffed", false)),
			"chase": bool(info.get("chase", false)),
			"damage": maxi(0, int(info.get("damage", 0))),
			"hp_lost": maxi(0, int(info.get("hp_lost", 0))),
			"target_hp": maxi(0, int(info.get("target_hp", 0))),
			"dodged": bool(info.get("dodged", false)),
			"immune": bool(info.get("immune", false)),
			"frozen_turns": clampi(
				int(info.get("frozen_turns", 0)), 0, ZHEYU_FORMAT.FROZEN_TURNS_MAX
			),
		})
	return out


## 冻结公开事件白名单镜像（恰好 9 字段；格保持公开 {col,row} 字典直传）。
static func convert_freeze_events(events: Array) -> Array:
	var out: Array = []
	for raw in events:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = raw
		var event_type := str(info.get("type", ""))
		if not ZHEYU_FORMAT.FREEZE_EVENT_TYPES.has(event_type):
			continue
		out.append({
			"type": event_type,
			"caster_id": str(info.get("caster_id", "")),
			"unit_id": str(info.get("unit_id", "")),
			"side": str(info.get("side", "")),
			"owner_side": str(info.get("owner_side", "")),
			"reason": str(info.get("reason", "")),
			"remaining_turns": clampi(
				int(info.get("remaining_turns", 0)), 0, ZHEYU_FORMAT.FROZEN_TURNS_MAX
			),
			"cell": ZHEYU_FORMAT.cell_to_public(info.get("cell", null)),
			"effect_id": maxi(ZHEYU_FORMAT.EFFECT_ID_MIN, int(info.get("effect_id", -1))),
		})
	return out
