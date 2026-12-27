extends SceneTree

## Headless check: 大厅沙盒模式 → main.tscn 的棋子仓库浮层、拖拽生成、星级/阵营、
## 立即行动与清空。
## 用法：godot --headless --path . -s tests/integration/main_sandbox_check.gd

const SCREEN := Vector2(1600, 1000)


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var net = root.get_node_or_null("NetSession")
	if net == null:
		_fail("NetSession autoload is missing")
		return
	net.set_local_match_mode("sandbox")

	var host := Control.new()
	host.size = SCREEN
	root.add_child(host)

	var main = load("res://scripts/main.gd").new()
	main.size = SCREEN
	host.add_child(main)
	await process_frame
	await process_frame

	if not main._sandbox_mode:
		_fail("main did not detect sandbox mode")
		return
	if not is_instance_valid(main._warehouse) or not is_instance_valid(main._warehouse_tab):
		_fail("sandbox warehouse/tab was not built")
		return
	var state = main._local_turn_flow.director.state
	if state == null or not state.is_sandbox():
		_fail("MatchState is not in sandbox mode")
		return

	var warehouse = main._warehouse
	var shop_rect: Rect2 = main._shop.panel_rect()
	if warehouse.position != shop_rect.position or warehouse.size != shop_rect.size:
		_fail("warehouse should cover the shop column: %s vs %s" % [
			str(Rect2(warehouse.position, warehouse.size)), str(shop_rect)
		])
		return
	if warehouse.is_open():
		_fail("warehouse should start closed")
		return

	var config = root.get_node_or_null("ConfigDB")
	var expected_rows := 0
	for piece_id in config.pieces:
		if not bool(config.pieces[piece_id].get("is_hero", false)):
			expected_rows += 1
	var rows: Array = warehouse.piece_rows()
	if rows.size() != expected_rows:
		_fail("warehouse should list every non-hero piece: %d vs %d" % [
			rows.size(), expected_rows
		])
		return
	var first_row = rows[0]
	if first_row == null or first_row.size.y <= 0.0:
		_fail("warehouse rows should be laid out inside the scroll list")
		return
	var row_press := InputEventMouseButton.new()
	row_press.button_index = MOUSE_BUTTON_LEFT
	row_press.pressed = true
	first_row._gui_input(row_press)
	if not main._drag_layer.dragging:
		_fail("pressing a warehouse row should start the drag layer")
		return
	main._drag_layer.cancel()
	await process_frame

	main._sandbox_wiring.toggle()
	if not warehouse.is_open() or main._warehouse_tab.text != "收":
		_fail("tab should open the warehouse and switch to 收")
		return
	main._sandbox_wiring.toggle()
	if warehouse.is_open() or main._warehouse_tab.text != "仓":
		_fail("tab should close the warehouse and switch back to 仓")
		return

	warehouse._on_star_pressed(3)
	if warehouse.selected_star() != 3:
		_fail("star selector did not switch to 3")
		return
	warehouse._on_side_pressed("enemy")
	if warehouse.selected_side() != "enemy":
		_fail("side selector did not switch to enemy")
		return
	warehouse._on_rarity_pressed(3)
	if warehouse.selected_rarity() != 3:
		_fail("rarity selector did not switch to 3")
		return
	for row in warehouse.piece_rows():
		var row_rarity := int(config.pieces[row.piece_id()].get("rarity", 1))
		if row.visible != (row_rarity == 3):
			_fail("rarity filter 3 visibility mismatch on %s" % row.piece_id())
			return
	warehouse._on_rarity_pressed(0)
	if warehouse.selected_rarity() != 0 \
		or warehouse._piece_list.visible_row_count() != rows.size():
		_fail("rarity all filter should restore every row")
		return
	if warehouse._rarity_buttons.size() != 6:
		_fail("warehouse should build 6 rarity buttons")
		return
	var rarity_rects := {}
	for button in warehouse._rarity_buttons:
		var btn_rect := Rect2(button.position, button.size)
		if btn_rect.size.x <= 0.0 or btn_rect.size.y <= 0.0:
			_fail("rarity buttons should be laid out")
			return
		if btn_rect.position.x < 0.0 or btn_rect.position.y < 0.0 \
			or btn_rect.end.x > warehouse.size.x + 0.01 \
			or btn_rect.end.y > warehouse.size.y + 0.01:
			_fail("rarity button should stay inside the warehouse panel")
			return
		for key in rarity_rects:
			if btn_rect.intersects(rarity_rects[key]):
				_fail("rarity buttons should not overlap")
				return
		rarity_rects[button.get_instance_id()] = btn_rect
	if not (warehouse._rarity_buttons[3].position.y > \
		warehouse._rarity_buttons[0].position.y + 1.0):
		_fail("rarity buttons should be arranged in two rows")
		return
	if warehouse.immediate_action():
		_fail("immediate action should default to off (N13)")
		return
	warehouse._on_immediate_pressed()
	if not warehouse.immediate_action():
		_fail("immediate action toggle did not turn on")
		return

	# 棋盘上限压到 0，证明仓库不受上限限制。
	var player = state.get_player("player")
	player.board_piece_cap_base = 0
	player.bench_unlocked_count = 0

	var cell := Vector2i(4, 4)
	main._sandbox_wiring.on_drag_requested("ink_dragon", 3)
	if not main._drag_layer.dragging:
		_fail("warehouse drag did not start")
		return
	main._drop_wiring.on_drag_dropped(main._board.cell_global_rect(cell).get_center())
	await process_frame

	var unit_id: String = state.board.unit_at(cell)
	if unit_id == "":
		_fail("dropped sandbox piece did not reach the board")
		return
	var unit = state.find_unit(unit_id)
	if unit == null or unit.side != "enemy" or int(unit.star) != 3:
		_fail("sandbox piece should be enemy 3-star: %s" % str(unit))
		return
	if unit.entered_board_this_turn:
		_fail("immediate action should skip summoning sickness")
		return
	var piece: Dictionary = config.get_piece("ink_dragon")
	var expected := StarRules.stats_for(piece, 3, state.star_scaling)
	if int(unit.max_hp) != int(expected.get("hp", 0)) or int(unit.atk) != int(expected.get("atk", 0)):
		_fail("3-star stats mismatch: hp=%d atk=%d expected %s" % [
			int(unit.max_hp), int(unit.atk), str(expected)
		])
		return
	# 已占用格不能再生成。
	main._sandbox_wiring.on_drag_requested("ink_blade", 1)
	var target: Dictionary = main._drop_wiring.drop_target_at(main._board.cell_global_rect(cell).get_center())
	if bool(target.get("valid", false)):
		_fail("occupied cell should reject a sandbox drop")
		return
	main._drag_layer.cancel()
	await process_frame

	# 清空：再放两枚，一次清掉。
	main._sandbox_wiring.on_drag_requested("ink_blade", 1)
	main._drop_wiring.on_drag_dropped(main._board.cell_global_rect(Vector2i(2, 2)).get_center())
	main._sandbox_wiring.on_drag_requested("ink_scribe", 2)
	main._drop_wiring.on_drag_dropped(main._board.cell_global_rect(Vector2i(5, 5)).get_center())
	await process_frame
	main._sandbox_wiring.on_clear_requested()
	await process_frame
	if state.get_player("enemy").board_piece_count() != 0 \
		or state.get_player("player").board_piece_count() != 0:
		_fail("clear should remove all normal pieces")
		return
	if state.find_unit("player_hero") == null or state.find_unit("enemy_hero") == null:
		_fail("clear should keep both heroes")
		return

	print("main sandbox check: OK")
	quit(0)


func _fail(message: String) -> void:
	printerr("main sandbox check FAIL: " + message)
	quit(1)
