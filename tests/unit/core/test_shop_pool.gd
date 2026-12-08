extends "res://tests/test_case.gd"

## 共享商店池：份数、等级门槛、加权抽取、占位/退回、锁定、返还上限。

const MatchStateScript = preload("res://core/model/match_state.gd")
const ShopPoolRulesScript = preload("res://core/rules/shop_pool_rules.gd")
const BattleRNGScript = preload("res://core/rng/battle_rng.gd")


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"stats": {"hp": 30, "atk": 1, "spd": 1, "mov": 1, "rng": 1},
	}


func _piece(piece_id: String, rarity: int) -> Dictionary:
	return {
		"id": piece_id,
		"rarity": rarity,
		"cost": rarity,
		"is_hero": false,
		"flags": {"shop_eligible": true},
	}


func _pieces() -> Dictionary:
	return {
		"a1": _piece("a1", 1),
		"b1": _piece("b1", 1),
		"c2": _piece("c2", 2),
		"d3": _piece("d3", 3),
	}


func _pool_data() -> Dictionary:
	return {
		"slots": 5,
		"refresh_cost": 1,
		"draw_mode": "flat_copies",
		"copies_by_rarity": {"1": 21, "2": 18, "3": 15, "4": 12, "5": 9},
		"entries": [
			{"piece_id": "a1"},
			{"piece_id": "b1"},
			{"piece_id": "c2"},
			{"piece_id": "d3"},
		],
	}


func _state():
	var state = MatchStateScript.new()
	var ok: bool = state.setup(
		{"first_side": "player", "max_rounds": 5, "heroes": {"player": "h_p", "enemy": "h_e"}},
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
	var pool = ShopPoolRulesScript.ensure_pool(state, _pool_data(), _pieces())
	assert_true(pool != null, "pool built")
	return state


func test_initial_copies_are_per_piece() -> void:
	var state = _state()
	assert_eq(int(state.shop_pool.initial["a1"]), 21, "rarity 1 copies")
	assert_eq(int(state.shop_pool.initial["b1"]), 21, "rarity 1 copies second piece")
	assert_eq(int(state.shop_pool.initial["c2"]), 18, "rarity 2 copies")
	assert_eq(int(state.shop_pool.initial["d3"]), 15, "rarity 3 copies")
	assert_eq(state.shop_pool.total_remaining(), 21 + 21 + 18 + 15, "total pool")


func test_shop_level_gates_rarity() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.shop_level = 1
	state.shop_pool.remaining["a1"] = 0
	state.shop_pool.remaining["b1"] = 0

	var result: Dictionary = ShopPoolRulesScript.refresh(
		state, "player", ShopPoolRulesScript.MODE_MANUAL, null
	)
	assert_true(result.ok, "refresh ok")
	assert_true(bool(result.sold_out), "level 1 has no eligible copies")
	for slot in player.shop_slots:
		assert_true(slot.is_empty(), "level 1 must not draw rarity 2")
	assert_eq(int(state.shop_pool.remaining["c2"]), 18, "rarity 2 untouched at level 1")

	player.shop_level = 2
	result = ShopPoolRulesScript.refresh(state, "player", ShopPoolRulesScript.MODE_MANUAL, null)
	assert_false(bool(result.sold_out), "level 2 can draw rarity 2")
	assert_eq(int(state.shop_pool.remaining["c2"]), 13, "five rarity 2 copies drawn")
	assert_eq(str(player.shop_slots[0].get("piece_id", "")), "c2", "first eligible is c2")


func test_refresh_reserves_and_returns_copies() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.shop_level = 1

	var first: Dictionary = ShopPoolRulesScript.refresh(
		state, "player", ShopPoolRulesScript.MODE_MANUAL, null
	)
	assert_true(first.ok, "first refresh ok")
	assert_eq(str(player.shop_slots[0].get("piece_id", "")), "a1", "first pick a1")
	assert_eq(int(state.shop_pool.remaining["a1"]), 16, "five a1 reserved")
	assert_eq(ShopPoolRulesScript.reserved_count(state, "a1"), 5, "reserved count")

	var second: Dictionary = ShopPoolRulesScript.refresh(
		state, "player", ShopPoolRulesScript.MODE_MANUAL, null
	)
	assert_eq(int(second.returned), 5, "old slots returned")
	assert_eq(int(state.shop_pool.remaining["a1"]), 16, "returned then re-reserved")
	assert_eq(
		int(state.shop_pool.remaining["a1"]) + ShopPoolRulesScript.reserved_count(state, "a1"),
		21,
		"remaining + reserved = initial"
	)


func test_duplicates_allowed_but_last_copy_not_repeated() -> void:
	var state = _state()
	state.shop_pool.initial["a1"] = 2
	state.shop_pool.remaining["a1"] = 2
	state.shop_pool.remaining["b1"] = 0
	state.shop_pool.remaining["c2"] = 0
	state.shop_pool.remaining["d3"] = 0
	var player = state.get_player("player")
	player.shop_level = 1

	var result: Dictionary = ShopPoolRulesScript.refresh(
		state, "player", ShopPoolRulesScript.MODE_MANUAL, null
	)
	assert_true(result.ok, "refresh ok")
	var a1_count := 0
	var empty_count := 0
	for slot in player.shop_slots:
		if slot.is_empty():
			empty_count += 1
		elif str(slot.get("piece_id", "")) == "a1":
			a1_count += 1
	assert_eq(a1_count, 2, "only two a1 copies exist")
	assert_eq(empty_count, 3, "remaining slots are sold out")
	assert_eq(int(state.shop_pool.remaining["a1"]), 0, "pool exhausted")


func test_turn_start_keeps_locked_slots_then_unlocks() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.shop_level = 1
	ShopPoolRulesScript.refresh(state, "player", ShopPoolRulesScript.MODE_MANUAL, null)
	var before: Array = player.shop_slots.duplicate(true)
	player.shop_locked = true

	var kept: Dictionary = ShopPoolRulesScript.refresh(
		state, "player", ShopPoolRulesScript.MODE_TURN_START, null
	)
	assert_eq(int(kept.returned), 0, "locked slots are not returned")
	assert_eq(int(kept.drawn.size()), 0, "full locked shop needs no draw")
	assert_false(player.shop_locked, "turn start auto-unlocks")
	assert_eq(player.shop_slots, before, "locked slots preserved")

	var next: Dictionary = ShopPoolRulesScript.refresh(
		state, "player", ShopPoolRulesScript.MODE_TURN_START, null
	)
	assert_eq(int(next.returned), 5, "unlocked shop is returned next turn")
	assert_eq(int(next.drawn.size()), 5, "unlocked shop redraws five")
	assert_false(player.shop_locked, "still unlocked")


func test_manual_refresh_clears_lock_and_redraws_all() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.shop_level = 1
	ShopPoolRulesScript.refresh(state, "player", ShopPoolRulesScript.MODE_MANUAL, null)
	player.shop_locked = true

	var result: Dictionary = ShopPoolRulesScript.refresh(
		state, "player", ShopPoolRulesScript.MODE_MANUAL, null
	)
	assert_eq(int(result.returned), 5, "manual refresh returns even locked slots")
	assert_eq(int(result.drawn.size()), 5, "manual refresh redraws all")
	assert_false(player.shop_locked, "manual refresh clears lock")


func test_return_copies_caps_at_initial() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.shop_owned["a1"] = 3
	state.shop_pool.remaining["a1"] = 18
	var returned := ShopPoolRulesScript.return_copies(state, "player", "a1", 5)
	assert_eq(returned, 3, "return capped by initial copies")
	assert_eq(int(state.shop_pool.remaining["a1"]), 21, "pool back to initial")
	assert_eq(int(player.shop_owned.get("a1", -1)), 0, "owned copies consumed")

	var again := ShopPoolRulesScript.return_copies(state, "player", "a1", 5)
	assert_eq(again, 0, "cannot exceed initial copies")


func test_return_copies_rejects_untracked_copy() -> void:
	var state = _state()
	var enemy = state.get_player("enemy")
	enemy.shop_owned["a1"] = 3
	state.shop_pool.remaining["a1"] = 18
	var returned := ShopPoolRulesScript.return_copies(state, "player", "a1", 3)
	assert_eq(returned, 0, "untracked copy must not overfill the pool")
	assert_eq(int(state.shop_pool.remaining["a1"]), 18, "pool unchanged")


func test_copies_for_star() -> void:
	assert_eq(ShopPoolRulesScript.copies_for_star(1), 1)
	assert_eq(ShopPoolRulesScript.copies_for_star(2), 3)
	assert_eq(ShopPoolRulesScript.copies_for_star(3), 9)
	assert_eq(ShopPoolRulesScript.copies_for_star(0), 0)


func test_sold_out_flags() -> void:
	var state = _state()
	state.shop_pool.remaining["a1"] = 0
	state.shop_pool.remaining["c2"] = 0
	var flags: Dictionary = ShopPoolRulesScript.sold_out_flags(state)
	assert_true(bool(flags.get("a1", false)), "a1 sold out")
	assert_true(bool(flags.get("c2", false)), "c2 sold out")
	assert_false(bool(flags.get("b1", true)), "b1 still available")


func test_weighted_pick_uses_remaining_copies() -> void:
	var rng := BattleRNGScript.new(1)
	assert_eq(rng.pick_weighted_with_roll(["a", "b"], [2, 1], 1), "a", "roll 1")
	assert_eq(rng.pick_weighted_with_roll(["a", "b"], [2, 1], 2), "a", "roll 2")
	assert_eq(rng.pick_weighted_with_roll(["a", "b"], [2, 1], 3), "b", "roll 3")
	assert_eq(rng.pick_weighted_with_roll(["a", "b"], [2, 1], 99), "b", "roll clamps")
