extends "res://tests/test_case.gd"

## 出售规则：金币、棋盘/备战席移除、返池份数、英雄/敌方/pending 拒绝。
## 2026-12-09 用户确认：所有星级固定 1 金；1★/2★/3★ 返 1/3/9 份。

const MatchStateScript = preload("res://core/model/match_state.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const StarRulesScript = preload("res://core/rules/star_rules.gd")
const ShopPoolRulesScript = preload("res://core/rules/shop_pool_rules.gd")
const SellRulesScript = preload("res://core/rules/sell_rules.gd")


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


func _piece_def(piece_id: String, rarity := 1) -> Dictionary:
	return {
		"id": piece_id,
		"rarity": rarity,
		"cost": 3,
		"is_hero": false,
		"flags": {"shop_eligible": true, "sellable": true},
		"stats": {"hp": 70, "atk": 12, "mov": 3, "rng": 1},
	}


func _pieces() -> Dictionary:
	return {
		"a1": _piece_def("a1"),
		"b1": _piece_def("b1"),
		"token": _piece_def("token"),
		"clone": _clone_def(),
	}


func _clone_def() -> Dictionary:
	var def := _piece_def("clone")
	def["sell_gold"] = 0
	def["flags"] = {
		"shop_eligible": false, "sellable": true, "summon_only": true, "copyable": false,
	}
	return def


func _pool_data() -> Dictionary:
	return {
		"slots": 5,
		"refresh_cost": 1,
		"draw_mode": "flat_copies",
		"copies_by_rarity": {"1": 21, "2": 18, "3": 15, "4": 12, "5": 9},
		"entries": [
			{"piece_id": "a1"},
			{"piece_id": "b1"},
		],
	}


func _state():
	var state = MatchStateScript.new()
	var ok: bool = state.setup(
		{
			"first_side": "player",
			"max_rounds": 5,
			"heroes": {"player": "h_p", "enemy": "h_e"},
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
	var pool = ShopPoolRulesScript.ensure_pool(state, _pool_data(), _pieces())
	assert_true(pool != null, "pool built")
	state.get_player("player").gold = 30
	state.get_player("enemy").gold = 30
	return state


func _make_unit(state, side: String, piece_id: String, star: int, cell: Vector2i, unit_id: String):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, piece_id, _pieces()[piece_id], side, cell, star)
	StarRulesScript.apply_to_unit(unit, _pieces()[piece_id], state.star_scaling)
	state.get_player(side).add_unit(unit)
	assert_true(state.board.place(unit_id, cell), "unit placed at %s" % str(cell))
	return unit


func test_sell_board_unit_gives_one_gold_and_returns_one_copy() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.shop_owned["a1"] = 1
	state.shop_pool.remaining["a1"] = 20
	_make_unit(state, "player", "a1", 1, Vector2i(1, 7), "player_a1_sell")

	var result: Dictionary = SellRulesScript.sell_unit(
		state, "player", "player_a1_sell", _pieces(), 1
	)
	assert_true(bool(result.get("ok", false)), "sell should succeed")
	assert_eq(str(result.get("source", "")), SellRulesScript.SOURCE_BOARD, "source board")
	assert_eq(int(result.get("star", 0)), 1, "star 1")
	assert_eq(int(result.get("gold", 0)), 1, "one gold")
	assert_eq(int(result.get("returned", 0)), 1, "one copy returned")
	assert_eq(int(player.gold), 31, "gold added")
	assert_eq(state.board.unit_at(Vector2i(1, 7)), "", "board cell cleared")
	assert_eq(player.get_unit("player_a1_sell"), null, "unit removed from player")
	assert_eq(int(state.shop_pool.remaining.get("a1", 0)), 21, "pool copy returned")
	assert_eq(int(player.shop_owned.get("a1", 0)), 0, "owned copy consumed")


func test_sell_bench_two_star_returns_three_copies() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.shop_owned["a1"] = 3
	state.shop_pool.remaining["a1"] = 18
	player.set_bench_piece(0, "a1", 2)

	var result: Dictionary = SellRulesScript.sell_bench(state, "player", 0, _pieces(), 1)
	assert_true(bool(result.get("ok", false)), "bench sell should succeed")
	assert_eq(str(result.get("source", "")), SellRulesScript.SOURCE_BENCH, "source bench")
	assert_eq(int(result.get("star", 0)), 2, "star 2")
	assert_eq(int(result.get("returned", 0)), 3, "three copies returned")
	assert_eq(int(player.gold), 31, "one gold for 2 star as well")
	assert_eq(player.bench_piece(0), "", "bench slot cleared")
	assert_eq(int(state.shop_pool.remaining.get("a1", 0)), 21, "pool refilled")
	assert_eq(int(player.shop_owned.get("a1", 0)), 0, "owned copies consumed")


func test_sell_bench_three_star_returns_nine_copies() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.shop_owned["a1"] = 9
	state.shop_pool.remaining["a1"] = 12
	player.set_bench_piece(0, "a1", 3)

	var result: Dictionary = SellRulesScript.sell_bench(state, "player", 0, _pieces(), 1)
	assert_true(bool(result.get("ok", false)), "3 star sell should succeed")
	assert_eq(int(result.get("returned", 0)), 9, "nine copies returned")
	assert_eq(int(player.gold), 31, "3 star still sells for one gold")
	assert_eq(int(state.shop_pool.remaining.get("a1", 0)), 21, "pool refilled")
	assert_eq(int(player.shop_owned.get("a1", 0)), 0, "owned copies consumed")


func test_sell_any_own_board_cell_including_enemy_half() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.shop_owned["a1"] = 1
	state.shop_pool.remaining["a1"] = 20
	_make_unit(state, "player", "a1", 1, Vector2i(1, 1), "player_a1_forward")

	var result: Dictionary = SellRulesScript.sell_unit(
		state, "player", "player_a1_forward", _pieces(), 1
	)
	assert_true(bool(result.get("ok", false)), "forward unit can be sold")
	assert_eq(state.board.unit_at(Vector2i(1, 1)), "", "enemy-half cell cleared")


func test_sell_hero_is_rejected() -> void:
	var state = _state()
	var player = state.get_player("player")
	var hero = state.get_hero("player")
	assert_true(hero != null, "hero exists")

	var result: Dictionary = SellRulesScript.sell_unit(
		state, "player", hero.battle_unit_id, _pieces(), 1
	)
	assert_false(bool(result.get("ok", false)), "hero cannot be sold")
	assert_eq(str(result.get("error_code", "")), SellRulesScript.ERR_HERO_RESTRICTED, "hero error")
	assert_eq(int(player.gold), 30, "no gold for hero")
	assert_true(player.get_unit(hero.battle_unit_id) != null, "hero stays on board")


func test_sell_rejects_enemy_side_and_pending_merge() -> void:
	var state = _state()
	var enemy = state.get_player("enemy")
	enemy.shop_owned["a1"] = 1
	state.shop_pool.remaining["a1"] = 20
	_make_unit(state, "enemy", "a1", 1, Vector2i(1, 0), "enemy_a1_sell")

	var wrong_side: Dictionary = SellRulesScript.sell_unit(
		state, "player", "enemy_a1_sell", _pieces(), 1
	)
	assert_false(bool(wrong_side.get("ok", false)), "cannot sell enemy unit")
	assert_eq(str(wrong_side.get("error_code", "")), SellRulesScript.ERR_NO_UNIT, "not a player unit")

	var not_turn: Dictionary = SellRulesScript.sell_unit(
		state, "enemy", "enemy_a1_sell", _pieces(), 1
	)
	assert_false(bool(not_turn.get("ok", false)), "cannot sell on enemy turn")
	assert_eq(str(not_turn.get("error_code", "")), SellRulesScript.ERR_NOT_YOUR_TURN, "turn error")

	state.pending_merge = {
		"side": "player",
		"piece_id": "a1",
		"star": 2,
		"bonuses": {},
	}
	var pending: Dictionary = SellRulesScript.sell_bench(state, "player", 0, _pieces(), 1)
	assert_false(bool(pending.get("ok", false)), "pending merge blocks selling")
	assert_eq(str(pending.get("error_code", "")), SellRulesScript.ERR_PENDING_MERGE, "pending error")


func test_sell_rejects_empty_bench_and_missing_unit() -> void:
	var state = _state()
	var player = state.get_player("player")
	var empty: Dictionary = SellRulesScript.sell_bench(state, "player", 0, _pieces(), 1)
	assert_false(bool(empty.get("ok", false)), "empty bench cannot be sold")
	assert_eq(str(empty.get("error_code", "")), SellRulesScript.ERR_BENCH_EMPTY, "bench empty error")

	var missing: Dictionary = SellRulesScript.sell_unit(
		state, "player", "no_such_unit", _pieces(), 1
	)
	assert_false(bool(missing.get("ok", false)), "missing unit cannot be sold")
	assert_eq(str(missing.get("error_code", "")), SellRulesScript.ERR_NO_UNIT, "missing unit error")
	assert_eq(int(player.gold), 30, "no gold on rejected sales")


func test_sell_non_pool_piece_still_gives_gold_but_returns_zero_copies() -> void:
	var state = _state()
	var player = state.get_player("player")
	_make_unit(state, "player", "token", 1, Vector2i(1, 7), "player_token_sell")

	var result: Dictionary = SellRulesScript.sell_unit(
		state, "player", "player_token_sell", _pieces(), 1
	)
	assert_true(bool(result.get("ok", false)), "non-pool piece can be sold")
	assert_eq(int(result.get("gold", 0)), 1, "still one gold")
	assert_eq(int(result.get("returned", 0)), 0, "no pool copies for untracked token")
	assert_eq(int(player.gold), 31, "gold added")


func test_sell_clone_is_zero_gold_and_zero_pool_return() -> void:
	var state = _state()
	var player = state.get_player("player")
	_make_unit(state, "player", "clone", 1, Vector2i(1, 7), "p_clone_sell")
	var result: Dictionary = SellRulesScript.sell_unit(
		state, "player", "p_clone_sell", _pieces(), 1
	)
	assert_true(bool(result.get("ok", false)), "clone can be sold")
	assert_eq(int(result.get("gold", 0)), 0, "clone sells for 0 gold (piece data)")
	assert_eq(int(result.get("returned", 0)), 0, "summon-only piece returns 0 copies")
	assert_eq(int(player.gold), 30, "no gold added")
	assert_eq(player.get_unit("p_clone_sell"), null, "clone removed")


func test_piece_sell_gold_overrides_fallback() -> void:
	var state = _state()
	var player = state.get_player("player")
	var pieces := _pieces()
	var def: Dictionary = pieces["a1"]
	def["sell_gold"] = 2
	pieces["a1"] = def
	_make_unit(state, "player", "a1", 1, Vector2i(1, 7), "p_a1_priced")
	var result: Dictionary = SellRulesScript.sell_unit(
		state, "player", "p_a1_priced", pieces, 1
	)
	assert_true(bool(result.get("ok", false)), "sale ok")
	assert_eq(int(result.get("gold", 0)), 2, "piece sell_gold overrides fallback 1")
	assert_eq(int(player.gold), 32, "two gold added")


func test_sell_acted_unit_is_allowed_and_does_not_end_match() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.shop_owned["a1"] = 1
	state.shop_pool.remaining["a1"] = 20
	var unit = _make_unit(state, "player", "a1", 1, Vector2i(1, 7), "player_a1_acted")
	unit.has_acted_this_turn = true

	var result: Dictionary = SellRulesScript.sell_unit(
		state, "player", "player_a1_acted", _pieces(), 1
	)
	assert_true(bool(result.get("ok", false)), "acted unit can still be sold")
	assert_eq(state.winner, "", "selling does not end the match")
