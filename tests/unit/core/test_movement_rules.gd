extends "res://tests/test_case.gd"

const BoardStateScript = preload("res://core/model/board_state.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const MovementRulesScript = preload("res://core/rules/movement_rules.gd")


func _unit(pos: Vector2i, mov := 2):
	var unit = BattleUnitScript.new()
	unit.setup_from_data("u1", "ink_blade", {
		"stats": {"hp": 70, "atk": 12, "def": 3, "res": 3, "spd": 6, "mov": mov, "rng": 1},
		"rarity": 1,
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
