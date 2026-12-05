extends "res://tests/test_case.gd"

const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const TargetingRulesScript = preload("res://core/rules/targeting_rules.gd")


func _unit(pos: Vector2i, attack_pattern := "any", rng := 1):
	var unit = BattleUnitScript.new()
	unit.setup_from_data("u1", "ink_blade", {
		"stats": {"hp": 70, "atk": 12, "def": 3, "res": 3, "spd": 6, "mov": 3, "rng": rng},
		"rarity": 1,
		"attack_pattern": attack_pattern,
	}, "player", pos)
	return unit


func test_surround_8() -> void:
	var unit = _unit(Vector2i(3, 3), "any", 1)
	var cells: Array[Vector2i] = TargetingRulesScript.attack_cells(unit)
	assert_eq(cells.size(), 8)
	assert_true(cells.has(Vector2i(2, 2)))
	assert_true(cells.has(Vector2i(4, 4)))
	assert_false(cells.has(Vector2i(3, 3)))


func test_orthogonal_4() -> void:
	var unit = _unit(Vector2i(3, 3), "orthogonal", 1)
	var cells: Array[Vector2i] = TargetingRulesScript.attack_cells(unit)
	assert_eq(cells.size(), 4)
	assert_false(cells.has(Vector2i(2, 2)))


func test_range_2_any() -> void:
	var unit = _unit(Vector2i(3, 3), "any", 2)
	var cells: Array[Vector2i] = TargetingRulesScript.attack_cells(unit)
	assert_eq(cells.size(), 24)


func test_can_attack_unit() -> void:
	var attacker = _unit(Vector2i(3, 3), "any", 1)
	var target = _unit(Vector2i(4, 4), "orthogonal", 1)
	target.side = "enemy"
	target.battle_unit_id = "e1"
	assert_true(TargetingRulesScript.can_attack_unit(attacker, target))

	target.pos = Vector2i(5, 5)
	assert_false(TargetingRulesScript.can_attack_unit(attacker, target))
