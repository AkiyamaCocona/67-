extends SceneTree

## Headless check: 单机沙盒「沙盒调整」右键面板与主场景接线。
## 覆盖：右键只弹面板、步进 / 内联输入 / 重置即时生效且徽记刷新、clamp、2★/3★ 重置、
## 英雄与敌方棋子可调、与技能栏并成同一上下文（点面板内不关 / 左键外部全关 /
## 右键同棋子关 / 右键另一棋子切换 / ESC 先关）、仓库封锁与恢复、不耗行动/金币、
## 非沙盒模式行为不变。
## 用法：godot --headless --path . -s tests/integration/main_sandbox_adjust_check.gd

const SCREEN := Vector2(1600, 1000)
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const StarRulesScript := preload("res://core/rules/star_rules.gd")


func _init() -> void:
	call_deferred("_run")


func _expect(cond: bool, message: String) -> bool:
	if cond:
		return true
	printerr("main sandbox adjust check FAIL: " + message)
	quit(1)
	return false


func _run() -> void:
	await process_frame
	var net = root.get_node_or_null("NetSession")
	if not _expect(net != null, "NetSession autoload is missing"):
		return
	net.set_local_match_mode("sandbox")

	var host := Control.new()
	host.size = SCREEN
	root.add_child(host)
	var main = load("res://scripts/main.gd").new()
	main.size = SCREEN
	host.add_child(main)
	await process_frame
	await process_frame

	if not _expect(main._sandbox_mode, "sandbox mode not detected"):
		return
	if not _expect(is_instance_valid(main._sandbox_stat_menu), "sandbox stat menu node missing"):
		return
	if not _expect(main._sandbox_stat_menu.z_index == main.UiLayers.SKILL_MENU,
		"sandbox stat menu must reuse SKILL_MENU layer"):
		return
	var state = main._local_turn_flow.director.state
	var blade_id := _spawn(main, "player", Vector2i(2, 4), "ink_blade", 2)
	if blade_id == "":
		return
	if not _check_piece_steps(main, state, blade_id):
		return
	if not _check_clamps(main, state, blade_id):
		return
	if not _check_inline_input(main, state, blade_id):
		return
	if not _check_star3_reset(main, state):
		return
	if not await _check_hero(main, state):
		return
	if not _check_enemy_piece(main, state):
		return
	if not await _check_combined_context(main, state, blade_id):
		return
	if not _check_warehouse_block(main, blade_id):
		return

	host.queue_free()
	await process_frame
	await process_frame
	if not await _run_non_sandbox(net):
		return
	print("main sandbox adjust check: OK")
	quit(0)


func _run_non_sandbox(net) -> bool:
	net.set_local_match_mode("standard")
	var host := Control.new()
	host.size = SCREEN
	root.add_child(host)
	var main = load("res://scripts/main.gd").new()
	main.size = SCREEN
	host.add_child(main)
	await process_frame
	await process_frame
	if not _expect(not main._sandbox_mode and not is_instance_valid(main._warehouse),
		"standard mode has no sandbox setup"):
		return false
	var state = main._local_turn_flow.director.state
	if not _expect(state != null and not state.is_sandbox(), "standard match state"):
		return false
	var cell := Vector2i(2, 4)
	var config = root.get_node_or_null("ConfigDB")
	var unit = BattleUnitScript.new()
	unit.setup_from_data("p_noskill", "ink_blade", config.get_piece("ink_blade"), "player", cell)
	state.get_player("player").add_unit(unit)
	state.board.place("p_noskill", cell)
	main._sync_all()
	_right_click(main, _center(main, cell))
	if not _expect(not main._sandbox_stat_menu.is_showing() \
		and not main._skill_menu.is_showing(),
		"plain piece opens no menu in standard mode"):
		return false
	var hero_cell: Vector2i = main._board.hero_cell("player")
	_right_click(main, _center(main, hero_cell))
	if not _expect(main._skill_menu.is_showing() \
		and not main._sandbox_stat_menu.is_showing(),
		"hero opens only skill menu in standard mode"):
		return false
	_press_key(main, KEY_ESCAPE)
	if not _expect(not main._skill_menu.is_showing(), "ESC closes skill menu in standard"):
		return false
	host.queue_free()
	await process_frame
	return true


func _check_piece_steps(main, state, uid: String) -> bool:
	if not _expect(not main._skill_menu.is_showing() \
		and not main._sandbox_stat_menu.is_showing(), "menus start hidden"):
		return false
	_right_click(main, _center(main, Vector2i(2, 4)))
	var menu = main._sandbox_stat_menu
	if not _expect(menu.is_showing(), "right-clicking piece opens adjust panel"):
		return false
	if not _expect(not main._skill_menu.is_showing() and not main._treasure_menu.is_showing(),
		"no-skill piece opens only adjust panel"):
		return false
	if not _expect(main._skill_side == "player" and main._skill_unit_id == uid,
		"menu tracks owner side/unit"):
		return false
	if not _expect(menu.title_text().find("沙 盒 调 整") >= 0 \
		and menu.title_text().find(_piece_name(main, "ink_blade")) >= 0,
		"title has prefix and piece name"):
		return false
	var unit = state.find_unit(uid)
	var view = main._board.unit_view(uid)
	var base := _base(unit, state)
	var base_atk := int(base["atk"])
	var base_hp := int(base["hp"])
	if not _expect(int(unit.atk) == base_atk and int(unit.max_hp) == base_hp,
		"2-star spawn uses base stats"):
		return false
	if not _expect(menu.value_text("atk") == str(base_atk) \
		and menu.value_text("hp") == str(base_hp), "panel shows current values"):
		return false
	var player = state.get_player("player")
	var gold_before := int(player.gold)
	var actionable_before: bool = main._local_turn_flow.director.actionable_unit_ids().has(uid)
	var acted_before: bool = bool(unit.has_acted_this_turn)
	menu.step_button("atk", 1).pressed.emit()
	if not _expect(int(unit.atk) == base_atk + 1 and int(view.atk) == base_atk + 1 \
		and menu.value_text("atk") == str(base_atk + 1),
		"+1 atk applies and badge/panel refresh"):
		return false
	menu.step_button("atk", 5).pressed.emit()
	if not _expect(int(unit.atk) == base_atk + 6 and int(view.atk) == base_atk + 6,
		"+5 atk applies"):
		return false
	menu.step_button("atk", -1).pressed.emit()
	menu.step_button("atk", -5).pressed.emit()
	if not _expect(int(unit.atk) == base_atk and int(view.atk) == base_atk,
		"-1 / -5 atk restore"):
		return false
	menu.step_button("hp", 1).pressed.emit()
	if not _expect(int(unit.max_hp) == base_hp + 1 and int(unit.hp) == base_hp + 1 \
		and int(view.max_hp) == base_hp + 1 and int(view.hp) == base_hp + 1,
		"+1 hp raises max/current and refreshes badge"):
		return false
	menu.step_button("hp", 5).pressed.emit()
	if not _expect(int(unit.max_hp) == base_hp + 6 and int(unit.hp) == base_hp + 6,
		"+5 hp applies"):
		return false
	menu.step_button("hp", -1).pressed.emit()
	menu.step_button("hp", -5).pressed.emit()
	if not _expect(int(unit.max_hp) == base_hp and int(unit.hp) == base_hp \
		and menu.value_text("hp") == str(base_hp), "-1 / -5 hp restore"):
		return false
	if not _expect(int(player.gold) == gold_before, "adjust costs no gold"):
		return false
	if not _expect(bool(unit.has_acted_this_turn) == acted_before, "adjust consumes no action"):
		return false
	if not _expect(main._local_turn_flow.director.actionable_unit_ids().has(uid) == actionable_before,
		"actionable state unchanged"):
		return false
	if not _expect(unit.bonuses.is_empty(), "adjust leaves bonuses untouched"):
		return false
	return true


func _check_clamps(main, state, uid: String) -> bool:
	var menu = main._sandbox_stat_menu
	var unit = state.find_unit(uid)
	var view = main._board.unit_view(uid)
	var base := _base(unit, state)
	if not _expect(menu.is_showing(), "panel still open for clamp checks"):
		return false
	var guard := 0
	while int(unit.atk) > 0 and guard < 60:
		menu.step_button("atk", -5).pressed.emit()
		guard += 1
	if not _expect(int(unit.atk) == 0 and int(view.atk) == 0 \
		and menu.value_text("atk") == "0", "atk clamps to lower bound 0"):
		return false
	menu.step_button("atk", -1).pressed.emit()
	if not _expect(int(unit.atk) == 0, "atk stays at 0 below lower bound"):
		return false
	guard = 0
	while int(unit.max_hp) > 5 and guard < 120:
		menu.step_button("hp", -5).pressed.emit()
		guard += 1
	menu.step_button("hp", -5).pressed.emit()
	if not _expect(int(unit.max_hp) == 1 and int(unit.hp) == 1 \
		and int(view.max_hp) == 1 and int(view.hp) == 1 \
		and menu.value_text("hp") == "1", "hp clamps to lower bound 1"):
		return false
	if not _expect(int(unit.hp) <= int(unit.max_hp), "hp never exceeds max_hp"):
		return false
	menu.reset_button().pressed.emit()
	if not _expect(int(unit.atk) == int(base["atk"]) and int(unit.max_hp) == int(base["hp"]) \
		and int(unit.hp) == int(base["hp"]), "reset restores 2-star base stats"):
		return false
	if not _expect(int(view.atk) == int(base["atk"]) and int(view.max_hp) == int(base["hp"]) \
		and int(view.hp) == int(base["hp"]), "reset refreshes HP/ATK badges"):
		return false
	if not _expect(menu.value_text("atk") == str(int(base["atk"])) \
		and menu.value_text("hp") == str(int(base["hp"])), "reset refreshes panel values"):
		return false
	return true


func _check_inline_input(main, state, uid: String) -> bool:
	var menu = main._sandbox_stat_menu
	var unit = state.find_unit(uid)
	var view = main._board.unit_view(uid)
	var base := _base(unit, state)
	var base_atk := int(base["atk"])
	var base_hp := int(base["hp"])
	if not _expect(menu.is_showing(), "panel showing for inline input"):
		return false
	menu.value_button("atk").pressed.emit()
	if not _expect(menu.is_editing() and menu.line_edit().text == str(base_atk),
		"clicking atk value opens inline edit prefilled with atk"):
		return false
	menu.line_edit().text = "42"
	menu.line_edit().text_submitted.emit("42")
	if not _expect(int(unit.atk) == 42 and int(view.atk) == 42 \
		and menu.value_text("atk") == "42" and not menu.is_editing(),
		"inline atk input applies"):
		return false
	menu.value_button("hp").pressed.emit()
	if not _expect(menu.is_editing() and menu.line_edit().text == str(base_hp),
		"hp edit prefills max_hp"):
		return false
	menu.line_edit().text = "25"
	menu.line_edit().text_submitted.emit("25")
	if not _expect(int(unit.max_hp) == 25 and int(unit.hp) == 25 \
		and int(view.max_hp) == 25 and int(view.hp) == 25 and menu.value_text("hp") == "25",
		"inline hp input targets max_hp"):
		return false
	menu.begin_edit("hp")
	menu.line_edit().text = ""
	menu.line_edit().text_submitted.emit("")
	if not _expect(int(unit.max_hp) == 25 and int(unit.hp) == 25 and not menu.is_editing(),
		"empty input restores original without change"):
		return false
	menu.begin_edit("atk")
	menu.line_edit().text = "abc"
	menu.line_edit().text_submitted.emit("abc")
	if not _expect(int(unit.atk) == 42 and menu.value_text("atk") == "42",
		"invalid input restores original without change"):
		return false
	menu.begin_edit("atk")
	menu.line_edit().text = "9999"
	menu.line_edit().text_submitted.emit("9999")
	if not _expect(int(unit.atk) == 9999 and int(view.atk) == 9999 \
		and menu.value_text("atk") == "9999", "input above max clamps to 9999"):
		return false
	menu.begin_edit("hp")
	menu.line_edit().text = "0"
	menu.line_edit().text_submitted.emit("0")
	if not _expect(int(unit.max_hp) == 1 and int(unit.hp) == 1 and int(view.max_hp) == 1 \
		and menu.value_text("hp") == "1", "hp input 0 clamps to 1"):
		return false
	menu.reset_button().pressed.emit()
	if not _expect(int(unit.atk) == base_atk and int(unit.max_hp) == base_hp \
		and int(unit.hp) == base_hp, "reset after inline input restores base"):
		return false
	return true


func _check_star3_reset(main, state) -> bool:
	_left_click(main, Vector2(20, 20))
	if not _expect(not main._sandbox_stat_menu.is_showing(), "left click outside closes panel"):
		return false
	var cell := Vector2i(1, 3)
	var uid := _spawn(main, "player", cell, "ink_dragon", 3)
	if uid == "":
		return false
	var unit = state.find_unit(uid)
	var base := _base(unit, state)
	_right_click(main, _center(main, cell))
	if not _expect(main._sandbox_stat_menu.is_showing() \
		and not main._skill_menu.is_showing(), "3-star piece opens only adjust panel"):
		return false
	main._sandbox_stat_menu.step_button("atk", 5).pressed.emit()
	if not _expect(int(unit.atk) == int(base["atk"]) + 5, "3-star atk adjust"):
		return false
	main._sandbox_stat_menu.reset_button().pressed.emit()
	if not _expect(int(unit.atk) == int(base["atk"]) and int(unit.max_hp) == int(base["hp"]) \
		and int(unit.hp) == int(base["hp"]), "3-star reset restores current star base"):
		return false
	_left_click(main, Vector2(20, 20))
	if not _expect(not main._sandbox_stat_menu.is_showing(), "dismiss 3-star panel"):
		return false
	return true


func _check_hero(main, state) -> bool:
	var hero = state.get_hero("player")
	var hero_uid := str(hero.battle_unit_id)
	var cell: Vector2i = main._board.hero_cell("player")
	var base := _base(hero, state)
	var gold := int(state.get_player("player").gold)
	_right_click(main, _center(main, cell))
	await create_timer(0.3).timeout
	var menu = main._sandbox_stat_menu
	if not _expect(menu.is_showing() and main._skill_menu.is_showing(),
		"hero right-click opens skill menu + adjust panel"):
		return false
	var skill_rect: Rect2 = main._skill_menu.panel_global_rect()
	var panel_rect: Rect2 = menu.panel_global_rect()
	if not _expect(menu.panel_side() in ["above", "below"],
		"adjust panel stacks above/below skill column"):
		return false
	if not _expect(absf(panel_rect.position.x - skill_rect.position.x) <= 0.01,
		"adjust panel shares skill column left edge"):
		return false
	if not _expect(not panel_rect.intersects(skill_rect), "no overlap with skill panel"):
		return false
	if not _expect(menu.value_text("atk") == str(int(hero.atk)) \
		and menu.value_text("hp") == str(int(hero.hp)), "hero panel shows values"):
		return false
	menu.step_button("atk", 1).pressed.emit()
	if not _expect(int(hero.atk) == int(base["atk"]) + 1 and main._skill_menu.is_showing(),
		"hero atk adjust keeps shared context open"):
		return false
	menu.step_button("hp", 5).pressed.emit()
	var view = main._board.unit_view(hero_uid)
	if not _expect(int(hero.max_hp) == int(base["hp"]) + 5 \
		and int(hero.hp) == int(base["hp"]) + 5, "hero hp adjust"):
		return false
	if not _expect(int(view.hp) == int(hero.hp) and int(view.max_hp) == int(hero.max_hp),
		"hero hp badge refreshes"):
		return false
	menu.reset_button().pressed.emit()
	if not _expect(int(hero.atk) == int(base["atk"]) and int(hero.max_hp) == int(base["hp"]) \
		and int(hero.hp) == int(base["hp"]) and int(view.hp) == int(base["hp"]),
		"hero reset restores base stats"):
		return false
	if not _expect(int(state.get_player("player").gold) == gold, "hero adjust costs no gold"):
		return false
	_right_click(main, _center(main, cell))
	if not _expect(not menu.is_showing() and not main._skill_menu.is_showing(),
		"right click same hero closes both panels"):
		return false
	return true


func _check_enemy_piece(main, state) -> bool:
	var cell := Vector2i(5, 3)
	var uid := _spawn(main, "enemy", cell, "ink_blade", 1)
	if uid == "":
		return false
	var unit = state.find_unit(uid)
	var base := _base(unit, state)
	var player_gold := int(state.get_player("player").gold)
	var enemy_gold := int(state.get_player("enemy").gold)
	var active_before := str(state.active_side)
	_right_click(main, _center(main, cell))
	var menu = main._sandbox_stat_menu
	if not _expect(menu.is_showing() and not main._skill_menu.is_showing(),
		"enemy piece opens only adjust panel"):
		return false
	if not _expect(main._skill_side == "enemy" and main._skill_unit_id == uid,
		"panel tracks enemy owner"):
		return false
	menu.step_button("atk", 1).pressed.emit()
	if not _expect(int(unit.atk) == int(base["atk"]) + 1, "enemy atk adjust"):
		return false
	menu.step_button("hp", 1).pressed.emit()
	if not _expect(int(unit.max_hp) == int(base["hp"]) + 1 \
		and int(unit.hp) == int(base["hp"]) + 1, "enemy hp adjust"):
		return false
	if not _expect(menu.is_showing(), "enemy panel stays open after adjust"):
		return false
	if not _expect(int(state.get_player("player").gold) == player_gold \
		and int(state.get_player("enemy").gold) == enemy_gold,
		"enemy adjust costs no gold"):
		return false
	if not _expect(str(state.active_side) == active_before, "active side unchanged"):
		return false
	_left_click(main, Vector2(20, 20))
	if not _expect(not menu.is_showing(), "left click outside closes enemy panel"):
		return false
	return true


func _check_combined_context(main, state, blade_id: String) -> bool:
	var monkey_cell := Vector2i(6, 2)
	var monkey_id := _spawn(main, "player", monkey_cell, "monkey_king", 1)
	if monkey_id == "":
		return false
	var monkey = state.find_unit(monkey_id)
	var monkey_base := _base(monkey, state)
	var monkey_pos := _center(main, monkey_cell)
	var blade_pos := _center(main, Vector2i(2, 4))
	var menu = main._sandbox_stat_menu
	_right_click(main, monkey_pos)
	await create_timer(0.3).timeout
	if not _expect(menu.is_showing() and main._skill_menu.is_showing() \
		and main._skill_menu.skill_button_count() > 0,
		"skill piece opens skill + adjust together"):
		return false
	var skill_rect: Rect2 = main._skill_menu.panel_global_rect()
	var panel_rect: Rect2 = menu.panel_global_rect()
	if not _expect(menu.panel_side() in ["above", "below"] \
		and absf(panel_rect.position.x - skill_rect.position.x) <= 0.01 \
		and not panel_rect.intersects(skill_rect),
		"adjust panel stacked same column without overlap"):
		return false
	_left_click(main, menu.panel_global_rect().get_center())
	if not _expect(menu.is_showing() and main._skill_menu.is_showing(),
		"left click inside panel keeps context open"):
		return false
	menu.step_button("atk", 1).pressed.emit()
	if not _expect(int(monkey.atk) == int(monkey_base["atk"]) + 1 \
		and menu.is_showing() and main._skill_menu.is_showing(),
		"panel button applies and keeps shared context"):
		return false
	_left_click(main, Vector2(30, 30))
	if not _expect(not menu.is_showing() and not main._skill_menu.is_showing(),
		"left click outside closes whole context"):
		return false
	return await _check_switch_and_esc(main, monkey_pos, blade_pos, blade_id)


func _check_switch_and_esc(main, monkey_pos: Vector2, blade_pos: Vector2, blade_id: String) -> bool:
	var menu = main._sandbox_stat_menu
	_right_click(main, monkey_pos)
	if not _expect(menu.is_showing() and main._skill_menu.is_showing(),
		"reopen combined context"):
		return false
	_right_click(main, monkey_pos)
	if not _expect(not menu.is_showing() and not main._skill_menu.is_showing(),
		"right click same piece closes whole context"):
		return false
	_right_click(main, monkey_pos)
	_right_click(main, blade_pos)
	if not _expect(menu.is_showing() and not main._skill_menu.is_showing(),
		"right click other piece switches context"):
		return false
	if not _expect(main._skill_unit_id == blade_id \
		and menu.title_text().find(_piece_name(main, "ink_blade")) >= 0,
		"context switched to blade"):
		return false
	_right_click(main, monkey_pos)
	if not _expect(menu.is_showing() and main._skill_menu.is_showing(),
		"reopen combined context for ESC check"):
		return false
	_press_key(main, KEY_ESCAPE)
	if not _expect(not menu.is_showing() and not main._skill_menu.is_showing() \
		and not main._settings.is_open(), "first ESC closes context only"):
		return false
	_press_key(main, KEY_ESCAPE)
	if not _expect(main._settings.is_open(), "second ESC opens settings"):
		return false
	main._settings.close()
	return true


func _check_warehouse_block(main, blade_id: String) -> bool:
	if not _expect(blade_id != "", "blade target exists"):
		return false
	var menu = main._sandbox_stat_menu
	var tab = main._warehouse_tab
	var warehouse = main._warehouse
	if not _expect(is_instance_valid(tab) and is_instance_valid(warehouse),
		"sandbox warehouse built"):
		return false
	var rows: Array = warehouse.piece_rows()
	if not _expect(not rows.is_empty(), "warehouse lists piece rows"):
		return false
	var row = rows[0]
	var blade_pos := _center(main, Vector2i(2, 4))
	_right_click(main, blade_pos)
	if not _expect(menu.is_showing() and tab.mouse_filter == Control.MOUSE_FILTER_IGNORE \
		and bool(warehouse._input_blocked), "adjust panel blocks warehouse tab/panel"):
		return false
	_press_row(row)
	if not _expect(not main._drag_layer.dragging, "row drag blocked while panel open"):
		return false
	_left_click(main, Vector2(20, 20))
	if not _expect(tab.mouse_filter == Control.MOUSE_FILTER_STOP \
		and not bool(warehouse._input_blocked), "warehouse restored after panel closes"):
		return false
	_press_row(row)
	if not _expect(main._drag_layer.dragging, "row drag works again"):
		return false
	main._drag_layer.cancel()
	_right_click(main, blade_pos)
	_press_key(main, KEY_G)
	if not _expect(not menu.is_showing() and warehouse.is_open() and tab.text == "收",
		"G dismisses panel then opens warehouse"):
		return false
	if not _expect(tab.mouse_filter == Control.MOUSE_FILTER_STOP \
		and not bool(warehouse._input_blocked), "warehouse usable after G"):
		return false
	_press_key(main, KEY_G)
	if not _expect(not warehouse.is_open() and tab.text == "仓", "second G closes warehouse"):
		return false
	warehouse.open_panel()
	_right_click(main, blade_pos)
	if not _expect(menu.is_showing() and warehouse.is_open(),
		"panel opens while warehouse is open"):
		return false
	if not _expect(tab.mouse_filter == Control.MOUSE_FILTER_IGNORE \
		and bool(warehouse._input_blocked), "open warehouse blocked under panel"):
		return false
	if not _expect(main._dismiss_skill_menu(), "dismiss closes sandbox panel"):
		return false
	if not _expect(tab.mouse_filter == Control.MOUSE_FILTER_STOP \
		and not bool(warehouse._input_blocked) and warehouse.is_open(),
		"warehouse restored while staying open"):
		return false
	warehouse.close_panel()
	return true


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _spawn(main, side: String, cell: Vector2i, piece_id: String, star: int) -> String:
	var result: Dictionary = main._local_turn_flow.sandbox_spawn(side, cell, piece_id, star, true)
	if not _expect(bool(result.get("ok", false)), "sandbox_spawn failed: %s" % str(result)):
		return ""
	main._sync_all()
	return str(result.get("unit_id", ""))


func _base(unit, state) -> Dictionary:
	var config = root.get_node_or_null("ConfigDB")
	var data: Dictionary = {}
	if bool(unit.is_hero):
		data = config.get_hero(str(unit.def_id))
	if data.is_empty():
		data = config.get_piece(str(unit.def_id))
	return StarRulesScript.base_stats_for(data, int(unit.star), state.star_scaling)


func _piece_name(main, piece_id: String) -> String:
	var config = root.get_node_or_null("ConfigDB")
	return main._piece_display_name(config.get_piece(piece_id), piece_id)


func _center(main, cell: Vector2i) -> Vector2:
	return main._board.cell_global_rect(cell).get_center()


func _press_row(row) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	row._gui_input(press)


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
