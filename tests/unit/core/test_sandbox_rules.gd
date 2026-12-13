extends "res://tests/test_case.gd"

## 单机沙盒规则：任意一方/任意空格、绕过上限与部署区、星级、立即行动、
## 移除/清空、非沙盒与待处理状态拒绝。核心不依赖 UI。

const MatchStateScript = preload("res://core/model/match_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const SandboxRulesScript = preload("res://core/rules/sandbox_rules.gd")


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


func _piece_def(piece_id: String, rarity := 1, traits: Array = []) -> Dictionary:
	return {
		"id": piece_id,
		"rarity": rarity,
		"is_hero": false,
		"stats": {"hp": 70, "atk": 12, "mov": 3, "rng": 1},
		"traits": traits,
	}


func _pieces() -> Dictionary:
	return {
		"ink_blade": _piece_def("ink_blade", 1),
		"ink_dragon": _piece_def("ink_dragon", 5),
		"monkey_king": _piece_def("monkey_king", 1, ["first_strike"]),
	}


func _state(sandbox := true):
	var state = MatchStateScript.new()
	var ok: bool = state.setup(
		{
			"first_side": "player",
			"max_rounds": 5,
			"heroes": {"player": "h_p", "enemy": "h_e"},
			"board_piece_cap": {"base": 0, "bench_unlock_order": [], "bench_unlock_costs": []},
		},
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
	if sandbox:
		state.match_mode = "sandbox"
	MatchFlowScript.start_match(state)
	return state


func test_spawns_any_side_and_cell_bypassing_cap_and_deployment() -> void:
	var state = _state()
	var player_piece: Dictionary = SandboxRulesScript.spawn_piece(
		state, "player", Vector2i(0, 0), "ink_blade", 1, _pieces()
	)
	assert_true(bool(player_piece.get("ok", false)), "player piece on enemy half")
	var enemy_piece: Dictionary = SandboxRulesScript.spawn_piece(
		state, "enemy", Vector2i(7, 7), "ink_dragon", 1, _pieces()
	)
	assert_true(bool(enemy_piece.get("ok", false)), "enemy piece on player half")
	assert_eq(state.board.unit_at(Vector2i(0, 0)), str(player_piece["unit_id"]), "board holds player piece")
	assert_eq(state.board.unit_at(Vector2i(7, 7)), str(enemy_piece["unit_id"]), "board holds enemy piece")
	assert_eq(state.get_player("player").board_piece_count(), 1, "cap 0 was bypassed")
	assert_eq(state.get_player("enemy").board_piece_count(), 1, "enemy cap bypassed")


func test_star_scaling_applies_to_sandbox_piece() -> void:
	var state = _state()
	var result: Dictionary = SandboxRulesScript.spawn_piece(
		state, "player", Vector2i(4, 6), "ink_blade", 3, _pieces()
	)
	assert_true(bool(result.get("ok", false)), "spawn 3 star")
	var unit = state.find_unit(str(result["unit_id"]))
	assert_eq(int(unit.star), 3, "star recorded")
	assert_eq(int(unit.max_hp), 280, "3 star hp x4")
	assert_eq(int(unit.atk), 48, "3 star atk x4")


func test_immediate_action_skips_summoning_sickness() -> void:
	var state = _state()
	var sick: Dictionary = SandboxRulesScript.spawn_piece(
		state, "player", Vector2i(4, 6), "ink_blade", 1, _pieces(), false
	)
	var sick_unit = state.find_unit(str(sick["unit_id"]))
	assert_true(bool(sick_unit.entered_board_this_turn), "normal spawn is sick")
	assert_true(bool(sick_unit.summoned_this_turn), "normal spawn is summoned")

	var ready: Dictionary = SandboxRulesScript.spawn_piece(
		state, "player", Vector2i(5, 6), "ink_blade", 1, _pieces(), true
	)
	var ready_unit = state.find_unit(str(ready["unit_id"]))
	assert_false(bool(ready_unit.entered_board_this_turn), "immediate spawn is ready")
	assert_false(bool(ready_unit.summoned_this_turn), "immediate spawn not summoned")


func test_first_strike_spawn_is_ready_even_without_immediate_toggle() -> void:
	var state = _state()
	var spawned: Dictionary = SandboxRulesScript.spawn_piece(
		state, "player", Vector2i(4, 6), "monkey_king", 1, _pieces(), false
	)
	assert_true(bool(spawned.get("ok", false)), "spawn first strike piece")
	var unit = state.find_unit(str(spawned["unit_id"]))
	assert_true(bool(unit.summoned_this_turn), "still summoned")
	assert_false(bool(unit.entered_board_this_turn), "first strike ignores summoning sickness")


func test_rejects_non_sandbox_occupied_bounds_and_heroes() -> void:
	var standard = _state(false)
	var rejected: Dictionary = SandboxRulesScript.spawn_piece(
		standard, "player", Vector2i(4, 6), "ink_blade", 1, _pieces()
	)
	assert_false(bool(rejected.get("ok", false)), "standard mode rejected")
	assert_eq(str(rejected.get("error_code", "")), SandboxRulesScript.ERR_NOT_SANDBOX, "not sandbox code")

	var state = _state()
	SandboxRulesScript.spawn_piece(state, "player", Vector2i(4, 6), "ink_blade", 1, _pieces())
	assert_eq(
		str(SandboxRulesScript.spawn_piece(
			state, "enemy", Vector2i(4, 6), "ink_blade", 1, _pieces()
		).get("error_code", "")),
		SandboxRulesScript.ERR_OCCUPIED,
		"occupied cell"
	)
	assert_eq(
		str(SandboxRulesScript.spawn_piece(
			state, "player", Vector2i(8, 8), "ink_blade", 1, _pieces()
		).get("error_code", "")),
		SandboxRulesScript.ERR_INVALID_CELL,
		"out of bounds"
	)
	assert_eq(
		str(SandboxRulesScript.spawn_piece(
			state, "player", Vector2i(5, 6), "missing_piece", 1, _pieces()
		).get("error_code", "")),
		SandboxRulesScript.ERR_UNKNOWN_PIECE,
		"unknown piece"
	)
	assert_eq(
		str(SandboxRulesScript.spawn_piece(
			state, "player", Vector2i(5, 6), "h_p", 1, {"h_p": _hero_def()}
		).get("error_code", "")),
		SandboxRulesScript.ERR_HERO_NOT_EDITABLE,
		"hero rejected"
	)


func test_pending_merge_blocks_spawn() -> void:
	var state = _state()
	state.pending_merge = {"side": "player", "piece_id": "ink_blade", "star": 2}
	var result: Dictionary = SandboxRulesScript.spawn_piece(
		state, "player", Vector2i(4, 6), "ink_blade", 1, _pieces()
	)
	assert_false(bool(result.get("ok", false)), "pending merge blocks")
	assert_eq(str(result.get("error_code", "")), SandboxRulesScript.ERR_PENDING_MERGE, "merge code")


func test_clear_removes_normal_pieces_and_bench_but_keeps_heroes() -> void:
	var state = _state()
	SandboxRulesScript.spawn_piece(state, "player", Vector2i(4, 6), "ink_blade", 1, _pieces())
	SandboxRulesScript.spawn_piece(state, "enemy", Vector2i(3, 1), "ink_dragon", 2, _pieces())
	state.get_player("player").set_bench_piece(0, "ink_blade", 1)
	var result: Dictionary = SandboxRulesScript.clear_units(state)
	assert_true(bool(result.get("ok", false)), "clear ok")
	assert_eq(int(result.get("removed", 0)), 2, "two normal pieces removed")
	assert_true(state.find_unit("player_hero") != null, "player hero kept")
	assert_true(state.find_unit("enemy_hero") != null, "enemy hero kept")
	assert_true(state.get_player("player").is_bench_empty(0), "bench cleared")
	assert_eq(state.get_player("player").board_piece_count(), 0, "no normal pieces left")
