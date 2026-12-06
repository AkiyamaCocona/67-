extends "res://tests/test_case.gd"

const BoardOrientation := preload("res://scripts/board/board_orientation.gd")


func test_no_flip_keeps_core_cells() -> void:
	var o = BoardOrientation.new()
	o.setup(8, 8, false)
	assert_eq(o.to_view(Vector2i(0, 0)), Vector2i(0, 0))
	assert_eq(o.to_view(Vector2i(3, 5)), Vector2i(3, 5))
	assert_eq(o.to_view(Vector2i(7, 7)), Vector2i(7, 7))


func test_flip_is_180_rotation() -> void:
	var o = BoardOrientation.new()
	o.setup(8, 8, true)
	assert_eq(o.to_view(Vector2i(0, 0)), Vector2i(7, 7))
	assert_eq(o.to_view(Vector2i(7, 7)), Vector2i(0, 0))
	# N12 示例：客机自己的英雄 (4,0) 显示在下方 (3,7)。
	assert_eq(o.to_view(Vector2i(4, 0)), Vector2i(3, 7))
	assert_eq(o.to_view(Vector2i(3, 7)), Vector2i(4, 0))


func test_flip_mapping_is_self_inverse() -> void:
	var o = BoardOrientation.new()
	o.setup(8, 8, true)
	for row in range(8):
		for col in range(8):
			var cell := Vector2i(col, row)
			assert_eq(o.to_core(o.to_view(cell)), cell, "cell %s" % str(cell))
