extends SceneTree

## Headless check: 宝器栏接口 + 定海神针。
## - 未装备宝器时右键只弹技能栏，不弹宝器栏；
## - 猴哥筋斗云返回后自动装备定海神针（同时照常获得 1 个强化，飘字提示获得宝器）；
##   真实数据 chance=0.2（2026-12-27 用户确认），本集成检查仅在本进程内用数据副本把
##   chance 固定为 1.0 以确定性覆盖必掉 + 飘字路径；概率/hit/miss 由 test_treasure_rules 固定种子覆盖；
## - 右键已装备棋子：右侧技能栏 + 左侧宝器栏同时弹出，不重叠；
## - 右键外部/ESC 关闭两栏；英雄右键不弹宝器栏；只有宝器没技能的棋子只弹宝器栏。
## 用法：godot --headless --path . -s tests/integration/main_treasure_check.gd

const BattleUnitScript = preload("res://core/model/battle_unit.gd")

const MONKEY_ID := "player_monkey_king_treasure_check"
const ENEMY_CELL := Vector2i(3, 0)
const LANDING := Vector2i(5, 6)
const PLAIN_ID := "player_ink_blade_treasure_check"
const CLOUD_ID := "monkey_somersault_cloud"

const TREASURE_NAME := "定海神针"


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
	if not is_instance_valid(main._treasure_menu):
		_fail("main did not build treasure menu")
		return
	if not is_instance_valid(main._treasure_entries):
		_fail("main did not build treasure entries")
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
		"player", ENEMY_CELL, 1
	)
	monkey.entered_board_this_turn = false
	monkey.summoned_this_turn = false
	state.board.place(MONKEY_ID, ENEMY_CELL)
	player.add_unit(monkey)
	main._sync_all()

	# 1) 未装备宝器：右键只弹技能栏，不弹宝器栏。
	_right_click(main, board.cell_global_rect(ENEMY_CELL).get_center())
	await process_frame
	if not main._skill_menu.is_showing():
		_fail("right-clicking the monkey should open its skill menu")
		return
	if main._treasure_menu.is_showing():
		_fail("treasure bar must not show before a treasure is equipped")
		return
	main._close_skill_menu(false)
	await process_frame

	# 2) 筋斗云返回：自动装备定海神针，仍照常抽 1 个强化，并飘字提示。
	# 真实数据 chance=0.2：仅在测试进程内换成 chance=1.0 的副本，确定性覆盖必掉 + 飘字路径。
	var real_cloud: Dictionary = config.abilities.get(CLOUD_ID, {})
	var real_grants: Array = real_cloud.get("treasure_grants", [])
	if real_grants.is_empty() \
		or absf(float((real_grants[0] as Dictionary).get("chance", 0.0)) - 0.2) > 0.0001:
		_fail("ConfigDB cloud treasure chance should be 0.2")
		return
	var patched_cloud: Dictionary = real_cloud.duplicate(true)
	(patched_cloud["treasure_grants"] as Array)[0]["chance"] = 1.0
	config.abilities[CLOUD_ID] = patched_cloud
	var result: Dictionary = flow.use_cloud(MONKEY_ID, LANDING)
	config.abilities[CLOUD_ID] = real_cloud
	await process_frame
	if not bool(result.get("ok", false)):
		_fail("cloud should succeed: %s" % str(result.get("error_code", "")))
		return
	if monkey.pos != LANDING:
		_fail("monkey should land at %s, got %s" % [str(LANDING), str(monkey.pos)])
		return
	if monkey.treasure_id != "dinghai_shenzhen":
		_fail("cloud return should auto-equip dinghai_shenzhen, got '%s'" % monkey.treasure_id)
		return
	if monkey.enhancements.size() != 1:
		_fail("cloud should still grant one random enhancement, got %d"
			% monkey.enhancements.size())
		return
	if str(result.get("treasure_id", "")) != "dinghai_shenzhen":
		_fail("cloud result should include treasure_id")
		return
	var event: Dictionary = state.cloud_events[0]
	if not bool(event.get("treasure_equipped", false)) \
		or str(event.get("treasure_id", "")) != "dinghai_shenzhen":
		_fail("cloud event should carry treasure fields")
		return
	if main._treasure_menu.is_showing():
		_fail("treasure bar should stay closed until right-clicked")
		return

	# 2b) 同一批次在猴哥棋子旁飘出两条同格式提示：习得 · XXX / 获得 · 定海神针。
	await create_timer(0.55).timeout
	var learned_labels: Array = _cloud_reward_labels(main)
	if learned_labels.size() != 2:
		_fail("cloud batch should spawn two reward lines near the monkey, got %d (%s)"
			% [learned_labels.size(), str(_label_texts(learned_labels))])
		return
	var learned_texts: Array = _label_texts(learned_labels)
	var has_learned := false
	var has_treasure := false
	for text in learned_texts:
		if str(text).begins_with("习得 · "):
			has_learned = true
		if str(text) == "获得 · %s" % TREASURE_NAME:
			has_treasure = true
	if not has_learned or not has_treasure:
		_fail("reward lines should be [习得 · XXX, 获得 · 定海神针], got %s" % str(learned_texts))
		return
	var first_label: Label = learned_labels[0]
	var second_label: Label = learned_labels[1]
	for check_label in [first_label, second_label]:
		if check_label.get_theme_font_size("font_size") != 20:
			_fail("reward lines should share the same font size")
			return
		if check_label.get_theme_color("font_color") != Color("#e8c878"):
			_fail("reward lines should share the same gold color")
			return
		if check_label.get_theme_constant("outline_size") != 4:
			_fail("reward lines should share the same outline")
			return
		var label_center: Vector2 = check_label.get_global_rect().get_center()
		if label_center.distance_to(board.cell_global_center(LANDING)) > 420.0:
			_fail("reward line should float next to the monkey, got %s" % str(label_center))
			return
	if first_label.horizontal_alignment != second_label.horizontal_alignment:
		_fail("reward lines should align on the same side")
		return
	if absf(first_label.position.x - second_label.position.x) > 0.01:
		_fail("reward lines should be vertically stacked in one column")
		return
	if absf(absf(first_label.position.y - second_label.position.y) - 32.0) > 0.5:
		_fail("reward lines should be stacked 32px apart, got %f"
			% absf(first_label.position.y - second_label.position.y))
		return

	# 3) 右键已装备的猴哥：右技能栏 + 左宝器栏同时弹出，不重叠。
	await create_timer(0.45).timeout
	_right_click(main, board.cell_global_rect(LANDING).get_center())
	await process_frame
	if not main._skill_menu.is_showing():
		_fail("skill menu should open for the monkey with treasure")
		return
	if not main._treasure_menu.is_showing():
		_fail("treasure bar should open for the equipped monkey")
		return
	if main._treasure_menu.treasure_name_text() != TREASURE_NAME:
		_fail("treasure bar should show %s, got %s"
			% [TREASURE_NAME, main._treasure_menu.treasure_name_text()])
		return
	if main._treasure_menu.status_text() != "已装备":
		_fail("treasure bar should show 已装备, got %s" % main._treasure_menu.status_text())
		return
	var anchor_rect: Rect2 = board.cell_global_rect(LANDING)
	var treasure_rect: Rect2 = main._treasure_menu.panel_global_rect()
	var skill_rect: Rect2 = main._skill_menu.panel_global_rect()
	if treasure_rect.size.x <= 0.0 or treasure_rect.size.y <= 0.0:
		_fail("treasure panel should have a size")
		return
	if treasure_rect.intersects(skill_rect):
		_fail("treasure panel must not overlap skill panel")
		return
	if main._treasure_menu.side() == "left":
		if treasure_rect.end.x > anchor_rect.position.x:
			_fail("left treasure panel should sit left of the piece")
			return
	if treasure_rect.position.x < 0.0 or treasure_rect.position.y < 0.0 \
		or treasure_rect.end.x > 1600.0 or treasure_rect.end.y > 1000.0:
		_fail("treasure panel should stay on screen: %s" % str(treasure_rect))
		return

	# 点宝器栏内部不关闭。
	_left_click(main, treasure_rect.get_center())
	await process_frame
	if not main._treasure_menu.is_showing() or not main._skill_menu.is_showing():
		_fail("left-clicking inside the treasure panel must not close the panels")
		return

	# 左键点外部：两栏同时关闭。
	_left_click(main, board.cell_global_rect(Vector2i(0, 0)).get_center())
	await process_frame
	if main._skill_menu.is_showing() or main._treasure_menu.is_showing():
		_fail("left-clicking elsewhere should close both panels")
		return

	# 再次右键 → ESC 同时关闭两栏，且不打开设置。
	_right_click(main, board.cell_global_rect(LANDING).get_center())
	await process_frame
	if not main._treasure_menu.is_showing() or not main._skill_menu.is_showing():
		_fail("both panels should reopen")
		return
	_press_key(main, KEY_ESCAPE)
	await process_frame
	if main._skill_menu.is_showing() or main._treasure_menu.is_showing():
		_fail("ESC should close both panels")
		return
	if main._settings.is_open():
		_fail("first ESC should not open settings while panels were open")
		return

	# 4) 英雄右键：只弹技能栏，不弹宝器栏。
	var hero_cell: Vector2i = board.hero_cell("player")
	_right_click(main, board.cell_global_rect(hero_cell).get_center())
	await process_frame
	if not main._skill_menu.is_showing():
		_fail("hero right-click should open skill menu")
		return
	if main._treasure_menu.is_showing():
		_fail("hero should not show a treasure bar")
		return
	main._close_skill_menu(false)
	await process_frame

	# 5) 只有宝器、没有技能的普通棋子：只弹宝器栏。
	var plain = BattleUnitScript.new()
	plain.setup_from_data(
		PLAIN_ID, "ink_blade", config.get_piece("ink_blade"),
		"player", Vector2i(2, 6), 1
	)
	plain.treasure_id = "dinghai_shenzhen"
	state.board.place(PLAIN_ID, Vector2i(2, 6))
	player.add_unit(plain)
	main._sync_all()
	_right_click(main, board.cell_global_rect(Vector2i(2, 6)).get_center())
	await process_frame
	if main._skill_menu.is_showing():
		_fail("skill menu should stay closed for a piece with no skills")
		return
	if not main._treasure_menu.is_showing():
		_fail("treasure bar should open for a treasure-only piece")
		return
	if main._treasure_menu.treasure_name_text() != TREASURE_NAME:
		_fail("treasure-only piece should show %s" % TREASURE_NAME)
		return

	print("main treasure check: OK")
	quit(0)


func _right_click(main, position: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = true
	event.position = position
	event.global_position = position
	main._input(event)


func _left_click(main, position: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = position
	event.global_position = position
	main._input(event)


func _press_key(main, keycode: int) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.pressed = true
	main._unhandled_input(event)


func _cloud_reward_labels(main) -> Array:
	var result: Array = []
	if not is_instance_valid(main._board) or not is_instance_valid(main._board._fx_layer):
		return result
	for child in main._board._fx_layer.get_children():
		if child is Label and str(child.name).begins_with("CloudRewardLearned"):
			result.append(child)
	return result


func _label_texts(labels: Array) -> Array:
	var texts: Array = []
	for label in labels:
		texts.append(label.text)
	return texts


func _fail(message: String) -> void:
	printerr("main treasure check FAIL: " + message)
	quit(1)
