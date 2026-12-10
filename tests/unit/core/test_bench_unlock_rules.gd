extends "res://tests/test_case.gd"

## 备战席锁格与棋盘普通棋子上限：初始 7、按 2/4/8/16 解锁、
## 每解锁一格 +1、锁格不可放置、快照同步解锁进度。

const MatchStateScript = preload("res://core/model/match_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const DeploymentRulesScript = preload("res://core/rules/deployment_rules.gd")
const BenchUnlockRulesScript = preload("res://core/rules/bench_unlock_rules.gd")
const SnapshotScript = preload("res://core/net/match_snapshot.gd")


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"stats": {"hp": 30, "atk": 1, "spd": 1, "mov": 1, "rng": 1},
	}


func _piece_def(piece_id: String) -> Dictionary:
	return {
		"id": piece_id,
		"rarity": 1,
		"cost": 1,
		"is_hero": false,
		"flags": {"shop_eligible": true, "sellable": true},
		"stats": {"hp": 70, "atk": 12, "spd": 6, "mov": 3, "rng": 1},
	}


func _pieces() -> Dictionary:
	var pieces := {}
	for i in 8:
		var piece_id := "p%d" % i
		pieces[piece_id] = _piece_def(piece_id)
	return pieces


func _state():
	var state = MatchStateScript.new()
	var ok: bool = state.setup(
		{
			"first_side": "player",
			"max_rounds": 30,
			"heroes": {"player": "h_p", "enemy": "h_e"},
			"star_scaling": {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]},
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
	var player = state.get_player("player")
	player.gold = 1000
	player.ensure_shop_slots(5)
	return state


func _buy(state, piece_id: String, cell: Vector2i) -> Dictionary:
	var player = state.get_player("player")
	player.shop_slots[0] = {"piece_id": piece_id, "star": 1}
	return DeploymentRulesScript.buy_from_shop(
		state, "player", 0, {"kind": "board", "cell": cell}, _pieces()
	)


func test_initial_locks_and_board_cap() -> void:
	var state = _state()
	var player = state.get_player("player")
	assert_eq(player.bench_unlock_order, [6, 2, 7, 3], "bottom-to-top, left-to-right")
	assert_eq(player.board_piece_cap(), 7, "initial board cap is 7")
	assert_eq(player.board_piece_count(), 0, "hero is not counted")
	assert_true(player.is_bench_locked(6), "slot 6 locked")
	assert_true(player.is_bench_locked(7), "slot 7 locked")
	assert_true(player.is_bench_locked(2), "slot 2 locked")
	assert_true(player.is_bench_locked(3), "slot 3 locked")
	assert_false(player.is_bench_locked(0), "slot 0 unlocked")
	assert_false(player.is_bench_locked(4), "slot 4 unlocked")
	assert_eq(int(player.locked_bench_slots().get(6, -1)), 2, "slot 6 costs 2")
	assert_eq(int(player.locked_bench_slots().get(2, -1)), 4, "slot 2 costs 4")
	assert_eq(int(player.locked_bench_slots().get(7, -1)), 8, "slot 7 costs 8")
	assert_eq(int(player.locked_bench_slots().get(3, -1)), 16, "slot 3 costs 16")


func test_locked_slots_are_not_placeable_or_free() -> void:
	var state = _state()
	var player = state.get_player("player")
	assert_false(player.is_bench_free(6), "locked slot is not free")
	player.shop_slots[0] = {"piece_id": "p0", "star": 1}
	var locked: Dictionary = DeploymentRulesScript.buy_from_shop(
		state, "player", 0,
		{"kind": "bench", "index": 6}, _pieces()
	)
	assert_eq(str(locked.get("error_code", "")), DeploymentRulesScript.ERR_BENCH_LOCKED, "locked target")
	# 第一次放进 0 后，下一个可用格是 1，而不是锁住的 2/3。
	player.set_bench_piece(0, "p0", 1)
	assert_eq(player.first_empty_bench(), 1, "first free skips locked slots")


func test_unlock_order_costs_and_cap_growth() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.gold = 1
	var poor: Dictionary = BenchUnlockRulesScript.unlock(state, "player", 6)
	assert_eq(str(poor.get("error_code", "")), BenchUnlockRulesScript.ERR_NOT_ENOUGH_GOLD, "cost check")

	player.gold = 100
	var out_of_order: Dictionary = BenchUnlockRulesScript.unlock(state, "player", 7)
	assert_eq(
		str(out_of_order.get("error_code", "")),
		BenchUnlockRulesScript.ERR_OUT_OF_ORDER,
		"must unlock 6 first"
	)

	var first: Dictionary = BenchUnlockRulesScript.unlock(state, "player", 6)
	assert_true(bool(first.get("ok", false)), "unlock slot 6")
	assert_eq(int(first.get("cost", -1)), 2, "first unlock costs 2")
	assert_eq(int(player.gold), 98, "gold deducted")
	assert_eq(player.bench_unlocked_count, 1, "one slot unlocked")
	assert_eq(player.board_piece_cap(), 8, "board cap +1")
	assert_false(player.is_bench_locked(6), "slot 6 now usable")
	assert_eq(player.next_bench_unlock_index(), 2, "next is slot 2")
	assert_eq(player.next_bench_unlock_cost(), 4, "next costs 4")

	var second: Dictionary = BenchUnlockRulesScript.unlock(state, "player", 2)
	assert_true(bool(second.get("ok", false)), "unlock slot 2")
	var third: Dictionary = BenchUnlockRulesScript.unlock(state, "player", 7)
	assert_true(bool(third.get("ok", false)), "unlock slot 7")
	var fourth: Dictionary = BenchUnlockRulesScript.unlock(state, "player", 3)
	assert_true(bool(fourth.get("ok", false)), "unlock slot 3")
	assert_eq(player.board_piece_cap(), 11, "all unlocks add four")
	assert_eq(player.next_bench_unlock_index(), -1, "all unlocked")
	assert_eq(int(player.gold), 70, "2 + 4 + 8 + 16 spent")


func test_board_cap_blocks_shop_and_bench_placement() -> void:
	var state = _state()
	var player = state.get_player("player")
	for i in 7:
		var result: Dictionary = _buy(state, "p%d" % i, Vector2i(i, 6))
		assert_true(bool(result.get("ok", false)), "purchase %d should fit" % i)
	assert_eq(player.board_piece_count(), 7, "seven normal pieces")
	assert_eq(player.board_piece_cap(), 7, "at cap")

	var blocked: Dictionary = _buy(state, "p7", Vector2i(7, 6))
	assert_eq(str(blocked.get("error_code", "")), DeploymentRulesScript.ERR_BOARD_CAP, "8th rejected")
	assert_false(
		DeploymentRulesScript.can_place_on_board(state, "player", Vector2i(7, 6)),
		"can_place_on_board respects cap"
	)

	player.set_bench_piece(0, "p7", 1)
	var deploy: Dictionary = DeploymentRulesScript.deploy_from_bench(
		state, "player", 0, Vector2i(7, 7), _pieces()
	)
	assert_eq(str(deploy.get("error_code", "")), DeploymentRulesScript.ERR_BOARD_CAP, "deploy rejected")

	BenchUnlockRulesScript.unlock(state, "player", 6)
	assert_eq(player.board_piece_cap(), 8, "cap raised")
	var deploy_ok: Dictionary = DeploymentRulesScript.deploy_from_bench(
		state, "player", 0, Vector2i(7, 7), _pieces()
	)
	assert_true(bool(deploy_ok.get("ok", false)), "deploy fits after unlock")
	assert_eq(player.board_piece_count(), 8, "eight normal pieces")


func test_snapshot_carries_bench_unlock_progress() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.gold = 100
	BenchUnlockRulesScript.unlock(state, "player", 6)
	BenchUnlockRulesScript.unlock(state, "player", 2)
	assert_eq(player.bench_unlocked_count, 2, "two unlocked")

	var snapshot: Dictionary = SnapshotScript.capture(state)
	var mirror = _state()
	var mirror_player = mirror.get_player("player")
	assert_true(SnapshotScript.apply(snapshot, mirror), "snapshot applies")
	assert_eq(mirror_player.bench_unlocked_count, 2, "unlock progress copied")
	assert_eq(mirror_player.board_piece_cap(), 9, "mirror cap follows unlock")
	assert_false(mirror_player.is_bench_locked(6), "mirror slot 6 unlocked")
	assert_false(mirror_player.is_bench_locked(2), "mirror slot 2 unlocked")
	assert_true(mirror_player.is_bench_locked(7), "mirror slot 7 still locked")
