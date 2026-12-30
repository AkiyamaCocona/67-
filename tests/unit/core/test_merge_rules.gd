extends "res://tests/test_case.gd"

## 三合一：3 枚同名同星 → 高 1 星；先进备战席；满则待放置/回收；
## 2★ 放置时检查 3★；属性 2★×2、3★×4；永久增益相加。

const MatchStateScript = preload("res://core/model/match_state.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const DeploymentRulesScript = preload("res://core/rules/deployment_rules.gd")
const MergeRulesScript = preload("res://core/rules/merge_rules.gd")
const ShopPoolRulesScript = preload("res://core/rules/shop_pool_rules.gd")
const StarRulesScript = preload("res://core/rules/star_rules.gd")


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


func _piece_def(piece_id: String, rarity := 1, cost := 3, traits: Array = []) -> Dictionary:
	return {
		"id": piece_id,
		"rarity": rarity,
		"cost": cost,
		"is_hero": false,
		"flags": {"shop_eligible": true},
		"stats": {"hp": 70, "atk": 12, "mov": 3, "rng": 1},
		"traits": traits,
	}


func _pieces() -> Dictionary:
	return {
		"ink_blade": _piece_def("ink_blade"),
		"jade_spirit": _piece_def("jade_spirit", 2),
		"monkey_king": _piece_def("monkey_king", 1, 3, ["first_strike"]),
		"monkey_king_clone": {
			"id": "monkey_king_clone", "rarity": 1, "cost": 0, "is_hero": false,
			"abilities": [],
			"flags": {"shop_eligible": false, "sellable": true, "summon_only": true},
			"stats": {"hp": 1, "atk": 1, "mov": 1, "rng": 1},
		},
	}


func _pool_data() -> Dictionary:
	return {
		"slots": 5,
		"refresh_cost": 1,
		"draw_mode": "flat_copies",
		"copies_by_rarity": {"1": 21, "2": 18, "3": 15, "4": 12, "5": 9},
		"entries": [
			{"piece_id": "ink_blade"},
			{"piece_id": "jade_spirit"},
		],
	}


func _state():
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
	var player = state.get_player("player")
	player.gold = 100
	player.ensure_shop_slots(5)
	ShopPoolRulesScript.ensure_pool(state, _pool_data(), _pieces())
	return state


func _shop_piece(state, piece_id: String) -> void:
	var player = state.get_player("player")
	player.shop_slots[0] = {"piece_id": piece_id, "star": 1}


func _buy(state, piece_id: String, target: Dictionary) -> Dictionary:
	_shop_piece(state, piece_id)
	return DeploymentRulesScript.buy_from_shop(
		state, "player", 0, target, _pieces()
	)


func _make_unit(state, piece_id: String, star: int, cell: Vector2i, bonuses := {}):
	var player = state.get_player("player")
	player.unit_serial = int(player.unit_serial) + 1
	var unit_id := "player_%s_%d" % [piece_id, int(player.unit_serial)]
	var unit = BattleUnitScript.new()
	unit.setup_from_data(
		unit_id, piece_id, _pieces()[piece_id], "player", cell, star, bonuses
	)
	StarRulesScript.apply_to_unit(unit, _pieces()[piece_id], state.star_scaling)
	player.add_unit(unit)
	assert_true(state.board.place(unit_id, cell), "place test unit")
	return unit


func test_summon_only_clone_never_merges() -> void:
	var state = _state()
	# 造三枚同名同星分身，显式守卫必须拒绝三合（summon_only）。
	for i in range(3):
		_make_unit(state, "monkey_king_clone", 1, Vector2i(i, 6))
	var result := MergeRulesScript.try_merge(
		state, "player", "monkey_king_clone", 1, _pieces()
	)
	assert_false(bool(result.get("ok", false)), "summon-only clone merge rejected")
	assert_eq(str(result.get("error_code", "")), MergeRulesScript.ERR_UNKNOWN_PIECE,
		"summon_only guard rejects")
	assert_eq((result.get("merges", []) as Array).size(), 0, "no merge produced")


func test_three_one_star_merge_to_two_star_on_bench() -> void:
	var state = _state()
	var player = state.get_player("player")
	var cells := [Vector2i(0, 7), Vector2i(1, 7), Vector2i(2, 7)]
	for cell in cells:
		var result := _buy(state, "ink_blade", {"kind": "board", "cell": cell})
		assert_true(bool(result.ok), "buy should succeed: %s" % str(result.get("error_code", "")))
	assert_false(state.is_pending_merge(), "bench has room, no pending placement")
	assert_eq(int(state.merge_seq), 1, "merge seq increments once")
	assert_eq(state.merge_events.size(), 1, "merge event recorded")
	assert_eq((state.merge_events[0].get("sources", []) as Array).size(), 3, "merge event has three sources")
	assert_eq(player.bench_piece(4), "ink_blade", "merged unit goes to bottom-left bench slot")
	assert_eq(player.bench_star(4), 2, "merged unit is 2 star")
	assert_eq(int(player.shop_owned.get("ink_blade", 0)), 3, "owned copies stay 3")
	for cell in cells:
		assert_eq(state.board.unit_at(cell), "", "merged board copies are removed")

	var deploy := DeploymentRulesScript.deploy_from_bench(
		state, "player", 4, Vector2i(4, 7), _pieces()
	)
	assert_true(bool(deploy.ok), "deploy merged unit")
	var unit = state.find_unit(str(deploy.get("unit_id", "")))
	assert_true(unit != null, "merged unit exists")
	if unit != null:
		assert_eq(int(unit.star), 2, "deployed unit keeps star")
		assert_eq(int(unit.max_hp), 140, "2★ hp is 2x")
		assert_eq(int(unit.atk), 24, "2★ atk is 2x")
		assert_true(unit.entered_board_this_turn, "merged unit is summoning sick")


func test_bench_merge_priority_is_bottom_row_left_to_right() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.set_bench_piece(4, "jade_spirit", 1)
	var first := _buy(state, "ink_blade", {"kind": "board", "cell": Vector2i(0, 7)})
	assert_true(bool(first.ok), "first buy")
	player.set_bench_piece(5, "jade_spirit", 1)
	var second := _buy(state, "ink_blade", {"kind": "board", "cell": Vector2i(1, 7)})
	assert_true(bool(second.ok), "second buy")
	var third := _buy(state, "ink_blade", {"kind": "board", "cell": Vector2i(2, 7)})
	assert_true(bool(third.ok), "third buy")
	assert_eq(player.bench_piece(6), "ink_blade", "skips occupied 4 and 5, uses 6")
	assert_eq(player.bench_star(6), 2, "merged unit is 2 star")


func test_two_copies_do_not_merge() -> void:
	var state = _state()
	var player = state.get_player("player")
	_buy(state, "ink_blade", {"kind": "board", "cell": Vector2i(1, 7)})
	_buy(state, "ink_blade", {"kind": "board", "cell": Vector2i(2, 7)})
	assert_eq(player.bench_count(), 0, "no merged bench unit")
	assert_eq(int(player.shop_owned.get("ink_blade", 0)), 2, "two copies owned")


func test_three_two_star_merge_to_three_star() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.shop_owned["ink_blade"] = 9
	for i in 3:
		player.set_bench_piece(i, "ink_blade", 2)
	var result := MergeRulesScript.try_merge(state, "player", "ink_blade", 2, _pieces())
	assert_true(bool(result.ok), "merge ok")
	assert_true(bool(result.get("merges", []).size() > 0), "merged")
	assert_eq(player.bench_piece(4), "ink_blade", "3★ goes to next bench slot")
	assert_eq(player.bench_star(4), 3, "3 star")
	for i in 3:
		assert_eq(player.bench_piece(i), "", "2★ copies removed")

	var deploy := DeploymentRulesScript.deploy_from_bench(
		state, "player", 4, Vector2i(5, 7), _pieces()
	)
	assert_true(bool(deploy.ok), "deploy 3★")
	var unit = state.find_unit(str(deploy.get("unit_id", "")))
	if unit != null:
		assert_eq(int(unit.star), 3, "3★ star")
		assert_eq(int(unit.max_hp), 280, "3★ hp is 4x")
		assert_eq(int(unit.atk), 48, "3★ atk is 4x")


func test_first_strike_merged_piece_is_ready_when_placed() -> void:
	var state = _state()
	var player = state.get_player("player")
	for cell in [Vector2i(0, 3), Vector2i(1, 3), Vector2i(2, 3)]:
		_make_unit(state, "monkey_king", 1, cell)
	for i in player.bench.size():
		player.set_bench_piece(i, "jade_spirit", 1)
	var merged := MergeRulesScript.try_merge(state, "player", "monkey_king", 1, _pieces())
	assert_true(bool(merged.ok), "merge ok")
	assert_true(state.is_pending_merge(), "bench full => pending placement")
	var placed := MergeRulesScript.place_pending(state, "player", Vector2i(4, 7), _pieces())
	assert_true(bool(placed.ok), "place pending")
	var unit = state.find_unit(str(placed.get("unit_id", "")))
	assert_true(unit != null, "placed unit exists")
	assert_true(unit.summoned_this_turn, "merged piece is summoned")
	assert_false(unit.entered_board_this_turn, "first strike merged piece is not sick")


func test_full_bench_waits_for_board_placement() -> void:
	var state = _state()
	var player = state.get_player("player")
	_buy(state, "ink_blade", {"kind": "board", "cell": Vector2i(0, 7)})
	_buy(state, "ink_blade", {"kind": "board", "cell": Vector2i(1, 7)})
	for i in player.bench.size():
		player.set_bench_piece(i, "jade_spirit", 1)
	var third := _buy(state, "ink_blade", {"kind": "board", "cell": Vector2i(2, 7)})
	assert_true(bool(third.ok), "third buy succeeds")
	assert_true(state.is_pending_merge(), "bench full => pending placement")
	assert_eq(state.pending_merge_side(), "player", "pending side")
	assert_eq(str(state.pending_merge.get("piece_id", "")), "ink_blade", "pending piece")
	assert_eq(int(state.pending_merge.get("star", 0)), 2, "pending star")

	var placed := MergeRulesScript.place_pending(
		state, "player", Vector2i(4, 7), _pieces()
	)
	assert_true(bool(placed.ok), "place pending")
	assert_false(state.is_pending_merge(), "pending cleared")
	var unit = state.find_unit(str(placed.get("unit_id", "")))
	assert_true(unit != null, "placed unit exists")
	if unit != null:
		assert_eq(int(unit.star), 2, "placed unit star")
		assert_true(unit.entered_board_this_turn, "placed unit sick")


func test_no_space_recycles_and_returns_pool_copies() -> void:
	var state = _state()
	var player = state.get_player("player")
	# 三枚 1★ 已购买，位于棋盘非友方行；备战席与友方两行全部占满。
	player.shop_owned["ink_blade"] = 3
	state.shop_pool.remaining["ink_blade"] = 18
	for cell in [Vector2i(4, 3), Vector2i(4, 4), Vector2i(4, 5)]:
		_make_unit(state, "ink_blade", 1, cell)
	for i in player.bench.size():
		player.set_bench_piece(i, "jade_spirit", 1)
	for cell in state.friendly_cells("player"):
		if not state.board.is_occupied(cell):
			_make_unit(state, "jade_spirit", 1, cell)

	var result := MergeRulesScript.try_merge(state, "player", "ink_blade", 1, _pieces())
	assert_true(bool(result.ok), "merge ok")
	assert_true(bool(result.get("recycled", false)), "recycled")
	assert_eq(int(state.shop_pool.remaining.get("ink_blade", 0)), 21, "3 copies returned to pool")
	assert_eq(int(player.shop_owned.get("ink_blade", 0)), 0, "owned copies cleared")
	for cell in [Vector2i(4, 3), Vector2i(4, 4), Vector2i(4, 5)]:
		assert_eq(state.board.unit_at(cell), "", "recycled copy removed")


func test_merge_carries_bonuses() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.shop_owned["ink_blade"] = 3
	for i in 3:
		player.set_bench_piece(i, "ink_blade", 1, {"hp": 10, "atk": 5, "crit_chance": 0.05})
	var result := MergeRulesScript.try_merge(state, "player", "ink_blade", 1, _pieces())
	assert_true(bool(result.ok), "merge ok")
	assert_eq(player.bench_star(4), 2, "2★")
	assert_eq(int(player.bench_bonuses(4).get("hp", 0)), 30, "hp bonuses summed")
	assert_eq(int(player.bench_bonuses(4).get("atk", 0)), 15, "atk bonuses summed")
	assert_almost_eq(float(player.bench_bonuses(4).get("crit_chance", 0.0)), 0.15, 0.0001, "float bonuses summed")

	var deploy := DeploymentRulesScript.deploy_from_bench(
		state, "player", 4, Vector2i(6, 7), _pieces()
	)
	assert_true(bool(deploy.ok), "deploy")
	var unit = state.find_unit(str(deploy.get("unit_id", "")))
	if unit != null:
		assert_eq(int(unit.max_hp), 170, "2★ hp + buff")
		assert_eq(int(unit.atk), 39, "2★ atk + buff")


func test_merge_carries_enhancements_without_duplicates() -> void:
	var state = _state()
	var first = _make_unit(state, "ink_blade", 1, Vector2i(0, 7))
	var second = _make_unit(state, "ink_blade", 1, Vector2i(1, 7))
	var third = _make_unit(state, "ink_blade", 1, Vector2i(2, 7))
	first.set_enhancements(["e1"])
	second.set_enhancements(["e2", "e1"])
	third.set_enhancements(["e2"])
	var result: Dictionary = MergeRulesScript.try_merge(
		state, "player", "ink_blade", 1, _pieces()
	)
	assert_true(bool(result.get("ok", false)), "merge ok")
	var player = state.get_player("player")
	assert_eq(player.bench_piece(4), "ink_blade", "merged on bench")
	assert_eq(player.bench_enhancements(4), ["e1", "e2"], "union without duplicates")
	var deploy: Dictionary = DeploymentRulesScript.deploy_from_bench(
		state, "player", 4, Vector2i(4, 7), _pieces()
	)
	assert_true(bool(deploy.get("ok", false)), "deploy merged unit")
	var deployed = player.get_unit(str(deploy.get("unit_id", "")))
	assert_true(deployed != null, "deployed unit exists")
	if deployed != null:
		assert_eq(deployed.enhancements, ["e1", "e2"], "enhancements survive deploy")


func test_merge_unions_keywords_and_sums_thorns() -> void:
	var state = _state()
	var player = state.get_player("player")
	var first = _make_unit(state, "ink_blade", 1, Vector2i(0, 3))
	first.add_trait("divine_shield")
	first.add_trait("thorns")
	first.set_keyword("thorns", 1)
	var second = _make_unit(state, "ink_blade", 1, Vector2i(1, 3))
	second.add_trait("thorns")
	second.set_keyword("thorns", 2)
	second.add_trait("taunt")
	player.set_bench_piece(
		0, "ink_blade", 1, {}, [], 0, {"lifesteal": 1, "thorns": 1}
	)

	var result := MergeRulesScript.try_merge(state, "player", "ink_blade", 1, _pieces())
	assert_true(bool(result.ok), "merge ok")
	assert_eq(player.bench_star(4), 2, "merged on bench")
	var merged: Dictionary = player.bench_keywords(4)
	assert_eq(int(merged.get("thorns", 0)), 4, "thorns values summed")
	assert_eq(int(merged.get("divine_shield", 0)), 1, "divine shield kept")
	assert_eq(int(merged.get("taunt", 0)), 1, "taunt kept")
	assert_eq(int(merged.get("lifesteal", 0)), 1, "lifesteal kept")

	var deploy := DeploymentRulesScript.deploy_from_bench(
		state, "player", 4, Vector2i(6, 7), _pieces()
	)
	assert_true(bool(deploy.ok), "deploy")
	var unit = state.find_unit(str(deploy.get("unit_id", "")))
	assert_true(unit != null, "deployed unit exists")
	if unit != null:
		assert_eq(unit.keyword_value("thorns"), 4, "deployed unit keeps thorns")
		assert_true(unit.has_trait("divine_shield"), "deployed unit keeps shield")


func test_pending_merge_carries_keywords() -> void:
	var state = _state()
	var player = state.get_player("player")
	for i in player.bench.size():
		player.set_bench_piece(i, "jade_spirit", 1)
	for cell in [Vector2i(0, 3), Vector2i(1, 3), Vector2i(2, 3)]:
		var unit = _make_unit(state, "ink_blade", 1, cell)
		unit.add_trait("windfury")
		unit.add_trait("thorns")
		unit.set_keyword("thorns", 2)
	var result := MergeRulesScript.try_merge(state, "player", "ink_blade", 1, _pieces())
	assert_true(bool(result.ok), "merge ok")
	assert_true(state.is_pending_merge(), "bench full => pending")
	assert_eq(
		int((state.pending_merge.get("keywords", {}) as Dictionary).get("thorns", 0)),
		6,
		"pending keeps summed thorns"
	)

	var placed := MergeRulesScript.place_pending(
		state, "player", Vector2i(4, 7), _pieces()
	)
	assert_true(bool(placed.ok), "place pending")
	var unit = state.find_unit(str(placed.get("unit_id", "")))
	assert_true(unit != null, "placed unit exists")
	if unit != null:
		assert_eq(unit.keyword_value("thorns"), 6, "placed unit keeps thorns")
		assert_true(unit.has_trait("windfury"), "placed unit keeps windfury")


func test_merge_dodge_unlock_and_limited_used_union() -> void:
	var pieces: Dictionary = _pieces()
	pieces["xiaoxue"] = {
		"id": "xiaoxue", "rarity": 4, "cost": 3, "is_hero": false,
		"flags": {"shop_eligible": true},
		"stats": {"hp": 16, "atk": 12, "mov": 2, "rng": 2},
		"traits": [], "keyword_unlocks": [{"keyword": "dodge", "min_star": 2}],
		"keyword_values": {"dodge": 30},
	}
	var state = _state()
	var player = state.get_player("player")
	for i in 3:
		var lim: Array = ["xiaoxue_xuezhongmitu"] if i == 0 else []
		player.set_bench_piece(i, "xiaoxue", 1, {}, [], 0, {}, "", "", 0, {}, false, lim)
	var merged: Dictionary = MergeRulesScript.try_merge(state, "player", "xiaoxue", 1, pieces)
	assert_true(bool(merged.get("ok", false)), "2★ merge ok")
	var idx := int(((merged.get("merges", []) as Array)[0] as Dictionary).get("index", -1))
	assert_eq(int(player.bench_keywords(idx).get("dodge", 0)), 30, "merge adds unlocked dodge 30")
	assert_eq(player.bench_limited_used(idx), ["xiaoxue_xuezhongmitu"], "merge unions limited_used")
	var second = _state()
	var p2 = second.get_player("player")
	for i in 3:
		var lim2: Array = ["xiaoxue_xuezhongmitu"] if i == 1 else []
		p2.set_bench_piece(i, "xiaoxue", 2, {}, [], 0, {"dodge": 30}, "", "", 0, {}, false, lim2)
	var merged2: Dictionary = MergeRulesScript.try_merge(second, "player", "xiaoxue", 2, pieces)
	var idx2 := int(((merged2.get("merges", []) as Array)[0] as Dictionary).get("index", -1))
	assert_eq(int(p2.bench_keywords(idx2).get("dodge", 0)), 30, "3★ merge keeps dodge 30 (max, not 1)")
	assert_eq(p2.bench_limited_used(idx2), ["xiaoxue_xuezhongmitu"], "3★ merge union limited_used")


func test_heroes_and_shop_slots_do_not_count() -> void:
	var state = _state()
	var player = state.get_player("player")
	_buy(state, "ink_blade", {"kind": "board", "cell": Vector2i(1, 7)})
	_buy(state, "ink_blade", {"kind": "board", "cell": Vector2i(2, 7)})
	player.shop_slots[0] = {"piece_id": "ink_blade", "star": 1}
	var result := MergeRulesScript.try_merge(state, "player", "ink_blade", 1, _pieces())
	assert_eq((result.get("merges", []) as Array).size(), 0, "shop slot is not owned")
	assert_eq(state.get_player("player").bench_count(), 0, "no merge from shop slot")


func _full_bench_with_filler(state) -> void:
	var player = state.get_player("player")
	player.ensure_bench()
	for i in player.bench.size():
		player.set_bench_piece(i, "filler", 1)


func test_pending_merge_queue_head_then_queue() -> void:
	var state = _state()
	var player = state.get_player("player")
	_full_bench_with_filler(state)
	for cell in [Vector2i(0, 3), Vector2i(1, 3), Vector2i(2, 3)]:
		_make_unit(state, "ink_blade", 1, cell)
	for cell in [Vector2i(0, 4), Vector2i(1, 4), Vector2i(2, 4)]:
		_make_unit(state, "jade_spirit", 1, cell)
	assert_eq(state.pending_merge_count(), 0, "starts with no pending")
	var first := MergeRulesScript.try_merge(state, "player", "ink_blade", 1, _pieces())
	assert_true(bool(first.ok), "first merge ok")
	assert_true(bool(first.get("pending", false)), "first pending")
	assert_eq(state.pending_merge_count(), 1, "head only after first")
	assert_eq(str(state.pending_merge.get("piece_id", "")), "ink_blade", "head ink_blade")
	assert_eq(int(state.pending_merge.get("star", 0)), 2, "head star 2")
	assert_true(state.pending_merge_queue.is_empty(), "queue empty")
	var second := MergeRulesScript.try_merge(state, "player", "jade_spirit", 1, _pieces())
	assert_true(bool(second.ok), "second merge ok")
	assert_true(bool(second.get("pending", false)), "second pending")
	# 不再覆写 head：第二项进队列尾部。
	assert_eq(state.pending_merge_count(), 2, "pending count 2")
	assert_eq(str(state.pending_merge.get("piece_id", "")), "ink_blade", "head not overwritten")
	assert_eq(state.pending_merge_queue.size(), 1, "queue has one entry")
	assert_eq(
		str((state.pending_merge_queue[0] as Dictionary).get("piece_id", "")),
		"jade_spirit", "queue entry jade_spirit"
	)
	assert_eq(
		int((state.pending_merge_queue[0] as Dictionary).get("star", 0)),
		2, "queue entry star 2"
	)
	assert_true(state.is_pending_merge(), "is_pending_merge true")
	# 放置 head：队列头晋升为新 head。
	var place1 := MergeRulesScript.place_pending(
		state, "player", Vector2i(0, 7), _pieces()
	)
	assert_true(bool(place1.get("ok", false)), "place head ok")
	assert_eq(str(place1.get("piece_id", "")), "ink_blade", "placed ink_blade")
	assert_eq(state.pending_merge_count(), 1, "queue head promoted -> count 1")
	assert_true(state.is_pending_merge(), "still pending")
	assert_eq(str(state.pending_merge.get("piece_id", "")), "jade_spirit", "new head jade_spirit")
	assert_eq(int(state.pending_merge.get("star", 0)), 2, "new head star 2")
	assert_true(state.pending_merge_queue.is_empty(), "queue cleared after promotion")
	# 放置第二项：全部清空。
	var place2 := MergeRulesScript.place_pending(
		state, "player", Vector2i(1, 7), _pieces()
	)
	assert_true(bool(place2.get("ok", false)), "place second ok")
	assert_false(state.is_pending_merge(), "no pending after second placement")
	assert_eq(state.pending_merge_count(), 0, "count 0")
	assert_true(state.pending_merge_queue.is_empty(), "queue empty")
	assert_eq(state.pending_merge, {}, "head cleared")
	assert_eq(player.bench_piece(4), "filler", "bench still full of filler")


func test_pending_merge_queue_follow_appended_after_existing_queue() -> void:
	var state = _state()
	_full_bench_with_filler(state)
	# 三组 1★ 各 3 枚产生三连 pending；另有两枚 2★ 墨刀客，让放置 2★ 后立刻升 3★。
	for cell in [Vector2i(0, 3), Vector2i(1, 3), Vector2i(2, 3)]:
		_make_unit(state, "ink_blade", 1, cell)
	for cell in [Vector2i(0, 4), Vector2i(1, 4), Vector2i(2, 4)]:
		_make_unit(state, "jade_spirit", 1, cell)
	for cell in [Vector2i(0, 5), Vector2i(1, 5), Vector2i(2, 5)]:
		_make_unit(state, "monkey_king", 1, cell)
	for cell in [Vector2i(4, 3), Vector2i(5, 3)]:
		_make_unit(state, "ink_blade", 2, cell)
	var r1 := MergeRulesScript.try_merge(state, "player", "ink_blade", 1, _pieces())
	var r2 := MergeRulesScript.try_merge(state, "player", "jade_spirit", 1, _pieces())
	var r3 := MergeRulesScript.try_merge(state, "player", "monkey_king", 1, _pieces())
	assert_true(bool(r1.get("pending", false)) \
		and bool(r2.get("pending", false)) and bool(r3.get("pending", false)),
		"all three merges pending")
	assert_eq(state.pending_merge_count(), 3, "head + 2 queued")
	assert_eq(str(state.pending_merge.get("piece_id", "")), "ink_blade", "head ink_blade 2★")
	# 放置 head（墨刀客 2★）→ 3★ 三合 follow 进队尾（排在 jade_spirit / monkey_king 之后）。
	var placed := MergeRulesScript.place_pending(
		state, "player", Vector2i(0, 7), _pieces()
	)
	assert_true(bool(placed.get("ok", false)), "place head ok")
	var follow: Dictionary = placed.get("merge", {})
	assert_true(bool(follow.get("ok", false)), "follow merge ok")
	assert_eq((follow.get("merges", []) as Array).size(), 1, "follow merged 2★ x3 -> 3★")
	assert_eq(state.pending_merge_count(), 3, "head promoted + follow appended = 3")
	assert_eq(str(state.pending_merge.get("piece_id", "")), "jade_spirit",
		"old queue head jade_spirit promoted")
	assert_eq(state.pending_merge_queue.size(), 2, "two queued entries")
	assert_eq(
		str((state.pending_merge_queue[0] as Dictionary).get("piece_id", "")),
		"monkey_king", "existing queue order preserved (monkey_king first)"
	)
	assert_eq(
		str((state.pending_merge_queue[1] as Dictionary).get("piece_id", "")),
		"ink_blade", "follow pending appended at queue tail"
	)
	assert_eq(
		int((state.pending_merge_queue[1] as Dictionary).get("star", 0)),
		3, "follow pending is 3★ ink_blade"
	)
	# 依次放置剩下三个。
	var p2 := MergeRulesScript.place_pending(state, "player", Vector2i(1, 7), _pieces())
	assert_true(bool(p2.get("ok", false)), "place jade_spirit ok")
	assert_eq(str(state.pending_merge.get("piece_id", "")), "monkey_king", "head monkey_king")
	var p3 := MergeRulesScript.place_pending(state, "player", Vector2i(2, 7), _pieces())
	assert_true(bool(p3.get("ok", false)), "place monkey_king ok")
	assert_eq(str(state.pending_merge.get("piece_id", "")), "ink_blade", "head ink_blade 3★")
	assert_eq(int(state.pending_merge.get("star", 0)), 3, "head star 3")
	assert_eq(state.pending_merge_queue.size(), 0, "queue empty")
	var p4 := MergeRulesScript.place_pending(state, "player", Vector2i(4, 7), _pieces())
	assert_true(bool(p4.get("ok", false)), "place 3★ ok")
	assert_false(state.is_pending_merge(), "all pending resolved")
	assert_eq(state.pending_merge_count(), 0, "count 0")
	var placed_unit = state.find_unit(str(p4.get("unit_id", "")))
	assert_true(placed_unit != null and int(placed_unit.star) == 3, "3★ placed on board")


func test_pending_merge_queue_cleared_by_setup() -> void:
	var state = _state()
	state.pending_merge = {"side": "player", "piece_id": "ink_blade", "star": 2}
	state.pending_merge_queue = [{"side": "player", "piece_id": "jade_spirit", "star": 2}]
	assert_true(state.is_pending_merge(), "pending before setup")
	assert_eq(state.pending_merge_count(), 2, "count 2 before setup")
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
	assert_true(ok, "state re-setup")
	assert_eq(state.pending_merge, {}, "setup clears pending head")
	assert_eq(state.pending_merge_queue, [], "setup clears pending queue")
	assert_eq(state.pending_merge_count(), 0, "count 0 after setup")
	assert_false(state.is_pending_merge(), "not pending after setup")
	# 复用同一 state 调 MatchFlow.start_match 也防御性清空 head + 队列。
	state.pending_merge = {"side": "player", "piece_id": "ink_blade", "star": 2}
	state.pending_merge_queue = [{"side": "player", "piece_id": "jade_spirit", "star": 2}]
	assert_true(state.is_pending_merge(), "pending before start_match")
	assert_eq(state.pending_merge_count(), 2, "count 2 before start_match")
	MatchFlowScript.start_match(state)
	assert_eq(state.pending_merge, {}, "start_match clears pending head")
	assert_eq(state.pending_merge_queue, [], "start_match clears pending queue")
	assert_eq(state.pending_merge_count(), 0, "count 0 after start_match")
	assert_false(state.is_pending_merge(), "not pending after start_match")
