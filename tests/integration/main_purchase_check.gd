extends SceneTree

## Headless check: main.tscn 的拖拽购买 / 备战席 / 部署 / 下一回合移动。
## 用法：godot --headless --path . -s tests/integration/main_purchase_check.gd

const SCREEN := Vector2(1600, 1000)


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var host := Control.new()
	host.size = SCREEN
	root.add_child(host)

	var main = load("res://scripts/main.gd").new()
	main.size = SCREEN
	host.add_child(main)
	await process_frame
	await process_frame

	if not is_instance_valid(main._shop) or not is_instance_valid(main._bench):
		_fail("main did not build shop/bench")
		return

	var state = main._local_turn_flow.director.state
	var player = state.get_player("player")
	player.gold = 100
	player.shop_level = 5
	player.shop_slots = [
		{"piece_id": "ink_scribe", "star": 1},
		{"piece_id": "jade_spirit", "star": 1},
		{"piece_id": "ink_dragon", "star": 1},
		{"piece_id": "jade_warden", "star": 1},
		{"piece_id": "ink_blade", "star": 1},
	]
	main._sync_all()
	await process_frame

	if not main._shop._slots[0]._art.visible:
		_fail("shop slot should draw the wide vector banner")
		return
	if main._shop._slots[0]._name_label.text == "":
		_fail("shop slot should show the localized name")
		return

	# 1) 商店 → 友方区域最下面一行
	var first_cell := Vector2i(1, 7)
	main._drag_wiring.on_shop_drag_started(0)
	if not main._drag_layer.dragging:
		_fail("shop drag did not start")
		return
	main._drop_wiring.on_drag_dropped(main._board.cell_global_rect(first_cell).get_center())
	await process_frame
	if int(player.gold) != 97:
		_fail("buying should spend 3 gold, gold=%d" % int(player.gold))
		return
	if player.shop_slots[0] != {}:
		_fail("bought shop slot should be empty")
		return
	var first_id: String = state.board.unit_at(first_cell)
	if first_id == "" or not main._board._unit_views.has(first_id):
		_fail("bought piece should appear on the board")
		return
	var first_unit = state.find_unit(first_id)
	if first_unit == null or not first_unit.entered_board_this_turn:
		_fail("bought piece should be summoning sick")
		return
	if main._board._unit_views[first_id].active:
		_fail("summoning-sick piece must not be highlighted as actionable")
		return

	# 2) 非法落点：棋盘中间不应扣钱
	main._drag_wiring.on_shop_drag_started(1)
	var gold_before: int = player.gold
	main._drop_wiring.on_drag_dropped(main._board.cell_global_rect(Vector2i(4, 4)).get_center())
	if int(player.gold) != gold_before:
		_fail("dropping outside the friendly zone must not spend gold")
		return
	if player.shop_slots[1].is_empty():
		_fail("rejected drop must keep the shop slot")
		return

	# 3) 商店 → 备战席
	main._drag_wiring.on_shop_drag_started(1)
	var bench_tile = main._bench._tiles[4]
	var bench_pos: Vector2 = main._bench.get_global_transform() * (
		bench_tile.position + bench_tile.size * 0.5
	)
	main._drop_wiring.on_drag_dropped(bench_pos)
	await process_frame
	if player.bench_piece(4) != "jade_spirit":
		_fail("shop drop on bench should store the piece id, got '%s'" % player.bench_piece(4))
		return
	if int(player.gold) != 94:
		_fail("bench purchase should also cost 3 gold, gold=%d" % int(player.gold))
		return

	# 4) 备战席 → 友方区域
	var bench_cell := Vector2i(2, 7)
	main._drag_wiring.on_bench_drag_started(4, "jade_spirit")
	main._drop_wiring.on_drag_dropped(main._board.cell_global_rect(bench_cell).get_center())
	await process_frame
	var bench_unit_id: String = state.board.unit_at(bench_cell)
	if bench_unit_id == "":
		_fail("bench piece should deploy onto the board")
		return
	if player.bench_piece(4) != "":
		_fail("bench slot should be cleared after deploy")
		return
	var bench_unit = state.find_unit(bench_unit_id)
	if bench_unit == null or not bench_unit.entered_board_this_turn:
		_fail("deployed piece should be summoning sick")
		return

	# 5) 过两回合后可以移动（直接走 director，跳过热座换手保护）
	main._local_turn_flow.director.end_turn()
	main._local_turn_flow.director.end_turn()
	await process_frame
	if state.active_side != "player":
		_fail("expected player's turn again")
		return
	if bench_unit.entered_board_this_turn:
		_fail("summoning sickness should clear on the owner's next turn")
		return
	if not main._board._unit_views[first_id].active:
		_fail("unit should be highlighted as actionable on the next turn")
		return

	var piece_view = main._board._unit_views[first_id]
	var piece_press := InputEventMouseButton.new()
	piece_press.button_index = MOUSE_BUTTON_LEFT
	piece_press.pressed = true
	piece_view._gui_input(piece_press)
	if main._board.has_move_targets():
		_fail("pressing a normal piece must not show move targets before release")
		return
	var piece_release := InputEventMouseButton.new()
	piece_release.button_index = MOUSE_BUTTON_LEFT
	piece_release.pressed = false
	piece_view._gui_input(piece_release)
	if not main._board.has_move_targets():
		_fail("releasing a normal piece should show move targets")
		return
	main._local_turn_flow._clear_selection()

	main._local_turn_flow._move.select(first_id)
	main._local_turn_flow._move.commit(Vector2i(1, 6))
	await process_frame
	if first_unit.pos != Vector2i(1, 6):
		_fail("unit should move to (1,6), got %s" % str(first_unit.pos))
		return
	if main._board.unit_cell(first_id) != Vector2i(1, 6):
		_fail("board view did not follow the move")
		return
	if not first_unit.has_acted_this_turn:
		_fail("moving should consume the unit's action")
		return
	if main._board._unit_views[first_id].active:
		_fail("unit should stop being actionable after moving")
		return

	# 6) 真实输入事件：按住货位 → 拖到友方区域 → 松开
	player.gold = 100
	player.shop_slots[3] = {"piece_id": "jade_warden", "star": 1}
	main._sync_all()
	await process_frame
	var slot_center: Vector2 = main._shop._slots[3]._hit.get_global_rect().get_center()
	_send_button(slot_center, true)
	await process_frame
	if not main._drag_layer.dragging:
		_fail("mouse press on a shop slot should start the drag layer")
		return
	var target_center: Vector2 = main._board.cell_global_rect(Vector2i(5, 7)).get_center()
	_send_motion(target_center)
	await process_frame
	_send_button(target_center, false)
	await process_frame
	if state.board.unit_at(Vector2i(5, 7)) == "":
		_fail("mouse release over the friendly zone should buy and place the piece")
		return

	# 7) 回归：在货位上按住→松开（原地丢弃）→立刻再按住，第二次仍要开始拖拽。
	player.gold = 100
	player.shop_slots[4] = {"piece_id": "ink_blade", "star": 1}
	main._sync_all()
	await process_frame
	var repeat_center: Vector2 = main._shop._slots[4]._hit.get_global_rect().get_center()
	_send_button(repeat_center, true)
	await process_frame
	if not main._drag_layer.dragging:
		_fail("first press on the shop slot should start dragging")
		return
	_send_button(repeat_center, false)
	await process_frame
	if main._drag_layer.dragging:
		_fail("releasing over the shop slot should end the drag")
		return
	_send_button(repeat_center, true)
	await process_frame
	if not main._drag_layer.dragging:
		_fail("pressing the shop slot again after a release should start a new drag")
		return
	main._drag_layer.cancel()
	await process_frame

	print("main purchase check: OK")
	quit(0)


func _send_button(pos: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = pos
	event.global_position = pos
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	root.push_input(event, true)


func _send_motion(pos: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = pos
	event.global_position = pos
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(event, true)


func _fail(message: String) -> void:
	printerr("main purchase check FAIL: " + message)
	quit(1)
