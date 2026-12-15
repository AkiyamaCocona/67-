extends SceneTree

## Headless check: 猴哥带隐身法 → 右键技能栏显示「隐身法 1 金」→ 点击施放：
## 扣 1 金、消耗行动、进入隐身（视图半透明 + 剩余 3 回合标记）；
## 再开技能栏显示「隐 3 回合」，再点提示不能续放。
## 用法：godot --headless --path . -s tests/integration/main_stealth_check.gd

const BattleUnitScript = preload("res://core/model/battle_unit.gd")

const MONKEY_ID := "player_monkey_king_stealth_check"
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
	monkey.set_enhancements(["monkey_enhance_yinshen"])
	state.board.place(MONKEY_ID, HOME_CELL)
	player.add_unit(monkey)
	player.gold = 10
	main._sync_all()

	# 技能栏：筋斗云 + 隐身法（1 金）。
	_right_click(main, board.cell_global_rect(HOME_CELL).get_center())
	await process_frame
	if not main._skill_menu.is_showing():
		_fail("right-clicking the monkey should open its skill menu")
		return
	if main._skill_menu.skill_button_count() != 2:
		_fail("expected 筋斗云 + 隐身法 rows, got %d"
			% main._skill_menu.skill_button_count())
		return
	if main._skill_menu.skill_name_at(1) != "隐身法":
		_fail("unexpected enhancement row: %s" % main._skill_menu.skill_name_at(1))
		return
	if main._skill_menu.skill_cost_at(1) != 1:
		_fail("隐身法 should cost 1 gold, got %d" % main._skill_menu.skill_cost_at(1))
		return

	var gold_before := int(player.gold)
	main._skill_menu.press_skill(1)
	await create_timer(0.32).timeout

	if int(player.gold) != gold_before - 1:
		_fail("隐身法 should deduct 1 gold, %d -> %d" % [gold_before, int(player.gold)])
		return
	if not monkey.is_stealthed() or monkey.active_stealth_turns() != 3:
		_fail("monkey should be stealthed with 3 full turns")
		return
	if not monkey.has_acted_this_turn:
		_fail("casting 隐身法 must consume the turn action")
		return
	var view = board._unit_views.get(MONKEY_ID)
	if view == null:
		_fail("monkey view missing")
		return
	if not bool(view.stealth) or int(view.stealth_turns) != 3:
		_fail("view should show stealth with 3 remaining rounds")
		return
	if view.modulate.a < 1.0:
		_fail("stealth smoke must not fade the whole token, alpha=%f" % view.modulate.a)
		return

	# 再开技能栏：显示剩余回合，点击提示不能续放。
	_right_click(main, board.cell_global_rect(HOME_CELL).get_center())
	await process_frame
	if not main._skill_menu.is_showing():
		_fail("menu should reopen while stealthed")
		return
	if str(main._skill_menu._rows[1].detail) != "隐 3 回合":
		_fail("stealth row should show 隐 3 回合, got '%s'"
			% str(main._skill_menu._rows[1].detail))
		return
	main._skill_menu.press_skill(1)
	await create_timer(0.32).timeout
	if main._toast.text.find("不 能 续 放") < 0:
		_fail("recast while stealthed should be rejected, got %s" % main._toast.text)
		return
	if int(player.gold) != gold_before - 1:
		_fail("rejected recast must not spend gold")
		return

	print("main stealth check: OK")
	quit(0)


func _right_click(main, position: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = true
	event.position = position
	event.global_position = position
	main._input(event)


func _fail(message: String) -> void:
	push_error("main stealth check FAIL: " + message)
	print("main stealth check FAIL: " + message)
	quit(1)
