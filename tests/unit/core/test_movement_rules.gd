extends "res://tests/test_case.gd"

const BoardStateScript = preload("res://core/model/board_state.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const MovementRulesScript = preload("res://core/rules/movement_rules.gd")


func _unit(pos: Vector2i, mov := 2, pattern := "orthogonal"):
	var unit = BattleUnitScript.new()
	unit.setup_from_data("u1", "ink_blade", {
		"stats": {"hp": 70, "atk": 12, "mov": mov, "rng": 1},
		"rarity": 1,
		"move_pattern": pattern,
	}, "player", pos)
	return unit


func test_reachable_open_board() -> void:
	var board = BoardStateScript.new()
	board.setup(8, 8)
	var unit = _unit(Vector2i(3, 3), 2)
	board.place(unit.battle_unit_id, unit.pos)

	var cells: Dictionary = MovementRulesScript.reachable_cells(board, unit)
	assert_eq(cells.size(), 12)
	assert_true(cells.has(Vector2i(3, 1)))
	assert_true(cells.has(Vector2i(2, 2)))
	assert_false(cells.has(Vector2i(0, 0)))
	assert_false(cells.has(Vector2i(3, 3)))


func test_blocked_unit() -> void:
	var board = BoardStateScript.new()
	board.setup(8, 8)
	var unit = _unit(Vector2i(3, 3), 2)
	board.place(unit.battle_unit_id, unit.pos)
	board.place("blocker", Vector2i(4, 3))

	var cells: Dictionary = MovementRulesScript.reachable_cells(board, unit)
	assert_false(cells.has(Vector2i(4, 3)))
	assert_false(cells.has(Vector2i(5, 3)))


func test_edge_and_path() -> void:
	var board = BoardStateScript.new()
	board.setup(8, 8)
	var unit = _unit(Vector2i(0, 0), 1)
	board.place(unit.battle_unit_id, unit.pos)

	var cells: Dictionary = MovementRulesScript.reachable_cells(board, unit)
	assert_eq(cells.size(), 2)
	assert_true(cells.has(Vector2i(1, 0)))
	assert_true(cells.has(Vector2i(0, 1)))

	var path: Array[Vector2i] = MovementRulesScript.find_path(board, unit, Vector2i(1, 0))
	assert_eq(path.size(), 1)
	assert_eq(path[0], Vector2i(1, 0))


func test_move_unit_updates_state() -> void:
	var board = BoardStateScript.new()
	board.setup(8, 8)
	var unit = _unit(Vector2i(3, 3), 2)
	board.place(unit.battle_unit_id, unit.pos)

	assert_true(MovementRulesScript.move_unit(board, unit, Vector2i(3, 4)))
	assert_eq(unit.pos, Vector2i(3, 4))
	assert_eq(board.unit_at(Vector2i(3, 3)), "")
	assert_eq(board.unit_at(Vector2i(3, 4)), unit.battle_unit_id)


func test_any_pattern_chebyshev_one() -> void:
	var board = BoardStateScript.new()
	board.setup(8, 8)
	var unit = _unit(Vector2i(3, 3), 1, "any")
	board.place(unit.battle_unit_id, unit.pos)

	var cells: Dictionary = MovementRulesScript.reachable_cells(board, unit)
	assert_eq(cells.size(), 8, "centre hero should reach 8 surrounding cells")
	assert_true(cells.has(Vector2i(4, 4)), "diagonal step should be allowed")
	assert_false(cells.has(Vector2i(3, 3)), "own cell is not a target")
	assert_false(cells.has(Vector2i(5, 3)), "distance 2 is out of range")

	var corner = _unit(Vector2i(0, 0), 1, "any")
	board.setup(8, 8)
	board.place(corner.battle_unit_id, corner.pos)
	assert_eq(MovementRulesScript.reachable_cells(board, corner).size(), 3, "corner has 3 neighbours")


func test_any_pattern_blocked_neighbour() -> void:
	var board = BoardStateScript.new()
	board.setup(8, 8)
	var unit = _unit(Vector2i(3, 3), 1, "any")
	board.place(unit.battle_unit_id, unit.pos)
	board.place("blocker", Vector2i(4, 4))

	var cells: Dictionary = MovementRulesScript.reachable_cells(board, unit)
	assert_eq(cells.size(), 7)
	assert_false(cells.has(Vector2i(4, 4)), "occupied cell is not a target")


func test_any_pattern_moves_diagonally() -> void:
	var board = BoardStateScript.new()
	board.setup(8, 8)
	var unit = _unit(Vector2i(3, 3), 1, "any")
	board.place(unit.battle_unit_id, unit.pos)

	assert_true(MovementRulesScript.move_unit(board, unit, Vector2i(4, 4)))
	assert_eq(unit.pos, Vector2i(4, 4))


# --- 凌空（airwalk）：前向跳跃，只看落点 ---

func _airwalk_unit(pos: Vector2i, star := 1, side := "player"):
	var unit = BattleUnitScript.new()
	unit.setup_from_data("u1", "monkey_king", {
		"stats": {"hp": 3, "atk": 3, "mov": 2, "rng": 1},
		"rarity": 1,
		"move_pattern": "airwalk",
		"attack_pattern": "forward_arc",
	}, side, pos, star)
	return unit


func test_airwalk_one_star_jumps_over_blocker() -> void:
	var board = BoardStateScript.new()
	board.setup(8, 8)
	var unit = _airwalk_unit(Vector2i(3, 4), 1)
	board.place(unit.battle_unit_id, unit.pos)
	board.place("blocker", Vector2i(3, 3))

	var cells: Dictionary = MovementRulesScript.reachable_cells(board, unit)
	assert_false(cells.has(Vector2i(3, 3)), "occupied landing cell is not reachable")
	assert_true(cells.has(Vector2i(3, 2)), "1★ jumps over the blocker to 2 cells ahead")
	assert_false(cells.has(Vector2i(3, 1)), "1★ cannot reach 3 cells ahead")
	assert_false(cells.has(Vector2i(2, 2)), "1★ only moves straight forward")


func test_airwalk_two_star_reaches_three() -> void:
	var board = BoardStateScript.new()
	board.setup(8, 8)
	var unit = _airwalk_unit(Vector2i(3, 4), 2)
	board.place(unit.battle_unit_id, unit.pos)

	var cells: Dictionary = MovementRulesScript.reachable_cells(board, unit)
	assert_true(cells.has(Vector2i(3, 1)), "2★ reaches 3 cells ahead")
	assert_false(cells.has(Vector2i(3, 0)), "2★ stops at 3 cells")
	assert_false(cells.has(Vector2i(2, 2)), "2★ still moves straight forward")


func test_airwalk_three_star_forward_box() -> void:
	var board = BoardStateScript.new()
	board.setup(8, 8)
	var unit = _airwalk_unit(Vector2i(3, 4), 3)
	board.place(unit.battle_unit_id, unit.pos)

	var cells: Dictionary = MovementRulesScript.reachable_cells(board, unit)
	assert_true(cells.has(Vector2i(2, 1)), "3★ reaches the far-left corner")
	assert_true(cells.has(Vector2i(4, 3)), "3★ reaches the near-right cell")
	assert_false(cells.has(Vector2i(5, 1)), "3★ is limited to 3 columns")
	assert_false(cells.has(Vector2i(3, 0)), "3★ is limited to 3 rows ahead")
	assert_false(cells.has(Vector2i(3, 4)), "own row is excluded")


func test_airwalk_enemy_moves_down() -> void:
	var board = BoardStateScript.new()
	board.setup(8, 8)
	var unit = _airwalk_unit(Vector2i(3, 3), 1, "enemy")
	board.place(unit.battle_unit_id, unit.pos)

	var cells: Dictionary = MovementRulesScript.reachable_cells(board, unit)
	assert_true(cells.has(Vector2i(3, 4)), "enemy forward is down")
	assert_true(cells.has(Vector2i(3, 5)), "enemy 1★ reaches 2 cells down")
	assert_false(cells.has(Vector2i(3, 2)), "enemy cannot move backwards")


func test_airwalk_find_path_is_direct() -> void:
	var board = BoardStateScript.new()
	board.setup(8, 8)
	var unit = _airwalk_unit(Vector2i(3, 4), 1)
	board.place(unit.battle_unit_id, unit.pos)
	board.place("blocker", Vector2i(3, 3))

	var path: Array[Vector2i] = MovementRulesScript.find_path(board, unit, Vector2i(3, 2))
	assert_eq(path.size(), 1, "airwalk path is a direct jump")
	assert_eq(path[0], Vector2i(3, 2))
