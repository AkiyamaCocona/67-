extends SceneTree

## Headless check: 沙盒技能栏/宝器栏展开期间整体封锁仓库（页签 + 浮层所有控件，
## 含棋子行拖拽），关闭后完全恢复；G / ESC 方案 C / B / 技能释放不回归。
## 根因：Godot 的 z_index 只改绘制顺序，输入按树序；页签与仓库都晚于技能栏，
## 技能栏盖在上面时仍会先收到点击/拖拽。
## 用法：godot --headless --path . -s tests/integration/main_sandbox_skill_input_check.gd

const SCREEN := Vector2(1600, 1000)
const BattleUnitScript = preload("res://core/model/battle_unit.gd")


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var net = root.get_node_or_null("NetSession")
	if net == null:
		_fail("NetSession autoload is missing")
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

	if not main._sandbox_mode or not is_instance_valid(main._warehouse_tab) \
		or not is_instance_valid(main._warehouse):
		_fail("sandbox warehouse/tab was not built")
		return
	var board = main._board
	var state = main._local_turn_flow.director.state
	var tab: Button = main._warehouse_tab
	var warehouse = main._warehouse
	var rows: Array = warehouse.piece_rows()
	if rows.is_empty():
		_fail("warehouse should list piece rows")
		return
	var row = rows[0]

	# 记录原始 mouse_filter，关闭菜单后要逐个还原。
	var original_filters := {}
	var controls: Array = []
	_collect_controls(warehouse, controls)
	for control in controls:
		original_filters[control.get_instance_id()] = int(control.mouse_filter)
	if tab.mouse_filter != Control.MOUSE_FILTER_STOP:
		_fail("warehouse tab should be interactive when no menu is open")
		return

	# 靶子：让墨锋有合法目标，技能按钮可真正走完释放流程。
	var hero_cell: Vector2i = board.hero_cell("player")
	var target_cell: Vector2i = hero_cell + Vector2i(1, 0)
	var config = root.get_node_or_null("ConfigDB")
	var target = BattleUnitScript.new()
	target.setup_from_data(
		"e_input_target", "ink_blade", config.get_piece("ink_blade"), "enemy", target_cell
	)
	state.get_player("enemy").add_unit(target)
	state.board.place("e_input_target", target_cell)
	main._sync_all()
	var hero_pos: Vector2 = board.cell_global_rect(hero_cell).get_center()

	# --- 技能栏开着：整个仓库封锁，页签/浮层控件/拖拽入口全失效 ---
	_right_click(main, hero_pos)
	if not main._skill_menu.is_showing():
		_fail("right-clicking the hero should open the skill menu")
		return
	if tab.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		_fail("warehouse tab must be blocked while the skill menu is open")
		return
	for control in controls:
		if is_instance_valid(control) and control.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			_fail("warehouse control %s must be blocked while the menu is open" % control.name)
			return
	if warehouse.get("interactive") == true or row.get("interactive") == true:
		_fail("warehouse/row interactive flags must be off while the menu is open")
		return
	_press_row(row)
	if main._drag_layer.dragging:
		_fail("warehouse row drag must be blocked while the skill menu is open")
		return

	# --- 技能按钮仍能正常点击释放；关闭后仓库整体恢复 ---
	main._skill_menu.press_skill(0)
	await create_timer(0.32).timeout
	if main._skill_menu.is_showing() or not main._skill_targeting_active():
		_fail("choosing a skill should close the menu and enter target selection")
		return
	main._cancel_skill_targeting()
	if tab.mouse_filter != Control.MOUSE_FILTER_STOP:
		_fail("warehouse tab should be restored after the menu closes")
		return
	_verify_filters_restored(controls, original_filters)
	_press_row(row)
	if not main._drag_layer.dragging:
		_fail("warehouse row drag should work again after the menu closes")
		return
	main._drag_layer.cancel()

	# --- 仓库与技能栏同时开着：仓库照样全封，关栏后恢复 ---
	_press_key(main, KEY_G)
	if not main._warehouse.is_open():
		_fail("G should open the warehouse")
		return
	_press_key(main, KEY_G)
	if main._warehouse.is_open():
		_fail("second G should close the warehouse")
		return
	main._warehouse.open_panel()
	_right_click(main, hero_pos)
	if not main._skill_menu.is_showing() or not main._warehouse.is_open():
		_fail("warehouse and skill menu should both be showing for the overlap case")
		return
	for control in controls:
		if is_instance_valid(control) and control.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			_fail("open warehouse must be fully blocked under the skill menu")
			return
	_press_row(row)
	if main._drag_layer.dragging:
		_fail("row drag must stay blocked while the menu is open over the warehouse")
		return
	main._dismiss_skill_menu()
	_verify_filters_restored(controls, original_filters)
	_press_row(row)
	if not main._drag_layer.dragging:
		_fail("row drag should resume after dismissing the menu")
		return
	main._drag_layer.cancel()
	main._warehouse.close_panel()

	# --- G：先收技能栏再开仓库 ---
	_right_click(main, hero_pos)
	_press_key(main, KEY_G)
	if main._skill_menu.is_showing() or not main._warehouse.is_open() or tab.text != "收":
		_fail("G should dismiss the menu then open the warehouse")
		return
	_verify_filters_restored(controls, original_filters)
	_press_key(main, KEY_G)
	if main._warehouse.is_open() or tab.text != "仓":
		_fail("second G should close the warehouse")
		return

	# --- ESC 方案 C ---
	_right_click(main, hero_pos)
	_press_key(main, KEY_ESCAPE)
	if main._skill_menu.is_showing() or main._settings.is_open():
		_fail("first ESC should only close the skill menu")
		return
	_verify_filters_restored(controls, original_filters)
	_press_key(main, KEY_ESCAPE)
	if not main._settings.is_open():
		_fail("second ESC should open settings")
		return
	main._settings.close()

	# --- B 键换盘面 ---
	var style_before: int = main._style_index
	_right_click(main, hero_pos)
	_press_key(main, KEY_B)
	if main._skill_menu.is_showing() or main._style_index == style_before:
		_fail("B should dismiss the menu then change the board style")
		return
	_verify_filters_restored(controls, original_filters)

	print("main sandbox skill input check: OK")
	quit(0)


func _collect_controls(node: Node, out: Array) -> void:
	for child in node.get_children():
		if child is Control:
			out.append(child)
		_collect_controls(child, out)


func _verify_filters_restored(controls: Array, originals: Dictionary) -> void:
	for control in controls:
		if not is_instance_valid(control):
			continue
		var id: int = control.get_instance_id()
		if not originals.has(id) or int(control.mouse_filter) != int(originals[id]):
			_fail("warehouse control %s did not restore its mouse filter" % control.name)
			quit(1)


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


func _press_key(main, keycode: int) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.pressed = true
	main._unhandled_input(event)


func _fail(message: String) -> void:
	printerr("main sandbox skill input check FAIL: " + message)
	quit(1)
