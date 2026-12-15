extends SceneTree

## Headless check: main.tscn 双方英雄可在本地行动窗口内移动。
## 覆盖：选中→绿色可达格→点击移动→消耗行动；非可达格/棋子本身取消选择。
## 用法：godot --headless --path . -s tests/integration/main_hero_move_check.gd

const HERO_PIECE_INPUT := preload("res://scripts/board/hero_piece_input.gd")

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var host := Control.new()
	host.size = Vector2(1600, 1000)
	root.add_child(host)

	var main = load("res://scripts/main.gd").new()
	main.size = Vector2(1600, 1000)
	host.add_child(main)
	await process_frame
	await process_frame

	if not is_instance_valid(main._local_turn_flow):
		_fail("main did not build local turn flow")
		return

	var flow = main._local_turn_flow
	var board = main._board
	var state = flow.director.state
	if state == null:
		_fail("director state is null")
		return

	var player_hero = state.get_hero("player")
	var enemy_hero = state.get_hero("enemy")

	# 1. Player turn: the player hero is actionable and reaches its 5 in-board
	#    Chebyshev neighbours (it starts on the bottom edge).
	if player_hero.pos != Vector2i(3, 7):
		_fail("player hero should start on D1, got %s" % str(player_hero.pos))
		return
	if not board._hero_views["player"].active:
		_fail("player hero should be highlighted before moving")
		return

	# 2026-12-08：按下只用于长按攻击计时，松开左键才弹出绿色移动格。
	var hero_view = board._hero_views["player"]
	var select_press := InputEventMouseButton.new()
	select_press.button_index = MOUSE_BUTTON_LEFT
	select_press.pressed = true
	hero_view._gui_input(select_press)
	if board.has_move_targets():
		_fail("pressing the hero must not show move targets before release")
		return
	var select_release := InputEventMouseButton.new()
	select_release.button_index = MOUSE_BUTTON_LEFT
	select_release.pressed = false
	hero_view._gui_input(select_release)
	if not board.has_move_targets():
		_fail("releasing the hero should show move targets")
		return
	if is_instance_valid(main._attack_gesture):
		main._attack_gesture.cancel()
	flow._clear_selection()

	flow._move.select("player_hero")
	if not board.has_move_targets():
		_fail("selecting the hero should show move targets")
		return
	if board._move_targets.size() != 5:
		_fail("expected 5 reachable cells from D1, got %d" % board._move_targets.size())
		return
	if not board._move_targets.has(Vector2i(3, 6)) or not board._move_targets.has(Vector2i(4, 7)):
		_fail("expected adjacent cells to be reachable: %s" % str(board._move_targets))
		return
	if board._move_targets.has(Vector2i(3, 7)) or board._move_targets.has(Vector2i(0, 0)):
		_fail("own cell and distant cells must not be reachable")
		return

	flow._move.commit(Vector2i(3, 6))
	if player_hero.pos != Vector2i(3, 6):
		_fail("player hero should move to D2, got %s" % str(player_hero.pos))
		return
	if board.hero_cell("player") != Vector2i(3, 6):
		_fail("board hero cell was not updated")
		return
	if not player_hero.has_acted_this_turn:
		_fail("moving must consume the hero's action")
		return
	if board._hero_views["player"].active:
		_fail("hero must stop being highlighted after moving")
		return
	if board.has_move_targets():
		_fail("move targets should be cleared after moving")
		return

	# 2. A hero that already acted cannot be selected again this turn.
	flow._move.select("player_hero")
	if board.has_move_targets():
		_fail("acted hero must not show move targets")
		return

	# 3. Enemy turn: the enemy hero moves too (hot-seat parity; bypass handoff guard).
	flow.director.end_turn()
	if state.active_side != "enemy":
		_fail("expected enemy turn, got %s" % state.active_side)
		return
	flow._move.select("enemy_hero")
	if board._move_targets.size() != 5:
		_fail("expected 5 reachable cells for enemy hero at E8, got %d" % board._move_targets.size())
		return
	flow._move.commit(Vector2i(4, 1))
	if enemy_hero.pos != Vector2i(4, 1):
		_fail("enemy hero should move to E7, got %s" % str(enemy_hero.pos))
		return
	if not enemy_hero.has_acted_this_turn:
		_fail("enemy move must consume its action")
		return

	# 4. Round 2: player hero is actionable again at its new cell.
	flow.director.end_turn()
	if state.active_side != "player" or state.round != 2:
		_fail("expected round 2 player, got round %d %s" % [state.round, state.active_side])
		return
	if not board._hero_views["player"].active:
		_fail("player hero should be actionable again in round 2")
		return
	flow._move.select("player_hero")
	if board._move_targets.size() != 8:
		_fail("centre-ish hero should reach 8 cells, got %d" % board._move_targets.size())
		return

	# 5. Clicking a non-target tile cancels the selection without moving.
	board._on_tile_clicked(0)
	if board.has_move_targets() or flow._move._controller.selected_unit_id != "":
		_fail("clicking a non-target tile should cancel selection")
		return
	if player_hero.pos != Vector2i(3, 6):
		_fail("cancelling selection must not move the hero")
		return

	# 6. Clicking the selected hero itself also cancels.
	flow._move.select("player_hero")
	if not board.has_move_targets():
		_fail("hero should be selectable again after cancelling")
		return
	board._on_hero_pressed("player")
	if board.has_move_targets() or flow._move._controller.selected_unit_id != "":
		_fail("clicking the hero itself should cancel selection")
		return

	# 7. Clicking outside the board also cancels the selection.
	flow._move.select("player_hero")
	if not board.has_move_targets():
		_fail("hero should be selectable before testing outside clicks")
		return
	var outside := InputEventMouseButton.new()
	outside.button_index = MOUSE_BUTTON_LEFT
	outside.pressed = true
	outside.position = Vector2(1200, 500)
	outside.global_position = outside.position
	root.push_input(outside)
	await process_frame
	if board.has_move_targets() or flow._move._controller.selected_unit_id != "":
		_fail("clicking outside the board should cancel selection")
		return

	# 8. Left-button press scales the hero down, release restores it.
	var view = board._hero_views["player"]
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	view._gui_input(press)
	if not view._input._pressing:
		_fail("hero should enter pressing state on left button down")
		return
	await create_timer(0.12).timeout
	if absf(view.scale.x - HERO_PIECE_INPUT.PRESS_SCALE) > 0.01:
		_fail("hero should shrink while pressed, got scale %f" % view.scale.x)
		return

	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	view._gui_input(release)
	if view._input._pressing:
		_fail("hero should leave pressing state on left button release")
		return
	await create_timer(0.20).timeout
	if absf(view.scale.x - 1.0) > 0.01:
		_fail("hero should return to normal scale after release, got %f" % view.scale.x)
		return

	print("main hero move check: OK")
	quit(0)


func _fail(message: String) -> void:
	printerr("main hero move check FAIL: " + message)
	quit(1)
