extends "res://tests/test_case.gd"

const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const TargetingRulesScript = preload("res://core/rules/targeting_rules.gd")
const TreasureRulesScript = preload("res://core/rules/treasure_rules.gd")


func _unit(pos: Vector2i, attack_pattern := "any", rng := 1):
	var unit = BattleUnitScript.new()
	unit.setup_from_data("u1", "ink_blade", {
		"stats": {"hp": 70, "atk": 12, "mov": 3, "rng": rng},
		"rarity": 1,
		"attack_pattern": attack_pattern,
	}, "player", pos)
	return unit


func _treasures(bonus := 1) -> Dictionary:
	return {
		"dinghai_shenzhen": {
			"id": "dinghai_shenzhen",
			"type": "treasure",
			"unique": true,
			"effects": [{"type": "attack_modifier", "range_bonus": bonus}],
		},
	}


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


# --- 前方三格（forward_arc） ---

func test_forward_arc_player_three_cells() -> void:
	var unit = _unit(Vector2i(3, 3), "forward_arc", 1)
	var cells: Array[Vector2i] = TargetingRulesScript.attack_cells(unit)
	assert_eq(cells.size(), 3)
	assert_true(cells.has(Vector2i(2, 2)))
	assert_true(cells.has(Vector2i(3, 2)))
	assert_true(cells.has(Vector2i(4, 2)))
	assert_false(cells.has(Vector2i(3, 4)), "does not attack backwards")
	assert_false(cells.has(Vector2i(2, 3)), "does not attack sideways")


func test_forward_arc_enemy_mirrors() -> void:
	var unit = _unit(Vector2i(3, 3), "forward_arc", 1)
	unit.side = "enemy"
	var cells: Array[Vector2i] = TargetingRulesScript.attack_cells(unit)
	assert_true(cells.has(Vector2i(3, 4)), "enemy forward is down")
	assert_false(cells.has(Vector2i(3, 2)), "enemy does not attack backwards")


func test_forward_arc_range_check() -> void:
	var unit = _unit(Vector2i(3, 3), "forward_arc", 1)
	assert_true(TargetingRulesScript.is_in_attack_range_to_cell(unit, Vector2i(2, 2)))
	assert_true(TargetingRulesScript.is_in_attack_range_to_cell(unit, Vector2i(3, 2)))
	assert_false(TargetingRulesScript.is_in_attack_range_to_cell(unit, Vector2i(3, 4)))
	assert_false(TargetingRulesScript.is_in_attack_range_to_cell(unit, Vector2i(5, 2)))


func test_forward_arc_rng_2_two_rows_three_cols_player() -> void:
	var unit = _unit(Vector2i(3, 3), "forward_arc", 2)
	var cells: Array[Vector2i] = TargetingRulesScript.attack_cells(unit)
	assert_eq(cells.size(), 6, "2 rows x 3 cols")
	for x in [2, 3, 4]:
		assert_true(cells.has(Vector2i(x, 2)), "front row 1")
		assert_true(cells.has(Vector2i(x, 1)), "front row 2")
	assert_false(cells.has(Vector2i(3, 4)), "backward excluded")
	assert_false(cells.has(Vector2i(1, 2)), "lateral 2 excluded")
	assert_false(cells.has(Vector2i(3, 0)), "depth 3 excluded")


func test_forward_arc_rng_2_enemy_mirrors() -> void:
	var unit = _unit(Vector2i(3, 3), "forward_arc", 2)
	unit.side = "enemy"
	var cells: Array[Vector2i] = TargetingRulesScript.attack_cells(unit)
	assert_eq(cells.size(), 6, "enemy 2 rows x 3 cols downward")
	for x in [2, 3, 4]:
		assert_true(cells.has(Vector2i(x, 4)))
		assert_true(cells.has(Vector2i(x, 5)))
	assert_false(cells.has(Vector2i(3, 1)), "enemy does not attack backwards")


func test_forward_arc_rng_2_range_check() -> void:
	var unit = _unit(Vector2i(3, 3), "forward_arc", 2)
	assert_true(TargetingRulesScript.is_in_attack_range_to_cell(unit, Vector2i(3, 2)))
	assert_true(TargetingRulesScript.is_in_attack_range_to_cell(unit, Vector2i(2, 1)))
	assert_false(TargetingRulesScript.is_in_attack_range_to_cell(unit, Vector2i(1, 1)),
		"lateral 2 not in forward_arc")
	assert_false(TargetingRulesScript.is_in_attack_range_to_cell(unit, Vector2i(3, 0)),
		"depth 3 out of range")
	assert_false(TargetingRulesScript.is_in_attack_range_to_cell(unit, Vector2i(3, 4)),
		"backward out of range")


func test_treasure_range_bonus_keeps_pattern() -> void:
	var treasures := _treasures(1)
	# 猴哥：forward_arc rng1 -> rng2，正前方 2 行 × 3 列。
	var monkey = _unit(Vector2i(3, 3), "forward_arc", 1)
	monkey.equip_treasure("dinghai_shenzhen")
	assert_eq(TargetingRulesScript.attack_cells(monkey).size(), 3, "no treasures dict = base")
	assert_eq(TargetingRulesScript.attack_cells(monkey, treasures).size(), 6,
		"equipped forward_arc 2 rows x 3 cols")
	assert_true(TargetingRulesScript.is_in_attack_range_to_cell(
		monkey, Vector2i(3, 1), treasures
	), "row 2 forward reachable")
	assert_false(TargetingRulesScript.is_in_attack_range_to_cell(
		monkey, Vector2i(3, 1)
	), "without treasures base range still rng1")
	assert_false(TargetingRulesScript.is_in_attack_range_to_cell(
		monkey, Vector2i(1, 2), treasures
	), "forward_arc stays 3 columns wide")

	# 1C（any）-> 2C（切比雪夫 ≤2，24 格）。
	var any_unit = _unit(Vector2i(3, 3), "any", 1)
	any_unit.equip_treasure("dinghai_shenzhen")
	var any_cells: Array[Vector2i] = TargetingRulesScript.attack_cells(any_unit, treasures)
	assert_eq(any_cells.size(), 24, "1C -> 2C")
	assert_true(any_cells.has(Vector2i(2, 2)))
	assert_true(any_cells.has(Vector2i(3, 1)))

	# 2M（orthogonal）-> 3M（曼哈顿 ≤3，24 格）。
	var orth = _unit(Vector2i(3, 3), "orthogonal", 2)
	orth.equip_treasure("dinghai_shenzhen")
	var orth_cells: Array[Vector2i] = TargetingRulesScript.attack_cells(orth, treasures)
	assert_eq(orth_cells.size(), 24, "2M -> 3M")
	assert_true(orth_cells.has(Vector2i(6, 3)))
	assert_false(orth_cells.has(Vector2i(6, 4)), "stays orthogonal")

	# 有效普攻参数：形状不变，rng+1。
	var profile: Dictionary = TreasureRulesScript.effective_attack(monkey, treasures)
	assert_eq(str(profile.get("attack_pattern", "")), "forward_arc", "pattern unchanged")
	assert_eq(int(profile.get("rng", 0)), 2, "rng 1 + 1")
