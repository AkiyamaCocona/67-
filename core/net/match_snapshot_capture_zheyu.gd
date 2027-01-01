extends RefCounted

## 快照捕获叶子（format 37 · 哲宇·炎之男 + 通用冻结）：
## 顶层公开全量累积 three_point_seq / three_point_events（17 字段）与
## freeze_seq / freeze_events（9 字段），以及 units[].next_shot_buff / frozen_turns。
## 全部公开信息、随机归房主 three_point_rng、无隐藏信息；捕获只读权威状态，
## 不执行规则、不掷骰、不预测。

const ZHEYU_FORMAT := preload("res://core/net/match_snapshot_format_zheyu.gd")
const ThreePointRulesScript := preload("res://core/rules/three_point_rules.gd")
const FreezeRulesScript := preload("res://core/rules/freeze_rules.gd")


## 顶层公开事件 block（4 个字段；seq 按捕获后数组长度写，契约 seq == events.size()）。
static func capture_event_block(state) -> Dictionary:
	var three_point_events := capture_three_point_events(state)
	var freeze_events := capture_freeze_events(state)
	return {
		"three_point_seq": three_point_events.size(),
		"three_point_events": three_point_events,
		"freeze_seq": freeze_events.size(),
		"freeze_events": freeze_events,
	}


## 三分球公开事件：白名单恰好 17 字段；cell/target_cell 归一为公开 {col,row}。
## 未知类型 / 非字典条目跳过。
static func capture_three_point_events(state) -> Array:
	var out: Array = []
	for raw in ZHEYU_FORMAT.three_point_events_of(state):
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


## 冻结公开事件：白名单恰好 9 字段；cell 归一为公开 {col,row}。
static func capture_freeze_events(state) -> Array:
	var out: Array = []
	for raw in ZHEYU_FORMAT.freeze_events_of(state):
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


## units[] 两个可选公开字段（始终写，便于客机镜像显示）：
## next_shot_buff = 3★「炎之三分」本回合下一次普攻覆盖；frozen_turns = 冻结剩余完整回合。
static func add_unit_fields(info: Dictionary, unit) -> void:
	info[ZHEYU_FORMAT.UNIT_NEXT_SHOT_BUFF] = ThreePointRulesScript.next_shot_buff(unit)
	info[ZHEYU_FORMAT.UNIT_FROZEN_TURNS] = FreezeRulesScript.frozen_turns(unit)
