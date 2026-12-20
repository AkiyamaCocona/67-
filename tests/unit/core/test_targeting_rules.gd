extends "res://tests/test_case.gd"

const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const MatchStateScript = preload("res://core/model/match_state.gd")
const BoardStateScript = preload("res://core/model/board_state.gd")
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


# --- 敌方攻击法天象地：按悬停 footprint 格逐格判射程（target_cell 全程保真） ---

func _state_with_fatian_target(center := Vector2i(3, 3)) -> Dictionary:
	var state = MatchStateScript.new()
	state.board = BoardStateScript.new()
	state.board.setup(8, 8)
	# 法天象地目标（enemy）中心 center，footprint = center ±1（9 格同 id）。
	var target = _unit(center, "any", 1)
	target.side = "enemy"
	target.battle_unit_id = "e_fatian"
	target.fatian_active = true
	target.fatian_form = {
		"active": true, "center": center, "mult": 5,
		"footprint_radius": 1, "attack_radius": 3,
	}
	state.board.place(target.battle_unit_id, center)
	var footprint: Array[Vector2i] = []
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			footprint.append(center + Vector2i(dx, dy))
	assert_true(state.board.place_footprint(target.battle_unit_id, footprint), "place footprint")
	return {"state": state, "target": target, "footprint": footprint}


func test_can_attack_cell_judges_hovered_footprint_cell() -> void:
	var fixture := _state_with_fatian_target(Vector2i(3, 3))
	var state = fixture.state
	var target = fixture.target
	# rng=2（any）攻击者中心在 (0,3)：到目标中心切比雪夫 3 = 超程；
	# 最近 footprint 格 (2,3) 距离 2 = 在程内。
	var attacker = _unit(Vector2i(0, 3), "any", 2)
	assert_false(
		TargetingRulesScript.can_attack_cell(state, attacker, target, Vector2i(3, 3)),
		"center out of range -> false"
	)
	assert_true(
		TargetingRulesScript.can_attack_cell(state, attacker, target, Vector2i(2, 3)),
		"in-range footprint cell -> true"
	)
	assert_true(
		TargetingRulesScript.can_attack_cell(state, attacker, target, Vector2i(2, 2)),
		"another in-range footprint cell -> true"
	)
	assert_false(
		TargetingRulesScript.can_attack_cell(state, attacker, target, Vector2i(4, 3)),
		"footprint cell still out of range -> false"
	)
	assert_false(
		TargetingRulesScript.can_attack_cell(state, attacker, target, Vector2i(1, 3)),
		"non-footprint cell -> false"
	)


func test_can_attack_cell_hover_out_of_range_not_rescued_by_other_cell() -> void:
	var fixture := _state_with_fatian_target(Vector2i(3, 3))
	var state = fixture.state
	var target = fixture.target
	# 悬停 (4,3) 在程外；即便同单位 (2,3) 在程内，也不自动吸附 / 不整体命中。
	var attacker = _unit(Vector2i(0, 3), "any", 2)
	assert_false(
		TargetingRulesScript.can_attack_cell(state, attacker, target, Vector2i(4, 3)),
		"hovered out-of-range cell false despite another in-range cell"
	)


func test_can_attack_unit_target_cell_override_and_sentinel() -> void:
	var fixture := _state_with_fatian_target(Vector2i(3, 3))
	var target = fixture.target
	var attacker = _unit(Vector2i(0, 3), "any", 2)
	assert_false(TargetingRulesScript.can_attack_unit(attacker, target), "sentinel uses center -> out of range")
	assert_true(
		TargetingRulesScript.can_attack_unit(attacker, target, {}, Vector2i(2, 3)),
		"explicit in-range cell -> true"
	)
	assert_false(
		TargetingRulesScript.can_attack_unit(attacker, target, {}, Vector2i(4, 3)),
		"explicit out-of-range cell -> false"
	)


func test_hero_attacker_uses_hovered_cell_too() -> void:
	var fixture := _state_with_fatian_target(Vector2i(3, 3))
	var state = fixture.state
	var target = fixture.target
	var hero = BattleUnitScript.new()
	hero.setup_from_data("h_attacker", "hero", {
		"is_hero": true, "rarity": 0, "attack_pattern": "any",
		"stats": {"hp": 30, "atk": 10, "mov": 1, "rng": 2},
	}, "player", Vector2i(0, 3))
	assert_true(hero.is_hero, "hero attacker")
	assert_true(
		TargetingRulesScript.can_attack_cell(state, hero, target, Vector2i(2, 3)),
		"hero can attack hovered in-range footprint cell"
	)
	assert_false(
		TargetingRulesScript.can_attack_cell(state, hero, target, Vector2i(3, 3)),
		"hero center out of range still false"
	)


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
