extends SceneTree

## Headless check: 猴哥带火眼金睛 → 技能栏显示「火眼金睛 1 金 / 标记：无」→
## 点击后进入选目标 → 选中隐身敌人 → 扣 1 金、显形、挂标记、不消耗行动；
## 下一次普攻 +2 并消耗标记。另验证召唤失调时绿框但不接收移动。
## 用法：godot --headless --path . -s tests/integration/main_huoyan_check.gd

const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const EnhancementRulesScript = preload("res://core/rules/enhancement_rules.gd")

const MONKEY_ID := "player_monkey_king_huoyan_check"
const ENEMY_ID := "enemy_blade_huoyan_check"
const MONKEY_CELL := Vector2i(3, 5)
const ENEMY_CELL := Vector2i(3, 4)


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
		"player", MONKEY_CELL, 1
	)
	monkey.set_enhancements(["monkey_enhance_huoyan"])
	EnhancementRulesScript.apply_traits(
		monkey, monkey.enhancements, config.abilities
	)
	state.board.place(MONKEY_ID, MONKEY_CELL)
	player.add_unit(monkey)

	var enemy = BattleUnitScript.new()
	enemy.setup_from_data(
		ENEMY_ID, "ink_blade", config.get_piece("ink_blade"),
		"enemy", ENEMY_CELL, 1
	)
	enemy.max_hp = 10
	enemy.hp = 10
	enemy.begin_stealth(3)
	state.board.place(ENEMY_ID, ENEMY_CELL)
	state.get_player("enemy").add_unit(enemy)
	player.gold = 10
	main._sync_all()
	await process_frame

	# 召唤失调：绿框（免费技能可用），但不是普通可行动。
	monkey.entered_board_this_turn = true
	main._sync_all()
	await process_frame
	if flow.director.actionable_unit_ids().has(MONKEY_ID):
		_fail("summoning-sick monkey must not be normally actionable")
		return
	if not flow.director.highlightable_unit_ids().has(MONKEY_ID):
		_fail("summoning-sick monkey with free skill should be green-highlighted")
		return
	monkey.entered_board_this_turn = false
	main._sync_all()
	await process_frame

	_right_click(main, board.cell_global_rect(MONKEY_CELL).get_center())
	await process_frame
	if not main._skill_menu.is_showing():
		_fail("right-clicking the monkey should open its skill menu")
		return
	var huoyan_index := _skill_index(main, "火眼金睛")
	if huoyan_index < 0:
		_fail("skill menu should contain 火眼金睛")
		return
	if main._skill_menu.skill_cost_at(huoyan_index) != 1:
		_fail("火眼金睛 should cost 1 gold")
		return
	if str(main._skill_menu._rows[huoyan_index].detail) != "":
		_fail("火眼金睛 should have no warning detail, got %s"
			% str(main._skill_menu._rows[huoyan_index].detail))
		return
	if str(main._skill_menu._rows[huoyan_index].subtext) != "标记：无":
		_fail("empty mark line should read 标记：无, got %s"
			% str(main._skill_menu._rows[huoyan_index].subtext))
		return

	var gold_before := int(player.gold)
	main._skill_menu.press_skill(huoyan_index)
	await create_timer(0.32).timeout
	if not main._skill_targeting_active():
		_fail("火眼金睛 should enter target selection")
		return
	if not board._skill_targets.has(ENEMY_CELL):
		_fail("stealthed enemy should be a legal mark target")
		return
	if board._skill_targets.has(MONKEY_CELL):
		_fail("self must not be a mark target")
		return

	var gesture = main._skill_target_gesture
	gesture.press_at(board.cell_global_center(ENEMY_CELL))
	if not gesture.release_at(board.cell_global_center(ENEMY_CELL)):
		_fail("releasing on the enemy should cast the mark")
		return
	await process_frame
	main._sync_all()
	await process_frame

	if main._skill_targeting_active():
		_fail("targeting should end after casting")
		return
	if int(player.gold) != gold_before - 1:
		_fail("火眼金睛 should deduct 1 gold")
		return
	if monkey.has_acted_this_turn:
		_fail("火眼金睛 must not consume the turn action")
		return
	if not monkey.huoyan_used_this_turn:
		_fail("火眼金睛 once-per-turn flag should be set")
		return
	if str(monkey.mark_target_id()) != ENEMY_ID or monkey.mark_remaining_turns() != 3:
		_fail("mark should be stored with 3 full turns")
		return
	if enemy.is_stealthed():
		_fail("marking a stealthed target should reveal it")
		return
	if int(state.huoyan_seq) != 1:
		_fail("huoyan event should be recorded once")
		return

	# 技能栏显示当前标记对象与剩余回合（等火眼金睛表现队列播完解除输入锁）。
	for _i in 120:
		if not main._combat_visuals.is_busy():
			break
		await process_frame
	_right_click(main, board.cell_global_rect(MONKEY_CELL).get_center())
	await process_frame
	huoyan_index = _skill_index(main, "火眼金睛")
	if huoyan_index < 0:
		_fail("skill menu should reopen after casting")
		return
	var expected := "标记：墨刀客 · 剩 3 回合"
	if str(main._skill_menu._rows[huoyan_index].subtext) != expected:
		_fail("mark line should be '%s', got '%s'"
			% [expected, str(main._skill_menu._rows[huoyan_index].subtext)])
		return
	main._close_skill_menu(false)
	await process_frame

	# 下一次普攻 +2 并消耗标记。
	var hp_before: int = enemy.hp
	var result: Dictionary = flow.attack_unit(MONKEY_ID, ENEMY_ID)
	if not bool(result.get("ok", false)):
		_fail("attack on marked target should succeed: %s"
			% str(result.get("error_code", "")))
		return
	if int(result.get("huoyan_bonus", 0)) != 2:
		_fail("attack should record +2 bonus")
		return
	if enemy.hp != hp_before - 5:
		_fail("attack should deal ATK 3 + 2, hp %d -> %d" % [hp_before, enemy.hp])
		return
	if str(monkey.mark_target_id()) != "":
		_fail("mark should be consumed by the attack")
		return

	print("main huoyan check: OK")
	quit(0)


func _skill_index(main, skill_name: String) -> int:
	for i in main._skill_menu.skill_button_count():
		if main._skill_menu.skill_name_at(i) == skill_name:
			return i
	return -1


func _right_click(main, position: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = true
	event.position = position
	event.global_position = position
	main._input(event)


func _fail(message: String) -> void:
	push_error("main huoyan check FAIL: " + message)
	print("main huoyan check FAIL: " + message)
	quit(1)
