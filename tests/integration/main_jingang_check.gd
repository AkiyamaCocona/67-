extends SceneTree

## Headless check: 猴哥 3★ 强化「金刚不坏」表现层 + 主场景接入（2026-12-19）。
## 覆盖：
## - 技能栏被动行（不可点击 / 无价签 / 右侧「被动」/ 无「未接入」）；
## - 介绍框 passive_line「金刚不坏：受到的伤害减半（向上取整）」；
## - 棋盘令牌「金」印由公开 enhancement 驱动；与定身「定」同场共用横向容器；
## - 命中帧先亮金印、0.12s 后落数值包；飘减半后数字且为普通墨色（含真伤）；
## - 护罩 / 救命毫毛抑制不亮字；reset 静默清亮字。
## 用法：godot --headless --path . -s tests/integration/main_jingang_check.gd

const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const UnitAttackFxScript = preload("res://scripts/board/unit_attack_fx.gd")
const StatusSealView = preload("res://scripts/art/status_seal_view.gd")

const SCREEN := Vector2(1600, 1000)
const JINGANG_ID := "monkey_enhance_jingang"
const MONKEY_ID := "player_monkey_jingang_check"
const MONKEY_CELL := Vector2i(2, 5)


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

	if not is_instance_valid(main._local_turn_flow) or not is_instance_valid(main._board):
		_fail("main did not build local turn flow / board")
		return
	var board = main._board
	var state = main._local_turn_flow.director.state
	var config = main.get_node_or_null("/root/ConfigDB")
	if state == null or config == null:
		_fail("missing state / ConfigDB")
		return

	var monkey = _add_unit(main, config)
	if monkey == null:
		return
	monkey.status_seal_order = {"jin": 2, "ding": 1}
	main._sync_all()
	await process_frame
	var view = board.unit_view(MONKEY_ID)
	if not is_instance_valid(view) or view.get("jingang") != true:
		_fail("public enhancement should drive the gold seal on the board token")
		return

	# --- 1) 技能栏：被动行 ---
	_right_click(main, board.cell_global_rect(MONKEY_CELL).get_center())
	await process_frame
	if not main._skill_menu.is_showing():
		_fail("right-clicking monkey should open its skill menu")
		return
	var idx := _skill_index(main, JINGANG_ID)
	if idx < 0:
		_fail("skill menu should contain the jingang passive row")
		return
	var row = main._skill_menu._rows[idx]
	if not bool(row.passive) or int(main._skill_menu.skill_cost_at(idx)) != 0:
		_fail("jingang must be a free passive row")
		return
	if str(row.detail) != "被动" or str(row.detail).contains("未接入"):
		_fail("jingang row must read 被动 and never 未接入, got '%s'" % str(row.detail))
		return

	# --- 2) 介绍框 passive_line ---
	main._close_skill_menu(false)
	await process_frame
	var tile_index: int = MONKEY_CELL.y * 8 + MONKEY_CELL.x
	board._tiles[tile_index].mouse_entered.emit()
	await process_frame
	var info: Dictionary = main._piece_info.current_info()
	if str(info.get("passive_line", "")) != "金刚不坏：受到的伤害减半（向上取整）":
		_fail("piece info passive_line mismatch: '%s'" % str(info.get("passive_line", "")))
		return
	board._tiles[tile_index].mouse_exited.emit()
	main._hide_piece_info()

	# --- 3) 容器与定身同场 ---
	view.set_immobilized(true)
	var plan: Array = view.immobilize_draw_plan()
	if plan.size() != 4 or plan[1] != "frame":
		_fail("ding + jin should share the layered status-seal draw plan")
		return
	var keys: Array = StatusSealView.resolved_keys(
		true, true, StatusSealView.status_order(monkey)
	)
	if keys != ["ding", "jin"]:
		_fail("acquisition order should place ding left, jin right, got %s" % str(keys))
		return
	view.set_immobilized(false)

	# --- 4) 命中帧亮字在先，数值包延迟 0.12s；飘减半后墨色数字 ---
	var hp_before := int(view.get("hp"))
	var numbers_before := _damage_numbers(main).size()
	UnitAttackFxScript._impact(
		board, MONKEY_ID, board.unit_global_center(MONKEY_ID),
		2, view.size.x, hp_before - 2, false, 0, true, []
	)
	if view.jingang_flash_progress() < 0.0:
		_fail("jingang flash should start at the hit frame")
		return
	if int(view.get("hp")) != hp_before:
		_fail("HP must wait for the delayed numeric package")
		return
	if _damage_numbers(main).size() != numbers_before:
		_fail("damage number must wait for the delayed numeric package")
		return
	await create_timer(0.20).timeout
	if int(view.get("hp")) != hp_before - 2:
		_fail("halved HP should land after the flash delay: got %d expected %d" % [
			int(view.get("hp")), hp_before - 2
		])
		return
	var numbers := _damage_numbers(main)
	if numbers.size() != numbers_before + 1:
		_fail("exactly one halved damage number should appear")
		return
	var number = numbers[numbers.size() - 1]
	var number_text := str(number.get("text"))
	if number_text != "-2":
		_fail("damage number should show the halved 2, got '%s'" % number_text)
		return
	var color: Color = number.get("theme_override_colors/font_color")
	if color == Color("#ffffff"):
		_fail("jingang damage number must not use the white true-damage color")
		return

	# --- 5) 护罩 / 救命毫毛抑制不亮字 ---
	view.reset_jingang_flash()
	UnitAttackFxScript._impact(
		board, MONKEY_ID, board.unit_global_center(MONKEY_ID),
		6, view.size.x, hp_before - 12, false, 0, false, [MONKEY_ID]
	)
	if view.jingang_flash_progress() >= 0.0:
		_fail("shield-immune damage must not light the gold seal")
		return
	board.mark_haomao_suppressed(MONKEY_ID)
	UnitAttackFxScript._impact(
		board, MONKEY_ID, board.unit_global_center(MONKEY_ID),
		99, view.size.x, 0, false, 0, false, []
	)
	if view.jingang_flash_progress() >= 0.0:
		_fail("haomao-suppressed hit must not light the gold seal")
		return
	board.clear_haomao_suppressed(MONKEY_ID)

	# --- 6) reset 静默清亮字 ---
	view.play_jingang_flash()
	if view.jingang_flash_progress() < 0.0:
		_fail("flash should be active before reset")
		return
	main._combat_visuals.reset()
	await process_frame
	if view.jingang_flash_progress() >= 0.0:
		_fail("reset should silently clear the gold seal flash")
		return

	print("main jingang check: OK")
	quit(0)


func _add_unit(main, config):
	var state = main._current_match_state()
	var unit = BattleUnitScript.new()
	unit.setup_from_data(
		MONKEY_ID, "monkey_king", config.get_piece("monkey_king"), "player", MONKEY_CELL, 3
	)
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.has_acted_this_turn = false
	unit.entry_seq = state.next_entry_seq()
	unit.set_enhancements([JINGANG_ID])
	if not state.board.place(MONKEY_ID, MONKEY_CELL):
		_fail("failed to place monkey at %s" % str(MONKEY_CELL))
		return null
	state.get_player("player").add_unit(unit)
	main._sync_all()
	return unit


func _skill_index(main, skill_id: String) -> int:
	for i in main._skill_menu.skill_button_count():
		if str(main._skill_menu._skills[i].get("id", "")) == skill_id:
			return i
	return -1


func _right_click(main, position: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = true
	event.position = position
	event.global_position = position
	main._input(event)


func _damage_numbers(node) -> Array:
	var out: Array = []
	if not is_instance_valid(node):
		return out
	if node.name == "DamageNumber":
		out.append(node)
	for child in node.get_children():
		out.append_array(_damage_numbers(child))
	return out


func _fail(message: String) -> void:
	push_error("main jingang check FAIL: " + message)
	print("main jingang check FAIL: " + message)
	quit(1)
