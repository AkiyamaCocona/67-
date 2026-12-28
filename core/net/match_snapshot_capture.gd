extends RefCounted

## 快照捕获：对局状态 → 纯数据字典。
## 由 match_snapshot.gd 的 capture() 调用；不碰节点/RPC/文件。

const FORMAT := preload("res://core/net/match_snapshot_format.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")
const ImmobilizeRulesScript := preload("res://core/rules/immobilize_rules.gd")
const HaomaoRulesScript := preload("res://core/rules/haomao_rules.gd")
const FatianRulesDataScript := preload("res://core/rules/fatian_rules_data.gd")


## viewer_side 非空时，只带该方自己的商店格/锁定状态（私有信息）。
## 不传 viewer_side 时带上双方商店格与池余量，供单机测试/调试使用。
static func capture(state, viewer_side := "") -> Dictionary:
	var units: Array = []
	for unit in state.get_units():
		if unit == null:
			continue
		units.append(_capture_unit(unit))

	var heroes: Dictionary = {}
	for side in FORMAT.SIDES:
		var hero = state.get_hero(side)
		if hero == null:
			continue
		heroes[side] = {
			"hp": hero.hp,
			"max_hp": hero.max_hp,
			"alive": hero.is_alive(),
		}

	# 金币、商店星级/折扣是公开信息；商店 5 格是私有信息，按 viewer 裁剪。
	var players: Dictionary = {}
	for side in FORMAT.SIDES:
		var player = state.get_player(side)
		if player == null:
			continue
		var info := {
			"gold": player.gold,
			"own_turn_index": player.own_turn_index,
			"shop_level": player.shop_level,
			"shop_upgrade_discount": player.shop_upgrade_discount,
			# 备战席解锁进度与棋盘普通棋子上限是公开信息。
			"bench_unlocked": player.bench_unlocked_count,
			# 保护罩（画地为牢）本回合已施放次数：公开规则状态，便于客机校验/显示。
			"protection_shield_casts_this_turn": int(player.protection_shield_casts_this_turn),
			# 定身术连续限制记录：施法方上一己方回合定身的目标与回合序号（公开）。
			"last_immobilized_unit_id": str(player.last_immobilized_unit_id),
			"last_immobilized_turn_index": int(player.last_immobilized_turn_index),
			# 备战席是公开信息（docs/11）：双方都能看到对方买了什么。
			# 宝箱本体公开，候选只给宝箱主人（2026-12-10）。
			"bench": _capture_bench(
				player.bench, viewer_side == "" or viewer_side == side
			),
		}
		if viewer_side == "" or viewer_side == side:
			info["shop_locked"] = bool(player.shop_locked)
			info["shop_slots"] = _capture_shop_slots(player.shop_slots)
		players[side] = info

	var sold_out: Dictionary = {}
	if state.shop_pool != null:
		sold_out = state.shop_pool.sold_out_flags()

	# 卵神抛硬币（format 29）：房主 coin_flip_rng 的公开结算事件。
	# coinflip_seq 按**实际捕获后的事件数组长度**写（契约 seq == events.size()，
	# 全量累积）；旧 format 28 状态无事件时自然为 0。
	var coinflip_events := _capture_coinflip_events(state)
	# 反击（format 30）：全量累积公开结算事件，seq 按实际捕获后长度写（seq == size）。
	var counterattack_events := _capture_counterattack_events(state)
	# 安检墙（format 31）：当前棋盘活跃墙（创建顺序、每条恰好 6 公开字段）与
	# 全量累积公开事件（spawn 7 / damaged 11 / destroyed 5 字段，seq == size）。
	var walls := _capture_walls(state)
	var wall_events := _capture_wall_events(state)

	var snapshot := {
		"format": FORMAT.FORMAT_VERSION,
		"round": state.round,
		"max_rounds": state.max_rounds,
		"active_side": state.active_side,
		"first_side": state.first_side,
		"phase": state.phase,
		"winner": state.winner,
		"heroes": heroes,
		"players": players,
		"units": units,
		"ground_treasures": _capture_ground_treasures(state.board),
		# 保护罩（画地为牢等）：公开状态（绑格、剩余完整回合、是否英雄罩）。
		"protection_shields": _capture_protection_shields(state),
		"shop_sold_out": sold_out,
		"pending_merge": state.pending_merge.duplicate(true),
		"pending_chest": state.pending_chest.duplicate(true),
		"merge_seq": state.merge_seq,
		"merge_events": state.merge_events.duplicate(true),
		"ability_seq": state.ability_seq,
		"ability_events": state.ability_events.duplicate(true),
		"cloud_seq": state.cloud_seq,
		"cloud_events": state.cloud_events.duplicate(true),
		"huoyan_seq": state.huoyan_seq,
		"huoyan_events": state.huoyan_events.duplicate(true),
		"transform_seq": state.transform_seq,
		"transform_events": state.transform_events.duplicate(true),
		"shield_seq": state.shield_seq,
		"shield_events": state.shield_events.duplicate(true),
		# 定身术（猴哥 2★）：公开状态与事件（目标黄框、连续限制记录均公开，无隐藏信息）。
		"immobilize_seq": int(state.immobilize_seq),
		"immobilize_events": state.immobilize_events.duplicate(true),
		# 救命毫毛（3★）：公开救回事件；状态/绑定随 units 公开，无隐藏信息。
		"haomao_seq": int(state.haomao_seq),
		"haomao_events": state.haomao_events.duplicate(true),
		# 荆棘（公开）：含减半后数值；无新隐藏信息。
		"thorns_seq": int(state.thorns_seq),
		"thorns_events": state.thorns_events.duplicate(true),
		# 攻击（format 27）：每次攻击命令一条公开事件，target_cell 由逻辑层 Vector2i
		# 转成公开 {col,row}，全程保真；房主权威写入，无新隐藏信息。
		"attack_seq": FORMAT.attack_seq_of(state),
		"attack_events": _capture_attack_events(state),
		# 法天象地（format 25）：公开事件 + 逐格占位表（9 格同 unit_id + fatian 标记），
		# 无新隐藏信息；客机按公开字段镜像 3×3 占位与形态动画，不本地执行规则。
		"fatian_seq": int(state.fatian_seq),
		"fatian_events": state.fatian_events.duplicate(true),
		"board_cells": _capture_board_cells(state.board),
		# 身外化身（format 28）：公开分身召唤/移动/自动攻击/消散事件，
		# 逻辑层格子 Vector2i → 公开 {col,row}、全程保真；房主权威写入，无新隐藏信息。
		"shenwai_seq": FORMAT.shenwai_seq_of(state),
		"shenwai_events": _capture_shenwai_events(state),
		# 卵神抛硬币（format 29）：房主 coin_flip_rng 的公开结算事件，
		# 全量累积、seq == events.size()；逻辑层 cell {col,row} 直接透传，无新隐藏信息。
		"coinflip_seq": coinflip_events.size(),
		"coinflip_events": coinflip_events,
		# 反击（format 30）：全量累积、seq == events.size()、每条恰好 12 字段；
		# 逻辑层 cell/target_cell Vector2i → 公开 {col,row}，无新隐藏信息。
		"counterattack_seq": counterattack_events.size(),
		"counterattack_events": counterattack_events,
		# 安检墙（format 31）：公开墙状态（活跃墙按创建顺序）+ 全量累积事件；
		# 逻辑层 cells/target_cell Vector2i → 公开 {col,row}，无新隐藏信息、无随机。
		"walls": walls,
		"wall_seq": wall_events.size(),
		"wall_events": wall_events,
	}
	# 池余量只给单机测试/调试；联机快照只公开售罄状态。
	if viewer_side == "" and state.shop_pool != null:
		snapshot["shop_pool_remaining"] = state.shop_pool.duplicate_remaining()
	return snapshot


static func _capture_bench(bench: Array, include_choices: bool) -> Array:
	var out: Array = []
	for entry in bench:
		if typeof(entry) != TYPE_DICTIONARY:
			out.append({})
			continue
		if str(entry.get("kind", "")) == "chest":
			var chest := {
				"kind": "chest",
				"rarity": int(entry.get("rarity", 0)),
			}
			if include_choices:
				chest["choices"] = FORMAT.string_array(entry.get("choices", []))
			out.append(chest)
		elif str(entry.get("piece_id", "")) != "":
			var piece_entry := {
				"kind": "piece",
				"piece_id": str(entry.get("piece_id", "")),
				"star": int(entry.get("star", 1)),
				"bonuses": entry.get("bonuses", {}).duplicate(true),
				"enhancements": FORMAT.string_array(entry.get("enhancements", [])),
			}
			# 三合保留的隐身剩余半回合数；0 时不带，保持旧条目形状。
			var bench_stealth := int(entry.get("stealth", 0))
			if bench_stealth > 0:
				piece_entry["stealth"] = bench_stealth
			# 关键词层数（荆棘数值等）；空时不带。
			var bench_keywords = entry.get("keywords", {})
			if typeof(bench_keywords) == TYPE_DICTIONARY and not (bench_keywords as Dictionary).is_empty():
				piece_entry["keywords"] = (bench_keywords as Dictionary).duplicate(true)
			# 宝器（装备 id）；未装备时不带。
			var bench_treasure := str(entry.get("treasure_id", ""))
			if bench_treasure != "":
				piece_entry["treasure_id"] = bench_treasure
			# 救命毫毛救回保管的身份/绑定字段（公开）；普通商店棋子不带。
			var bench_unit_id := str(entry.get("unit_id", ""))
			if bench_unit_id != "":
				piece_entry["unit_id"] = bench_unit_id
			var bench_entry_seq := int(entry.get("entry_seq", 0))
			if bench_entry_seq > 0:
				piece_entry["entry_seq"] = bench_entry_seq
			var bench_origins = entry.get("enhancement_origins", {})
			if typeof(bench_origins) == TYPE_DICTIONARY \
				and not (bench_origins as Dictionary).is_empty():
				piece_entry["enhancement_origins"] = (bench_origins as Dictionary).duplicate(true)
			if bool(entry.get("haomao_spent", false)):
				piece_entry["haomao_spent"] = true
			out.append(piece_entry)
		else:
			out.append({})
	return out


## 地面宝器（定海神针亡语留下的中立占格）：公开信息，按格子排序。
static func _capture_ground_treasures(board) -> Array:
	var out: Array = []
	if board == null:
		return out
	var grounds: Dictionary = board.ground_treasures()
	var cells: Array = grounds.keys()
	cells.sort_custom(func(a, b) -> bool:
		if int(a.y) != int(b.y):
			return int(a.y) < int(b.y)
		return int(a.x) < int(b.x)
	)
	for key in cells:
		var cell: Vector2i = key
		var entry = grounds[key]
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		out.append({
			"col": cell.x,
			"row": cell.y,
			"treasure_id": str((entry as Dictionary).get("treasure_id", "")),
			"enhancements": FORMAT.string_array((entry as Dictionary).get("enhancements", [])),
		})
	return out


## 活跃保护罩：公开字段 + 绑格坐标（col/row，与 units/ground_treasures 风格一致）。
static func _capture_protection_shields(state) -> Array:
	var out: Array = []
	for raw in ProtectionShieldRulesScript.all_active_shields(state):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = raw
		var cell_raw = info.get("cell", Vector2i.ZERO)
		var cell: Vector2i = cell_raw if typeof(cell_raw) == TYPE_VECTOR2I else Vector2i.ZERO
		out.append({
			"caster_id": str(info.get("caster_id", "")),
			"side": str(info.get("side", info.get("owner_side", ""))),
			"owner_side": str(info.get("owner_side", info.get("side", ""))),
			"target_id": str(info.get("target_id", "")),
			"target_side": str(info.get("target_side", "")),
			"col": cell.x,
			"row": cell.y,
			"remaining_turns": int(info.get("remaining_turns", 0)),
			"max_turns": int(info.get("max_turns", 0)),
			"is_hero_shield": bool(info.get("is_hero_shield", false)),
			"enhancement_id": str(info.get("enhancement_id", "")),
			"effect_id": int(info.get("effect_id", -1)),
		})
	return out


static func _capture_shop_slots(slots: Array) -> Array:
	var out: Array = []
	for slot in slots:
		if typeof(slot) == TYPE_DICTIONARY and not slot.is_empty():
			out.append({
				"piece_id": str(slot.get("piece_id", "")),
				"star": int(slot.get("star", 1)),
			})
		else:
			out.append({})
	return out


## 攻击公开事件（format 27）：逻辑层 Vector2i → 公开 {col,row}；每次攻击一条。
static func _capture_attack_events(state) -> Array:
	var out: Array = []
	for raw in FORMAT.attack_events_of(state):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = raw
		var cell_raw = info.get(FORMAT.ATTACK_CELL_FIELD, null)
		var cell: Vector2i = cell_raw if typeof(cell_raw) == TYPE_VECTOR2I else Vector2i(-1, -1)
		out.append({
			"attacker_id": str(info.get("attacker_id", "")),
			"target_id": str(info.get("target_id", "")),
			FORMAT.ATTACK_CELL_FIELD: {"col": cell.x, "row": cell.y},
		})
	return out


## 身外化身公开事件（format 28）：逻辑层格子 Vector2i / {col,row} → 统一 {col,row}；
## 四类事件字段以 decisions/0042 §8 为准，全部公开棋盘信息，无隐藏信息。
static func _capture_shenwai_events(state) -> Array:
	var out: Array = []
	for raw in FORMAT.shenwai_events_of(state):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = raw
		var event_type := str(info.get("type", ""))
		if not FORMAT.SHENWAI_EVENT_TYPES.has(event_type):
			continue
		var captured: Dictionary = {"type": event_type}
		match event_type:
			"shenwai_summon":
				captured["caster_id"] = str(info.get("caster_id", ""))
				var clones: Array = []
				for raw_clone in info.get("clones", []):
					if typeof(raw_clone) != TYPE_DICTIONARY:
						continue
					var clone: Dictionary = raw_clone
					clones.append({
						"unit_id": str(clone.get("unit_id", "")),
						"cell": _shenwai_cell(clone.get("cell", null)),
						"atk": int(clone.get("atk", 0)),
						"max_hp": int(clone.get("max_hp", 0)),
					})
				captured["clones"] = clones
				captured["count"] = int(info.get("count", clones.size()))
			"shenwai_move":
				captured["clone_id"] = str(info.get("clone_id", ""))
				captured["from"] = _shenwai_cell(info.get("from", null))
				captured["to"] = _shenwai_cell(info.get("to", null))
			"shenwai_attack":
				captured["clone_id"] = str(info.get("clone_id", ""))
				captured["target_id"] = str(info.get("target_id", ""))
				captured["target_cell"] = _shenwai_cell(info.get("target_cell", null))
				captured["damage"] = int(info.get("damage", 0))
				captured["target_died"] = bool(info.get("target_died", false))
			"shenwai_dispel":
				captured["clone_id"] = str(info.get("clone_id", ""))
				captured["reason"] = str(info.get("reason", ""))
		out.append(captured)
	return out


## 身外化身事件格子：Vector2i 或 {col,row} 都收敛为公开 {col,row}。
static func _shenwai_cell(raw) -> Dictionary:
	if typeof(raw) == TYPE_DICTIONARY:
		var info: Dictionary = raw
		return {"col": int(info.get("col", -1)), "row": int(info.get("row", -1))}
	var cell: Vector2i = raw if typeof(raw) == TYPE_VECTOR2I else Vector2i(-1, -1)
	return {"col": cell.x, "row": cell.y}


## 卵神抛硬币公开事件（format 29）：字段表取 FORMAT.COINFLIP_* 常量，
## 逻辑层 cell {col,row} 直接透传（兼容 Vector2i），全是公开结算信息，无隐藏信息。
static func _capture_coinflip_events(state) -> Array:
	var out: Array = []
	for raw in FORMAT.coinflip_events_of(state):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = raw
		var event_type := str(info.get("type", ""))
		if not FORMAT.COINFLIP_EVENT_TYPES.has(event_type):
			continue
		var captured: Dictionary = {"type": event_type}
		for field in FORMAT.COINFLIP_STRING_FIELDS:
			captured[field] = str(info.get(field, ""))
		for field in FORMAT.COINFLIP_NUMERIC_FIELDS:
			captured[field] = int(info.get(field, 0))
		captured[FORMAT.COINFLIP_CELL_FIELD] = _coinflip_cell(
			info.get(FORMAT.COINFLIP_CELL_FIELD, null)
		)
		out.append(captured)
	return out


## 反击公开事件（format 30）：白名单恰好 12 个字段（字段表取 FORMAT.COUNTERATTACK_*），
## 逻辑层 cell / target_cell（Vector2i 或 {col,row}）收敛为公开 {col,row}；
## 全部为公开结算结果，无新隐藏信息、不执行规则。
static func _capture_counterattack_events(state) -> Array:
	var out: Array = []
	for raw in FORMAT.counterattack_events_of(state):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = raw
		var event_type := str(info.get("type", ""))
		if not FORMAT.COUNTERATTACK_EVENT_TYPES.has(event_type):
			continue
		var captured: Dictionary = {"type": event_type}
		for field in FORMAT.COUNTERATTACK_STRING_FIELDS:
			captured[field] = str(info.get(field, ""))
		for field in FORMAT.COUNTERATTACK_NUMERIC_FIELDS:
			captured[field] = int(info.get(field, 0))
		for field in FORMAT.COUNTERATTACK_BOOL_FIELDS:
			captured[field] = bool(info.get(field, false))
		for field in FORMAT.COUNTERATTACK_CELL_FIELDS:
			captured[field] = _coinflip_cell(info.get(field, null))
		out.append(captured)
	return out


## 安检墙公开状态（format 31）：活跃墙按创建顺序（board.all_walls() 插入序），
## 每条白名单恰好 6 字段 {wall_id, owner_id, owner_side, cells, hp, max_hp}；
## cells 每项 Vector2i → 公开 {col,row}（已按 col 升序，保持原序）。
static func _capture_walls(state) -> Array:
	var out: Array = []
	if state == null or state.board == null:
		return out
	for raw in state.board.all_walls():
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = raw
		out.append({
			"wall_id": str(info.get("wall_id", "")),
			"owner_id": str(info.get("owner_id", "")),
			"owner_side": str(info.get("owner_side", "")),
			"cells": _wall_cells_public(info.get("cells", [])),
			"hp": int(info.get("hp", 0)),
			"max_hp": int(info.get("max_hp", 0)),
		})
	return out


## 安检墙公开事件（format 31）：字段表取 FORMAT.WALL_EVENT_FIELDS（按 type 白名单），
## 逻辑层 cells / target_cell（Vector2i 或 {col,row}）收敛为公开 {col,row}；
## 全部为公开棋盘信息，无隐藏信息、不执行规则。
static func _capture_wall_events(state) -> Array:
	var out: Array = []
	for raw in FORMAT.wall_events_of(state):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = raw
		var event_type := str(info.get("type", ""))
		if not FORMAT.WALL_EVENT_TYPES.has(event_type):
			continue
		var captured: Dictionary = {"type": event_type}
		captured["wall_id"] = str(info.get("wall_id", ""))
		captured["owner_id"] = str(info.get("owner_id", ""))
		captured["owner_side"] = str(info.get("owner_side", ""))
		if event_type == "damaged":
			captured["attacker_id"] = str(info.get("attacker_id", ""))
			captured["target_cell"] = _coinflip_cell(info.get("target_cell", null))
		captured["cells"] = _wall_cells_public(info.get("cells", []))
		if event_type == "spawn":
			captured["hp"] = int(info.get("hp", 0))
			captured["max_hp"] = int(info.get("max_hp", 0))
		elif event_type == "damaged":
			captured["damage"] = int(info.get("damage", 0))
			captured["hp"] = int(info.get("hp", 0))
			captured["max_hp"] = int(info.get("max_hp", 0))
			captured["ranged"] = bool(info.get("ranged", false))
		out.append(captured)
	return out


## 墙格列表公开化：逐项 Vector2i / {col,row} → {col,row}（缺省 -1,-1 由校验拒绝）。
static func _wall_cells_public(raw) -> Array:
	var out: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	for item in raw:
		out.append(_coinflip_cell(item))
	return out


## 抛硬币事件格：Vector2i 或 {col,row} 都收敛为公开 {col,row}（缺省 -1,-1 由校验拒绝）。
static func _coinflip_cell(raw) -> Dictionary:
	if typeof(raw) == TYPE_DICTIONARY:
		var info: Dictionary = raw
		return {"col": int(info.get("col", -1)), "row": int(info.get("row", -1))}
	var cell: Vector2i = raw if typeof(raw) == TYPE_VECTOR2I else Vector2i(-1, -1)
	return {"col": cell.x, "row": cell.y}


## 逐格占用表（format 25）：法天象地 9 格写同一 unit_id，带 fatian 标记；
## 地面宝器仍由 ground_treasures[] 单独携带，不在此表。格子按 row/col 排序保证确定性。
static func _capture_board_cells(board) -> Array:
	var out: Array = []
	if board == null:
		return out
	var cells: Dictionary = board.all_cells()
	var keys: Array = cells.keys()
	keys.sort_custom(func(a, b) -> bool:
		if int(a.y) != int(b.y):
			return int(a.y) < int(b.y)
		return int(a.x) < int(b.x)
	)
	for key in keys:
		var cell: Vector2i = key
		var unit_id := str(cells[key])
		out.append({
			"col": cell.x,
			"row": cell.y,
			"unit_id": unit_id,
			"fatian": board.has_footprint(unit_id),
		})
	return out


## 身外化身公开字段：核心属性不存在时回落 meta / 缺省值，避免旧模型报错。
static func _shenwai_string_field(unit, field: String) -> String:
	var value = FORMAT.shenwai_unit_field_of(unit, field)
	if value == null:
		return ""
	return str(value)


static func _shenwai_number_field(unit, field: String) -> int:
	var value = FORMAT.shenwai_unit_field_of(unit, field)
	if value == null:
		return 0
	return int(value)


static func _capture_unit(unit) -> Dictionary:
	var info := {
		"id": unit.battle_unit_id,
		"entry_seq": int(unit.entry_seq),
		"def_id": unit.def_id,
		"side": unit.side,
		"pos": {"col": unit.pos.x, "row": unit.pos.y},
		"faction": unit.faction,
		"is_hero": unit.is_hero,
		"hp": unit.hp,
		"max_hp": unit.max_hp,
		"atk": unit.atk,
		"mov": unit.mov,
		"rng": unit.rng,
		"rarity": unit.rarity,
		"star": unit.star,
		"bonuses": unit.bonuses.duplicate(true),
		"ability_bonuses": unit.ability_bonuses.duplicate(true),
		"enhancements": unit.enhancements.duplicate(),
		"treasure_id": str(unit.treasure_id),
		"attack_pattern": unit.attack_pattern,
		"move_pattern": unit.move_pattern,
		"damage_bonus": unit.damage_bonus,
		"damage_reduction": unit.damage_reduction,
		"damage_taken_multiplier": unit.damage_taken_multiplier,
		"crit_chance": unit.crit_chance,
		"crit_multiplier": unit.crit_multiplier,
		"tags": unit.tags.duplicate(),
		"traits": unit.traits.duplicate(),
		"keyword_stacks": unit.keyword_stacks.duplicate(true),
		"attacks_made": unit.attacks_made_this_turn,
		"moved": unit.moved_this_turn,
		"abilities": unit.abilities.duplicate(),
		"alive": unit.is_alive(),
		"acted": unit.has_acted_this_turn,
		"entered": unit.entered_board_this_turn,
		"summoned": unit.summoned_this_turn,
		"cloud_used": unit.cloud_used_this_turn,
		"stealth": int(unit.active_stealth_turns()),
		"mark_target": str(unit.mark_target_id()),
		"mark_turns": int(unit.mark_remaining_turns()),
		"huoyan_used": unit.huoyan_used_this_turn,
		# 独立行动额度（三头六臂等）：公开当前形态拥有哪些类别额度，以及
		# 本回合是否已用过消耗行动的主动技能额度（客机据此镜像/显示可用状态）。
		"action_quotas": _capture_action_quotas(unit),
		"action_skill_used": bool(unit.action_skill_used_this_turn),
		# 定身术剩余完整回合数（公开；0 = 未被定身）。只做镜像显示，不本地执行规则。
		"immobilized_turns": ImmobilizeRulesScript.immobilized_turns(unit),
		# 救命毫毛：绑定原持有者的技能 origin + 三态（公开，客机直接显示）。
		"enhancement_origins": unit.enhancement_origins.duplicate(true),
		"haomao_state": HaomaoRulesScript.state_of(unit),
		# 状态印章容器（公开；跟真实 unit_id，不随七十二变形态重置）。
		"status_seal_order": _capture_status_seals(unit),
		# 法天象地形态（format 26）：是否激活 / 中心格 / 放大系数 / 几何半径，
		# attack_radius 为含宝器加成的有效值；全部公开、无隐藏信息（base_attack_radius 不入快照）。
		# 当前血与面板值已体现在 unit.hp/max_hp/atk。
		"fatian": FatianRulesDataScript.public_state(unit),
	}
	if unit.is_transformed():
		info["transform"] = unit.transform_info()
	# 身外化身（format 28）：分身施法者 unit_id / 召唤时己方回合序号（均公开）；
	# 普通单位缺省空串 / 0，分身由核心在召唤时填入。字段名从 FORMAT 共享常量取。
	for field in FORMAT.SHENWAI_UNIT_STRING_FIELDS:
		info[field] = _shenwai_string_field(unit, field)
	for field in FORMAT.SHENWAI_UNIT_NUMERIC_FIELDS:
		info[field] = _shenwai_number_field(unit, field)
	return info


## 只公开固定键的印章序号（数值非隐藏信息；过滤掉未知键，顺序固定确定性）。
static func _capture_status_seals(unit) -> Dictionary:
	var out: Dictionary = {}
	var raw = unit.status_seal_order
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	for key in FORMAT.STATUS_SEAL_KEYS:
		if (raw as Dictionary).has(key):
			out[key] = maxi(0, int((raw as Dictionary)[key]))
	return out


## 只捕获固定类别中为 true 的额度；非拥有者返回空字典。
static func _capture_action_quotas(unit) -> Dictionary:
	var out: Dictionary = {}
	var raw = unit.action_quotas
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	for category in FORMAT.ACTION_QUOTA_CATEGORIES:
		if bool((raw as Dictionary).get(category, false)):
			out[category] = true
	return out
