extends SceneTree

## Headless check: 介绍框仅在纯鼠标悬停观察时弹出（用户 2027-01-01 拍板口径）。
## 覆盖三处 UiLayers.HOVER_HINT 宣纸介绍栏（棋子 / 安检墙 / 地面宝器）+ 商店/备战席来源：
## 左键按下即收、长按待判定/攻击瞄准、技能瞄准（左键已松开）、表现全锁、pending_merge/chest、
## 拖拽/铲子、松手不自动弹、重新悬停恢复、180° 翻转、敌方回合纯悬停仍可弹、
## 原生 tooltip 与非介绍框反馈不受影响。
## 用法：godot --headless --path . -s tests/integration/main_hover_hint_guard_check.gd

const HOVER_GUARD := preload("res://scripts/ui/hover_hint_guard.gd")
const LOADING_REGISTRY := preload("res://scripts/ui/match_loading_registry.gd")
const UiLayers := preload("res://scripts/ui/ui_layers.gd")
const SCREEN := Vector2(1600, 1000)
const WALL_CELLS := [Vector2i(2, 4), Vector2i(3, 4), Vector2i(4, 4)]
const WALL_ID := "wall_hover_guard_check"
const TREASURE_CELL := Vector2i(5, 4)
const SOURCES := ["piece", "wall", "treasure", "shop", "bench"]

var _main = null
var _state = null
var _board = null
var _hero_cell := Vector2i(3, 7)
var _fake_overlay = null


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var net = root.get_node_or_null("NetSession")
	if net == null or not net.has_method("set_local_match_mode"):
		_fail("NetSession autoload is missing")
		return
	net.set_local_match_mode("sandbox")
	var host := Control.new()
	host.size = SCREEN
	root.add_child(host)
	_main = load("res://scripts/main.gd").new()
	_main.size = SCREEN
	host.add_child(_main)
	await process_frame
	await process_frame
	if not await _setup_state():
		return
	if not await _check_press_hide_and_rehover():
		return
	if not await _check_focus_out_and_overlay_press():
		return
	if not await _check_aiming_states():
		return
	if not await _check_locks_and_drags():
		return
	if not await _check_flip_and_enemy_turn():
		return
	if not await _check_native_tooltips_and_feedback():
		return
	if not await _check_warehouse_drag_then_hover():
		return
	print("main hover hint guard check: OK")
	quit(0)


func _setup_state() -> bool:
	if not is_instance_valid(_main._local_turn_flow) or not is_instance_valid(_main._board):
		return _fail("main did not build local turn flow / board")
	_state = _main._local_turn_flow.director.state
	_board = _main._board
	_hero_cell = _board.hero_cell("player")
	TranslationServer.set_locale("zh_CN")
	var player = _state.get_player("player")
	player.gold = 100
	player.shop_slots = [
		{"piece_id": "ink_blade", "star": 1},
		{"piece_id": "jade_spirit", "star": 1},
		{},
		{},
		{},
	]
	player.set_bench_piece(0, "ink_blade", 1, {})
	if not _state.board.place_wall(WALL_ID, "p_guard", "player", WALL_CELLS, 90, 90, true, true):
		return _fail("failed to place wall fixture")
	if not _state.board.place_ground_treasure("dinghai_shenzhen", TREASURE_CELL, []):
		return _fail("failed to place ground treasure fixture")
	_main._sync_all()
	await process_frame
	# 初始墙面 spawn 表现会短暂全锁输入；清队列回到纯悬停观察态。
	_main._combat_visuals._queue.clear()
	if not HOVER_GUARD.allowed(_main):
		return _fail("guard should allow pure hover after fixture setup")
	if _board.wall_view(WALL_ID) == null or _board.ground_treasure_view(TREASURE_CELL) == null:
		return _fail("wall / ground treasure view fixtures missing")
	for kind in SOURCES:
		_hover(kind)
		await process_frame
		if not _check_visible(kind, true, "initial " + kind):
			return false
		_unhover(kind)
	return true


func _check_press_hide_and_rehover() -> bool:
	for kind in SOURCES:
		_main._hide_all_hover_hints()
		_hover(kind)
		await process_frame
		if not _check_visible(kind, true, "hover before press " + kind):
			return false
		_left_button(true)
		if not _check_visible(kind, false, "immediate hide on left press " + kind):
			return false
		if not _sources_cleared():
			return false
		_main._sync_all()
		_left_button(false)
		await process_frame
		_main._sync_all()
		await process_frame
		if not _check_visible(kind, false, "no auto re-pop after release " + kind):
			return false
		_unhover(kind)
		_hover(kind)
		await process_frame
		if not _check_visible(kind, true, "re-hover restores " + kind):
			return false
		_unhover(kind)
	return true


## M2/G2：失焦清零、窗口外松开漏收 release 的位移兜底、早退界面下旗标仍正确翻转。
func _check_focus_out_and_overlay_press() -> bool:
	_main._hide_all_hover_hints()
	_left_button(true)
	if HOVER_GUARD.allowed(_main):
		return _fail("left press should block hover before focus out")
	_main._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	if _main._input_router.is_left_button_down():
		return _fail("focus out must clear left button flag")
	if not await _assert_all_shown("pure hover after focus out"):
		return false
	# 残留旗标 + 无左键位移（窗口外松开未失焦）→ 兜底清零。
	_main._hide_all_hover_hints()
	_main._input_router._left_button_down = true
	var motion := InputEventMouseMotion.new()
	motion.button_mask = 0
	_main._input(motion)
	if _main._input_router.is_left_button_down():
		return _fail("mouse motion without left mask must clear stale flag")
	if not await _assert_all_shown("pure hover after motion clear"):
		return false
	# 设置 / 宝箱 reopen 挡板：on_input 早退前必须先翻转旗标，无残留。
	_main._open_settings()
	if not await _check_overlay_press_flags("settings open"):
		_main._settings.close()
		return false
	_main._settings.close()
	_main._chest_reward.show_reopen()
	if not await _check_overlay_press_flags("chest reopen blocker"):
		_main._chest_reward.hide_overlay()
		return false
	_main._chest_reward.hide_overlay()
	return await _assert_all_shown("pure hover after overlay press checks")


func _check_overlay_press_flags(label: String) -> bool:
	_left_button(true)
	if HOVER_GUARD.allowed(_main):
		return _fail(label + ": guard should block while left held")
	_left_button(false)
	return true


func _check_aiming_states() -> bool:
	# 长按待判定 + 拉箭瞄准：左键按住且攻击手势 _aiming=true。
	_main._hide_all_hover_hints()
	_left_button(true)
	_main._attack_gesture._candidate_id = str(_state.get_player("player").hero_unit_id)
	_main._attack_gesture._aiming = true
	if not await _assert_all_blocked("attack aim (left held)"):
		return false
	# G3① 左键已松开，仅凭 is_aiming() 门禁也必须挡住（不被左键旗标掩盖）。
	_left_button(false)
	_main._attack_gesture._candidate_id = ""
	if _main._input_router.is_left_button_down():
		return _fail("left button should be released during sole attack aim check")
	if HOVER_GUARD.allowed(_main) or not _main._attack_gesture.is_aiming():
		return _fail("attack gesture is_aiming() alone must keep guard false")
	if not await _assert_all_blocked("attack aim alone (left released)"):
		return false
	_main._attack_gesture._aiming = false
	# 技能瞄准：左键已松开但技能瞄准态仍在，必须继续挡。
	_main._skill_target_gesture._active = true
	if not _main._skill_targeting_active():
		return _fail("skill targeting should remain active after left release")
	if not await _assert_all_blocked("skill aiming (left released)"):
		return false
	_main._skill_target_gesture._active = false
	return await _assert_all_shown("pure hover after aiming ends")


func _check_locks_and_drags() -> bool:
	var checks := [
		{"name": "combat visuals busy", "set": Callable(self, "_lock_combat_visuals"), "clear": Callable(self, "_unlock_combat_visuals")},
		{"name": "pending_merge", "set": Callable(self, "_lock_pending_merge"), "clear": Callable(self, "_unlock_pending_merge")},
		{"name": "pending_chest", "set": Callable(self, "_lock_pending_chest"), "clear": Callable(self, "_unlock_pending_chest")},
		{"name": "drag source", "set": Callable(self, "_lock_drag"), "clear": Callable(self, "_unlock_drag")},
		{"name": "sell shovel drag", "set": Callable(self, "_lock_shovel"), "clear": Callable(self, "_unlock_shovel")},
		{"name": "bench swap animation", "set": Callable(self, "_lock_bench_swap"), "clear": Callable(self, "_unlock_bench_swap")},
		{"name": "chest flight active", "set": Callable(self, "_lock_chest_flight"), "clear": Callable(self, "_unlock_chest_flight")},
		{"name": "online pending", "set": Callable(self, "_lock_online_pending"), "clear": Callable(self, "_unlock_online_pending")},
		{"name": "loading overlay active", "set": Callable(self, "_lock_loading_overlay"), "clear": Callable(self, "_unlock_loading_overlay")},
	]
	for entry in checks:
		_main._hide_all_hover_hints()
		entry["set"].call()
		if not await _assert_all_blocked(str(entry["name"])):
			entry["clear"].call()
			return false
		entry["clear"].call()
	return await _assert_all_shown("pure hover after all locks clear")


func _check_flip_and_enemy_turn() -> bool:
	# 180° 只翻视图：记录未翻转时各来源镜像格的矩形，翻转后断言锚点映射到镜像显示格。
	_main._hide_all_hover_hints()
	var enemy = _state.get_player("enemy")
	enemy.shop_slots = [{"piece_id": "ink_blade", "star": 1}, {}, {}, {}, {}]
	enemy.set_bench_piece(0, "ink_blade", 1, {})
	var hero_before: Rect2 = _board.cell_global_rect(_hero_cell)
	var hero_mirror_unflipped: Rect2 = _board.cell_global_rect(_mirror_cell(_hero_cell))
	var wall_mirror_unflipped: Rect2 = _board.cell_global_rect(_mirror_cell(WALL_CELLS[0]))
	var treasure_mirror_unflipped: Rect2 = _board.cell_global_rect(_mirror_cell(TREASURE_CELL))
	_main._online = true
	_main._net = FakeNet.new()
	_board.set_board_flip(true)
	_main._sync_all()
	_main._combat_visuals._queue.clear()
	if not _board.is_flipped() or _main._board_view_side() != "enemy":
		return _fail("180 degree flip should only change the view side")
	if not _rects_close(_board.cell_global_rect(_hero_cell), hero_mirror_unflipped) \
		or _rects_close(_board.cell_global_rect(_hero_cell), hero_before) \
		or not _rects_close(_board.cell_global_rect(WALL_CELLS[0]), wall_mirror_unflipped) \
		or not _rects_close(_board.cell_global_rect(TREASURE_CELL), treasure_mirror_unflipped):
		return _fail("180 degree flip must map display-cell anchors to mirrored rects")
	if not await _assert_all_shown("180 degree flip"):
		return false
	_hover("piece")
	await process_frame
	if not _rects_close(_main._piece_info_wiring._anchor(), hero_mirror_unflipped):
		return _fail("piece info anchor under flip must follow the mirrored display cell")
	_unhover("piece")
	if _main._piece_info.rotation != 0.0 or _main._wall_info_tip.rotation != 0.0 \
		or _main._ground_treasure_info_tip.rotation != 0.0:
		return _fail("180 degree flip must not rotate tip text")
	# 敌方回合纯悬停观察：不得因回合归属误禁。
	_state.active_side = "enemy"
	if not await _assert_all_shown("enemy turn pure hover"):
		return false
	_state.active_side = "player"
	_main._online = false
	_main._net = null
	_board.set_board_flip(false)
	_main._sync_all()
	_main._combat_visuals._queue.clear()
	_main._hide_all_hover_hints()
	return true


## G3② 原生 tooltip 精确文案与非介绍框反馈层均不受悬停门禁影响。
func _check_native_tooltips_and_feedback() -> bool:
	var locked_slots: Dictionary = _state.get_player("player").locked_bench_slots()
	if locked_slots.is_empty():
		return _fail("fixture should have locked bench slots")
	var locked_index := int(locked_slots.keys()[0])
	var locked_tip := "花费 %d 金解锁 · 棋盘上限 +1" % int(locked_slots[locked_index])
	var upgrade_tip := "升级商店星级（当前 %d 金）· 星级越高，能刷出的稀有度越高" \
		% int(_main._shop._upgrade_cost_value)
	if not _assert_tooltip_texts(locked_index, locked_tip, upgrade_tip, "before left press"):
		return false
	if not await _check_non_info_layers(locked_index, locked_tip, upgrade_tip):
		return false
	if _main._piece_info.z_index != UiLayers.HOVER_HINT \
		or _main._wall_info_tip.z_index != UiLayers.HOVER_HINT \
		or _main._ground_treasure_info_tip.z_index != UiLayers.HOVER_HINT:
		return _fail("all three tips must stay on HOVER_HINT layer")
	if is_instance_valid(_main._merge_prompt) and _main._merge_prompt.z_index != UiLayers.MERGE_PROMPT:
		return _fail("merge prompt layer must stay unchanged")
	return true


func _assert_tooltip_texts(locked_index: int, locked_tip: String, upgrade_tip: String, label: String) -> bool:
	if str(_main._gear_button.tooltip_text) != "设置（ESC）":
		return _fail(label + ": gear native tooltip text changed")
	if str(_main._bench._hits[locked_index].tooltip_text) != locked_tip:
		return _fail(label + ": locked bench native tooltip text changed")
	if str(_main._shop._upgrade_button.tooltip_text) != upgrade_tip:
		return _fail(label + ": shop upgrade native tooltip text changed")
	return true


func _check_non_info_layers(locked_index: int, locked_tip: String, upgrade_tip: String) -> bool:
	var drag_visible: bool = _main._drag_layer.visible
	var drag_children: int = _main._drag_layer.get_child_count()
	var damage_before := _damage_number_count()
	_main._targeting_focus.begin("请选择一个敌方目标", _board, [WALL_CELLS[0]], "wall", _main._attack_arrow)
	_main._attack_arrow.begin(_board.cell_global_center(_hero_cell))
	_main._chest_reward.show_reopen()
	_left_button(true)
	if not await _assert_all_blocked("non-info feedback with left held"):
		return false
	_main._show_toast("测 试")
	_board.spawn_damage_number_at(_board.cell_global_center(_hero_cell), 3)
	if not _main._targeting_focus.visible or _main._targeting_focus.z_index != UiLayers.TARGETING_FOCUS:
		return _fail("targeting_focus_overlay must stay visible on its own layer")
	if not _main._chest_reward.is_showing() or _main._chest_reward.mode() != "reopen" \
		or _main._chest_reward.z_index != UiLayers.CHEST_OVERLAY:
		return _fail("chest_reward_view reopen blocker must stay visible on its own layer")
	if not _main._attack_arrow.is_aiming() or _main._attack_arrow.z_index != UiLayers.TARGETING_ARROW:
		return _fail("attack arrow must stay active while hover hint is blocked")
	if _main._drag_layer.visible != drag_visible or _main._drag_layer.get_child_count() != drag_children \
		or _main._drag_layer.z_index != UiLayers.DRAG_SHADOW:
		return _fail("drag shadow layer must stay untouched by hover hint guard")
	if not _main._toast.visible or _main._toast.z_index != UiLayers.TOAST:
		return _fail("toast feedback must not be suppressed by hover hint guard")
	if _damage_number_count() != damage_before + 1:
		return _fail("damage numbers must still spawn while hover hint is blocked")
	if not _assert_tooltip_texts(locked_index, locked_tip, upgrade_tip, "with left held"):
		return false
	_left_button(false)
	_main._targeting_focus.end()
	_main._attack_arrow.stop()
	_main._chest_reward.hide_overlay()
	if _main._attack_arrow.z_index != UiLayers.ATTACK_ARROW or _main._targeting_focus.visible:
		return _fail("non-info layers must restore their baseline state")
	return true


func _damage_number_count() -> int:
	if not is_instance_valid(_board._fx_layer):
		return 0
	var count := 0
	for child in _board._fx_layer.get_children():
		if child.name == "DamageNumber":
			count += 1
	return count


func _assert_all_blocked(label: String) -> bool:
	if HOVER_GUARD.allowed(_main):
		return _fail(label + ": guard should be false")
	for kind in SOURCES:
		_main._hide_all_hover_hints()
		_hover(kind)
		await process_frame
		if not _check_visible(kind, false, label + " / " + kind):
			return false
		_unhover(kind)
	return true


func _assert_all_shown(label: String) -> bool:
	if not HOVER_GUARD.allowed(_main):
		return _fail(label + ": guard should be true")
	for kind in SOURCES:
		_main._hide_all_hover_hints()
		_hover(kind)
		await process_frame
		if not _check_visible(kind, true, label + " / " + kind):
			return false
		_unhover(kind)
	return true


func _check_visible(kind: String, expected: bool, label: String) -> bool:
	var shown := false
	match kind:
		"piece", "shop", "bench":
			shown = _main._piece_info.is_showing()
		"wall":
			shown = _main._wall_info_tip.is_showing()
		"treasure":
			shown = _main._ground_treasure_info_tip.is_showing()
		_:
			return _fail(label + ": unknown source " + kind)
	if shown != expected:
		return _fail(label + ": expected showing=" + str(expected) + ", got " + str(shown))
	return true


func _sources_cleared() -> bool:
	if not _main._piece_info_wiring.source.is_empty():
		return _fail("piece info source must be cleared on left press")
	if _main._wall_info_wiring._wall_id != "" or _main._wall_info_wiring._cell != Vector2i(-1, -1):
		return _fail("wall info source must be cleared on left press")
	if _main._ground_treasure_info_wiring._cell != Vector2i(-1, -1):
		return _fail("ground treasure info source must be cleared on left press")
	return true


func _mirror_cell(cell: Vector2i) -> Vector2i:
	return Vector2i(7 - cell.x, 7 - cell.y)


func _rects_close(a: Rect2, b: Rect2) -> bool:
	return absf(a.position.x - b.position.x) < 0.5 \
		and absf(a.position.y - b.position.y) < 0.5 \
		and absf(a.size.x - b.size.x) < 0.5 \
		and absf(a.size.y - b.size.y) < 0.5


func _tile_index(cell: Vector2i) -> int:
	return cell.y * 8 + cell.x


func _hover(kind: String) -> void:
	match kind:
		"piece":
			_board._tiles[_tile_index(_hero_cell)].mouse_entered.emit()
		"wall":
			_board._tiles[_tile_index(WALL_CELLS[0])].mouse_entered.emit()
		"treasure":
			_board._tiles[_tile_index(TREASURE_CELL)].mouse_entered.emit()
		"shop":
			_main._shop._slots[0]._hit.mouse_entered.emit()
		"bench":
			_main._bench._hits[0].mouse_entered.emit()


func _unhover(kind: String) -> void:
	match kind:
		"piece":
			_board._tiles[_tile_index(_hero_cell)].mouse_exited.emit()
		"wall":
			_board._tiles[_tile_index(WALL_CELLS[0])].mouse_exited.emit()
		"treasure":
			_board._tiles[_tile_index(TREASURE_CELL)].mouse_exited.emit()
		"shop":
			_main._shop._slots[0]._hit.mouse_exited.emit()
		"bench":
			_main._bench._hits[0].mouse_exited.emit()


func _left_button(pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = Vector2(800, 500)
	event.global_position = event.position
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	_main._input(event)
	if _main._input_router.is_left_button_down() != pressed:
		_fail("left button flag mismatch for pressed=" + str(pressed))


func _lock_combat_visuals() -> void:
	_main._combat_visuals._queue.enqueue("guard_check", func() -> float: return 3.0, 3.0)


func _unlock_combat_visuals() -> void:
	_main._combat_visuals._queue.clear()


func _lock_pending_merge() -> void:
	_state.pending_merge = {"piece_id": "ink_blade", "star": 2, "cell": Vector2i(5, 6), "side": "player"}


func _unlock_pending_merge() -> void:
	_state.pending_merge = {}


func _lock_pending_chest() -> void:
	_state.pending_chest = {"index": 0, "side": "player"}


func _unlock_pending_chest() -> void:
	_state.pending_chest = {}


func _lock_drag() -> void:
	_main._drag_source = "shop"


func _unlock_drag() -> void:
	_main._drag_source = ""


func _lock_shovel() -> void:
	_main._sell_shovel._dragging = true


func _unlock_shovel() -> void:
	_main._sell_shovel._dragging = false


func _lock_bench_swap() -> void:
	_main._bench_swap_animation._playing = true


func _unlock_bench_swap() -> void:
	_main._bench_swap_animation._playing = false


func _lock_chest_flight() -> void:
	_main._chest_flight_active = true


func _unlock_chest_flight() -> void:
	_main._chest_flight_active = false


func _lock_online_pending() -> void:
	_main._online = true
	_main._online_turn_flow = FakePendingFlow.new()


func _unlock_online_pending() -> void:
	_main._online = false
	_main._online_turn_flow = null


func _lock_loading_overlay() -> void:
	_fake_overlay = FakeLoadingOverlay.new()
	LOADING_REGISTRY.register(_fake_overlay)


func _unlock_loading_overlay() -> void:
	LOADING_REGISTRY.clear(_fake_overlay)
	_fake_overlay = null


## S28 回归：沙盒棋子仓库保持打开，从仓库真实拖棋到棋盘后，三处介绍栏仍可纯悬停弹出。
## 同时覆盖拖拽中/左键按住期间禁弹、松手不自动重弹、移开再移回才弹。
func _check_warehouse_drag_then_hover() -> bool:
	if not _main._sandbox_mode or not is_instance_valid(_main._warehouse):
		return _fail("sandbox warehouse fixture missing")
	_main._hide_all_hover_hints()
	_main._sandbox_wiring.toggle()
	await process_frame
	if not _main._warehouse.is_open():
		return _fail("warehouse should be open")
	# 仓库打开时，棋盘纯悬停观察仍应可弹（不能把仓库开着当全局门禁）。
	_hover("piece")
	await process_frame
	if not _check_visible("piece", true, "pure hover while warehouse is open"):
		return false
	_unhover("piece")
	var row = _main._warehouse.piece_rows()[0]
	var press_pos: Vector2 = row.get_global_rect().get_center()
	root.push_input(_mouse_button(MOUSE_BUTTON_LEFT, true, press_pos), true)
	await process_frame
	if not _main._drag_layer.dragging or not _main._input_router.is_left_button_down():
		return _fail("warehouse row press should start drag and raise left button flag")
	if not await _assert_all_blocked("warehouse drag in progress"):
		return false
	var spawn_cell := Vector2i(4, 3)
	var drop_pos: Vector2 = _board.cell_global_rect(spawn_cell).get_center()
	root.push_input(_mouse_motion(press_pos, MOUSE_BUTTON_MASK_LEFT), true)
	root.push_input(_mouse_motion(drop_pos, MOUSE_BUTTON_MASK_LEFT), true)
	root.push_input(_mouse_button(MOUSE_BUTTON_LEFT, false, drop_pos), true)
	await process_frame
	if _main._drag_layer.dragging or _main._drag_source != "" \
		or _main._input_router.is_left_button_down():
		return _fail("warehouse drag release must clear drag state and left flag")
	if not _main._warehouse.is_open():
		return _fail("warehouse should stay open for repeated spawns")
	if _state.board.unit_at(spawn_cell) == "":
		return _fail("warehouse drag drop should spawn a piece on the board")
	for kind in SOURCES:
		if not _check_visible(kind, false, "no auto re-pop after warehouse drop " + kind):
			return false
	return await _assert_all_shown("pure hover after warehouse drag with warehouse still open")


func _mouse_button(index: int, pressed: bool, pos: Vector2) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = index
	event.pressed = pressed
	event.position = pos
	event.global_position = pos
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	return event


func _mouse_motion(pos: Vector2, mask: int) -> InputEventMouseMotion:
	var event := InputEventMouseMotion.new()
	event.position = pos
	event.global_position = pos
	event.button_mask = mask
	return event


func _fail(message: String) -> bool:
	printerr("main hover hint guard check FAIL: " + message)
	quit(1)
	return false


class FakeNet extends RefCounted:
	var local_side := "enemy"


class FakePendingFlow extends RefCounted:
	func is_pending() -> bool:
		return true


class FakeLoadingOverlay extends RefCounted:
	func is_active() -> bool:
		return true
