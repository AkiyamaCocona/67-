extends RefCounted

## 快照应用叶子（format 35 · 胖子 / 奶茶妹）：
## - 回合开始被动 / 主动治疗公开事件镜像（turn_start_seq/events、heal_seq/events）；
## - players[].temp_turn_gold 与 units[].free_ability_used 镜像恢复；
## 客机只做镜像回放，不本地执行规则 / 不掷骰 / 不预测 / 不回滚；
## 旧 format 34 缺字段 → seq 0 / [] / temp_turn_gold 0 / free_ability_used 清空（清残留）；
## 事件 cell / target_cell 在房主核心与快照公开形态都是 {col,row} 字典，客机镜像按
## {col,row} 直接透传（与房主 state.turn_start_events / heal_events 同形，供 UI 状态驱动回放）。

const FORMAT := preload("res://core/net/match_snapshot_format.gd")
const DANCHA_FORMAT := preload("res://core/net/match_snapshot_format_dancha.gd")


## 应用入口：apply.gd 在单位 / 棋盘 / 保护罩 / 小雪 / 贝宁犀玉恢复完成后调用（事件 + 玩家临时金币）。
static func apply(state, snapshot: Dictionary) -> void:
	if state == null:
		return
	apply_turn_start_events(state, snapshot)
	apply_heal_events(state, snapshot)
	apply_players(state, snapshot)


## 回合开始被动公开事件镜像（缺失字段 → seq 0 / 空事件，覆盖即清残留）。
static func apply_turn_start_events(state, snapshot: Dictionary) -> void:
	var raw = snapshot.get("turn_start_events", [])
	DANCHA_FORMAT.set_turn_start_events(
		state,
		maxi(0, int(snapshot.get("turn_start_seq", 0))),
		convert_turn_start_events(raw if typeof(raw) == TYPE_ARRAY else [])
	)


## 主动治疗公开事件镜像（缺失字段 → seq 0 / 空事件，覆盖即清残留）。
static func apply_heal_events(state, snapshot: Dictionary) -> void:
	var raw = snapshot.get("heal_events", [])
	DANCHA_FORMAT.set_heal_events(
		state,
		maxi(0, int(snapshot.get("heal_seq", 0))),
		convert_heal_events(raw if typeof(raw) == TYPE_ARRAY else [])
	)


## 公开回合开始被动事件白名单镜像（恰好 13 字段；cell 保持公开 {col,row} 字典直传）。
static func convert_turn_start_events(events: Array) -> Array:
	var out: Array = []
	for raw in events:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = raw
		var event_type := str(info.get("type", ""))
		if not DANCHA_FORMAT.TURN_START_EVENT_TYPES.has(event_type):
			continue
		var cell := DANCHA_FORMAT.cell_to_public(info.get("cell", null))
		out.append({
			"type": event_type,
			"side": str(info.get("side", "")),
			"unit_id": str(info.get("unit_id", "")),
			"ability_id": str(info.get("ability_id", "")),
			"star": int(info.get("star", 1)),
			"hp_cost": int(info.get("hp_cost", 0)),
			"hp_before": int(info.get("hp_before", 0)),
			"hp_after": int(info.get("hp_after", 0)),
			"gold_gain": int(info.get("gold_gain", 0)),
			"gold_after": int(info.get("gold_after", 0)),
			"temp_gold_after": int(info.get("temp_gold_after", 0)),
			"cell": {"col": int(cell.get("col", 0)), "row": int(cell.get("row", 0))},
			"died": bool(info.get("died", false)),
		})
	return out


## 公开治疗事件白名单镜像（恰好 11 字段；target_cell 保持公开 {col,row} 字典直传）。
static func convert_heal_events(events: Array) -> Array:
	var out: Array = []
	for raw in events:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = raw
		var event_type := str(info.get("type", ""))
		if not DANCHA_FORMAT.HEAL_EVENT_TYPES.has(event_type):
			continue
		var cell := DANCHA_FORMAT.cell_to_public(info.get("target_cell", null))
		out.append({
			"type": event_type,
			"caster_id": str(info.get("caster_id", "")),
			"ability_id": str(info.get("ability_id", "")),
			"target_id": str(info.get("target_id", "")),
			"target_cell": {"col": int(cell.get("col", 0)), "row": int(cell.get("row", 0))},
			"star": int(info.get("star", 1)),
			"hp_before": int(info.get("hp_before", 0)),
			"hp_after": int(info.get("hp_after", 0)),
			"max_hp": int(info.get("max_hp", 0)),
			"healed": int(info.get("healed", 0)),
			"target_is_hero": bool(info.get("target_is_hero", false)),
		})
	return out


## players[].temp_turn_gold 恢复：缺失（旧 34）→ 0 清残留；覆盖即覆盖。
static func apply_players(state, snapshot: Dictionary) -> void:
	var players = snapshot.get("players", {})
	if typeof(players) != TYPE_DICTIONARY:
		return
	var table: Dictionary = players
	for side in FORMAT.SIDES:
		if not table.has(side):
			continue
		var player = state.get_player(side)
		if player == null:
			continue
		var info = table[side]
		if typeof(info) != TYPE_DICTIONARY:
			continue
		DANCHA_FORMAT.set_temp_turn_gold(
			player,
			clampi(
				int((info as Dictionary).get(DANCHA_FORMAT.TEMP_TURN_GOLD_FIELD, 0)),
				0, DANCHA_FORMAT.TEMP_TURN_GOLD_MAX
			)
		)


## units[].free_ability_used 恢复：先清空旧值再按公开字典恢复（只认 true）；缺失 = 清空。
static func apply_unit_free_ability_used(unit, info: Dictionary) -> void:
	if unit == null:
		return
	var raw = info.get(DANCHA_FORMAT.FREE_ABILITY_USED_FIELD, {})
	DANCHA_FORMAT.set_free_ability_used(unit, raw if typeof(raw) == TYPE_DICTIONARY else {})
