extends RefCounted

## 联机对局快照：纯数据，不碰节点/RPC/文件。
## 房主生成完整快照（回合 + 全部棋盘单位），客机校验后应用；客机不本地执行规则。
## 单位字段自包含，客机不依赖 ConfigDB 也能重建/更新棋子，便于后续所有棋子类型。

const BattleUnitScript = preload("res://core/model/battle_unit.gd")

const FORMAT_VERSION := 12
const SIDES := ["player", "enemy"]
const PHASES := ["TURN_START", "TURN_ACTIONS", "TURN_END", "ROUND_END", "MATCH_END"]
const WINNERS := ["", "player", "enemy", "draw"]
const UNIT_NUMERIC_FIELDS := ["hp", "max_hp", "atk", "mov", "rng", "rarity", "star"]
const UNIT_FLOAT_FIELDS := [
	"damage_bonus",
	"damage_reduction",
	"damage_taken_multiplier",
	"crit_chance",
	"crit_multiplier",
]


## viewer_side 非空时，只带该方自己的商店格/锁定状态（私有信息）。
## 不传 viewer_side 时带上双方商店格与池余量，供单机测试/调试使用。
static func capture(state, viewer_side := "") -> Dictionary:
	var units: Array = []
	for unit in state.get_units():
		if unit == null:
			continue
		units.append(_capture_unit(unit))

	var heroes: Dictionary = {}
	for side in SIDES:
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
	for side in SIDES:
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

	var snapshot := {
		"format": FORMAT_VERSION,
		"round": state.round,
		"max_rounds": state.max_rounds,
		"active_side": state.active_side,
		"first_side": state.first_side,
		"phase": state.phase,
		"winner": state.winner,
		"heroes": heroes,
		"players": players,
		"units": units,
		"shop_sold_out": sold_out,
		"pending_merge": state.pending_merge.duplicate(true),
		"pending_chest": state.pending_chest.duplicate(true),
		"merge_seq": state.merge_seq,
		"merge_events": state.merge_events.duplicate(true),
		"ability_seq": state.ability_seq,
		"ability_events": state.ability_events.duplicate(true),
		"cloud_seq": state.cloud_seq,
		"cloud_events": state.cloud_events.duplicate(true),
	}
	# 池余量只给单机测试/调试；联机快照只公开售罄状态。
	if viewer_side == "" and state.shop_pool != null:
		snapshot["shop_pool_remaining"] = state.shop_pool.duplicate_remaining()
	return snapshot


static func is_valid(snapshot: Dictionary) -> bool:
	if snapshot.is_empty():
		return false
	if not _is_number(snapshot.get("format", null)) or int(snapshot.get("format", 0)) != FORMAT_VERSION:
		return false
	if not _is_number(snapshot.get("round", null)) or int(snapshot.get("round", 0)) < 1:
		return false
	if not _is_number(snapshot.get("max_rounds", null)) or int(snapshot.get("max_rounds", 0)) < 1:
		return false
	if not SIDES.has(str(snapshot.get("active_side", ""))):
		return false
	if not SIDES.has(str(snapshot.get("first_side", ""))):
		return false
	if not PHASES.has(str(snapshot.get("phase", ""))):
		return false
	if not WINNERS.has(str(snapshot.get("winner", ""))):
		return false

	var heroes = snapshot.get("heroes", {})
	if typeof(heroes) != TYPE_DICTIONARY:
		return false
	for side in SIDES:
		if not heroes.has(side):
			continue
		var info = heroes[side]
		if typeof(info) != TYPE_DICTIONARY:
			return false
		for key in ["hp", "max_hp"]:
			if not _is_number(info.get(key, null)):
				return false

	var players = snapshot.get("players", {})
	if typeof(players) != TYPE_DICTIONARY:
		return false
	for side in SIDES:
		if not players.has(side):
			continue
		var player_info = players[side]
		if typeof(player_info) != TYPE_DICTIONARY:
			return false
		for key in ["gold", "own_turn_index", "shop_level", "shop_upgrade_discount"]:
			if not _is_number(player_info.get(key, null)):
				return false
		if player_info.has("bench_unlocked"):
			var unlocked = player_info.get("bench_unlocked")
			if not _is_number(unlocked) or int(unlocked) < 0 or int(unlocked) > 8:
				return false
		if player_info.has("shop_locked") and typeof(player_info.get("shop_locked")) != TYPE_BOOL:
			return false
		if player_info.has("shop_slots") and not _is_valid_shop_slots(player_info.get("shop_slots")):
			return false
		if player_info.has("bench") and not _is_valid_bench(player_info.get("bench")):
			return false

	var pending_merge = snapshot.get("pending_merge", {})
	if typeof(pending_merge) != TYPE_DICTIONARY:
		return false
	if not pending_merge.is_empty():
		if not SIDES.has(str(pending_merge.get("side", ""))):
			return false
		if str(pending_merge.get("piece_id", "")) == "":
			return false
		if not _is_number(pending_merge.get("star", null)):
			return false
		if not _is_bonuses(pending_merge.get("bonuses", {})):
			return false
		if pending_merge.has("enhancements") \
			and not _is_enhancements(pending_merge.get("enhancements")):
			return false
	var pending_chest = snapshot.get("pending_chest", {})
	if typeof(pending_chest) != TYPE_DICTIONARY:
		return false
	if not pending_chest.is_empty():
		if not SIDES.has(str(pending_chest.get("side", ""))):
			return false
		if not _is_number(pending_chest.get("index", null)):
			return false
	if not _is_number(snapshot.get("merge_seq", 0)):
		return false
	if typeof(snapshot.get("merge_events", [])) != TYPE_ARRAY:
		return false
	if not _is_number(snapshot.get("ability_seq", 0)):
		return false
	if typeof(snapshot.get("ability_events", [])) != TYPE_ARRAY:
		return false
	if not _is_number(snapshot.get("cloud_seq", 0)):
		return false
	if typeof(snapshot.get("cloud_events", [])) != TYPE_ARRAY:
		return false

	var sold_out = snapshot.get("shop_sold_out", {})
	if typeof(sold_out) != TYPE_DICTIONARY:
		return false
	for piece_id in sold_out:
		if typeof(sold_out[piece_id]) != TYPE_BOOL:
			return false

	if snapshot.has("shop_pool_remaining"):
		var remaining = snapshot.get("shop_pool_remaining")
		if typeof(remaining) != TYPE_DICTIONARY:
			return false
		for piece_id in remaining:
			if not _is_number(remaining[piece_id]) or int(remaining[piece_id]) < 0:
				return false

	var units = snapshot.get("units", null)
	if typeof(units) != TYPE_ARRAY:
		return false
	var seen_ids: Dictionary = {}
	var seen_cells: Dictionary = {}
	for entry in units:
		if not _is_valid_unit(entry):
			return false
		var unit_id := str(entry.get("id", ""))
		if seen_ids.has(unit_id):
			return false
		seen_ids[unit_id] = true
		var pos: Dictionary = entry.get("pos", {})
		var cell_key := "%d,%d" % [int(pos.get("col", 0)), int(pos.get("row", 0))]
		if seen_cells.has(cell_key):
			return false
		seen_cells[cell_key] = true

	return true


## 把快照写进本地镜像状态；失败返回 false，状态保持不变。
static func apply(snapshot: Dictionary, state) -> bool:
	if state == null or not is_valid(snapshot):
		return false

	state.round = maxi(1, int(snapshot.get("round", 1)))
	state.max_rounds = maxi(1, int(snapshot.get("max_rounds", 30)))
	state.active_side = str(snapshot.get("active_side", "player"))
	state.first_side = str(snapshot.get("first_side", "player"))
	state.phase = str(snapshot.get("phase", "TURN_ACTIONS"))
	state.winner = str(snapshot.get("winner", ""))

	var heroes: Dictionary = snapshot.get("heroes", {})
	for side in SIDES:
		var hero = state.get_hero(side)
		if hero == null or not heroes.has(side):
			continue
		var info: Dictionary = heroes[side]
		hero.max_hp = maxi(1, int(info.get("max_hp", hero.max_hp)))
		hero.hp = clampi(int(info.get("hp", hero.hp)), 0, hero.max_hp)
		hero.alive = bool(info.get("alive", hero.hp > 0)) and hero.hp > 0
		state.hero_dead[side] = not hero.alive

	var players: Dictionary = snapshot.get("players", {})
	for side in SIDES:
		var player = state.get_player(side)
		if player == null or not players.has(side):
			continue
		var player_info: Dictionary = players[side]
		player.gold = maxi(0, int(player_info.get("gold", player.gold)))
		player.own_turn_index = maxi(
			0, int(player_info.get("own_turn_index", player.own_turn_index))
		)
		player.shop_level = maxi(1, int(player_info.get("shop_level", player.shop_level)))
		player.shop_upgrade_discount = maxi(
			0, int(player_info.get("shop_upgrade_discount", player.shop_upgrade_discount))
		)
		player.bench_unlocked_count = clampi(
			int(player_info.get("bench_unlocked", player.bench_unlocked_count)),
			0,
			player.bench_unlock_order.size()
		)
		if player_info.has("bench"):
			_apply_bench(player, player_info.get("bench"))
		else:
			player.ensure_bench()
		# 商店 5 格是私有信息：快照没带的阵营一律清空，避免客机残留旧货。
		if player_info.has("shop_slots"):
			_apply_shop_slots(player, player_info.get("shop_slots"))
		else:
			player.shop_slots.clear()
		player.shop_locked = bool(player_info.get("shop_locked", false))

	state.shop_pool_public_sold_out = snapshot.get("shop_sold_out", {}).duplicate(true)
	if snapshot.has("shop_pool_remaining") and state.shop_pool != null:
		state.shop_pool.remaining = snapshot.get("shop_pool_remaining").duplicate(true)
	var pending_merge: Dictionary = snapshot.get("pending_merge", {})
	state.pending_merge = pending_merge.duplicate(true) if not pending_merge.is_empty() else {}
	var pending_chest: Dictionary = snapshot.get("pending_chest", {})
	state.pending_chest = pending_chest.duplicate(true) if not pending_chest.is_empty() else {}
	state.merge_seq = maxi(0, int(snapshot.get("merge_seq", 0)))
	var merge_events = snapshot.get("merge_events", [])
	state.merge_events = merge_events.duplicate(true) if typeof(merge_events) == TYPE_ARRAY else []
	state.ability_seq = maxi(0, int(snapshot.get("ability_seq", 0)))
	var ability_events = snapshot.get("ability_events", [])
	state.ability_events = ability_events.duplicate(true) if typeof(ability_events) == TYPE_ARRAY else []
	state.cloud_seq = maxi(0, int(snapshot.get("cloud_seq", 0)))
	var cloud_events = snapshot.get("cloud_events", [])
	state.cloud_events = cloud_events.duplicate(true) if typeof(cloud_events) == TYPE_ARRAY else []

	# 全部单位以 units 为准；缺失的单位（普通棋子死亡/移除）从镜像中删除。
	var seen: Dictionary = {}
	for info in snapshot.get("units", []):
		var side := str(info.get("side", ""))
		var player = state.get_player(side)
		if player == null:
			continue
		var unit_id := str(info.get("id", ""))
		var unit = player.get_unit(unit_id)
		if unit == null:
			unit = BattleUnitScript.new()
			unit.battle_unit_id = unit_id
			player.add_unit(unit)
		_apply_unit(info, unit)
		seen[unit_id] = true

	for side in SIDES:
		var player = state.get_player(side)
		if player == null:
			continue
		for unit_id in player.units.keys():
			if not seen.has(unit_id):
				player.remove_unit(unit_id)

	_rebuild_board(state)

	for side in SIDES:
		var hero = state.get_hero(side)
		state.hero_dead[side] = hero == null or not hero.is_alive()

	return true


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
				chest["choices"] = _string_array(entry.get("choices", []))
			out.append(chest)
		elif str(entry.get("piece_id", "")) != "":
			out.append({
				"kind": "piece",
				"piece_id": str(entry.get("piece_id", "")),
				"star": int(entry.get("star", 1)),
				"bonuses": entry.get("bonuses", {}).duplicate(true),
				"enhancements": _string_array(entry.get("enhancements", [])),
			})
		else:
			out.append({})
	return out


static func _is_valid_bench(bench: Variant) -> bool:
	if typeof(bench) != TYPE_ARRAY:
		return false
	if (bench as Array).size() > 8:
		return false
	for value in bench:
		if typeof(value) != TYPE_DICTIONARY:
			return false
		if value.is_empty():
			continue
		if str(value.get("kind", "")) == "chest":
			if not _is_number(value.get("rarity", null)):
				return false
			var rarity := int(value.get("rarity", 0))
			if rarity < 1 or rarity > 5:
				return false
			if value.has("choices") and not _is_string_array(value.get("choices")):
				return false
			continue
		if str(value.get("piece_id", "")) == "":
			return false
		if not _is_number(value.get("star", null)):
			return false
		if not _is_bonuses(value.get("bonuses", {})):
			return false
		if value.has("enhancements") and not _is_enhancements(value.get("enhancements")):
			return false
	return true


static func _apply_bench(player, bench: Variant) -> void:
	player.ensure_bench()
	var values: Array = bench if typeof(bench) == TYPE_ARRAY else []
	for i in player.bench.size():
		var entry: Dictionary = values[i] if i < values.size() and typeof(values[i]) == TYPE_DICTIONARY else {}
		if entry.is_empty():
			player.set_bench_piece(i, "")
			continue
		if str(entry.get("kind", "")) == "chest":
			player.set_bench_chest(
				i, int(entry.get("rarity", 1)), _string_array(entry.get("choices", []))
			)
			continue
		if str(entry.get("piece_id", "")) == "":
			player.set_bench_piece(i, "")
			continue
		player.set_bench_piece(
			i,
			str(entry.get("piece_id", "")),
			maxi(1, int(entry.get("star", 1))),
			entry.get("bonuses", {}),
			entry.get("enhancements", [])
		)


static func _is_string_array(value: Variant) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	var list: Array = value
	if list.size() > 8:
		return false
	for item in list:
		if typeof(item) != TYPE_STRING or str(item) == "":
			return false
	return true


static func _string_array(value: Variant) -> Array:
	var out: Array = []
	if typeof(value) != TYPE_ARRAY:
		return out
	for item in value:
		var text := str(item)
		if text != "":
			out.append(text)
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


static func _is_valid_shop_slots(slots: Variant) -> bool:
	if typeof(slots) != TYPE_ARRAY:
		return false
	for slot in slots:
		if typeof(slot) != TYPE_DICTIONARY:
			return false
		if slot.is_empty():
			continue
		if str(slot.get("piece_id", "")) == "":
			return false
		if not _is_number(slot.get("star", null)):
			return false
	return true


static func _apply_shop_slots(player, slots: Variant) -> void:
	player.shop_slots.clear()
	for slot in slots:
		if typeof(slot) == TYPE_DICTIONARY and not slot.is_empty():
			player.shop_slots.append({
				"piece_id": str(slot.get("piece_id", "")),
				"star": maxi(1, int(slot.get("star", 1))),
			})
		else:
			player.shop_slots.append({})


static func _capture_unit(unit) -> Dictionary:
	return {
		"id": unit.battle_unit_id,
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
		"attack_pattern": unit.attack_pattern,
		"move_pattern": unit.move_pattern,
		"damage_bonus": unit.damage_bonus,
		"damage_reduction": unit.damage_reduction,
		"damage_taken_multiplier": unit.damage_taken_multiplier,
		"crit_chance": unit.crit_chance,
		"crit_multiplier": unit.crit_multiplier,
		"tags": unit.tags.duplicate(),
		"abilities": unit.abilities.duplicate(),
		"alive": unit.is_alive(),
		"acted": unit.has_acted_this_turn,
		"entered": unit.entered_board_this_turn,
		"summoned": unit.summoned_this_turn,
		"cloud_used": unit.cloud_used_this_turn,
	}


static func _is_valid_unit(entry: Variant) -> bool:
	if typeof(entry) != TYPE_DICTIONARY:
		return false
	if str(entry.get("id", "")) == "":
		return false
	if not SIDES.has(str(entry.get("side", ""))):
		return false
	if typeof(entry.get("is_hero", null)) != TYPE_BOOL:
		return false
	if typeof(entry.get("alive", null)) != TYPE_BOOL:
		return false
	var pos = entry.get("pos", null)
	if typeof(pos) != TYPE_DICTIONARY:
		return false
	var col = pos.get("col", null)
	var row = pos.get("row", null)
	if not _is_number(col) or not _is_number(row):
		return false
	if int(col) < 0 or int(row) < 0 or int(col) > 255 or int(row) > 255:
		return false
	for key in UNIT_NUMERIC_FIELDS:
		if not _is_number(entry.get(key, null)):
			return false
	for key in UNIT_FLOAT_FIELDS:
		if not _is_number(entry.get(key, null)):
			return false
	for key in ["tags", "abilities"]:
		if typeof(entry.get(key, null)) != TYPE_ARRAY:
			return false
	if not _is_bonuses(entry.get("bonuses", {})):
		return false
	if not _is_ability_bonuses(entry.get("ability_bonuses", {})):
		return false
	if entry.has("enhancements") and not _is_enhancements(entry.get("enhancements")):
		return false
	if entry.has("cloud_used") and typeof(entry.get("cloud_used")) != TYPE_BOOL:
		return false
	var star_value := int(entry.get("star", 1))
	if star_value < 1 or star_value > 3:
		return false
	return true


static func _apply_unit(info: Dictionary, unit) -> void:
	unit.def_id = str(info.get("def_id", unit.def_id))
	unit.side = str(info.get("side", unit.side))
	unit.faction = str(info.get("faction", unit.faction))
	unit.is_hero = bool(info.get("is_hero", unit.is_hero))

	var pos: Dictionary = info.get("pos", {})
	unit.pos = Vector2i(int(pos.get("col", unit.pos.x)), int(pos.get("row", unit.pos.y)))

	unit.max_hp = maxi(1, int(info.get("max_hp", unit.max_hp)))
	unit.hp = clampi(int(info.get("hp", unit.hp)), 0, unit.max_hp)
	unit.atk = int(info.get("atk", unit.atk))
	unit.mov = maxi(0, int(info.get("mov", unit.mov)))
	unit.rng = maxi(1, int(info.get("rng", unit.rng)))
	unit.rarity = int(info.get("rarity", unit.rarity))
	unit.star = clampi(int(info.get("star", unit.star)), 1, 3)
	var bonuses = info.get("bonuses", {})
	unit.bonuses = bonuses.duplicate(true) if typeof(bonuses) == TYPE_DICTIONARY else {}
	unit.ability_bonuses = {}
	var ability_bonuses = info.get("ability_bonuses", {})
	if typeof(ability_bonuses) == TYPE_DICTIONARY:
		for key in ability_bonuses:
			unit.ability_bonuses[str(key)] = maxi(0, int(ability_bonuses[key]))
	unit.attack_pattern = str(info.get("attack_pattern", unit.attack_pattern))
	unit.move_pattern = str(info.get("move_pattern", unit.move_pattern))
	unit.damage_bonus = float(info.get("damage_bonus", unit.damage_bonus))
	unit.damage_reduction = float(info.get("damage_reduction", unit.damage_reduction))
	unit.damage_taken_multiplier = float(
		info.get("damage_taken_multiplier", unit.damage_taken_multiplier)
	)
	unit.crit_chance = float(info.get("crit_chance", unit.crit_chance))
	unit.crit_multiplier = float(info.get("crit_multiplier", unit.crit_multiplier))

	unit.tags.clear()
	for tag in info.get("tags", []):
		unit.tags.append(str(tag))
	unit.abilities.clear()
	for ability in info.get("abilities", []):
		unit.abilities.append(str(ability))
	unit.set_enhancements(info.get("enhancements", []))

	unit.alive = bool(info.get("alive", unit.hp > 0)) and unit.hp > 0
	unit.has_acted_this_turn = bool(info.get("acted", unit.has_acted_this_turn))
	unit.entered_board_this_turn = bool(info.get("entered", unit.entered_board_this_turn))
	unit.summoned_this_turn = bool(info.get("summoned", unit.summoned_this_turn))
	unit.cloud_used_this_turn = bool(
		info.get("cloud_used", unit.cloud_used_this_turn)
	)


## 按快照里的坐标重建占用表；死掉的英雄仍保留在棋盘上。
static func _rebuild_board(state) -> void:
	state.board.clear()
	for side in SIDES:
		var player = state.get_player(side)
		if player == null:
			continue
		for unit in player.board_units():
			if unit == null:
				continue
			if state.board.is_inside(unit.pos):
				state.board.place(unit.battle_unit_id, unit.pos)


static func _is_bonuses(value: Variant) -> bool:
	if typeof(value) != TYPE_DICTIONARY:
		return false
	for key in value:
		var amount = value[key]
		if typeof(amount) != TYPE_INT and typeof(amount) != TYPE_FLOAT:
			return false
	return true


## 筋斗云强化：非空、不重复的字符串数组。
static func _is_enhancements(value: Variant) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	var seen: Dictionary = {}
	for item in value:
		if typeof(item) != TYPE_STRING or str(item) == "":
			return false
		if seen.has(str(item)):
			return false
		seen[str(item)] = true
		if seen.size() > 32:
			return false
	return true


## 主动技能永久加值：字符串键 → 非负数字。
static func _is_ability_bonuses(value: Variant) -> bool:
	if typeof(value) != TYPE_DICTIONARY:
		return false
	for key in value:
		if typeof(key) != TYPE_STRING and typeof(key) != TYPE_STRING_NAME:
			return false
		if not _is_number(value[key]) or int(value[key]) < 0:
			return false
	return true


static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT
