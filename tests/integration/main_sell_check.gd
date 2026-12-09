extends SceneTree

## Headless check: main.tscn 的出售铲子 / 棋盘与备战席出售 / 非法目标 / 各盘面位置。
## 用法：godot --headless --path . -s tests/integration/main_sell_check.gd

const SCREEN := Vector2(1600, 1000)
const BATTLE_UNIT_SCRIPT := preload("res://core/model/battle_unit.gd")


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

	if not is_instance_valid(main._sell_shovel):
		_fail("main did not build the sell shovel")
		return
	var state = main._local_turn_flow.director.state
	var player = state.get_player("player")
	player.gold = 50

	var board_id := "player_sell_check"
	var board_unit = BATTLE_UNIT_SCRIPT.new()
	board_unit.setup_from_data(
		board_id, "ink_blade", main._local_turn_flow.director.pieces["ink_blade"],
		"player", Vector2i(1, 7)
	)
	player.add_unit(board_unit)
	if not state.board.place(board_id, Vector2i(1, 7)):
		_fail("could not seed board unit")
		return
	player.ensure_bench()
	player.set_bench_piece(0, "ink_blade", 1)
	main._sync_all()
	await process_frame

	# 1) 铲子 → 棋盘棋子
	_press_shovel(main)
	if not main._sell_shovel.is_dragging():
		_fail("pressing the shovel should start dragging")
		return
	_send_motion(main._board.unit_global_center(board_id))
	await process_frame
	_send_button(main._board.unit_global_center(board_id), false)
	await process_frame
	if state.board.unit_at(Vector2i(1, 7)) != "":
		_fail("board unit should be removed after selling")
		return
	if int(player.gold) != 51:
		_fail("board sale should add 1 gold, gold=%d" % int(player.gold))
		return

	# 2) 铲子 → 备战席棋子
	_press_shovel(main)
	_send_motion(main._bench.slot_global_center(0))
	await process_frame
	_send_button(main._bench.slot_global_center(0), false)
	await process_frame
	if player.bench_piece(0) != "":
		_fail("bench piece should be removed after selling")
		return
	if int(player.gold) != 52:
		_fail("bench sale should add 1 gold, gold=%d" % int(player.gold))
		return

	# 3) 英雄不可出售
	var hero = state.get_hero("player")
	var hero_center: Vector2 = main._board.unit_global_center(hero.battle_unit_id)
	_press_shovel(main)
	_send_motion(hero_center)
	await process_frame
	_send_button(hero_center, false)
	await process_frame
	if state.get_hero("player") == null:
		_fail("hero should not be sold")
		return
	if int(player.gold) != 52:
		_fail("rejected hero sale must not add gold")
		return

	# 4) 空格不可出售
	var empty_center: Vector2 = main._board.cell_global_rect(Vector2i(4, 4)).get_center()
	_press_shovel(main)
	_send_motion(empty_center)
	await process_frame
	_send_button(empty_center, false)
	await process_frame
	if int(player.gold) != 52:
		_fail("empty-cell drop must not add gold")
		return

	# 5) 每种盘面铲子都可见，且不压商店/金币牌/备战席
	for style in 6:
		main._set_board_style(style, false)
		await process_frame
		var rect: Rect2 = main._sell_shovel._idle_rect
		if rect.size.x <= 0.0 or rect.size.y <= 0.0:
			_fail("shovel is hidden on board style %d" % style)
			return
		if rect.position.x < 0.0 or rect.position.y < 0.0:
			_fail("shovel left the screen on style %d" % style)
			return
		if rect.end.x > SCREEN.x or rect.end.y > SCREEN.y:
			_fail("shovel overflowed the screen on style %d" % style)
			return
		var shop_rect: Rect2 = main._shop.panel_rect()
		var bench_rect := Rect2(
			main._bench.get_global_position(),
			main._bench.size * main._bench.get_global_transform().get_scale()
		)
		var gold_rect: Rect2 = main._gold_purse.get_global_rect()
		if rect.intersects(shop_rect):
			_fail("shovel covers the shop on board style %d" % style)
			return
		if rect.intersects(bench_rect):
			_fail("shovel covers the bench on board style %d" % style)
			return
		if main._gold_purse.visible and rect.intersects(gold_rect):
			_fail("shovel covers the gold plaque on board style %d" % style)
			return

	print("main sell check: OK")
	quit(0)


func _press_shovel(main) -> void:
	_send_button(main._sell_shovel._idle_rect.get_center(), true)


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
	printerr("main sell check FAIL: " + message)
	quit(1)
