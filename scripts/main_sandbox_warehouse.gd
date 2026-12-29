extends RefCounted

## 单机沙盒仓库：破解棋子库浮层、「仓」页签、拖拽生成与清空。
## 由 main.gd 持有；仓库节点与对局状态都借用它，沙盒命令仍由核心规则校验。

const StarRulesScript := preload("res://core/rules/star_rules.gd")
const KeywordRulesScript := preload("res://core/rules/keyword_rules.gd")

var _m = null
var _context_panel_open := false


## main 是 main.gd 实例。
func setup(main) -> void:
	_m = main


## 技能栏/宝器栏开着期间整体封锁沙盒仓库：页签 + 浮层内所有控件（含棋子行拖拽）。
## 不看遮挡——只要面板开着就全封，关闭后全部恢复。开合切换式，无每帧轮询。
func set_context_panel_open(open: bool) -> void:
	if open == _context_panel_open:
		return
	_context_panel_open = open
	if is_instance_valid(_m._warehouse_tab):
		_m._warehouse_tab.mouse_filter = Control.MOUSE_FILTER_IGNORE \
			if open else Control.MOUSE_FILTER_STOP
	if is_instance_valid(_m._warehouse):
		_m._warehouse.set_input_blocked(open)


func build() -> void:
	if not _m._sandbox_mode:
		return
	var state = _m._current_match_state()
	var config = _m.get_node_or_null("/root/ConfigDB")
	if state == null or config == null:
		return

	_m._warehouse = _m.SANDBOX_WAREHOUSE_SCRIPT.new()
	_m._warehouse.name = "SandboxWarehouse"
	_m.add_child(_m._warehouse)
	_m._warehouse.setup(
		_m._kai_font, config.pieces, state.star_scaling, _m._display_side()
	)
	_m._warehouse.drag_piece_requested.connect(on_drag_requested)
	_m._warehouse.clear_requested.connect(on_clear_requested)
	_m._warehouse.closed.connect(on_closed)

	_m._warehouse_tab = Button.new()
	_m._warehouse_tab.name = "WarehouseTab"
	_m._warehouse_tab.text = "仓"
	_m._warehouse_tab.focus_mode = Control.FOCUS_NONE
	_m._warehouse_tab.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_m._warehouse_tab.tooltip_text = "棋子仓库（G）"
	_m._warehouse_tab.z_index = _m.UiLayers.WAREHOUSE_TAB
	_m._warehouse_tab.add_theme_font_override("font", _m._kai_font)
	_m._warehouse_tab.add_theme_color_override("font_color", _m.INK)
	_m._warehouse_tab.add_theme_color_override("font_hover_color", _m.SEAL_RED)
	_apply_tab_style()
	_m._warehouse_tab.pressed.connect(toggle)
	_m.add_child(_m._warehouse_tab)


func _apply_tab_style() -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.96, 0.93, 0.84, 0.97)
	normal.border_color = Color(_m.GOLD.r, _m.GOLD.g, _m.GOLD.b, 0.72)
	normal.border_width_left = 1
	normal.border_width_top = 1
	normal.border_width_right = 1
	normal.border_width_bottom = 1
	normal.corner_radius_top_left = 2
	normal.corner_radius_top_right = 2
	normal.corner_radius_bottom_left = 2
	normal.corner_radius_bottom_right = 2
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(1.0, 0.97, 0.88, 1.0)
	hover.border_color = Color(_m.SEAL_RED.r, _m.SEAL_RED.g, _m.SEAL_RED.b, 0.86)
	_m._warehouse_tab.add_theme_stylebox_override("normal", normal)
	_m._warehouse_tab.add_theme_stylebox_override("hover", hover)
	_m._warehouse_tab.add_theme_stylebox_override("pressed", hover)
	_m._warehouse_tab.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


func toggle() -> void:
	if not is_instance_valid(_m._warehouse):
		return
	# 与 KEY_G 同一约定：页签点击先收技能栏/宝器栏，再开合仓库。
	_m._dismiss_skill_menu()
	if _m._warehouse.is_open():
		_m._warehouse.close_panel()
	else:
		_m._warehouse.open_panel()
	update_tab()


func close() -> void:
	if is_instance_valid(_m._warehouse) and _m._warehouse.is_open():
		_m._warehouse.close_panel()


func on_closed() -> void:
	update_tab()


func update_tab() -> void:
	if not is_instance_valid(_m._warehouse_tab) or not is_instance_valid(_m._warehouse):
		return
	_m._warehouse_tab.text = "收" if _m._warehouse.is_open() else "仓"


func on_drag_requested(piece_id: String, star: int) -> void:
	if not _m._can_place_now():
		return
	var state = _m._current_match_state()
	if state == null:
		return
	var config = _m.get_node_or_null("/root/ConfigDB")
	var piece: Dictionary = config.get_piece(piece_id) if config != null else {}
	if piece.is_empty():
		return
	_m._hide_piece_info()
	_m._hide_ground_treasure_info(true)
	_m._cancel_attack_gesture()
	_m._clear_board_selection()
	var stats := StarRulesScript.stats_for(piece, star, state.star_scaling)
	_m._begin_piece_drag(
		"sandbox", -1, piece_id, piece, star,
		int(stats.get("hp", 0)), int(stats.get("atk", 0)),
		KeywordRulesScript.innate_keywords(piece, star)
	)


func on_clear_requested() -> void:
	if not is_instance_valid(_m._local_turn_flow) or not _m._sandbox_mode:
		return
	var result: Dictionary = _m._local_turn_flow.sandbox_clear()
	if not bool(result.get("ok", false)):
		_m._show_toast(error_text(str(result.get("error_code", ""))))
		return
	_m._sync_all()
	_m._show_toast("已 清 空 · 移 除 %d 枚" % int(result.get("removed", 0)))


func spawn(piece_id: String, star: int, cell: Vector2i) -> void:
	if not _m._sandbox_mode or not is_instance_valid(_m._local_turn_flow):
		return
	var side := "player"
	var immediate := false
	if is_instance_valid(_m._warehouse):
		side = _m._warehouse.selected_side()
		immediate = _m._warehouse.immediate_action()
	var result: Dictionary = _m._local_turn_flow.sandbox_spawn(
		side, cell, piece_id, star, immediate
	)
	if not bool(result.get("ok", false)):
		_m._show_toast(error_text(str(result.get("error_code", ""))))
		return
	_m._sync_all()
	var config = _m.get_node_or_null("/root/ConfigDB")
	var piece: Dictionary = config.get_piece(piece_id) if config != null else {}
	_m._show_toast(
		"已 生 成 · %s · %d 星" % [_m._piece_display_name(piece, piece_id), star]
	)


func error_text(code: String) -> String:
	match code:
		"ERR_NOT_SANDBOX":
			return "只 在 沙 盒 模 式 可 用"
		"ERR_PHASE":
			return "现 在 不 是 行 动 窗 口"
		"ERR_PENDING_MERGE":
			return "请 先 放 置 合 成 棋 子"
		"ERR_PENDING_CHEST":
			return "请 先 选 择 宝 箱 奖 励"
		"ERR_OCCUPIED":
			return "此 处 已 有 棋 子"
		"ERR_INVALID_CELL":
			return "请 放 在 棋 盘 内"
		"ERR_HERO_NOT_EDITABLE":
			return "英 雄 不 可 编 辑"
		_:
			return "此 时 不 能 操 作"
