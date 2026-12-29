extends "res://tests/test_case.gd"

const EconomyRulesScript = preload("res://core/rules/economy_rules.gd")
const PlayerStateScript = preload("res://core/model/player_state.gd")


func test_fixed_reset() -> void:
	var economy := {
		"mode": "fixed_reset",
		"grant_per_turn": 100,
		"reset_on_turn_start": true,
		"max_turns_per_side": 30,
		"timeout_result": "draw",
	}
	assert_eq(EconomyRulesScript.grant_for_turn(economy, 1), 100)
	assert_eq(EconomyRulesScript.grant_for_turn(economy, 10), 100)

	var player = PlayerStateScript.new()
	player.gold = 55
	assert_eq(EconomyRulesScript.apply_turn_start(player, economy, 1), 100)
	assert_eq(player.gold, 100)


func test_ramp_reset() -> void:
	var economy := {
		"mode": "ramp_reset",
		"first_turn_grant": 3,
		"grant_increment": 1,
		"grant_cap": 10,
		"reset_on_turn_start": true,
	}
	assert_eq(EconomyRulesScript.grant_for_turn(economy, 1), 3)
	assert_eq(EconomyRulesScript.grant_for_turn(economy, 2), 4)
	assert_eq(EconomyRulesScript.grant_for_turn(economy, 8), 10)
	assert_eq(EconomyRulesScript.grant_for_turn(economy, 100), 10)


func test_max_turns() -> void:
	var economy := {"max_turns_per_side": 30, "timeout_result": "draw"}
	assert_eq(EconomyRulesScript.max_turns_per_side(economy), 30)
	assert_eq(EconomyRulesScript.timeout_result(economy), "draw")


func test_gold_cap_bonus_added_above_base_and_cap() -> void:
	# 2026-12-30 用户确认：每回合金币总上限封顶 999 金（基础 + bonus 之后封顶）。
	assert_eq(EconomyRulesScript.GOLD_CAP_TOTAL_MAX, 999, "total gold cap constant 999")
	# 测试固定重置：100 + bonus，总上限 999。
	var fixed := {
		"mode": "fixed_reset",
		"grant_per_turn": 100,
		"reset_on_turn_start": true,
	}
	assert_eq(EconomyRulesScript.grant_for_turn(fixed, 1), 100, "default bonus 0 unchanged")
	assert_eq(EconomyRulesScript.grant_for_turn(fixed, 1, 2), 102, "fixed 100 + 2 = 102")
	assert_eq(EconomyRulesScript.grant_for_turn(fixed, 9, -5), 100, "negative bonus ignored")
	assert_eq(EconomyRulesScript.grant_for_turn(fixed, 1, 898), 998, "fixed 100 + 898 = 998")
	assert_eq(EconomyRulesScript.grant_for_turn(fixed, 1, 899), 999, "fixed 100 + 899 -> 999")
	assert_eq(EconomyRulesScript.grant_for_turn(fixed, 1, 900), 999, "fixed 100 + 900 -> 999")
	assert_eq(EconomyRulesScript.grant_for_turn(fixed, 1, 999), 999, "fixed 100 + 999 -> 999")
	# 正式 ramp：先按原逻辑封顶 10，再加 bonus，最后总上限封顶 999。
	var ramp := {
		"mode": "ramp_reset",
		"first_turn_grant": 3,
		"grant_increment": 1,
		"grant_cap": 10,
		"reset_on_turn_start": true,
	}
	assert_eq(EconomyRulesScript.grant_for_turn(ramp, 1, 2), 5, "turn 1: 3 + 2 = 5")
	assert_eq(EconomyRulesScript.grant_for_turn(ramp, 8, 2), 12, "turn 8: cap 10 + 2 = 12")
	assert_eq(EconomyRulesScript.grant_for_turn(ramp, 100, 5), 15, "cap stays 10 + 5 = 15")
	assert_eq(EconomyRulesScript.grant_for_turn(ramp, 8, 989), 999, "cap 10 + 989 -> 999")
	assert_eq(EconomyRulesScript.grant_for_turn(ramp, 8, 999), 999, "cap 10 + 999 -> 999")
	# 未知 / 空 mode：保持旧行为返回 0，不把 bonus 单独发出去。
	assert_eq(
		EconomyRulesScript.grant_for_turn({"mode": "unknown", "grant_per_turn": 100}, 1, 4),
		0, "unknown mode returns 0 even with bonus"
	)
	assert_eq(EconomyRulesScript.grant_for_turn({}, 1, 4), 0, "empty mode returns 0")
	var player = PlayerStateScript.new()
	player.setup("player", "h_p", "hero_p")
	player.gold_cap_bonus = 4
	player.gold = 0
	assert_eq(
		EconomyRulesScript.apply_turn_start(player, ramp, 1), 7,
		"apply_turn_start uses gold_cap_bonus"
	)
	assert_eq(player.gold, 7, "gold reset to base + bonus")
	player.own_turn_index = 1
	assert_eq(EconomyRulesScript.gold_cap_for_player(ramp, player), 7, "gold_cap_for_player")
	assert_eq(EconomyRulesScript.gold_cap_for_player(ramp, null), 0, "null player -> 0")
	# apply_turn_start 与 gold_cap_for_player 在 gold_cap_bonus 很大时也封顶 999。
	player.gold_cap_bonus = 999
	player.own_turn_index = 8
	player.gold = 0
	assert_eq(
		EconomyRulesScript.apply_turn_start(player, ramp, 8), 999,
		"apply_turn_start caps total at 999"
	)
	assert_eq(player.gold, 999, "gold reset to capped 999")
	assert_eq(
		EconomyRulesScript.gold_cap_for_player(ramp, player), 999,
		"gold_cap_for_player caps total at 999"
	)
	# setup 清零 gold_cap_bonus。
	player.setup("player", "h_p", "hero_p")
	assert_eq(player.gold_cap_bonus, 0, "setup clears gold_cap_bonus")
