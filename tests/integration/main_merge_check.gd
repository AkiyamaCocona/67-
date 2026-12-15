extends SceneTree

## Headless check: main.tscn 三合一购买、备战席星级、部署属性、待放置提示。
## 用法：godot --headless --path . -s tests/integration/main_merge_check.gd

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

	if not is_instance_valid(main._bench) or not is_instance_valid(main._merge_prompt):
		_fail("main did not build bench/merge prompt")
		return
	if main._merge_prompt.visible:
		_fail("merge prompt should start hidden")
		return

	var state = main._local_turn_flow.director.state
	var player = state.get_player("player")
	player.gold = 100
	player.shop_level = 5
	main._sync_all()
	await process_frame

	# 连买 3 枚 ink_blade 到棋盘：自动合成 2★，进入备战席左下角。
	for cell in [Vector2i(0, 7), Vector2i(1, 7), Vector2i(2, 7)]:
		player.shop_slots[0] = {"piece_id": "ink_blade", "star": 1}
		main._sync_all()
		await process_frame
		main._drag_wiring.on_shop_drag_started(0)
		main._drop_wiring.on_drag_dropped(main._board.cell_global_rect(cell).get_center())
		await process_frame

	if player.bench_piece(4) != "ink_blade" or player.bench_star(4) != 2:
		_fail("three purchases should merge into a 2★ on bench slot 4")
		return
	if main._bench._piece_views[4].star != 2:
		_fail("bench view should show 2 stars")
		return
	for cell in [Vector2i(0, 7), Vector2i(1, 7), Vector2i(2, 7)]:
		if state.board.unit_at(cell) != "":
			_fail("merged board copies should be removed")
			return
	await process_frame
	await process_frame
	if main._merge_animation.get_child_count() <= 1:
		_fail("merge animation should spawn source ghosts")
		return

	# 部署 2★：棋盘视图与属性都应跟随星级。
	main._drag_wiring.on_bench_drag_started(4, "ink_blade")
	main._drop_wiring.on_drag_dropped(main._board.cell_global_rect(Vector2i(4, 7)).get_center())
	await process_frame
	var unit_id: String = state.board.unit_at(Vector2i(4, 7))
	if unit_id == "":
		_fail("merged unit should deploy")
		return
	var unit = state.find_unit(unit_id)
	if unit == null or int(unit.star) != 2 or int(unit.max_hp) != 140 or int(unit.atk) != 24:
		_fail("deployed 2★ should have star/2x stats")
		return
	if main._board._unit_views[unit_id].star != 2:
		_fail("board view should show 2 stars")
		return

	# 待放置提示：直接模拟 pending 状态，点一个己方空格后落地。
	state.pending_merge = {
		"side": "player",
		"piece_id": "jade_spirit",
		"star": 2,
		"bonuses": {},
	}
	main._sync_all()
	await process_frame
	if not main._merge_prompt.visible:
		_fail("pending merge should show the placement prompt")
		return
	var target := Vector2i(5, 7)
	if state.board.is_occupied(target):
		_fail("test target should be empty")
		return
	main._state_sync.on_merge_cell_chosen(target)
	await process_frame
	if state.is_pending_merge():
		_fail("placing the merged unit should clear pending")
		return
	var placed_id: String = state.board.unit_at(target)
	if placed_id == "":
		_fail("placed merged unit should land on the chosen cell")
		return
	var placed = state.find_unit(placed_id)
	if placed == null or int(placed.star) != 2:
		_fail("placed merged unit should be 2★")
		return
	if main._merge_prompt.visible:
		_fail("merge prompt should hide after placement")
		return

	print("main merge check: OK")
	quit(0)


func _fail(message: String) -> void:
	printerr("main merge check FAIL: " + message)
	quit(1)
