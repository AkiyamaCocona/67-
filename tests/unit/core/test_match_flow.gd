extends "res://tests/test_case.gd"

const MatchStateScript = preload("res://core/model/match_state.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")


func _hero_def(id: String) -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"stats": {"hp": 30, "atk": 1, "def": 0, "res": 0, "spd": 1, "mov": 1, "rng": 1},
	}


func _unit_def() -> Dictionary:
	return {
		"rarity": 1,
		"stats": {"hp": 10, "atk": 1, "def": 0, "res": 0, "spd": 1, "mov": 1, "rng": 1},
	}


func _state(max_rounds := 30):
	var state = MatchStateScript.new()
	var ok: bool = state.setup(
		{"first_side": "player", "max_rounds": max_rounds, "heroes": {"player": "h_p", "enemy": "h_e"}},
		{"h_p": _hero_def("h_p"), "h_e": _hero_def("h_e")},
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
	_add_unit(state, "p_unit", "player", Vector2i(1, 6))
	_add_unit(state, "e_unit", "enemy", Vector2i(6, 1))
	return state


func _add_unit(state, id: String, side: String, pos: Vector2i) -> void:
	var unit = BattleUnitScript.new()
	unit.setup_from_data(id, id, _unit_def(), side, pos)
	state.get_player(side).add_unit(unit)
	state.board.place(id, pos)


func test_start_match_enters_actions() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	assert_eq(state.phase, MatchFlowScript.PHASE_TURN_ACTIONS)
	assert_eq(state.active_side, "player")
	assert_eq(state.round, 1)


func test_end_turn_switches_side_then_round() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)

	var first: Dictionary = MatchFlowScript.end_turn(state, "player")
	assert_true(first.ok)
	assert_eq(state.active_side, "enemy")
	assert_eq(state.round, 1)

	var second: Dictionary = MatchFlowScript.end_turn(state, "enemy")
	assert_true(second.ok)
	assert_eq(state.active_side, "player")
	assert_eq(state.round, 2)


func test_wrong_side_is_rejected() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)

	var result: Dictionary = MatchFlowScript.end_turn(state, "enemy")
	assert_false(result.ok)
	assert_eq(result.error_code, "ERR_NOT_YOUR_TURN")
	assert_eq(state.active_side, "player")


func test_units_reset_on_their_turn() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var unit = state.find_unit("p_unit")
	unit.mark_acted()

	MatchFlowScript.end_turn(state, "player")
	MatchFlowScript.end_turn(state, "enemy")

	assert_eq(state.round, 2)
	assert_eq(state.active_side, "player")
	assert_false(unit.has_acted_this_turn)


func test_hero_death_ends_match() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	state.get_hero("enemy").take_damage(999)

	var result: Dictionary = MatchFlowScript.end_turn(state, "player")
	assert_true(result.ok)
	assert_eq(state.winner, "player")
	assert_eq(state.phase, MatchFlowScript.PHASE_MATCH_END)


func test_both_heroes_dead_is_draw() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	state.get_hero("player").take_damage(999)
	state.get_hero("enemy").take_damage(999)

	var result: Dictionary = MatchFlowScript.end_turn(state, "player")
	assert_true(result.ok)
	assert_eq(state.winner, "draw")
	assert_eq(state.phase, MatchFlowScript.PHASE_MATCH_END)


func test_30_rounds_is_draw() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var result: Dictionary = {}
	for i in 60:
		result = MatchFlowScript.end_turn(state, state.active_side)
		if not result.ok:
			break

	assert_eq(state.winner, "draw")
	assert_eq(state.round, 30)
	assert_eq(state.phase, MatchFlowScript.PHASE_MATCH_END)


func test_max_rounds_from_match_data() -> void:
	var state = _state(5)
	MatchFlowScript.start_match(state)
	var result: Dictionary = {}
	for i in 20:
		result = MatchFlowScript.end_turn(state, state.active_side)
		if not result.ok:
			break

	assert_eq(state.winner, "draw")
	assert_eq(state.round, 5)
	assert_eq(state.max_rounds, 5)


func test_normal_unit_death_removed() -> void:
	var state = _state()
	var unit = state.find_unit("e_unit")
	unit.take_damage(999)
	MatchFlowScript.resolve_deaths(state)

	assert_eq(state.get_player("enemy").get_unit("e_unit"), null)
	assert_eq(state.board.unit_at(Vector2i(6, 1)), "")


func test_can_end_turn_checks_side_and_phase() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	assert_true(MatchFlowScript.can_end_turn(state, "player"))
	assert_false(MatchFlowScript.can_end_turn(state, "enemy"))
