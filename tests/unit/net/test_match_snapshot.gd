extends "res://tests/test_case.gd"

const MatchStateScript = preload("res://core/model/match_state.gd")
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

	assert_false(SnapshotScript.is_valid({}), "empty snapshot")
