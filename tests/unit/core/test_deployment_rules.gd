extends "res://tests/test_case.gd"

## 购买/部署规则：金币、商店格清空、友方区域、备战席、召唤失调、下一回合恢复行动。
## 这些是 2026-12-07 用户确认的拖拽规则，核心不依赖 UI。

const MatchStateScript = preload("res://core/model/match_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const DeploymentRulesScript = preload("res://core/rules/deployment_rules.gd")
const ActionRulesScript = preload("res://core/rules/action_rules.gd")


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


func _piece_def(
	piece_id: String, rarity := 1, cost := 3, traits: Array = [],
	abilities: Array = ["basic_attack"]
) -> Dictionary:
	return {
		"id": piece_id,
		"rarity": rarity,
		"cost": cost,
		"is_hero": false,
		"flags": {"shop_eligible": true},
		"stats": {"hp": 70, "atk": 12, "mov": 3, "rng": 1},
		"traits": traits,
		"abilities": abilities,
	}


func _pieces() -> Dictionary:
	return {
		"ink_blade": _piece_def("ink_blade", 1, 3, [], ["basic_attack", "ink_veil"]),
		"jade_spirit": _piece_def("jade_spirit", 2),
		"ink_dragon": _piece_def("ink_dragon", 5),
		"monkey_king": _piece_def("monkey_king", 1, 3, ["first_strike"]),
	}


func _state():
	var state = MatchStateScript.new()
	var ok: bool = state.setup(
		{"first_side": "player", "max_rounds": 5, "heroes": {"player": "h_p", "enemy": "h_e"}},
		{"h_p": _hero_def(), "h_e": _hero_def()},
		{
			"cols": 8,
			"rows": 8,
			"deployment": {
				"player": {"rows": [6, 7]},
				"enemy": {"rows": [0, 1]},
			},
			"hero_start": {
				"player": {"col": 3, "row": 7},
				"enemy": {"col": 4, "row": 0},
			},
		}
	)
	assert_true(ok, "state setup")
	MatchFlowScript.start_match(state)
	var player = state.get_player("player")
	player.gold = 30
	player.shop_slots = [
		{"piece_id": "ink_blade", "star": 1},
		{"piece_id": "jade_spirit", "star": 1},
		{"piece_id": "ink_dragon", "star": 1},
		{},
		{},
	]
	return state


func test_friendly_zone_is_bottom_two_rows() -> void:
	var state = _state()
	assert_eq(state.deployment_rows("player"), Vector2i(6, 7), "player friendly rows")
	assert_eq(state.deployment_rows("enemy"), Vector2i(0, 1), "enemy friendly rows")
	assert_true(state.is_friendly_cell("player", Vector2i(0, 6)), "row 6 is friendly")
	assert_true(state.is_friendly_cell("player", Vector2i(7, 7)), "row 7 is friendly")
	assert_false(state.is_friendly_cell("player", Vector2i(0, 5)), "row 5 is not friendly")
	assert_false(state.is_friendly_cell("player", Vector2i(0, 0)), "enemy zone is not friendly")
	assert_eq(state.friendly_cells("player").size(), 16, "2 rows x 8 cols")


func test_buy_to_board_costs_gold_and_clears_slot() -> void:
	var state = _state()
	var player = state.get_player("player")
	var result: Dictionary = DeploymentRulesScript.buy_from_shop(
		state, "player", 0, {"kind": "board", "cell": Vector2i(1, 7)}, _pieces()
	)
	assert_true(bool(result.ok), "buy should succeed: %s" % str(result.get("error_code", "")))
	assert_eq(int(player.gold), 27, "3 gold spent")
	assert_eq(player.shop_slots[0], {}, "purchased slot becomes empty")
	assert_eq(int(player.shop_owned.get("ink_blade", 0)), 1, "owned count tracks purchase")
	assert_eq(str(result["unit_id"]), "player_ink_blade_1", "deterministic unit id")
	assert_eq(state.board.unit_at(Vector2i(1, 7)), "player_ink_blade_1", "unit placed on board")

	var unit = state.find_unit("player_ink_blade_1")
	assert_true(unit != null, "unit exists")
	assert_true(unit.entered_board_this_turn, "summoning sickness flag")
	assert_false(ActionRulesScript.can_act(unit), "new unit cannot act this turn")


func test_deploy_applies_huoyan_truesight_trait() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.set_bench_piece(0, "monkey_king", 1, {}, ["monkey_enhance_huoyan"])
	var abilities := {
		"monkey_enhance_huoyan": {
			"id": "monkey_enhance_huoyan",
			"type": "enhancement",
			"effects": [{"type": "truesight"}],
		},
	}
	var result: Dictionary = DeploymentRulesScript.deploy_from_bench(
		state, "player", 0, Vector2i(4, 7), _pieces(), {}, abilities
	)
	assert_true(bool(result.ok), "deploy should succeed")
	var unit = state.find_unit(str(result.get("unit_id", "")))
	assert_true(unit != null, "unit exists")
	assert_true(unit.has_trait("truesight"), "enhancement trait applied on deploy")


func test_buy_to_bench_does_not_create_unit() -> void:
	var state = _state()
	var player = state.get_player("player")
	var result: Dictionary = DeploymentRulesScript.buy_from_shop(
		state, "player", 1, {"kind": "bench", "index": 0}, _pieces()
	)
	assert_true(bool(result.ok), "bench buy should succeed")
	assert_eq(player.bench_piece(0), "jade_spirit", "bench keeps piece id")
	assert_eq(int(player.gold), 27, "gold spent")
	assert_true(state.find_unit("player_jade_spirit_1") == null, "bench piece is not a unit yet")


func test_deploy_from_bench_creates_sick_unit() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.set_bench_piece(0, "jade_spirit", 1)
	var result: Dictionary = DeploymentRulesScript.deploy_from_bench(
		state, "player", 0, Vector2i(2, 6), _pieces()
	)
	assert_true(bool(result.ok), "deploy should succeed: %s" % str(result.get("error_code", "")))
	assert_eq(player.bench_piece(0), "", "bench slot cleared")
	assert_eq(state.board.unit_at(Vector2i(2, 6)), "player_jade_spirit_1")
	var unit = state.find_unit("player_jade_spirit_1")
	assert_true(unit.entered_board_this_turn, "deployed unit is summoning sick")


func test_deploy_applies_on_deploy_stealth() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.set_bench_piece(0, "ink_blade", 1)
	var abilities := {
		"ink_veil": {
			"id": "ink_veil",
			"type": "passive",
			"trigger": "on_deploy",
			"effects": [{"type": "stealth", "own_turns": 1, "enemy_turns": 1}],
		}
	}
	var result: Dictionary = DeploymentRulesScript.deploy_from_bench(
		state, "player", 0, Vector2i(2, 6), _pieces(), {}, abilities
	)
	assert_true(bool(result.ok), "deploy should succeed")
	var unit = state.find_unit(str(result.get("unit_id", "")))
	assert_true(unit != null, "unit exists")
	assert_eq(unit.stealth_half_turns, 2, "on deploy stealth: 1 own + 1 enemy")


func test_first_strike_deploy_can_act_immediately() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.set_bench_piece(0, "monkey_king", 1)
	var result: Dictionary = DeploymentRulesScript.deploy_from_bench(
		state, "player", 0, Vector2i(2, 6), _pieces()
	)
	assert_true(bool(result.ok), "deploy first strike: %s" % str(result.get("error_code", "")))
	var unit = state.find_unit(str(result.get("unit_id", "")))
	assert_true(unit != null, "unit exists")
	assert_true(unit.summoned_this_turn, "still summoned this turn")
	assert_false(unit.entered_board_this_turn, "first strike ignores summoning sickness")
	assert_true(ActionRulesScript.can_act(unit), "first strike unit can act on deploy turn")


func test_rejects_invalid_placement() -> void:
	var state = _state()
	var player = state.get_player("player")

	var middle: Dictionary = DeploymentRulesScript.buy_from_shop(
		state, "player", 0, {"kind": "board", "cell": Vector2i(4, 4)}, _pieces()
	)
	assert_false(bool(middle.ok), "middle of the board is outside the friendly zone")
	assert_eq(int(player.gold), 30, "rejected purchase costs nothing")

	var hero_cell: Dictionary = DeploymentRulesScript.buy_from_shop(
		state, "player", 0, {"kind": "board", "cell": Vector2i(3, 7)}, _pieces()
	)
	assert_false(bool(hero_cell.ok), "occupied hero cell is rejected")

	player.shop_slots[0] = {"piece_id": "ink_blade", "star": 1}
	player.gold = 2
	var poor: Dictionary = DeploymentRulesScript.buy_from_shop(
		state, "player", 0, {"kind": "board", "cell": Vector2i(1, 7)}, _pieces()
	)
	assert_eq(str(poor.get("error_code", "")), DeploymentRulesScript.ERR_NOT_ENOUGH_GOLD, "gold check")


func test_bench_full_rejects_shop_drop() -> void:
	var state = _state()
	var player = state.get_player("player")
	for i in player.bench.size():
		player.set_bench_piece(i, "ink_blade", 1)
	var result: Dictionary = DeploymentRulesScript.buy_from_shop(
		state, "player", 0, {"kind": "bench", "index": 0}, _pieces()
	)
	assert_eq(str(result.get("error_code", "")), DeploymentRulesScript.ERR_BENCH_FULL, "bench occupied")


func test_only_active_side_can_buy() -> void:
	var state = _state()
	state.active_side = "enemy"
	var result: Dictionary = DeploymentRulesScript.buy_from_shop(
		state, "player", 0, {"kind": "board", "cell": Vector2i(1, 7)}, _pieces()
	)
	assert_eq(str(result.get("error_code", "")), DeploymentRulesScript.ERR_NOT_YOUR_TURN, "turn check")


func test_next_turn_clears_summoning_sickness() -> void:
	var state = _state()
	var player = state.get_player("player")
	DeploymentRulesScript.buy_from_shop(
		state, "player", 0, {"kind": "board", "cell": Vector2i(1, 7)}, _pieces()
	)
	var unit = state.find_unit("player_ink_blade_1")
	assert_false(ActionRulesScript.can_act(unit), "sick on purchase turn")

	MatchFlowScript.end_turn(state, "player")
	MatchFlowScript.end_turn(state, "enemy")
	assert_eq(state.active_side, "player", "back to player")
	assert_true(ActionRulesScript.can_act(unit), "sickness clears at owner's next turn")

	var moved: bool = MovementRules.move_unit(state.board, unit, Vector2i(1, 6))
	assert_true(moved, "unit can move after sickness clears")
