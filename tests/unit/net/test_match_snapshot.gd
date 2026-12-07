extends "res://tests/test_case.gd"

const MatchStateScript = preload("res://core/model/match_state.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const SnapshotScript = preload("res://core/net/match_snapshot.gd")


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"stats": {"hp": 30, "atk": 1, "def": 0, "res": 0, "spd": 1, "mov": 1, "rng": 1},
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

	var snapshot := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(snapshot), "gold snapshot is valid")
	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply gold snapshot")
	assert_eq(mirror.get_player("player").gold, 7, "player gold copied")
	assert_eq(mirror.get_player("player").own_turn_index, 3, "player turn index copied")
	assert_eq(mirror.get_player("enemy").gold, 2, "enemy gold copied")
	assert_eq(mirror.get_player("enemy").own_turn_index, 1, "enemy turn index copied")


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


func test_non_hero_unit_is_created_and_removed() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var unit = BattleUnitScript.new()
	unit.setup_from_data("p_blade", "ink_blade", {
		"stats": {"hp": 70, "atk": 12, "def": 3, "res": 3, "spd": 6, "mov": 3, "rng": 1},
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
	bad_players["players"] = {"player": {"gold": "many", "own_turn_index": 1}}
	assert_false(SnapshotScript.is_valid(bad_players), "gold must be numeric")

	assert_false(SnapshotScript.is_valid({}), "empty snapshot")
