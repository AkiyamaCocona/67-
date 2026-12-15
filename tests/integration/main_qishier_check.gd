extends SceneTree

## Headless check: 猴哥带七十二变 → 技能栏显示 3 金 → 进入选目标 → 选敌方普通棋子：
## 扣 3 金、消耗行动、变成目标形态、视图切换外观与「变」印记、保留原入场序号；
## 技能栏显示复制体技能 + 不可释放的「变身中 · 剩 N 回合」；介绍框声明由猴哥所变。
## 用法：godot --headless --path . -s tests/integration/main_qishier_check.gd

const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const PieceInfoBuilder := preload("res://scripts/ui/piece_info_builder.gd")

const MONKEY_ID := "player_monkey_king_qishier_check"
const ENEMY_ID := "enemy_blade_qishier_check"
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

	var monkey = BattleUnitScript.new()
	monkey.setup_from_data(
		MONKEY_ID, "monkey_king", config.get_piece("monkey_king"),
		"player", MONKEY_CELL, 1
	)
	monkey.entry_seq = state.next_entry_seq()
	monkey.entered_board_this_turn = false
	monkey.summoned_this_turn = false
	monkey.set_enhancements(["monkey_enhance_qishier"])
	state.board.place(MONKEY_ID, MONKEY_CELL)
	player.add_unit(monkey)

	var enemy = BattleUnitScript.new()
	enemy.setup_from_data(
		ENEMY_ID, "ink_blade", config.get_piece("ink_blade"),
		"enemy", ENEMY_CELL, 1
	)
	enemy.entry_seq = state.next_entry_seq()
	enemy.hp = 8
	state.board.place(ENEMY_ID, ENEMY_CELL)
	state.get_player("enemy").add_unit(enemy)
	player.gold = 10
	var entry_before: int = monkey.entry_seq
	main._sync_all()
	await process_frame

	_right_click(main, board.cell_global_rect(MONKEY_CELL).get_center())
	await process_frame
	if not main._skill_menu.is_showing():
		_fail("right-clicking the monkey should open its skill menu")
		return
	var qishier_index := _skill_index(main, "七十二变")
	if qishier_index < 0:
		_fail("skill menu should contain 七十二变")
		return
	if main._skill_menu.skill_cost_at(qishier_index) != 3:
		_fail("七十二变 should cost 3 gold")
		return

	var gold_before := int(player.gold)
	main._skill_menu.press_skill(qishier_index)
	await create_timer(0.32).timeout
	if not main._skill_targeting_active():
		_fail("七十二变 should enter target selection")
		return
	if not board._skill_targets.has(ENEMY_CELL):
		_fail("enemy ordinary piece should be a legal target")
		return
	if board._skill_targets.has(MONKEY_CELL):
		_fail("self must not be a target")
		return

	var gesture = main._skill_target_gesture
	gesture.press_at(board.cell_global_center(ENEMY_CELL))
	if not gesture.release_at(board.cell_global_center(ENEMY_CELL)):
		_fail("releasing on the target should cast 七十二变")
		return
	await process_frame
	await process_frame

	if main._skill_targeting_active():
		_fail("targeting should end after casting")
		return
	if int(player.gold) != gold_before - 3:
		_fail("七十二变 should deduct 3 gold")
		return
	if not monkey.has_acted_this_turn:
		_fail("七十二变 must consume the turn action")
		return
	if not monkey.is_transformed() or str(monkey.def_id) != "ink_blade":
		_fail("monkey should become ink_blade")
		return
	if int(monkey.entry_seq) != entry_before:
		_fail("transform must keep original entry_seq")
		return
	if int(monkey.hp) != 8:
		_fail("copy should use target current hp 8, got %d" % int(monkey.hp))
		return
	var view = board._unit_views.get(MONKEY_ID)
	if view == null:
		_fail("monkey view missing")
		return
	if str(view.piece.get("id", "")) != "ink_blade":
		_fail("view should switch to copied ink_blade art")
		return
	if not bool(view.transform) or int(view.transform_turns) != 3:
		_fail("view should show 变 + 3 turns")
		return

	# 介绍框声明由猴哥所变 + 剩余回合。
	var info: Dictionary = PieceInfoBuilder.for_unit(config, monkey)
	if str(info.get("transform_line", "")).find("由猴哥「七十二变」所变") < 0 \
		or str(info.get("transform_line", "")).find("剩余 3 回合") < 0:
		_fail("info panel should state transformed by monkey, got '%s'"
			% str(info.get("transform_line", "")))
		return

	# 技能栏：复制体（墨刀客无主动技能）+ 一行不可释放的「七十二变」。
	_right_click(main, board.cell_global_rect(MONKEY_CELL).get_center())
	await process_frame
	if not main._skill_menu.is_showing():
		_fail("transformed piece skill menu should open")
		return
	if main._skill_menu.skill_button_count() != 1:
		_fail("expected only locked 七十二变 row, got %d"
			% main._skill_menu.skill_button_count())
		return
	if str(main._skill_menu._rows[0].detail) != "变身中 · 剩 3 回合":
		_fail("locked row should show 变身中 · 剩 3 回合, got '%s'"
			% str(main._skill_menu._rows[0].detail))
		return
	main._close_skill_menu(false)
	await process_frame

	# 结束当前回合后：仍显示复制的形态（拥有者相对：自己回合结束不扣变身）。
	if not flow.director.end_turn().get("ok", false):
		_fail("end_turn failed")
		return
	main._sync_all()
	await process_frame
	if not monkey.is_transformed():
		_fail("own turn end should not tick transform")
		return

	print("main qishier check: OK")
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
	push_error("main qishier check FAIL: " + message)
	print("main qishier check FAIL: " + message)
	quit(1)
