extends TestCase

## 沙盒仓库稀有度筛选：纯匹配逻辑、空稀有度不崩、布局行位置与控件不重叠。

const PieceListScript := preload("res://scripts/sandbox/sandbox_piece_list.gd")
const LayoutScript := preload("res://scripts/sandbox/sandbox_warehouse_layout.gd")


func _font() -> SystemFont:
	return SystemFont.new()


func _piece(piece_id: String, rarity: int, is_hero := false) -> Dictionary:
	return {
		"id": piece_id,
		"rarity": rarity,
		"is_hero": is_hero,
		"name_key": piece_id,
		"faction": "ink_court",
		"stats": {"hp": 6, "atk": 3, "mov": 2, "rng": 1},
	}


func _pieces() -> Dictionary:
	return {
		"a1": _piece("a1", 1),
		"b1": _piece("b1", 1),
		"c3": _piece("c3", 3),
		"hero": _piece("hero", 0, true),
	}


func _visible_ids(list) -> Array:
	var ids: Array = []
	for row in list.rows():
		if is_instance_valid(row) and row.visible:
			ids.append(row.piece_id())
	ids.sort()
	return ids


func test_filter_matching_and_normalization() -> void:
	assert_true(PieceListScript.rarity_matches(1, 0), "all shows rarity 1")
	assert_true(PieceListScript.rarity_matches(5, 0), "all shows rarity 5")
	assert_true(PieceListScript.rarity_matches(3, 3), "rarity 3 matches filter 3")
	assert_false(PieceListScript.rarity_matches(1, 3), "rarity 1 hidden under filter 3")
	assert_false(PieceListScript.rarity_matches(3, 5), "empty rarity matches nothing")
	assert_eq(PieceListScript.normalize_rarity_filter(-2), 0, "negative clamps to all")
	assert_eq(PieceListScript.normalize_rarity_filter(9), 5, "above max clamps to 5")
	assert_eq(PieceListScript.RARITY_LABELS.size(), PieceListScript.RARITY_VALUES.size(),
		"labels and values stay aligned")


func test_list_filters_rows_and_handles_empty_rarity() -> void:
	var list = PieceListScript.new()
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		tree.root.add_child(list)
	list.setup(_font(), _pieces(), {}, 1)
	assert_eq(list.rows().size(), 3, "only non-hero pieces are listed")
	assert_eq(list.rarity_filter(), 0, "default filter is all")
	assert_eq(list.visible_row_count(), 3, "all rows visible by default")

	list.set_rarity_filter(1)
	assert_eq(_visible_ids(list), ["a1", "b1"], "rarity 1 filter keeps only rarity 1")

	list.set_rarity_filter(3)
	assert_eq(_visible_ids(list), ["c3"], "rarity 3 filter keeps only rarity 3")

	# 该稀有度 0 枚棋子：列表为空但不崩。
	list.set_rarity_filter(5)
	assert_eq(list.visible_row_count(), 0, "empty rarity hides every row")
	assert_eq(list.rows().size(), 3, "rows are hidden, not destroyed")

	# 筛选不影响星级选择（星级与稀有度筛选叠加）。
	list.set_star(3, {})
	list.set_rarity_filter(0)
	assert_eq(list.visible_row_count(), 3, "all filter restores every row")
	assert_eq(list.rarity_filter(), 0, "filter resets to all")
	var header_visible := 0
	for rarity in list._rarity_headers:
		if (list._rarity_headers[rarity] as Label).visible:
			header_visible += 1
	assert_eq(header_visible, 2, "headers restore for both existing rarities")

	list.set_rarity_filter(5)
	for rarity in list._rarity_headers:
		assert_false((list._rarity_headers[rarity] as Label).visible,
			"headers hidden when nothing matches")
	if list.get_parent() != null:
		list.get_parent().remove_child(list)
	list.free()


func test_rarity_buttons_lay_out_two_rows_of_three_between_stars_and_sides() -> void:
	for cfg in [[Vector2(320.0, 560.0), 1.0], [Vector2(246.0, 430.0), 0.768]]:
		var panel: Vector2 = cfg[0]
		var metrics: Dictionary = LayoutScript.metrics(panel, cfg[1])
		var stars: Array = metrics["stars"]
		var rarities: Array = metrics["rarities"]
		var sides: Array = metrics["sides"]
		assert_eq(rarities.size(), 6, "rarity filter has 6 buttons over two rows")
		var star_bottom: float = (stars[0] as Rect2).end.y
		var top_row: Array = rarities.slice(0, 3)
		var bottom_row: Array = rarities.slice(3, 6)
		var top_y: float = (top_row[0] as Rect2).position.y
		var bottom_y: float = (bottom_row[0] as Rect2).position.y
		assert_ge(top_y, star_bottom - 0.01, "rarity top row sits below stars")
		assert_gt(bottom_y, top_y, "rarity bottom row sits below top row")
		assert_gt((bottom_row[0] as Rect2).position.y,
			(top_row[0] as Rect2).end.y - 0.01, "rarity rows do not overlap")
		# 两行各自 3 列等宽、同一行内列对齐且不重叠、不出面板。
		for col in 3:
			var top: Rect2 = top_row[col]
			var bottom: Rect2 = bottom_row[col]
			assert_almost_eq(top.position.x, bottom.position.x, 0.01,
				"rarity columns align between rows")
			assert_almost_eq(top.size.x, bottom.size.x, 0.01, "rarity column width equal")
			assert_almost_eq(top.size.x, (top_row[0] as Rect2).size.x, 0.01,
				"rarity buttons equal width in row")
			assert_gt(top.size.y, 0.0, "rarity button has height")
			if col == 0:
				assert_ge(top.position.x, (metrics["margin"] as float) - 0.01,
					"rarity row stays inside left margin")
			else:
				assert_ge(top.position.x, (top_row[col - 1] as Rect2).end.x + 0.01,
					"rarity buttons do not overlap horizontally")
			assert_le(bottom.end.x, panel.x - (metrics["margin"] as float) + 0.01,
				"rarity bottom row stays inside right margin")
			assert_le(bottom.end.y, (sides[0] as Rect2).position.y + 0.01,
				"rarity rows stay above the side row")
		for rect in sides:
			assert_ge((rect as Rect2).position.y, (bottom_row[0] as Rect2).end.y - 0.01,
				"sides row sits below both rarity rows")
		assert_ge((metrics["immediate"] as Rect2).position.y,
			(sides[0] as Rect2).end.y - 0.01, "immediate row below sides")
		assert_ge((metrics["list"] as Rect2).position.y,
			(metrics["immediate"] as Rect2).end.y - 0.01, "list sits below immediate row")
		assert_gt((metrics["list"] as Rect2).size.y, 40.0, "list keeps positive height")
		assert_le((metrics["list"] as Rect2).end.y, panel.y, "list stays inside the panel")
