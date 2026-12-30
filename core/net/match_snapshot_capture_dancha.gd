extends RefCounted

## 快照捕获叶子（format 35 · 胖子 / 奶茶妹）：回合开始被动公开事件
## turn_start_seq/turn_start_events（self_damage_gold，恰好 13 字段）、主动治疗公开事件
## heal_seq/heal_events（heal_unit，恰好 11 字段）、players[].temp_turn_gold 与
## units[].free_ability_used（免费技能本回合已用记录）。全部公开信息、无随机、无隐藏信息；
## 捕获只读权威状态，不执行规则、不掷骰。

const DANCHA_FORMAT := preload("res://core/net/match_snapshot_format_dancha.gd")
const FORMAT := preload("res://core/net/match_snapshot_format.gd")


## 公开事件 block（顶层 4 个字段；seq 按捕获后数组长度写，契约 seq == events.size()）。
static func capture_event_block(state) -> Dictionary:
	var turn_start_events := capture_turn_start_events(state)
	var heal_events := capture_heal_events(state)
	return {
		"turn_start_seq": turn_start_events.size(),
		"turn_start_events": turn_start_events,
		"heal_seq": heal_events.size(),
		"heal_events": heal_events,
	}


## 回合开始被动公开事件：白名单恰好 13 字段；cell Vector2i / {col,row} → 公开 {col,row}；
## 未知类型 / 非字典条目跳过。
static func capture_turn_start_events(state) -> Array:
	var out: Array = []
	for raw in DANCHA_FORMAT.turn_start_events_of(state):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = raw
		var event_type := str(info.get("type", ""))
		if not DANCHA_FORMAT.TURN_START_EVENT_TYPES.has(event_type):
			continue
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
			"cell": DANCHA_FORMAT.cell_to_public(info.get("cell", null)),
			"died": bool(info.get("died", false)),
		})
	return out


## 主动治疗公开事件：白名单恰好 11 字段；target_cell 归一为公开 {col,row}。
static func capture_heal_events(state) -> Array:
	var out: Array = []
	for raw in DANCHA_FORMAT.heal_events_of(state):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = raw
		var event_type := str(info.get("type", ""))
		if not DANCHA_FORMAT.HEAL_EVENT_TYPES.has(event_type):
			continue
		out.append({
			"type": event_type,
			"caster_id": str(info.get("caster_id", "")),
			"ability_id": str(info.get("ability_id", "")),
			"target_id": str(info.get("target_id", "")),
			"target_cell": DANCHA_FORMAT.cell_to_public(info.get("target_cell", null)),
			"star": int(info.get("star", 1)),
			"hp_before": int(info.get("hp_before", 0)),
			"hp_after": int(info.get("hp_after", 0)),
			"max_hp": int(info.get("max_hp", 0)),
			"healed": int(info.get("healed", 0)),
			"target_is_hero": bool(info.get("target_is_hero", false)),
		})
	return out


## players[].temp_turn_gold（公开可选字段）：每方写入当前临时金币（clamp 0..999），
## gold 已包含临时金币（与 PlayerState.gold 语义一致）。
static func add_temp_turn_gold(players: Dictionary, state) -> void:
	if state == null or typeof(players) != TYPE_DICTIONARY:
		return
	var target: Dictionary = players
	for side in FORMAT.SIDES:
		if not target.has(side):
			continue
		var player = state.get_player(side)
		if player == null:
			continue
		var info = target[side]
		if typeof(info) != TYPE_DICTIONARY:
			continue
		(info as Dictionary)[DANCHA_FORMAT.TEMP_TURN_GOLD_FIELD] = clampi(
			int(player.temp_turn_gold), 0, DANCHA_FORMAT.TEMP_TURN_GOLD_MAX
		)


## units[].free_ability_used（公开可选字段）：只带 true 键、为空时不带（保持旧 34 条目形状）。
static func add_unit_free_ability_used(info: Dictionary, unit) -> void:
	if unit == null:
		return
	var raw = DANCHA_FORMAT.free_ability_used_of(unit)
	var out: Dictionary = {}
	for key in raw:
		if DANCHA_FORMAT.FREE_ABILITY_USED_MAX <= out.size():
			break
		var ability_id := str(key)
		if ability_id == "" or ability_id.length() > DANCHA_FORMAT.ID_MAX_LEN:
			continue
		if typeof(raw[key]) == TYPE_BOOL and bool(raw[key]):
			out[ability_id] = true
	if not out.is_empty():
		info[DANCHA_FORMAT.FREE_ABILITY_USED_FIELD] = out
