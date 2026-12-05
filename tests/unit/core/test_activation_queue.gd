extends "res://tests/test_case.gd"

const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const ActivationQueueScript = preload("res://core/rules/activation_queue.gd")


func _unit(id: String, side: String, spd: int):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(id, id, {
		"stats": {"hp": 10, "atk": 1, "def": 0, "res": 0, "spd": spd, "mov": 1, "rng": 1},
		"rarity": 1,
	}, side, Vector2i.ZERO)
	unit.battle_unit_id = id
	return unit


func test_filter_and_sort() -> void:
	var a = _unit("a", "player", 5)
	var b = _unit("b", "player", 7)
	var c = _unit("c", "enemy", 9)
	var queue: Array = ActivationQueueScript.build([a, b, c], "player")
	assert_eq(queue.size(), 2)
	assert_eq(queue[0].battle_unit_id, "b")
	assert_eq(queue[1].battle_unit_id, "a")


func test_excludes_sick_acted_dead() -> void:
	var sick = _unit("sick", "player", 6)
	sick.entered_board_this_turn = true
	var acted = _unit("acted", "player", 6)
	acted.has_acted_this_turn = true
	var dead = _unit("dead", "player", 6)
	dead.alive = false
	var alive = _unit("alive", "player", 6)

	var queue: Array = ActivationQueueScript.build([sick, acted, dead, alive], "player")
	assert_eq(queue.size(), 1)
	assert_eq(queue[0].battle_unit_id, "alive")
