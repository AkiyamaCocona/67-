extends "res://tests/test_case.gd"

## 通用词条：先攻免除上场当回合的召唤失调，但不增加本回合行动次数。

const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const KeywordRulesScript = preload("res://core/rules/keyword_rules.gd")


func _unit(traits: Array = []):
	var unit = BattleUnitScript.new()
	unit.setup_from_data("u1", "monkey_king", {
		"rarity": 1,
		"stats": {"hp": 3, "atk": 3, "mov": 2, "rng": 1},
		"traits": traits,
	}, "player", Vector2i(0, 0))
	return unit


func test_piece_data_traits_load_into_unit() -> void:
	var unit = _unit(["first_strike"])
	assert_true(unit.has_trait("first_strike"), "trait loaded from piece data")
	assert_true(KeywordRulesScript.has_first_strike(unit), "first strike helper")


func test_first_strike_skips_summoning_sickness() -> void:
	var unit = _unit(["first_strike"])
	KeywordRulesScript.mark_summoned(unit)
	assert_true(unit.summoned_this_turn, "still recorded as summoned")
	assert_false(unit.entered_board_this_turn, "first strike is not summoning sick")


func test_normal_unit_stays_sick() -> void:
	var unit = _unit()
	KeywordRulesScript.mark_summoned(unit)
	assert_true(unit.summoned_this_turn, "summoned")
	assert_true(unit.entered_board_this_turn, "without the keyword the unit is sick")


func test_mark_summoned_keeps_used_action() -> void:
	var unit = _unit(["first_strike"])
	unit.has_acted_this_turn = true
	KeywordRulesScript.mark_summoned(unit)
	assert_true(unit.has_acted_this_turn, "redeploying does not refill the action")
