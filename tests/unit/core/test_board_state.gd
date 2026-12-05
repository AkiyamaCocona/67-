extends "res://tests/test_case.gd"

const BoardStateScript = preload("res://core/model/board_state.gd")


func test_place_and_occupy() -> void:
	var board = BoardStateScript.new()
	board.setup(8, 8)
	assert_true(board.place("a", Vector2i(0, 0)))
	assert_eq(board.unit_at(Vector2i(0, 0)), "a")
	assert_false(board.place("b", Vector2i(0, 0)))
	assert_false(board.place("b", Vector2i(8, 0)))
	assert_false(board.place("b", Vector2i(-1, 0)))


func test_move_and_remove() -> void:
	var board = BoardStateScript.new()
	board.setup(8, 8)
	board.place("a", Vector2i(0, 0))
	assert_true(board.move(Vector2i(0, 0), Vector2i(1, 0)))
	assert_eq(board.unit_at(Vector2i(0, 0)), "")
	assert_eq(board.unit_at(Vector2i(1, 0)), "a")
	assert_false(board.move(Vector2i(1, 0), Vector2i(1, 0)))
	assert_eq(board.remove_at(Vector2i(1, 0)), "a")
	assert_eq(board.unit_at(Vector2i(1, 0)), "")


func test_blocked_move() -> void:
	var board = BoardStateScript.new()
	board.setup(8, 8)
	board.place("a", Vector2i(0, 0))
	board.place("b", Vector2i(1, 0))
	assert_false(board.move(Vector2i(0, 0), Vector2i(1, 0)))
	assert_eq(board.unit_at(Vector2i(0, 0)), "a")
	assert_eq(board.unit_at(Vector2i(1, 0)), "b")
