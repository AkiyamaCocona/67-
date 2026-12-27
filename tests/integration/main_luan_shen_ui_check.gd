extends SceneTree

## Headless check: 卵神 luan_shen 表现层主场景接入（纯表现层；无新命令/快照字段/隐藏信息）。
## 覆盖：
## - 右键棋盘卵神打开技能栏：两行不可点击被动行（无价签、「被动 · 抛硬币」、名称/描述来自 zh_CN、
##   绝不显示「未接入」）；悬停显示名字与描述；点击/长按不释放、不关栏、不进选目标、不扣金不耗行动；
## - 棋盘悬停介绍框 passive_line 列出两被动（以石击卵？→ 以卵击石？），
##   备战席/商店悬停不显示 passive_line（既有约定）。
## 用法：godot --headless --path . -s tests/integration/main_luan_shen_ui_check.gd

const BattleUnitScript := preload("res://core/model/battle_unit.gd")

const SCREEN := Vector2(1600, 1000)
const OUT_ID := "luan_shen_yishi_jiluan"
const IN_ID := "luan_shen_yiluan_jishi"
const LUAN_ID := "player_luan_shen_ui_check"
const LUAN_CELL := Vector2i(3, 5)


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
	if not is_instance_valid(main._board) or main._current_match_state() == null:
		_fail("main did not build board / state")
		return
	TranslationServer.set_locale("zh_CN")
	var config = main.get_node_or_null("/root/ConfigDB")
	if config == null:
		_fail("missing ConfigDB")
		return
	var luan = _add_luan(main, config)
	if luan == null:
		return
	var player = main._current_match_state().get_player("player")
	player.gold = 50
	main._sync_all()
	await process_frame

	# --- 1) 技能栏：右键打开 → 两行被动行 ---
	_right_click(main, main._board.cell_global_rect(LUAN_CELL).get_center())
	await process_frame
	if not main._skill_menu.is_showing():
		_fail("right-clicking luan_shen should open the skill menu")
		return
	var error: String = await _check_skill_menu(main, luan, player)
	if error != "":
		_fail(error)
		return
	main._close_skill_menu(false)
	await process_frame

	# --- 2) 棋盘介绍框 passive_line：两被动按 abilities 顺序 ---
	var tile_index: int = LUAN_CELL.y * 8 + LUAN_CELL.x
	main._board._tiles[tile_index].mouse_entered.emit()
	await process_frame
	if not main._piece_info.is_showing():
		_fail("hovering luan_shen cell should show piece info")
		return
	var board_info: Dictionary = main._piece_info.current_info()
	var pass_line := str(board_info.get("passive_line", ""))
	if not pass_line.contains("以石击卵？") or not pass_line.contains("以卵击石？"):
		_fail("board passive_line should name both passives, got '%s'" % pass_line)
		return
	if pass_line.find("以石击卵？") > pass_line.find("以卵击石？"):
		_fail("board passive_line order should be 以石击卵？ then 以卵击石？")
		return
	main._board._tiles[tile_index].mouse_exited.emit()
	await create_timer(0.2).timeout

	# --- 3) 备战席 / 商店悬停不显示 passive_line ---
	player.set_bench_piece(0, "luan_shen", 1)
	player.shop_slots = [{"piece_id": "luan_shen", "star": 1}]
	main._sync_all()
	await process_frame
	main._bench._hits[0].mouse_entered.emit()
	await process_frame
	if not main._piece_info.is_showing():
		_fail("hovering bench luan_shen should show piece info")
		return
	if str(main._piece_info.current_info().get("passive_line", "x")) != "":
		_fail("bench piece info must not show passive_line")
		return
	main._bench._hits[0].mouse_exited.emit()
	await create_timer(0.2).timeout
	main._shop._slots[0]._hit.mouse_entered.emit()
	await process_frame
	if not main._piece_info.is_showing():
		_fail("hovering shop luan_shen should show piece info")
		return
	if str(main._piece_info.current_info().get("passive_line", "x")) != "":
		_fail("shop piece info must not show passive_line")
		return
	main._shop._slots[0]._hit.mouse_exited.emit()
	await create_timer(0.2).timeout

	print("main luan_shen ui check: OK")
	quit(0)


func _check_skill_menu(main, luan, player) -> String:
	if main._skill_menu.skill_button_count() != 2:
		return "luan_shen should show exactly 2 passive rows, got %d" % \
			main._skill_menu.skill_button_count()
	var expected_names := ["以石击卵？", "以卵击石？"]
	var expected_ids := [OUT_ID, IN_ID]
	for i in 2:
		var row = main._skill_menu._rows[i]
		if str(row.skill_id) != expected_ids[i]:
			return "row %d id should be %s, got '%s'" % [i, expected_ids[i], str(row.skill_id)]
		if str(row.skill_name) != expected_names[i]:
			return "row %d name should be %s, got '%s'" % [
				i, expected_names[i], str(row.skill_name)
			]
		if not bool(row.passive):
			return "row %d should be passive" % i
		if bool(row._cost_view.visible):
			return "row %d must hide the gold price tag" % i
		if str(row.detail) != "被动 · 抛硬币":
			return "row %d detail should be 被动 · 抛硬币, got '%s'" % [i, str(row.detail)]
		if str(row.detail).contains("未接入"):
			return "row %d must never show 未接入" % i
		var entry: Dictionary = main._skill_entries.entry_by_id(expected_ids[i])
		var desc := str(entry.get("desc", ""))
		if desc == "" or desc.contains("未接入"):
			return "row %d description missing or 未接入: '%s'" % [i, desc]
	# 悬停两行：描述框分别给出名字与描述。
	for i in 2:
		main._skill_menu._rows[i].mouse_entered.emit()
		var tip = main._skill_menu._desc_tooltip
		if not tip.is_tip_showing():
			return "hovering row %d should show description tooltip" % i
		if str(tip.tip_title()) != expected_names[i]:
			return "row %d tooltip title should be %s, got '%s'" % [
				i, expected_names[i], str(tip.tip_title())
			]
		if not str(tip.tip_text()).contains("掷硬币") or str(tip.tip_text()).contains("未接入"):
			return "row %d tooltip should carry zh_CN description, got '%s'" % [
				i, str(tip.tip_text())
			]
	# 点击 / 长按被动行：不释放、不关栏、不进选目标、不扣金不耗行动、无「未接入」提示。
	var gold_before := int(player.gold)
	main._skill_menu.press_skill(0)
	main._skill_menu.hold_skill(0)
	main._skill_menu.hold_skill(1)
	await create_timer(0.32).timeout
	await process_frame
	if not main._skill_menu.is_showing():
		return "clicking passive rows must not close the skill menu"
	if main._skill_targeting_active() or main._cloud_targeting_active():
		return "passive rows must never enter targeting"
	if int(player.gold) != gold_before or bool(luan.has_acted_this_turn):
		return "passive rows must not spend gold/action"
	if _compact(main._toast.text).find("未接入") >= 0:
		return "passive rows must never toast 未接入"
	return ""


func _add_luan(main, config):
	var state = main._current_match_state()
	var unit = BattleUnitScript.new()
	unit.setup_from_data(LUAN_ID, "luan_shen", config.get_piece("luan_shen"), "player", LUAN_CELL, 1)
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.has_acted_this_turn = false
	unit.entry_seq = state.next_entry_seq()
	if not state.board.place(LUAN_ID, LUAN_CELL):
		_fail("failed to place %s at %s" % [LUAN_ID, str(LUAN_CELL)])
		return null
	state.get_player("player").add_unit(unit)
	return unit


func _right_click(main, position: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = true
	event.position = position
	event.global_position = position
	main._input(event)


func _compact(text: String) -> String:
	return str(text).replace(" ", "")


func _fail(message: String) -> void:
	push_error("main luan_shen ui check FAIL: " + message)
	print("main luan_shen ui check FAIL: " + message)
	quit(1)
