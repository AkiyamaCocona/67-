extends SceneTree

## Headless check: 按住技能行超过阈值 → 直接进入瞄准并沿用手上这次左键按压，
## 松开在合法目标上即可释放（一次按压完成选技能 + 锁定目标）。
## 用法：godot --headless --path . -s tests/integration/main_skill_hold_check.gd

const BattleUnitScript = preload("res://core/model/battle_unit.gd")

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
	if not is_instance_valid(main._skill_menu):
		_fail("main did not build hero skill menu")
		return

	var flow = main._local_turn_flow
	var board = main._board
	var state = flow.director.state
	var hero = state.get_hero("player")
	if state == null or hero == null:
		_fail("missing match state or player hero")
		return
	if str(state.active_side) != "player":
		_fail("player should start the turn")
		return

	var hero_cell: Vector2i = board.hero_cell("player")
	var hero_pos: Vector2 = board.cell_global_rect(hero_cell).get_center()
	var gold_before := int(state.get_player("player").gold)

	# 相邻敌方普通棋子作为靶子。
	var target_cell: Vector2i = hero_cell + Vector2i(1, 0)
	var config = main.get_node_or_null("/root/ConfigDB")
	var target = BattleUnitScript.new()
	target.setup_from_data(
		"e_hold_target", "ink_blade", config.get_piece("ink_blade"), "enemy", target_cell
	)
	state.get_player("enemy").add_unit(target)
	state.board.place("e_hold_target", target_cell)
	main._sync_all()

	_right_click(main, hero_pos)
	if not main._skill_menu.is_showing():
		_fail("right-clicking the hero should open the skill menu")
		return

	# 模拟「按住超过阈值」：直接走长按入口，不再需要第二次左键。
	main._skill_menu.hold_skill(0)
	if main._skill_menu.is_showing():
		_fail("holding a skill row should close the menu")
		return
	if not main._skill_targeting_active():
		_fail("holding a skill row should enter target selection")
		return
	if not main._skill_target_gesture._pressed:
		_fail("holding should carry the current left press into aiming")
		return
	if main._targeting_focus.is_prompt_visible():
		_fail("holding straight into aiming should skip the target prompt")
		return
	if not board.has_skill_targets():
		_fail("valid targets should be highlighted while holding")
		return

	var target_pos: Vector2 = board.cell_global_center(target_cell)
	if not main._skill_target_gesture.release_at(target_pos):
		_fail("releasing on a valid target after holding should cast the skill")
		return
	if int(state.get_player("player").gold) != gold_before - 2:
		_fail("墨锋 should cost 2 gold, gold=%d" % int(state.get_player("player").gold))
		return
	if not bool(hero.has_acted_this_turn):
		_fail("墨锋 should consume the hero action")
		return
	if int(target.hp) != 35:
		_fail("墨锋 should deal ceil(70 * 0.5) = 35, target hp=%d" % int(target.hp))
		return
	if int(state.ability_seq) != 1:
		_fail("ability event should be recorded once")
		return
	if main._skill_target_gesture.is_active():
		_fail("target selection should end after casting")
		return
	if main._targeting_focus.is_active():
		_fail("the focus layer should restore the scene after casting")
		return

	print("main skill hold check: OK")
	quit(0)


func _right_click(main, position: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = true
	event.position = position
	event.global_position = position
	main._input(event)


func _fail(message: String) -> void:
	printerr("main skill hold check FAIL: " + message)
	quit(1)
