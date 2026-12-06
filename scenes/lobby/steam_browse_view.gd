extends VBoxContainer

## Steam 浏览视图：可用性、好友房创建/刷新、大厅列表、Lobby ID 加入。

signal create_requested
signal refresh_requested
signal join_requested(lobby_id: int)
signal validation_failed(message: String)

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")

var _font: Font
var _availability: Label
var _persona: Label
var _create_button: Button
var _refresh_button: Button
var _rooms_box: VBoxContainer
var _rooms_scroll: ScrollContainer
var _empty_rooms: Label
var _lobby_id_edit: LineEdit
var _join_id_button: Button
var _labels: Array[Label] = []
var _buttons: Array[Button] = []
var _ui := 1.0


func _ready() -> void:
	add_theme_constant_override("separation", 8)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_font = LobbyTheme.make_font()
	_build()


func _build() -> void:
	_availability = _add_label("正在检测 Steam…", 16, LobbyTheme.INK)
	_persona = _add_label("", 12, Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.52))

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	add_child(actions)
	_create_button = _add_button(actions, "创 建 好 友 房", 15)
	LobbyTheme.apply_action_style(_create_button)
	_create_button.pressed.connect(func() -> void: create_requested.emit())
	_refresh_button = _add_button(actions, "刷 新 大 厅", 13)
	_refresh_button.pressed.connect(func() -> void: refresh_requested.emit())

	var list_title := _add_label("可加入的好友房", 13, Color(LobbyTheme.GOLD.darkened(0.22), 1.0))
	list_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	_rooms_scroll = ScrollContainer.new()
	_rooms_scroll.custom_minimum_size = Vector2(0, 150)
	_rooms_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_rooms_scroll)
	_rooms_box = VBoxContainer.new()
	_rooms_box.add_theme_constant_override("separation", 4)
	_rooms_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rooms_scroll.add_child(_rooms_box)
	_empty_rooms = _add_label("", 12, Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.42))

	var manual := HBoxContainer.new()
	manual.add_theme_constant_override("separation", 6)
	add_child(manual)
	_lobby_id_edit = LobbyTheme.make_line_edit(_font, "输入 Lobby ID")
	_lobby_id_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lobby_id_edit.custom_minimum_size = Vector2(0, 36)
	manual.add_child(_lobby_id_edit)
	_join_id_button = _add_button(manual, "加 入", 14)
	LobbyTheme.apply_action_style(_join_id_button)
	_join_id_button.custom_minimum_size = Vector2(70, 36)
	_join_id_button.pressed.connect(_on_join_id_pressed)

	_add_label("需要 GodotSteam 构建；标准 Godot 仅支持单机/局域网。", 11,
		Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.40))


func apply_ui(ui: float) -> void:
	_ui = ui
	for label in _labels:
		var base_size := float(label.get_meta("base_size", 13))
		label.add_theme_font_size_override("font_size", maxi(1, int(round(base_size * ui))))
	for button in _buttons:
		var base_size := float(button.get_meta("base_size", 15))
		button.add_theme_font_size_override("font_size", maxi(1, int(round(base_size * ui))))
	_rooms_scroll.custom_minimum_size = Vector2(0, 150.0 * ui)
	_lobby_id_edit.custom_minimum_size = Vector2(0, 36.0 * ui)
	_lobby_id_edit.add_theme_font_size_override("font_size", maxi(1, int(round(14.0 * ui))))


func apply_availability(available: bool, reason: String, persona: String) -> void:
	_availability.text = "Steam 可用 · 好友房模式" if available else "Steam 不可用"
	_availability.add_theme_color_override("font_color", LobbyTheme.INK if available else LobbyTheme.SEAL_RED)
	_persona.text = "当前账号：%s" % persona if available else reason
	_create_button.disabled = not available
	_refresh_button.disabled = not available
	_join_id_button.disabled = not available
	if not available:
		_empty_rooms.text = reason


func set_lobbies(entries: Array) -> void:
	for child in _rooms_box.get_children():
		child.queue_free()
	_empty_rooms.visible = entries.is_empty()
	if entries.is_empty():
		_empty_rooms.text = "暂无可加入的好友房"
	else:
		_empty_rooms.text = ""
	for entry in entries:
		var button := LobbyTheme.make_flat_button(_font)
		button.text = "%s  ·  %d/%d" % [
			str(entry.get("name", "好友房")),
			int(entry.get("players", 1)),
			int(entry.get("max_players", 2)),
		]
		LobbyTheme.apply_action_style(button)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size = Vector2(0, 36.0 * _ui)
		button.add_theme_font_size_override("font_size", maxi(1, int(round(13.0 * _ui))))
		button.pressed.connect(_on_lobby_row_pressed.bind(int(entry.get("id", 0))))
		_rooms_box.add_child(button)


func _on_join_id_pressed() -> void:
	var lobby_id := int(_lobby_id_edit.text.strip_edges())
	if lobby_id <= 0:
		validation_failed.emit("请输入有效的 Lobby ID")
		return
	join_requested.emit(lobby_id)


func _on_lobby_row_pressed(lobby_id: int) -> void:
	join_requested.emit(lobby_id)


func _add_label(text_value: String, base_size: int, color: Color) -> Label:
	var label := LobbyTheme.make_label(_font, text_value, base_size, color)
	label.set_meta("base_size", base_size)
	add_child(label)
	_labels.append(label)
	return label


func _add_button(parent: Node, text_value: String, base_size: int) -> Button:
	var button := LobbyTheme.make_flat_button(_font)
	button.text = text_value
	button.set_meta("base_size", base_size)
	button.add_theme_font_size_override("font_size", base_size)
	parent.add_child(button)
	_buttons.append(button)
	return button
