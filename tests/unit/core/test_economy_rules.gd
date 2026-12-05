extends "res://tests/test_case.gd"

const EconomyRulesScript = preload("res://core/rules/economy_rules.gd")
const PlayerStateScript = preload("res://core/model/player_state.gd")


func test_fixed_reset() -> void:
	var economy := {
		"mode": "fixed_reset",
		"grant_per_turn": 100,
		"reset_on_turn_start": true,
		"xp_per_turn": 2,
		"max_turns_per_side": 30,
		"timeout_result": "draw",
	}
	assert_eq(EconomyRulesScript.grant_for_turn(economy, 1), 100)
	assert_eq(EconomyRulesScript.grant_for_turn(economy, 10), 100)

	var player = PlayerStateScript.new()
	player.gold = 55
	player.xp = 0
	assert_eq(EconomyRulesScript.apply_turn_start(player, economy, 1), 100)
	assert_eq(player.gold, 100)
	assert_eq(player.xp, 2)


func test_ramp_reset() -> void:
	var economy := {
		"mode": "ramp_reset",
		"first_turn_grant": 3,
		"grant_increment": 1,
		"grant_cap": 10,
		"reset_on_turn_start": true,
		"xp_per_turn": 2,
	}
	assert_eq(EconomyRulesScript.grant_for_turn(economy, 1), 3)
	assert_eq(EconomyRulesScript.grant_for_turn(economy, 2), 4)
	assert_eq(EconomyRulesScript.grant_for_turn(economy, 8), 10)
	assert_eq(EconomyRulesScript.grant_for_turn(economy, 100), 10)


func test_max_turns() -> void:
	var economy := {"max_turns_per_side": 30, "timeout_result": "draw"}
	assert_eq(EconomyRulesScript.max_turns_per_side(economy), 30)
	assert_eq(EconomyRulesScript.timeout_result(economy), "draw")
