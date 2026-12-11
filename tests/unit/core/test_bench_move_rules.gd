extends "res://tests/test_case.gd"

## 备战席内部移动：棋子/宝箱 → 空格；不交换、不扣金、不消耗行动、不触发三合。
## 2026-12-10 用户确认。

const MatchStateScript = preload("res://core/model/match_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const BenchMoveRulesScript = preload("res://core/rules/bench_move_rules.gd")
const MergeRulesScript = preload("res://core/rules/merge_rules.gd")
const ChestRulesScript = preload("res://core/rules/chest_rules.gd")


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


func _state():
	var state = MatchStateScript.new()
	var ok: bool = state.setup(
		{
			"first_side": "player",
			"max_rounds": 30,
			"heroes": {"player": "h_p", "enemy": "h_e"},
			"board_piece_cap": {
				"base": 7,
				"bench_unlock_order": [6, 2, 7, 3],
				"bench_unlock_costs": [2, 4, 8, 16],
			},
		},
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
	state.get_player("player").gold = 30
	return state


func test_move_piece_between_bench_slots() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.set_bench_piece(0, "ink_blade", 2, {"hp": 10})
	var gold_before := int(player.gold)

	var result: Dictionary = BenchMoveRulesScript.move(state, "player", 0, 5)
	assert_true(bool(result.get("ok", false)), "move should succeed: %s" % str(result.get("error_code", "")))
	assert_eq(player.bench_piece(0), "", "source slot becomes empty")
	assert_eq(player.bench_piece(5), "ink_blade", "target receives the piece")
	assert_eq(player.bench_star(5), 2, "star is preserved")
	assert_eq(int(player.bench_bonuses(5).get("hp", 0)), 10, "bonuses are preserved")
	assert_eq(int(player.gold), gold_before, "moving costs no gold")
	assert_eq(player.bench_count(), 1, "no extra copy created")


func test_move_chest_keeps_rarity_and_choices() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.set_bench_chest(4, 3, ["ink_blade", "jade_spirit"])

	var result: Dictionary = BenchMoveRulesScript.move(state, "player", 4, 1)
	assert_true(bool(result.get("ok", false)), "chest move should succeed")
	assert_false(player.bench_is_chest(4), "source chest removed")
	assert_true(player.bench_is_chest(1), "chest appears in target slot")
	assert_eq(player.bench_chest_rarity(1), 3, "rarity preserved")
	assert_eq(player.bench_chest_choices(1), ["ink_blade", "jade_spirit"], "choices preserved")
	assert_eq(str(result.get("kind", "")), "chest", "result reports chest")


func test_rejects_occupied_target() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.set_bench_piece(0, "ink_blade", 1)
	player.set_bench_piece(1, "jade_spirit", 1)

	var result: Dictionary = BenchMoveRulesScript.move(state, "player", 0, 1)
	assert_eq(str(result.get("error_code", "")), BenchMoveRulesScript.ERR_BENCH_FULL, "target occupied")
	assert_eq(player.bench_piece(0), "ink_blade", "source unchanged")
	assert_eq(player.bench_piece(1), "jade_spirit", "target unchanged")


func test_rejects_locked_slots() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.set_bench_piece(0, "ink_blade", 1)

	var locked_target: Dictionary = BenchMoveRulesScript.move(state, "player", 0, 6)
	assert_eq(str(locked_target.get("error_code", "")), BenchMoveRulesScript.ERR_BENCH_LOCKED, "locked target")
	assert_eq(player.bench_piece(0), "ink_blade", "source unchanged after locked target")


func test_rejects_empty_same_and_wrong_side() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.set_bench_piece(0, "ink_blade", 1)

	var empty_source: Dictionary = BenchMoveRulesScript.move(state, "player", 1, 4)
	assert_eq(str(empty_source.get("error_code", "")), BenchMoveRulesScript.ERR_BENCH_EMPTY, "empty source")

	var same_slot: Dictionary = BenchMoveRulesScript.move(state, "player", 0, 0)
	assert_eq(str(same_slot.get("error_code", "")), BenchMoveRulesScript.ERR_SAME_SLOT, "same slot")

	state.active_side = "enemy"
	var wrong_side: Dictionary = BenchMoveRulesScript.move(state, "player", 0, 1)
	assert_eq(str(wrong_side.get("error_code", "")), BenchMoveRulesScript.ERR_NOT_YOUR_TURN, "active side check")
	assert_eq(player.bench_piece(0), "ink_blade", "piece stays in place")


func test_pending_states_block_bench_move() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.set_bench_piece(0, "ink_blade", 1)

	state.pending_chest = {"side": "player", "index": 4}
	var chest_block: Dictionary = BenchMoveRulesScript.move(state, "player", 0, 1)
	assert_eq(str(chest_block.get("error_code", "")), ChestRulesScript.ERR_PENDING_CHEST, "pending chest")
	state.pending_chest = {}

	state.pending_merge = {"side": "player", "piece_id": "ink_blade", "star": 2, "bonuses": {}}
	var merge_block: Dictionary = BenchMoveRulesScript.move(state, "player", 0, 1)
	assert_eq(str(merge_block.get("error_code", "")), MergeRulesScript.ERR_PENDING_MERGE, "pending merge")
	assert_eq(player.bench_piece(0), "ink_blade", "piece stays after pending blocks")


func test_swap_piece_and_chest() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.set_bench_piece(0, "ink_blade", 2, {"hp": 5})
	player.set_bench_chest(5, 3, ["ink_blade", "jade_spirit"])
	var gold_before := int(player.gold)

	var result: Dictionary = BenchMoveRulesScript.swap(state, "player", 0, 5)
	assert_true(bool(result.get("ok", false)), "swap should succeed: %s" % str(result.get("error_code", "")))
	assert_true(player.bench_is_chest(0), "chest moves to slot 0")
	assert_eq(player.bench_chest_rarity(0), 3, "chest rarity preserved")
	assert_eq(player.bench_chest_choices(0), ["ink_blade", "jade_spirit"], "chest choices preserved")
	assert_eq(player.bench_piece(5), "ink_blade", "piece moves to slot 5")
	assert_eq(player.bench_star(5), 2, "piece star preserved")
	assert_eq(int(player.bench_bonuses(5).get("hp", 0)), 5, "piece bonuses preserved")
	assert_eq(int(player.gold), gold_before, "swap costs no gold")
	assert_eq(str(result.get("from_kind", "")), "piece", "reports original source kind")
	assert_eq(str(result.get("to_kind", "")), "chest", "reports original target kind")


func test_swap_two_pieces_is_symmetric() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.set_bench_piece(0, "ink_blade", 1)
	player.set_bench_piece(1, "jade_spirit", 3, {"atk": 7})

	var result: Dictionary = BenchMoveRulesScript.swap(state, "player", 0, 1)
	assert_true(bool(result.get("ok", false)), "piece swap should succeed")
	assert_eq(player.bench_piece(0), "jade_spirit", "second piece moves to slot 0")
	assert_eq(player.bench_star(0), 3, "second star preserved")
	assert_eq(player.bench_piece(1), "ink_blade", "first piece moves to slot 1")
	assert_eq(player.bench_star(1), 1, "first star preserved")


func test_swap_rejects_empty_locked_and_same_slot() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.set_bench_piece(0, "ink_blade", 1)

	var empty_target: Dictionary = BenchMoveRulesScript.swap(state, "player", 0, 1)
	assert_eq(str(empty_target.get("error_code", "")), BenchMoveRulesScript.ERR_BENCH_EMPTY, "empty target")

	var same_slot: Dictionary = BenchMoveRulesScript.swap(state, "player", 0, 0)
	assert_eq(str(same_slot.get("error_code", "")), BenchMoveRulesScript.ERR_SAME_SLOT, "same slot")

	player.set_bench_piece(5, "ink_blade", 1)
	var locked: Dictionary = BenchMoveRulesScript.swap(state, "player", 0, 6)
	assert_eq(str(locked.get("error_code", "")), BenchMoveRulesScript.ERR_BENCH_LOCKED, "locked slot")
	assert_eq(player.bench_piece(0), "ink_blade", "source unchanged after failed swap")
