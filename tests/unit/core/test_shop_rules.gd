extends "res://tests/test_case.gd"

const ShopRulesScript = preload("res://core/rules/shop_rules.gd")
const PlayerStateScript = preload("res://core/model/player_state.gd")
const MatchStateScript = preload("res://core/model/match_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")


func _pool() -> Dictionary:
	return {"upgrade_costs": [6, 10, 15, 21]}


func _player(gold := 100):
	var player = PlayerStateScript.new()
	player.setup("player", "h_p", "player_hero")
	player.gold = gold
	return player


func _state(max_rounds := 5):
	var state = MatchStateScript.new()
	var ok: bool = state.setup(
		{"first_side": "player", "max_rounds": max_rounds, "heroes": {"player": "h_p", "enemy": "h_e"}},
		{
			"h_p": {"is_hero": true, "rarity": 0, "stats": {
				"hp": 30, "atk": 1, "spd": 1, "mov": 1, "rng": 1,
			}},
			"h_e": {"is_hero": true, "rarity": 0, "stats": {
				"hp": 30, "atk": 1, "spd": 1, "mov": 1, "rng": 1,
			}},
		},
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


func test_upgrade_cost_table() -> void:
	var pool := _pool()
	assert_eq(ShopRulesScript.max_level(pool), 5)
	assert_eq(ShopRulesScript.base_upgrade_cost(pool, 1), 6)
	assert_eq(ShopRulesScript.base_upgrade_cost(pool, 2), 10)
	assert_eq(ShopRulesScript.base_upgrade_cost(pool, 3), 15)
	assert_eq(ShopRulesScript.base_upgrade_cost(pool, 4), 21)
	assert_eq(ShopRulesScript.base_upgrade_cost(pool, 5), 0)


func test_upgrade_spends_gold_and_resets_discount() -> void:
	var pool := _pool()
	var player = _player(100)
	assert_eq(ShopRulesScript.current_upgrade_cost(player, pool), 6)

	var result: Dictionary = ShopRulesScript.upgrade(player, pool)
	assert_true(result.ok, "first upgrade ok")
	assert_eq(result.get("cost", -1), 6, "first upgrade cost")
	assert_eq(player.gold, 94, "gold after upgrade")
	assert_eq(player.shop_level, 2, "level after upgrade")
	assert_eq(player.shop_upgrade_discount, 0, "discount reset")
	assert_eq(ShopRulesScript.current_upgrade_cost(player, pool), 10, "next level cost is unchanged")


func test_turn_end_discount_floor_zero_and_reset_on_upgrade() -> void:
	var pool := _pool()
	var player = _player(100)

	for i in 6:
		ShopRulesScript.apply_turn_end(player, pool)
	assert_eq(player.shop_upgrade_discount, 6, "discount reaches base cost")
	assert_eq(ShopRulesScript.current_upgrade_cost(player, pool), 0, "cost floors at zero")

	ShopRulesScript.apply_turn_end(player, pool)
	assert_eq(player.shop_upgrade_discount, 6, "discount does not go past base cost")

	var result: Dictionary = ShopRulesScript.upgrade(player, pool)
	assert_true(result.ok, "free upgrade ok")
	assert_eq(result.get("cost", -1), 0, "free upgrade costs zero")
	assert_eq(player.gold, 100, "free upgrade does not spend gold")
	assert_eq(player.shop_level, 2, "level up from free upgrade")
	assert_eq(player.shop_upgrade_discount, 0, "discount cleared after upgrade")
	assert_eq(ShopRulesScript.current_upgrade_cost(player, pool), 10, "discount does not carry to next level")


func test_insufficient_gold_and_max_level() -> void:
	var pool := _pool()
	var player = _player(5)
	var result: Dictionary = ShopRulesScript.upgrade(player, pool)
	assert_false(result.ok, "upgrade without enough gold fails")
	assert_eq(result.get("error_code", ""), ShopRulesScript.ERR_NOT_ENOUGH_GOLD)
	assert_eq(player.shop_level, 1, "failed upgrade keeps level")
	assert_eq(player.gold, 5, "failed upgrade keeps gold")

	player.gold = 999
	player.shop_level = 5
	result = ShopRulesScript.upgrade(player, pool)
	assert_false(result.ok, "upgrade at max level fails")
	assert_eq(result.get("error_code", ""), ShopRulesScript.ERR_MAX_LEVEL)


func test_match_flow_applies_discount_to_ending_side_only() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var pool := _pool()

	MatchFlowScript.end_turn(state, "player", {}, pool)
	assert_eq(state.get_player("player").shop_upgrade_discount, 1, "ending side gets discount")
	assert_eq(state.get_player("enemy").shop_upgrade_discount, 0, "other side is untouched")
	assert_eq(ShopRulesScript.current_upgrade_cost(state.get_player("player"), pool), 5)
	assert_eq(ShopRulesScript.current_upgrade_cost(state.get_player("enemy"), pool), 6)
