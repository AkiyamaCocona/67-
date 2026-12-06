extends "res://tests/test_case.gd"

const ActionRulesScript = preload("res://core/rules/action_rules.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")


func _unit():
	var unit = BattleUnitScript.new()
	unit.setup_from_data("u1", "ink_blade", {
		"stats": {"hp": 10, "atk": 1, "def": 0, "res": 0, "spd": 1, "mov": 1, "rng": 1},
		"rarity": 1,
	}, "player", Vector2i.ZERO)
	return unit


func test_summoning_sickness() -> void:
	var unit = _unit()
	unit.entered_board_this_turn = true
	assert_true(ActionRulesScript.is_summoning_sick(unit))
	assert_false(ActionRulesScript.can_act(unit))
	assert_eq(ActionRulesScript.available_actions(unit).size(), 0)

	unit.entered_board_this_turn = false
	assert_false(ActionRulesScript.is_summoning_sick(unit))
	assert_true(ActionRulesScript.can_act(unit))
	assert_true(ActionRulesScript.can_activate(unit))
	assert_eq(ActionRulesScript.available_actions(unit).size(), 4)


func test_one_action_per_turn() -> void:
	var unit = _unit()
	assert_true(ActionRulesScript.can_act(unit))
	unit.mark_acted()
	assert_false(ActionRulesScript.can_act(unit))
	assert_eq(ActionRulesScript.available_actions(unit).size(), 0)


func test_dead_unit_cannot_act() -> void:
	var unit = _unit()
	unit.take_damage(999)
	assert_false(ActionRulesScript.can_act(unit))
	assert_eq(ActionRulesScript.available_actions(unit).size(), 0)
