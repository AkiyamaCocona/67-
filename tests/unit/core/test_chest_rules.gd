extends "res://tests/test_case.gd"

## 三合宝箱奖励：2★/3★ 落盘生成、稀有度锁定、开箱候选/占池/退回、
## 强制选择与行动锁、备战席满丢失。

const MatchStateScript = preload("res://core/model/match_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const ShopPoolRulesScript = preload("res://core/rules/shop_pool_rules.gd")
const DeploymentRulesScript = preload("res://core/rules/deployment_rules.gd")
const SellRulesScript = preload("res://core/rules/sell_rules.gd")
const ChestRulesScript = preload("res://core/rules/chest_rules.gd")
const BattleRNGScript = preload("res://core/rng/battle_rng.gd")


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"stats": {"hp": 30, "atk": 1, "spd": 1, "mov": 1, "rng": 1},
	}


func _piece_def(piece_id: String, rarity: int) -> Dictionary:
	return {
		"id": piece_id,
		"rarity": rarity,
		"cost": 3,
		"is_hero": false,
		"flags": {"shop_eligible": true, "sellable": true},
		"stats": {"hp": 70, "atk": 12, "spd": 6, "mov": 3, "rng": 1},
	}


func _pieces() -> Dictionary:
	return {
		"a1": _piece_def("a1", 1),
		"a2": _piece_def("a2", 2),
		"b2": _piece_def("b2", 2),
		"c2": _piece_def("c2", 2),
	}


func _pool_data(entries: Array) -> Dictionary:
	return {
		"slots": 5,
		"refresh_cost": 1,
		"draw_mode": "flat_copies",
		"copies_by_rarity": {"1": 20, "2": 18, "3": 16, "4": 14, "5": 12},
		"entries": entries,
	}


func _state(entries: Array = []) -> Variant:
	if entries.is_empty():
		entries = [
			{"piece_id": "a1"},
			{"piece_id": "a2", "copies": 10},
			{"piece_id": "b2", "copies": 5},
			{"piece_id": "c2", "copies": 5},
		]
	var state = MatchStateScript.new()
	var ok: bool = state.setup(
		{
			"first_side": "player",
			"max_rounds": 30,
			"heroes": {"player": "h_p", "enemy": "h_e"},
			"star_scaling": {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]},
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
	ShopPoolRulesScript.ensure_pool(state, _pool_data(entries), _pieces())
	var player = state.get_player("player")
	player.gold = 100
	player.shop_level = 1
	player.ensure_bench()
	return state


func test_grant_locks_rarity_at_creation() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.shop_level = 2
	var result: Dictionary = ChestRulesScript.grant(state, "player", 2, 3)
	assert_true(bool(result.get("ok", false)), "grant ok")
	assert_eq(int(result.get("index", -1)), 3, "preferred slot")
	assert_eq(player.bench_chest_rarity(3), 3, "rarity = shop level + 1")
	player.shop_level = 5
	assert_eq(player.bench_chest_rarity(3), 3, "rarity stays locked after upgrade")


func test_grant_ignores_one_star_and_bench_full() -> void:
	var state = _state()
	var player = state.get_player("player")
	var one: Dictionary = ChestRulesScript.grant(state, "player", 1, -1)
	assert_false(bool(one.get("ok", false)), "1 star grants no chest")
	for i in 8:
		player.set_bench_piece(i, "a1", 1)
	var full: Dictionary = ChestRulesScript.grant(state, "player", 2, -1)
	assert_false(bool(full.get("ok", false)), "full bench loses chest")


func test_open_rolls_distinct_weighted_and_reserves() -> void:
	var state = _state()
	var player = state.get_player("player")
	var pool = state.shop_pool
	player.set_bench_chest(2, 2)
	var result: Dictionary = ChestRulesScript.open(
		state, "player", 2, _pieces(), BattleRNGScript.new(7)
	)
	assert_true(bool(result.get("ok", false)), "open ok")
	var choices: Array = result.get("choices", [])
	assert_eq(choices.size(), 3, "three distinct candidates")
	var seen: Dictionary = {}
	for piece_id in choices:
		assert_false(seen.has(str(piece_id)), "no duplicate candidate")
		seen[str(piece_id)] = true
	assert_eq(int(pool.remaining["a2"]), 9, "a2 reserved one copy")
	assert_eq(int(pool.remaining["b2"]), 4, "b2 reserved one copy")
	assert_eq(int(pool.remaining["c2"]), 4, "c2 reserved one copy")
	assert_true(state.is_pending_chest(), "pending chest set")
	assert_eq(player.bench_chest_choices(2).size(), 3, "choices stored on chest")

	# 重新打开不重抽、不重复占池。
	var again: Dictionary = ChestRulesScript.open(
		state, "player", 2, _pieces(), BattleRNGScript.new(99)
	)
	assert_eq(again.get("choices", []), choices, "reopen keeps candidates")
	assert_eq(int(pool.remaining["a2"]), 9, "reopen does not reserve again")


func test_fewer_candidates_and_empty_pool() -> void:
	var two = _state([
		{"piece_id": "a1"},
		{"piece_id": "a2", "copies": 4},
		{"piece_id": "b2", "copies": 2},
	])
	var player = two.get_player("player")
	player.set_bench_chest(0, 2)
	var result: Dictionary = ChestRulesScript.open(
		two, "player", 0, _pieces(), BattleRNGScript.new(3)
	)
	assert_true(bool(result.get("ok", false)), "two-candidate open ok")
	assert_eq((result.get("choices", []) as Array).size(), 2, "only two distinct pieces")

	var one = _state([
		{"piece_id": "a1"},
		{"piece_id": "a2", "copies": 4},
	])
	var one_player = one.get_player("player")
	one_player.set_bench_chest(0, 2)
	var one_result: Dictionary = ChestRulesScript.open(
		one, "player", 0, _pieces(), BattleRNGScript.new(3)
	)
	assert_eq((one_result.get("choices", []) as Array).size(), 1, "only one distinct piece")

	var empty = _state([
		{"piece_id": "a1"},
		{"piece_id": "a2", "copies": 1},
	])
	empty.shop_pool.remaining["a2"] = 0
	var empty_player = empty.get_player("player")
	empty_player.set_bench_chest(0, 2)
	var empty_result: Dictionary = ChestRulesScript.open(
		empty, "player", 0, _pieces(), BattleRNGScript.new(3)
	)
	assert_false(bool(empty_result.get("ok", false)), "empty rarity cannot open")
	assert_eq(str(empty_result.get("error_code", "")), ChestRulesScript.ERR_NO_CHOICE, "no choice error")
	assert_false(empty.is_pending_chest(), "empty open does not force choice")


func test_choose_consumes_selected_and_returns_others() -> void:
	var state = _state()
	var player = state.get_player("player")
	var pool = state.shop_pool
	player.set_bench_chest(4, 2)
	var opened: Dictionary = ChestRulesScript.open(
		state, "player", 4, _pieces(), BattleRNGScript.new(5)
	)
	var choices: Array = opened.get("choices", [])
	var selected := str(choices[1])
	var before: Dictionary = pool.remaining.duplicate(true)
	var result: Dictionary = ChestRulesScript.choose(
		state, "player", 4, 1, _pieces()
	)
	assert_true(bool(result.get("ok", false)), "choose ok")
	assert_eq(player.bench_piece(4), selected, "chosen piece goes to chest slot")
	assert_eq(player.bench_star(4), 1, "reward is 1 star")
	assert_eq(int(pool.remaining[selected]), int(before[selected]), "selected stays consumed")
	for i in choices.size():
		if i == 1:
			continue
		var other := str(choices[i])
		assert_eq(int(pool.remaining[other]), int(before[other]) + 1, "unselected returned")
	assert_eq(int(player.shop_owned.get(selected, 0)), 1, "selected counted as owned")
	assert_false(state.is_pending_chest(), "pending cleared after choose")


func test_choose_can_complete_merge() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.set_bench_piece(0, "a2", 1)
	player.set_bench_piece(1, "a2", 1)
	player.set_bench_chest(2, 2)
	var opened: Dictionary = ChestRulesScript.open(
		state, "player", 2, _pieces(), BattleRNGScript.new(1)
	)
	var choices: Array = opened.get("choices", [])
	var pick := -1
	for i in choices.size():
		if str(choices[i]) == "a2":
			pick = i
			break
	assert_ge(pick, 0, "a2 is a candidate")
	var result: Dictionary = ChestRulesScript.choose(
		state, "player", 2, pick, _pieces()
	)
	assert_true(bool(result.get("ok", false)), "choose merge ok")
	var merges: Array = result.get("merge", {}).get("merges", [])
	assert_eq(merges.size(), 1, "three 1-star a2 merged")
	assert_eq(int(merges[0].get("to_star", 0)), 2, "merged to 2 star")
	# 合成结果按三合落位规则去备战席第一个空位（下排最左），不一定是宝箱原格。
	var merged_slot := int(merges[0].get("index", -1))
	assert_ge(merged_slot, 0, "merged piece has a bench slot")
	assert_eq(player.bench_piece(merged_slot), "a2", "merged piece sits in bench")
	assert_eq(player.bench_star(merged_slot), 2, "merged piece is 2 star")


func test_pending_chest_blocks_other_actions() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.set_bench_chest(0, 2)
	ChestRulesScript.open(state, "player", 0, _pieces(), BattleRNGScript.new(2))
	assert_true(state.is_pending_chest(), "pending chest")

	player.set_bench_piece(1, "a1", 1)
	var deploy: Dictionary = DeploymentRulesScript.deploy_from_bench(
		state, "player", 1, Vector2i(0, 6), _pieces()
	)
	assert_false(bool(deploy.get("ok", false)), "deploy blocked")
	assert_eq(str(deploy.get("error_code", "")), ChestRulesScript.ERR_PENDING_CHEST, "deploy error")

	var sell: Dictionary = SellRulesScript.sell_bench(
		state, "player", 1, _pieces(), 1
	)
	assert_false(bool(sell.get("ok", false)), "sell blocked")
	assert_eq(str(sell.get("error_code", "")), ChestRulesScript.ERR_PENDING_CHEST, "sell error")

	var end: Dictionary = MatchFlowScript.end_turn(state, "player", {}, {})
	assert_false(bool(end.get("ok", false)), "end turn blocked")
	assert_eq(str(end.get("error_code", "")), ChestRulesScript.ERR_PENDING_CHEST, "end turn error")


func test_deploy_two_star_grants_chest_in_freed_slot() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.set_bench_piece(5, "a1", 2)
	var result: Dictionary = DeploymentRulesScript.deploy_from_bench(
		state, "player", 5, Vector2i(0, 6), _pieces()
	)
	assert_true(bool(result.get("ok", false)), "deploy ok")
	var chest: Dictionary = result.get("chest", {})
	assert_true(bool(chest.get("ok", false)), "deploy grants chest")
	assert_eq(int(chest.get("index", -1)), 5, "chest uses freed bench slot")
	assert_eq(int(chest.get("rarity", 0)), 2, "rarity = shop level 1 + 1")
	assert_true(player.bench_is_chest(5), "bench slot holds chest")
