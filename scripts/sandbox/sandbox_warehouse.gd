extends Control

## 单机沙盒的「棋子仓库」浮层：列出全部非英雄棋子，可切星级/阵营后拖到棋盘。
## 只做视图与选择；生成/移除由 main → LocalTurnFlow → SandboxRules 执行。

signal drag_piece_requested(piece_id: String, star: int)
signal clear_requested
signal closed

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")
const ShopStyle := preload("res://scripts/shop/shop_style.gd")
const PIECE_LIST_SCRIPT := preload("res://scripts/sandbox/sandbox_piece_list.gd")
const CHOICE_STYLE := preload("res://scripts/sandbox/sandbox_choice_style.gd")
const CHOICE_ROW := preload("res://scripts/sandbox/sandbox_choice_row.gd")
const WAREHOUSE_LAYOUT := preload("res://scripts/sandbox/sandbox_warehouse_layout.gd")
const UiLayers := preload("res://scripts/ui/ui_layers.gd")

const STAR_LABELS := ["一 星", "二 星", "三 星"]

var _font: Font
var _pieces: Dictionary = {}
var _scaling: Dictionary = {}
var _ui := 1.0
var _star := 1
var _rarity_filter := 0
var _side := "player"
var _immediate := false
var _interactive := true
var _built := false
var _input_blocked := false
var _saved_mouse_filters := {}

var _panel: Panel
var _inner: Panel
var _title: Label
var _close_button: Button
var _star_buttons: Array = []
var _rarity_buttons: Array = []
var _side_buttons: Array = []
var _immediate_button: Button
var _clear_button: Button
var _piece_list: Control
var _hint: Label


func setup(font: Font, pieces: Dictionary, scaling: Dictionary, side: String) -> void:
	_font = font
	_pieces = pieces
	_scaling = scaling
	_side = side if side in ["player", "enemy"] else "player"
	_build()
	_refresh_choices()
	visible = false


func _build() -> void:
	if _built:
		return
	_built = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = UiLayers.RIGHT_COLUMN

	_panel = Panel.new()
	_panel.name = "WarehousePanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_theme_stylebox_override("panel", ShopStyle.make_panel_style())
	add_child(_panel)

	var paper := LobbyTheme.make_paper_rect()
	paper.name = "WarehousePaper"
	var material := paper.material as ShaderMaterial
	if material != null:
		material.set_shader_parameter("paper_color", Color("#efe5cc"))
		material.set_shader_parameter("paper_shadow", Color("#dbcca9"))
		material.set_shader_parameter("wash_strength", 0.55)
	_panel.add_child(paper)

	_inner = Panel.new()
	_inner.name = "GoldFrame"
	_inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_inner.add_theme_stylebox_override("panel", ShopStyle.make_inner_style())
	_panel.add_child(_inner)

	_title = LobbyTheme.make_label(_font, "棋 子 仓 库", 24, LobbyTheme.INK)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_panel.add_child(_title)

	_close_button = CHOICE_ROW.make_button(_panel, _font, "收", 14)
	_close_button.name = "CloseWarehouse"
	_close_button.pressed.connect(_on_close_pressed)

	_star_buttons = CHOICE_ROW.build(_panel, _font, STAR_LABELS, [1, 2, 3], _on_star_pressed)
	_rarity_buttons = CHOICE_ROW.build(
		_panel, _font,
		PIECE_LIST_SCRIPT.RARITY_LABELS, PIECE_LIST_SCRIPT.RARITY_VALUES,
		_on_rarity_pressed
	)
	_side_buttons = CHOICE_ROW.build(
		_panel, _font, ["棋 手", "对 手"], ["player", "enemy"], _on_side_pressed
	)

	_immediate_button = CHOICE_ROW.make_button(_panel, _font, "立即行动：关", 11)
	_immediate_button.tooltip_text = "开启后，新生成棋子当回合即可行动（默认关闭）"
	_immediate_button.pressed.connect(_on_immediate_pressed)

	_clear_button = CHOICE_ROW.make_button(_panel, _font, "清 空", 12)
	_clear_button.tooltip_text = "清空双方普通棋子与备战席，保留英雄"
	_clear_button.pressed.connect(func() -> void: clear_requested.emit())

	_piece_list = PIECE_LIST_SCRIPT.new()
	_piece_list.name = "PieceList"
	_panel.add_child(_piece_list)
	_piece_list.setup(_font, _pieces, _scaling, _star)
	_piece_list.drag_requested.connect(_on_row_drag_requested)

	_hint = LobbyTheme.make_label(
		_font, "按住棋子拖到棋盘任意空格", 10, ShopStyle.ink(0.46)
	)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_panel.add_child(_hint)


## 供集成检查读取当前列出的棋子行。
func piece_rows() -> Array:
	if not is_instance_valid(_piece_list):
		return []
	return _piece_list.rows()


func layout_for(rect: Rect2, ui: float) -> void:
	if not _built:
		return
	_ui = maxf(0.5, ui)
	position = rect.position
	size = rect.size
	_panel.position = Vector2.ZERO
	_panel.size = rect.size
	var inset := 5.0 * _ui
	_inner.position = Vector2(inset, inset)
	_inner.size = rect.size - Vector2(inset, inset) * 2.0

	var m: Dictionary = WAREHOUSE_LAYOUT.metrics(rect.size, _ui)
	_place(_title, m["title"], maxi(12, int(round(24.0 * _ui))))
	_place(_close_button, m["close"], maxi(9, int(round(14.0 * _ui))))
	var choice_font := maxi(9, int(round(12.0 * _ui)))
	CHOICE_ROW.place(_star_buttons, m["stars"], choice_font)
	CHOICE_ROW.place(_rarity_buttons, m["rarities"], choice_font)
	CHOICE_ROW.place(_side_buttons, m["sides"], choice_font)
	_place(_clear_button, m["clear"], maxi(9, int(round(12.0 * _ui))))
	_place(_immediate_button, m["immediate"], maxi(8, int(round(11.0 * _ui))))
	if is_instance_valid(_piece_list):
		_piece_list.layout_for(m["list"], _ui)
	_place(_hint, m["hint"], maxi(8, int(round(10.0 * _ui))))


func _place(control: Control, rect: Rect2, font_size: int) -> void:
	if not is_instance_valid(control):
		return
	control.position = rect.position
	control.size = rect.size
	if control is Button:
		(control as Button).add_theme_font_size_override("font_size", font_size)
	elif control is Label:
		(control as Label).add_theme_font_size_override("font_size", font_size)


func open_panel() -> void:
	visible = true
	modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 1.0, 0.14) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func close_panel() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func is_open() -> bool:
	return visible


func toggle_panel() -> void:
	if visible:
		close_panel()
	else:
		open_panel()


func selected_star() -> int:
	return _star


func selected_rarity() -> int:
	return _rarity_filter


func selected_side() -> String:
	return _side


func immediate_action() -> bool:
	return _immediate


func set_interactive(value: bool) -> void:
	_interactive = value
	if is_instance_valid(_piece_list):
		_piece_list.set_interactive(value)
	for button in _star_buttons + _rarity_buttons + _side_buttons + [_immediate_button, _clear_button]:
		if is_instance_valid(button):
			(button as Button).disabled = not value


## 技能栏/宝器栏展开时整体封锁仓库：递归把面板、滚动区、棋子行、所有按钮的
## mouse_filter 置 IGNORE（Godot 的 mouse_filter 不会从父节点继承给子节点），
## 同时禁用拖拽入口作逻辑双保险；关闭菜单后逐个恢复原值。切换式，无每帧轮询。
func set_input_blocked(blocked: bool) -> void:
	if blocked == _input_blocked:
		return
	_input_blocked = blocked
	var controls: Array = []
	_collect_controls(self, controls)
	if blocked:
		_saved_mouse_filters.clear()
		for control in controls:
			if is_instance_valid(control):
				_saved_mouse_filters[control.get_instance_id()] = int(control.mouse_filter)
				control.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# 即便某个控件的 mouse_filter 被后续重建，拖拽入口也不会发信号。
		set_interactive(false)
	else:
		for id in _saved_mouse_filters.keys():
			var node := instance_from_id(id) as Control
			if is_instance_valid(node):
				node.mouse_filter = int(_saved_mouse_filters[id])
		_saved_mouse_filters.clear()
		set_interactive(true)


func _collect_controls(node: Node, out: Array) -> void:
	for child in node.get_children():
		if child is Control:
			out.append(child)
		_collect_controls(child, out)


func _refresh_choices() -> void:
	CHOICE_ROW.refresh(_star_buttons, _star - 1)
	CHOICE_ROW.refresh(_rarity_buttons, _rarity_filter)
	CHOICE_ROW.refresh(_side_buttons, 0 if _side == "player" else 1)
	CHOICE_STYLE.apply(_immediate_button, _immediate)
	_immediate_button.text = "立即行动：%s" % ("开" if _immediate else "关")
	if is_instance_valid(_piece_list):
		_piece_list.set_star(_star, _scaling)
		_piece_list.set_rarity_filter(_rarity_filter)


func _on_star_pressed(star: int) -> void:
	_star = clampi(star, 1, 3)
	_refresh_choices()


func _on_rarity_pressed(rarity: int) -> void:
	_rarity_filter = PIECE_LIST_SCRIPT.normalize_rarity_filter(rarity)
	_refresh_choices()


func _on_side_pressed(side: String) -> void:
	_side = side
	_refresh_choices()


func _on_immediate_pressed() -> void:
	_immediate = not _immediate
	_refresh_choices()


func _on_row_drag_requested(piece_id: String) -> void:
	if not _interactive:
		return
	drag_piece_requested.emit(piece_id, _star)


func _on_close_pressed() -> void:
	close_panel()
