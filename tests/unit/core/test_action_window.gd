extends "res://tests/test_case.gd"

const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const ActionWindowScript = preload("res://core/rules/action_window.gd")


func _unit(id: String, side: String, spd: int):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(id, id, {
		"stats": {"hp": 10, "atk": 1, "def": 0, "res": 0, "spd": spd, "mov": 1, "rng": 1},
		"rarity": 1,
	}, side, Vector2i.ZERO)
	unit.battle_unit_id = id
	return unit


func test_no_speed_sorting() -> void:
	var low = _unit("low", "player", 1)
	var high = _unit("high", "player", 9)
	var mid = _unit("mid", "player", 5)

	var result: Array = ActionWindowScript.get_actionable_units([low, high, mid], "player")

	assert_eq(result.size(), 3)
	assert_eq(result[0].battle_unit_id, "low")
	assert_eq(result[1].battle_unit_id, "high")
	assert_eq(result[2].battle_unit_id, "mid")


func test_filters_enemy_sick_acted_dead() -> void:
	var sick = _unit("sick", "player", 6)
	sick.entered_board_this_turn = true
	var acted = _unit("acted", "player", 6)
	acted.has_acted_this_turn = true
	var dead = _unit("dead", "player", 6)
	dead.alive = false
	var enemy = _unit("enemy", "enemy", 6)
	var alive = _unit("alive", "player", 6)

	var result: Array = ActionWindowScript.get_actionable_units(
		[sick, acted, dead, enemy, alive], "player"
	)

	assert_eq(result.size(), 1)
	assert_eq(result[0].battle_unit_id, "alive")


func test_is_actionable_checks_side() -> void:
	var unit = _unit("u1", "player", 3)
	assert_true(ActionWindowScript.is_actionable(unit, "player"))
	assert_false(ActionWindowScript.is_actionable(unit, "enemy"))
	assert_false(ActionWindowScript.is_actionable(null, "player"))


func test_sandbox_style_spawn_is_not_actionable_until_ready() -> void:
	var spawned = _unit("spawned", "player", 4)
	spawned.entered_board_this_turn = true
	assert_false(ActionWindowScript.is_actionable(spawned, "player"))

	spawned.entered_board_this_turn = false
	assert_true(ActionWindowScript.is_actionable(spawned, "player"))
