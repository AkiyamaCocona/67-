extends "res://tests/test_case.gd"

const MatchStateScript = preload("res://core/model/match_state.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const SnapshotScript = preload("res://core/net/match_snapshot.gd")


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"stats": {"hp": 30, "atk": 1, "spd": 1, "mov": 1, "rng": 1},
	}


func _state(max_rounds := 5):
	var state = MatchStateScript.new()
	var ok: bool = state.setup(
		{"first_side": "player", "max_rounds": max_rounds, "heroes": {"player": "h_p", "enemy": "h_e"}},
		{"h_p": _hero_def(), "h_e": _hero_def()},
		{
			"cols": 8,
			"rows": 8,
			"hero_start": {
				"player": {"col": 3, "row": 7},
				"enemy": {"col": 4, "row": 0},
			},
		}
	)
	assert_true(ok, "state setup")
	return state


func test_roundtrip_keeps_turn_state() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	MatchFlowScript.end_turn(state, "player")

	var snapshot := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(snapshot), "captured snapshot is valid")

	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply snapshot")
	assert_eq(mirror.round, 1, "round")
	assert_eq(mirror.max_rounds, 5, "max_rounds")
	assert_eq(mirror.active_side, "enemy", "active_side")
	assert_eq(mirror.phase, MatchFlowScript.PHASE_TURN_ACTIONS, "phase")
	assert_eq(mirror.winner, "", "winner")


func test_hero_state_is_copied() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	state.get_hero("player").take_damage(7)
	state.get_hero("enemy").take_damage(999)

	var snapshot := SnapshotScript.capture(state)
	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply snapshot")

	var player_hero = mirror.get_hero("player")
	var enemy_hero = mirror.get_hero("enemy")
	assert_eq(player_hero.hp, 23, "player hero hp")
	assert_true(player_hero.is_alive(), "player hero alive")
	assert_false(enemy_hero.is_alive(), "enemy hero dead")
	assert_true(bool(mirror.hero_dead.get("enemy", false)), "enemy hero_dead flag")


func test_gold_and_turn_index_are_copied() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	state.get_player("player").gold = 7
	state.get_player("player").own_turn_index = 3
	state.get_player("enemy").gold = 2
	state.get_player("enemy").own_turn_index = 1
	state.get_player("player").shop_level = 3
	state.get_player("player").shop_upgrade_discount = 2
	state.get_player("enemy").shop_level = 2
	state.get_player("enemy").shop_upgrade_discount = 4

	var snapshot := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(snapshot), "gold snapshot is valid")
	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply gold snapshot")
	assert_eq(mirror.get_player("player").gold, 7, "player gold copied")
	assert_eq(mirror.get_player("player").own_turn_index, 3, "player turn index copied")
	assert_eq(mirror.get_player("enemy").gold, 2, "enemy gold copied")
	assert_eq(mirror.get_player("enemy").own_turn_index, 1, "enemy turn index copied")
	assert_eq(mirror.get_player("player").shop_level, 3, "player shop level copied")
	assert_eq(mirror.get_player("player").shop_upgrade_discount, 2, "player shop discount copied")
	assert_eq(mirror.get_player("enemy").shop_level, 2, "enemy shop level copied")
	assert_eq(mirror.get_player("enemy").shop_upgrade_discount, 4, "enemy shop discount copied")


func test_match_end_state_is_copied() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	state.get_hero("enemy").take_damage(999)
	MatchFlowScript.end_turn(state, "player")

	var snapshot := SnapshotScript.capture(state)
	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply snapshot")
	assert_eq(mirror.winner, "player", "winner")
	assert_eq(mirror.phase, MatchFlowScript.PHASE_MATCH_END, "phase")


func test_unit_positions_and_action_state_are_copied() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var hero = state.get_hero("player")
	var from_cell: Vector2i = hero.pos
	var to_cell := Vector2i(3, 6)
	assert_true(state.board.move(from_cell, to_cell), "move hero on host board")
	hero.pos = to_cell
	hero.mark_acted()

	var snapshot := SnapshotScript.capture(state)
	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply movement snapshot")

	var mirror_hero = mirror.get_hero("player")
	assert_eq(mirror_hero.pos, to_cell, "hero position copied")
	assert_true(mirror_hero.has_acted_this_turn, "hero acted flag copied")
	assert_eq(mirror.board.unit_at(from_cell), "", "old cell empty")
	assert_eq(mirror.board.unit_at(to_cell), "player_hero", "new cell occupied")


func test_shop_slots_are_private_per_viewer() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var player = state.get_player("player")
	var enemy = state.get_player("enemy")
	player.shop_slots = [
		{"piece_id": "ink_blade", "star": 1},
		{},
		{},
		{},
		{},
	]
	player.shop_locked = true
	enemy.shop_slots = [
		{"piece_id": "jade_spirit", "star": 1},
		{},
		{},
		{},
		{},
	]

	var player_snapshot := SnapshotScript.capture(state, "player")
	assert_true(SnapshotScript.is_valid(player_snapshot), "player snapshot valid")
	var player_info: Dictionary = player_snapshot.get("players", {}).get("player", {})
	var enemy_info: Dictionary = player_snapshot.get("players", {}).get("enemy", {})
	assert_true(player_info.has("shop_slots"), "viewer keeps own shop slots")
	assert_false(enemy_info.has("shop_slots"), "opponent shop slots are hidden")
	assert_true(bool(player_info.get("shop_locked", false)), "viewer lock copied")
	assert_false(player_snapshot.has("shop_pool_remaining"), "online snapshot hides pool counts")

	var mirror = _state()
	assert_true(SnapshotScript.apply(player_snapshot, mirror), "apply player snapshot")
	assert_eq(
		str(mirror.get_player("player").shop_slots[0].get("piece_id", "")),
		"ink_blade",
		"own shop copied"
	)
	assert_true(mirror.get_player("player").shop_locked, "own lock copied")
	assert_eq(mirror.get_player("enemy").shop_slots.size(), 0, "opponent slots cleared")

	var enemy_snapshot := SnapshotScript.capture(state, "enemy")
	var enemy_view: Dictionary = enemy_snapshot.get("players", {}).get("enemy", {})
	assert_true(enemy_view.has("shop_slots"), "enemy viewer keeps own shop slots")
	assert_false(
		(enemy_snapshot.get("players", {}).get("player", {}) as Dictionary).has("shop_slots"),
		"enemy must not see player shop"
	)


func test_bench_is_public_and_copied() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var player = state.get_player("player")
	player.set_bench_piece(0, "ink_blade", 1)
	player.set_bench_piece(3, "jade_spirit", 1)

	var snapshot := SnapshotScript.capture(state, "player")
	assert_true(SnapshotScript.is_valid(snapshot), "bench snapshot valid")
	var player_info: Dictionary = snapshot.get("players", {}).get("player", {})
	var enemy_info: Dictionary = snapshot.get("players", {}).get("enemy", {})
	assert_eq((player_info.get("bench", []) as Array).size(), 8, "bench array has eight slots")
	var bench_entry: Dictionary = player_info.get("bench", [])[0]
	assert_eq(str(bench_entry.get("piece_id", "")), "ink_blade", "player bench is captured")
	assert_eq(int(bench_entry.get("star", 0)), 1, "bench star is captured")
	assert_true(enemy_info.has("bench"), "opponent bench is public")

	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply bench snapshot")
	assert_eq(mirror.get_player("player").bench_piece(3), "jade_spirit", "bench copied to client")
	assert_eq(mirror.get_player("player").bench_star(3), 1, "bench star copied to client")
	assert_eq(mirror.get_player("player").bench_piece(1), "", "empty bench slot stays empty")


func test_chest_bench_and_choices_are_copied_per_viewer() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var player = state.get_player("player")
	player.set_bench_chest(0, 3)
	player.set_bench_chest(1, 4, ["ink_blade", "jade_spirit"])
	state.pending_chest = {"side": "player", "index": 1}

	var own_snapshot := SnapshotScript.capture(state, "player")
	assert_true(SnapshotScript.is_valid(own_snapshot), "own chest snapshot valid")
	var own_bench: Array = own_snapshot.get("players", {}).get("player", {}).get("bench", [])
	assert_eq(str((own_bench[0] as Dictionary).get("kind", "")), "chest", "chest kind captured")
	assert_eq(int((own_bench[0] as Dictionary).get("rarity", 0)), 3, "chest rarity captured")
	assert_eq((own_bench[1] as Dictionary).get("choices", []), ["ink_blade", "jade_spirit"], "owner sees choices")
	assert_eq(
		int((own_snapshot.get("pending_chest", {}) as Dictionary).get("index", -1)),
		1,
		"pending chest index"
	)

	var opponent_snapshot := SnapshotScript.capture(state, "enemy")
	var enemy_bench: Array = opponent_snapshot.get("players", {}).get("player", {}).get("bench", [])
	assert_eq(str((enemy_bench[1] as Dictionary).get("kind", "")), "chest", "opponent sees chest body")
	assert_false((enemy_bench[1] as Dictionary).has("choices"), "opponent cannot see choices")

	var mirror = _state()
	assert_true(SnapshotScript.apply(own_snapshot, mirror), "apply chest snapshot")
	var mirror_player = mirror.get_player("player")
	assert_true(mirror_player.bench_is_chest(0), "chest applied")
	assert_eq(mirror_player.bench_chest_rarity(0), 3, "chest rarity applied")
	assert_eq(mirror_player.bench_chest_choices(1), ["ink_blade", "jade_spirit"], "choices applied")
	assert_true(mirror.is_pending_chest(), "pending chest applied")
	assert_eq(mirror.pending_chest_index(), 1, "pending chest index applied")


func test_shop_pool_remaining_is_debug_only() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	state.shop_pool.order.clear()
	state.shop_pool.order.append("ink_blade")
	state.shop_pool.initial = {"ink_blade": 21}
	state.shop_pool.remaining = {"ink_blade": 3}

	var debug_snapshot := SnapshotScript.capture(state)
	assert_true(debug_snapshot.has("shop_pool_remaining"), "debug snapshot carries remaining")
	assert_true(SnapshotScript.is_valid(debug_snapshot), "debug snapshot valid")
	assert_eq(bool(debug_snapshot.get("shop_sold_out", {}).get("ink_blade", true)), false, "not sold out")

	var mirror = _state()
	assert_true(SnapshotScript.apply(debug_snapshot, mirror), "apply debug snapshot")
	assert_eq(int(mirror.shop_pool.remaining.get("ink_blade", 0)), 3, "remaining copied")


func test_non_hero_unit_is_created_and_removed() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var unit = BattleUnitScript.new()
	unit.setup_from_data("p_blade", "ink_blade", {
		"stats": {"hp": 70, "atk": 12, "spd": 6, "mov": 3, "rng": 1},
		"rarity": 1,
	}, "player", Vector2i(2, 6))
	state.get_player("player").add_unit(unit)
	assert_true(state.board.place(unit.battle_unit_id, unit.pos), "place normal unit")

	var snapshot := SnapshotScript.capture(state)
	assert_eq(snapshot.get("units", []).size(), 3, "snapshot carries every unit")
	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply unit snapshot")

	var copied = mirror.find_unit("p_blade")
	assert_true(copied != null, "normal unit recreated on client")
	if copied != null:
		assert_eq(copied.def_id, "ink_blade")
		assert_eq(copied.max_hp, 70)
		assert_eq(copied.atk, 12)
		assert_eq(copied.pos, Vector2i(2, 6))
		assert_eq(mirror.board.unit_at(Vector2i(2, 6)), "p_blade")

	state.board.remove_at(unit.pos)
	state.get_player("player").remove_unit(unit.battle_unit_id)
	snapshot = SnapshotScript.capture(state)
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply removal snapshot")
	assert_true(mirror.find_unit("p_blade") == null, "removed unit deleted on client")
	assert_eq(mirror.board.unit_at(Vector2i(2, 6)), "", "removed unit cell cleared")


func test_star_bonuses_and_pending_merge_are_copied() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var player = state.get_player("player")
	var unit = BattleUnitScript.new()
	unit.setup_from_data("p_star", "ink_blade", {
		"stats": {"hp": 140, "atk": 24, "spd": 6, "mov": 3, "rng": 1},
		"rarity": 1,
	}, "player", Vector2i(2, 6), 2, {"hp": 10, "atk": 5})
	player.add_unit(unit)
	assert_true(state.board.place(unit.battle_unit_id, unit.pos), "place starred unit")
	player.set_bench_piece(4, "ink_blade", 2, {"hp": 10, "atk": 5})
	state.pending_merge = {
		"side": "player",
		"piece_id": "ink_blade",
		"star": 2,
		"bonuses": {"hp": 10, "atk": 5},
	}
	state.merge_seq = 3
	state.merge_events = [{
		"side": "player",
		"piece_id": "ink_blade",
		"to_star": 2,
		"kind": "bench",
		"index": 4,
		"sources": [{"kind": "bench", "index": 0, "star": 1}],
	}]

	var snapshot := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(snapshot), "star snapshot valid")
	var unit_info: Dictionary = {}
	for info in snapshot.get("units", []):
		if str(info.get("id", "")) == "p_star":
			unit_info = info
			break
	assert_eq(int(unit_info.get("star", 0)), 2, "unit star captured")
	assert_eq(int((unit_info.get("bonuses", {}) as Dictionary).get("hp", 0)), 10, "unit bonuses captured")
	var pending: Dictionary = snapshot.get("pending_merge", {})
	assert_eq(str(pending.get("piece_id", "")), "ink_blade", "pending piece captured")
	assert_eq(int(snapshot.get("merge_seq", 0)), 3, "merge seq captured")
	assert_eq((snapshot.get("merge_events", []) as Array).size(), 1, "merge events captured")

	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply star snapshot")
	var copied = mirror.find_unit("p_star")
	if copied != null:
		assert_eq(int(copied.star), 2, "unit star copied")
		assert_eq(int(copied.bonuses.get("hp", 0)), 10, "unit bonuses copied")
	assert_eq(mirror.get_player("player").bench_star(4), 2, "bench star copied")
	assert_true(mirror.is_pending_merge(), "pending merge copied")
	assert_eq(int(mirror.pending_merge.get("star", 0)), 2, "pending star copied")
	assert_eq(int(mirror.merge_seq), 3, "merge seq copied")
	assert_eq(mirror.merge_events.size(), 1, "merge events copied")


func test_invalid_snapshot_rejected() -> void:
	var mirror = _state()
	var bad_format := SnapshotScript.capture(mirror)
	bad_format["format"] = 999
	assert_false(SnapshotScript.is_valid(bad_format), "wrong format")
	assert_false(SnapshotScript.apply(bad_format, mirror), "wrong format apply")

	var bad_side := SnapshotScript.capture(mirror)
	bad_side["active_side"] = "nobody"
	assert_false(SnapshotScript.is_valid(bad_side), "wrong side")

	var bad_round := SnapshotScript.capture(mirror)
	bad_round["round"] = 0
	assert_false(SnapshotScript.is_valid(bad_round), "round must be >= 1")

	var bad_players := SnapshotScript.capture(mirror)
	bad_players["players"] = {
		"player": {"gold": "many", "own_turn_index": 1, "shop_level": 1, "shop_upgrade_discount": 0},
	}
	assert_false(SnapshotScript.is_valid(bad_players), "gold must be numeric")

	var bad_shop := SnapshotScript.capture(mirror)
	bad_shop["players"]["player"]["shop_level"] = "star"
	assert_false(SnapshotScript.is_valid(bad_shop), "shop level must be numeric")

	assert_false(SnapshotScript.is_valid({}), "empty snapshot")
