extends SceneTree

## Headless check: 保安「安检」选点交互 / 聚焦层 / 预览 / 失败 toast / 输入锁（2026-12-28）。
## 覆盖（纯表现层；无新命令/快照字段）：
## - 技能栏点「安检」→ 进入选点：聚焦层压暗 + 提示语「请选择一个空格」+ 合法中格外框（kind=wall）；
##   合法中格 = 4C 切比雪夫内完全空格（含自身格排除 / 范围外排除）；
## - 悬停合法中格显示 1×3 / 1×2 / 1×1 实际生成形状预览（左右邻格独立判断）；
## - 取消：点非法格（自身格）退出不扣不耗；ESC 取消退出不扣不耗；
## - 松手提交合法中格：走 LocalTurnFlow.use_ability(target_cell) → 扣 1 金 + 行动 + 生成 1×3 墙；
##   生成表现入队全锁输入（设置/ESC 例外）；播完解锁；
## - 失败 toast：同回合再点 → 「本回合已无法行动」；下个己方回合墙未毁 → 「安检墙尚未被摧毁」；均不进选点；
## - 之后重新进入选点仍可正常进入（UI 不残留）。
## 用法：godot --headless --path . -s tests/integration/main_anjian_ui_check.gd

const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const TargetingFocusOverlayScript := preload("res://scripts/ui/targeting_focus_overlay.gd")
const WallArt := preload("res://scripts/art/wall_art.gd")

const SCREEN := Vector2(1600, 1000)
const ABILITY_ID := "bao_an_anjian"
const CASTER_ID := "p_bao_ui_anjian_check"
const CASTER_CELL := Vector2i(3, 5)
const CAST_CENTER := Vector2i(3, 4)

var _main = null
var _flow = null
var _board = null
var _state = null
var _config = null
var _gesture = null


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var host := Control.new()
	host.size = SCREEN
	root.add_child(host)
	_main = load("res://scripts/main.gd").new()
	_main.size = SCREEN
	host.add_child(_main)
	await process_frame
	await process_frame
	if not is_instance_valid(_main._local_turn_flow) or not is_instance_valid(_main._board):
		_fail("main did not build local turn flow / board")
		return
	_flow = _main._local_turn_flow
	_board = _main._board
	_state = _flow.director.state
	_config = _main.get_node_or_null("/root/ConfigDB")
	if _state == null or _config == null or _main._wall_target_gesture == null:
		_fail("missing state / ConfigDB / wall target gesture wiring")
		return
	TranslationServer.set_locale("zh_CN")
	_gesture = _main._wall_target_gesture
	var caster = _add_unit("player", CASTER_ID, "bao_an", CASTER_CELL, 2)
	_state.get_player("player").gold = 50
	_main._sync_all()
	await process_frame

	if not await _check_enter_selection_and_previews():
		return
	if not await _check_cancel_paths():
		return
	if not await _check_submit_and_lock():
		return
	if not await _check_toasts_after_cast():
		return
	print("main anjian ui check: OK")
	quit(0)


func _open_and_pick_wall_row() -> int:
	_right_click(_board.cell_global_rect(CASTER_CELL).get_center())
	await process_frame
	if not _main._skill_menu.is_showing():
		_fail("right-clicking 2★ bao_an should open the skill menu")
		return -1
	var idx := -1
	for i in _main._skill_menu._rows.size():
		if str(_main._skill_menu._rows[i].skill_name) == "安检":
			idx = i
			break
	if idx < 0:
		_fail("skill menu should contain 安检 row")
		return -1
	if _main._skill_menu.skill_cost_at(idx) != 1:
		_fail("安检 row should show 1 gold cost")
		return -1
	_main._skill_menu.press_skill(idx)
	await create_timer(0.32).timeout
	await process_frame
	return idx


func _check_enter_selection_and_previews() -> bool:
	var idx := await _open_and_pick_wall_row()
	if idx < 0:
		return false
	if not _main._skill_targeting_active() or not _gesture.is_active():
		_fail("picking 安检 row should enter wall cell selection")
		return false
	var focus = _main._targeting_focus
	if not focus.is_active() or not focus.is_prompt_visible():
		_fail("wall selection should show focus overlay with prompt")
		return false
	if str(focus._prompt.text) != "请选择一个空格":
		_fail("prompt should read 请选择一个空格, got '%s'" % str(focus._prompt.text))
		return false
	if focus.highlight_kind() != "wall" or focus._border != TargetingFocusOverlayScript.WALL_BORDER:
		_fail("wall selection should use kind=wall pale gold-green border")
		return false
	if focus.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		_fail("focus overlay must stay passive")
		return false
	var targets: Dictionary = _board._skill_targets
	if targets.is_empty():
		_fail("legal empty center cells should be highlighted for selection")
		return false
	if targets.has(CASTER_CELL):
		_fail("caster's own cell must not be a legal wall center")
		return false
	if not targets.has(Vector2i(3, 4)) or not targets.has(Vector2i(3, 1)):
		_fail("4C Chebyshev empty cells should be legal centers")
		return false
	if targets.has(Vector2i(3, 0)):
		_fail("cells beyond 4C must not be legal centers")
		return false
	# 聚焦期间不显示墙格/非法格（无单位格；砖块红色技能高亮关闭）。
	for key in targets:
		if _state.board.is_occupied(key):
			_fail("occupied cell %s must not be offered as wall center" % str(key))
			return false

	# 悬停合法中格 (3,3)：1×3 预览（左右邻格都空）。
	_gesture._update_hover(Vector2i(3, 3))
	var preview: Array = _gesture.preview_cells()
	if preview != [Vector2i(2, 3), Vector2i(3, 3), Vector2i(4, 3)]:
		_fail("hovering empty center should preview a 1x3 wall, got %s" % str(preview))
		return false
	if focus.is_prompt_visible():
		_fail("prompt should hide once hovering a legal center")
		return false
	# 左邻格被占 → 1×2 预览（中格 + 右格）。
	_add_unit("enemy", "e_block_left_anjian", "ink_blade", Vector2i(2, 3), 1)
	_gesture._update_hover(Vector2i(3, 3))
	preview = _gesture.preview_cells()
	if preview != [Vector2i(3, 3), Vector2i(4, 3)]:
		_fail("occupied left neighbor should preview 1x2, got %s" % str(preview))
		return false
	# 左右都被占 → 1×1 预览（仅中格）。
	_add_unit("enemy", "e_block_right_anjian", "ink_blade", Vector2i(4, 3), 1)
	_gesture._update_hover(Vector2i(3, 3))
	preview = _gesture.preview_cells()
	if preview != [Vector2i(3, 3)]:
		_fail("occupied both neighbors should preview 1x1, got %s" % str(preview))
		return false
	return true


func _check_cancel_paths() -> bool:
	var gold_before: int = int(_state.get_player("player").gold)
	var caster = _state.find_unit(CASTER_ID)
	# 1) 点非法格（自身格）取消：不提交、不扣不耗。
	if _gesture.select_at(_board.cell_global_center(CASTER_CELL)):
		_fail("clicking own cell must not submit wall placement")
		return false
	await process_frame
	if _main._skill_targeting_active() or _gesture.is_active() or _main._targeting_focus.is_active():
		_fail("invalid center click should cancel wall selection")
		return false
	if int(_state.get_player("player").gold) != gold_before or bool(caster.has_acted_this_turn):
		_fail("cancelled placement must not spend gold/action")
		return false
	if not _board._skill_targets.is_empty():
		_fail("cancelled placement must clear cell highlights")
		return false
	# 2) ESC 取消。
	var idx := await _open_and_pick_wall_row()
	if idx < 0:
		return false
	if not _gesture.is_active():
		_fail("second pick should re-enter wall selection")
		return false
	var key_event := InputEventKey.new()
	key_event.keycode = KEY_ESCAPE
	key_event.pressed = true
	_gesture._input(key_event)
	await process_frame
	if _main._skill_targeting_active() or _gesture.is_active():
		_fail("ESC should cancel wall selection")
		return false
	if _main._targeting_focus.is_active():
		_fail("focus overlay should end on ESC cancel")
		return false
	if int(_state.get_player("player").gold) != gold_before or bool(caster.has_acted_this_turn):
		_fail("ESC cancel must not spend gold/action")
		return false
	return true


func _check_submit_and_lock() -> bool:
	var idx := await _open_and_pick_wall_row()
	if idx < 0:
		return false
	_gesture._update_hover(CAST_CENTER)
	if _gesture.preview_cells() != [Vector2i(2, 4), Vector2i(3, 4), Vector2i(4, 4)]:
		_fail("preview before submit should be 1x3 row 4, got %s" % str(_gesture.preview_cells()))
		return false
	var gold_before: int = int(_state.get_player("player").gold)
	if not _gesture.select_at(_board.cell_global_center(CAST_CENTER)):
		_fail("clicking a legal center should submit wall placement")
		return false
	# 提交后立即：命令执行成功 → 生成表现入队并全锁（设置/ESC 例外）。
	if _main._skill_targeting_active():
		_fail("submitting should end wall selection")
		return false
	if not _main._combat_visuals.is_busy() or not _board.is_locked():
		_fail("wall spawn presentation should lock input right after submit")
		return false
	if _main._guards.can_place_now():
		_fail("can_place_now must be false during wall spawn lock")
		return false
	var hud = _main._current_hud()
	var button = hud.get("_button") if is_instance_valid(hud) else null
	if is_instance_valid(button) and not bool(button.disabled):
		_fail("end-turn button must be disabled during wall spawn lock")
		return false
	_main._open_settings()
	await process_frame
	if not _main._settings.is_open():
		_fail("settings (ESC) must stay openable during wall spawn lock")
		return false
	_main._settings.close()
	await process_frame
	if not await _wait_until(func() -> bool: return not _main._combat_visuals.is_busy(), 3.0):
		_fail("wall spawn presentation should finish within timeout")
		return false
	await process_frame
	if _board.is_locked() or not _main._guards.can_place_now():
		_fail("input lock should clear after wall spawn finishes")
		return false
	if int(_state.get_player("player").gold) != gold_before - 1:
		_fail("wall placement should spend 1 gold")
		return false
	var caster = _state.find_unit(CASTER_ID)
	if caster == null or not bool(caster.has_acted_this_turn):
		_fail("wall placement should consume caster action")
		return false
	var walls: Array = _state.board.all_walls()
	if walls.size() != 1:
		_fail("expected one wall on board, got %d" % walls.size())
		return false
	if walls[0].get("cells", []) != [Vector2i(2, 4), Vector2i(3, 4), Vector2i(4, 4)] \
			or int(walls[0].get("hp", 0)) != 90:
		_fail("wall state mismatch: %s" % str(walls[0]))
		return false
	var view = _board.wall_view(str(walls[0].get("wall_id", "")))
	if not is_instance_valid(view) or view.cells.size() != 3 or view.hp != 90:
		_fail("wall view should exist with 3 cells / 90 hp")
		return false
	if bool(view.enemy):
		_fail("player wall should use the friendly gold frame on the player view")
		return false
	if _main._wall_presentation._consumed != 1:
		_fail("wall presentation should consume spawn event once")
		return false
	return true


func _check_toasts_after_cast() -> bool:
	# 同回合再点：该棋子已行动 → toast 本回合已无法行动，不进选点、不扣金。
	var gold_before: int = int(_state.get_player("player").gold)
	var idx := await _open_and_pick_wall_row()
	if idx < 0:
		return false
	if _main._skill_targeting_active() or _gesture.is_active():
		_fail("disabled 安检 row must not enter selection")
		return false
	if _compact(_main._toast.text).find("本回合已无法行动") < 0:
		_fail("acted caster should toast 本回合已无法行动, got '%s'" % str(_main._toast.text))
		return false
	if int(_state.get_player("player").gold) != gold_before:
		_fail("failed activation must not spend gold")
		return false
	# 下一个己方回合：自有墙仍在 → toast 安检墙尚未被摧毁，不进选点。
	_flow.director.end_turn()
	await process_frame
	_flow.director.end_turn()
	await process_frame
	_main._sync_all()
	await process_frame
	if str(_state.active_side) != "player":
		_fail("turns should return to player")
		return false
	var gold_new_turn: int = int(_state.get_player("player").gold)
	idx = await _open_and_pick_wall_row()
	if idx < 0:
		return false
	if _main._skill_targeting_active() or _gesture.is_active():
		_fail("wall-alive row must not enter selection")
		return false
	if _compact(_main._toast.text).find("安检墙尚未被摧毁") < 0:
		_fail("wall alive should toast 安检墙尚未被摧毁, got '%s'" % str(_main._toast.text))
		return false
	if int(_state.get_player("player").gold) != gold_new_turn:
		_fail("blocked re-cast must not spend gold")
		return false
	var entry: Dictionary = {}
	for row in _main._skill_entries.piece_skill_entries(_state.find_unit(CASTER_ID)):
		if typeof(row) == TYPE_DICTIONARY and str(row.get("id", "")) == ABILITY_ID:
			entry = row
			break
	if str(entry.get("detail", "")) != "墙未毁":
		_fail("wall-alive row detail should be 墙未毁, got '%s'" % str(entry.get("detail", "")))
		return false
	if bool(entry.get("available", true)):
		_fail("wall-alive row must be unavailable")
		return false
	return true


func _add_unit(side: String, unit_id: String, piece_id: String, cell: Vector2i, star: int):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, piece_id, _config.get_piece(piece_id), side, cell, star)
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.has_acted_this_turn = false
	unit.entry_seq = _state.next_entry_seq()
	if not _state.board.place(unit_id, cell):
		_fail("failed to place %s at %s" % [unit_id, str(cell)])
		return null
	_state.get_player(side).add_unit(unit)
	return unit


func _right_click(position: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = true
	event.position = position
	event.global_position = position
	_main._input(event)


func _wait_until(predicate: Callable, timeout := 2.0) -> bool:
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < int(timeout * 1000.0):
		if bool(predicate.call()):
			return true
		await process_frame
	return bool(predicate.call())


func _compact(text: String) -> String:
	return str(text).replace(" ", "")


func _fail(message: String) -> void:
	push_error("main anjian ui check FAIL: " + message)
	print("main anjian ui check FAIL: " + message)
	quit(1)
