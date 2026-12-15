extends SceneTree

## Headless check: 右键猴哥 → 技能栏；未激活时点筋斗云只提示；
## 进入敌方区域后点筋斗云 → 己方两行空格亮起 → 点空格腾云移动、
## 不消耗行动、获得 1 个强化按钮；再点强化按钮提示效果未接入。
## 用法：godot --headless --path . -s tests/integration/main_cloud_check.gd

const BattleUnitScript = preload("res://core/model/battle_unit.gd")

const MONKEY_ID := "player_monkey_king_cloud_check"
const ENEMY_CELL := Vector2i(3, 0)
const HOME_CELL := Vector2i(2, 4)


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
	if not is_instance_valid(main._cloud_target_gesture):
		_fail("main did not build cloud target gesture")
		return

	var flow = main._local_turn_flow
	var board = main._board
	var state = flow.director.state
	var config = main.get_node_or_null("/root/ConfigDB")
	var player = state.get_player("player")
	if state == null or config == null or player == null:
		_fail("missing match state / config / player")
		return
	if str(state.active_side) != "player":
		_fail("player should start the turn")
		return

	var monkey = BattleUnitScript.new()
	monkey.setup_from_data(
		MONKEY_ID, "monkey_king", config.get_piece("monkey_king"),
		"player", HOME_CELL, 1
	)
	monkey.entered_board_this_turn = false
	monkey.summoned_this_turn = false
	state.board.place(MONKEY_ID, HOME_CELL)
	player.add_unit(monkey)
	main._sync_all()

	# 自己的半场：技能栏能开，但筋斗云显示未激活；点击只提示。
	_right_click(main, board.cell_global_rect(HOME_CELL).get_center())
	await process_frame
	if not main._skill_menu.is_showing():
		_fail("right-clicking the monkey should open its skill menu")
		return
	if main._skill_menu.skill_button_count() != 1:
		_fail("monkey should start with only 筋斗云, got %d rows"
			% main._skill_menu.skill_button_count())
		return
	if main._skill_menu.skill_name_at(0) != "筋斗云":
		_fail("unexpected skill row: %s" % main._skill_menu.skill_name_at(0))
		return
	if main._skill_menu.skill_cost_at(0) != 0:
		_fail("筋斗云 should cost 0 gold")
		return
	if str(main._skill_menu._rows[0].detail) != "未激活":
		_fail("cloud row should show 未激活 in own half, got %s"
			% str(main._skill_menu._rows[0].detail))
		return
	main._skill_menu.press_skill(0)
	await create_timer(0.32).timeout
	if main._cloud_targeting_active():
		_fail("inactive cloud must not enter target selection")
		return
	if main._toast.text.find("敌 方 区 域") < 0:
		_fail("inactive cloud should explain enemy-area requirement, got %s"
			% main._toast.text)
		return

	# 移到敌方区域，重新打开技能栏。
	state.board.move(HOME_CELL, ENEMY_CELL)
	monkey.pos = ENEMY_CELL
	main._sync_all()
	_right_click(main, board.cell_global_rect(ENEMY_CELL).get_center())
	await process_frame
	if not main._skill_menu.is_showing():
		_fail("menu should reopen in the enemy area")
		return
	if str(main._skill_menu._rows[0].detail) != "":
		_fail("activated cloud should have no warning detail, got %s"
			% str(main._skill_menu._rows[0].detail))
		return

	var gold_before := int(player.gold)
	main._skill_menu.press_skill(0)
	await create_timer(0.32).timeout
	if not main._cloud_targeting_active():
		_fail("activated cloud should enter friendly-cell selection")
		return
	if not board.has_move_targets():
		_fail("friendly empty cells should be highlighted")
		return
	if not main._targeting_focus.is_active():
		_fail("cloud landing selection should dim the scene")
		return
	if not main._targeting_focus.is_prompt_visible():
		_fail("cloud landing selection should prompt for a target")
		return

	# 选 (5,6)：移动成功、不消耗行动、0 金、获得 1 个强化。
	var landing := Vector2i(5, 6)
	if not main._cloud_target_gesture.select_at(board.cell_global_center(landing)):
		_fail("selecting a friendly empty cell should cast the cloud")
		return
	await process_frame
	if main._targeting_focus.is_active():
		_fail("the focus layer should restore the scene after the cloud lands")
		return
	if main._cloud_targeting_active():
		_fail("cloud selection should end after casting")
		return
	if main._cloud_target_gesture.is_active():
		_fail("cloud gesture should be inactive")
		return
	if monkey.pos != landing:
		_fail("monkey should move to %s, got %s" % [str(landing), str(monkey.pos)])
		return
	if state.board.unit_at(ENEMY_CELL) != "":
		_fail("origin cell should be cleared")
		return
	if not monkey.cloud_used_this_turn:
		_fail("cloud used flag should be set")
		return
	if monkey.has_acted_this_turn:
		_fail("cloud must not consume the turn action")
		return
	if int(player.gold) != gold_before:
		_fail("cloud should cost 0 gold")
		return
	if monkey.enhancements.size() != 1:
		_fail("cloud should grant exactly one enhancement, got %d"
			% monkey.enhancements.size())
		return
	if int(state.cloud_seq) != 1:
		_fail("cloud event should be recorded once")
		return

	# 技能栏现在多一个强化按钮；点击只提示「效果还未接入」。
	_right_click(main, board.cell_global_rect(landing).get_center())
	await process_frame
	if not main._skill_menu.is_showing():
		_fail("menu should reopen after cloud")
		return
	if main._skill_menu.skill_button_count() != 2:
		_fail("cloud + one enhancement should make 2 rows, got %d"
			% main._skill_menu.skill_button_count())
		return
	var enhancement_name: String = main._skill_menu.skill_name_at(1)
	if not ["隐身法", "火眼金睛", "七十二变"].has(enhancement_name):
		_fail("unexpected 1-star enhancement: %s" % enhancement_name)
		return
	var enhancement_detail := str(main._skill_menu._rows[1].detail)
	main._skill_menu.press_skill(1)
	await create_timer(0.32).timeout
	if enhancement_name == "隐身法":
		# 已接入：1 金 + 行动，施放后进入隐身。
		if enhancement_detail != "":
			_fail("隐身法 row should have no warning detail, got %s" % enhancement_detail)
			return
		if not monkey.is_stealthed():
			_fail("隐身法 should stealth the monkey")
			return
	elif enhancement_name == "火眼金睛":
		# 已接入：点击后进入选目标，不直接施放。
		if enhancement_detail != "":
			_fail("火眼金睛 row should have no warning detail, got %s" % enhancement_detail)
			return
		if not main._skill_targeting_active():
			_fail("火眼金睛 should enter target selection")
			return
		main._cancel_skill_targeting()
	elif enhancement_name == "七十二变":
		# 已接入：棋盘上没有其他普通棋子时显示「无目标」，不会进入选目标。
		if enhancement_detail != "无目标":
			_fail("七十二变 row without targets should show 无目标, got %s" % enhancement_detail)
			return
		if main._skill_targeting_active():
			_fail("七十二变 without targets must not enter target selection")
			return
	else:
		# 其余强化仍是占位：只提示未接入。
		if enhancement_detail != "未接入":
			_fail("enhancement row should be marked 未接入, got %s" % enhancement_detail)
			return
		if main._toast.text.find("还 未 接 入") < 0:
			_fail("clicking an enhancement should say it is not implemented, got %s"
				% main._toast.text)
			return

	print("main cloud check: OK")
	quit(0)


func _right_click(main, position: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = true
	event.position = position
	event.global_position = position
	main._input(event)


func _fail(message: String) -> void:
	printerr("main cloud check FAIL: " + message)
	quit(1)
