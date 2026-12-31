extends VBoxContainer

## 局域网浏览视图：创建房间 + 加入房间（发现列表 / 手动 IP）。

signal create_requested(room_name: String)
signal join_requested(ip: String, port: int)
signal refresh_requested
signal validation_failed(message: String)

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")

const CLASSIC_GAME_PORT := 27015
const BG_GAME_PORT := 27017
const CLASSIC_MODE_NAME := "经典局域网"
const BG_MODE_NAME := "酒馆联机"

var _font: Font
var _room_name_edit: LineEdit
var _create_button: Button
var _rooms_box: VBoxContainer
var _rooms_scroll: ScrollContainer
var _empty_rooms: Label
var _ip_edit: LineEdit
var _port_edit: LineEdit
var _join_button: Button
var _refresh_button: Button
var _manual_hint: Label

var _labels: Array[Label] = []
var _buttons: Array[Button] = []
var _ui := 1.0

## 当前面板对应的游戏端口 / 模式提示（经典 LAN 27015；酒馆联机 27017）。
var game_port := CLASSIC_GAME_PORT
var port_hint := "默认端口 27015"
var mode_name := ""
var _port_note: Label
var _net = null


func _ready() -> void:
	add_theme_constant_override("separation", 8)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_font = LobbyTheme.make_font()
	if _net == null:
		_net = get_node_or_null("/root/NetSession")
	_build()
	_refresh_mode_hints()


## 在 add_child（触发 _ready）之前设置，使创建/加入栏按当前入口模式初始化。
func configure_for_mode(port: int, hint_text: String, mode_label := "") -> void:
	game_port = port
	port_hint = hint_text
	mode_name = mode_label
	_refresh_mode_hints()


func reconfigure(port: int, hint_text: String, mode_label := "") -> void:
	configure_for_mode(port, hint_text, mode_label)
	if is_instance_valid(_port_edit):
		_port_edit.text = str(port)


func _current_mode_name() -> String:
	if mode_name != "":
		return mode_name
	return BG_MODE_NAME if game_port == BG_GAME_PORT else CLASSIC_MODE_NAME


func _empty_rooms_text() -> String:
	return "%s（端口 %d）正在搜索同网段房间…\n暂未发现请点「刷新」，同机双开可填 127.0.0.1:%d 手动加入" % [
		_current_mode_name(), game_port, game_port,
	]


func _manual_hint_text() -> String:
	return "同机双开请用 127.0.0.1:%d 手动加入 · 两端必须选同一入口（%s）" % [
		game_port, _current_mode_name(),
	]


func _refresh_mode_hints() -> void:
	if is_instance_valid(_empty_rooms):
		_empty_rooms.text = "" if _rooms_box != null and not _rooms_box.get_children().is_empty() \
			else _empty_rooms_text()
	if is_instance_valid(_manual_hint):
		_manual_hint.text = _manual_hint_text()
	if is_instance_valid(_port_note):
		_port_note.text = "%s · %s · 最大 2 人" % [_current_mode_name(), port_hint]


func _build() -> void:
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 26)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(columns)

	_build_create_column(columns)
	_build_divider(columns)
	_build_join_column(columns)


func _build_create_column(parent: HBoxContainer) -> void:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(col)

	_add_label(col, "创 建 房 间", 19, Color(LobbyTheme.GOLD.darkened(0.22), 1.0))
	_add_label(col, "房主创建后，同网段客机会自动看到房间；也可用右侧手动 IP。", 13,
		Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.56))
	col.add_child(_spacer(8))

	_add_label(col, "房 间 名", 13, Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.70))
	_room_name_edit = LobbyTheme.make_line_edit(_font, "例如：墨玉棋局")
	_room_name_edit.text = "%s 的棋局" % _net.get_profile_name()
	_room_name_edit.max_length = 24
	_room_name_edit.custom_minimum_size = Vector2(0, 38)
	col.add_child(_room_name_edit)

	col.add_child(_spacer(4))
	_create_button = _add_button(col, "创 建 房 间", 16)
	LobbyTheme.apply_action_style(_create_button)
	_create_button.pressed.connect(func() -> void: create_requested.emit(_room_name_edit.text))

	col.add_child(_spacer(10))
	_port_note = _add_label(col, "%s · 最大 2 人" % port_hint, 12,
		Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.42))
	_add_label(col, "客机加入后立即开局，无需准备。", 12,
		Color(LobbyTheme.SEAL_RED.r, LobbyTheme.SEAL_RED.g, LobbyTheme.SEAL_RED.b, 0.78))


func _build_divider(parent: HBoxContainer) -> void:
	var line := ColorRect.new()
	line.color = Color(LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, 0.24)
	line.custom_minimum_size = Vector2(1, 0)
	line.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(line)


func _build_join_column(parent: HBoxContainer) -> void:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(col)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	col.add_child(header)
	var title := _add_label(header, "加 入 房 间", 19, Color(LobbyTheme.GOLD.darkened(0.22), 1.0))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	_refresh_button = _add_button(header, "刷 新", 12)
	_refresh_button.custom_minimum_size = Vector2(64, 28)
	_refresh_button.pressed.connect(func() -> void: refresh_requested.emit())

	_build_room_list(col)
	_build_manual_row(col)
	_manual_hint = _add_label(col, _manual_hint_text(), 11,
		Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.40))
	_manual_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _build_room_list(col: VBoxContainer) -> void:
	_rooms_scroll = ScrollContainer.new()
	_rooms_scroll.custom_minimum_size = Vector2(0, 148)
	_rooms_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_rooms_scroll)

	_rooms_box = VBoxContainer.new()
	_rooms_box.add_theme_constant_override("separation", 4)
	_rooms_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rooms_scroll.add_child(_rooms_box)

	_empty_rooms = _add_label(col, _empty_rooms_text(), 12,
		Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.42))
	_empty_rooms.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_spacer(4))


func _build_manual_row(col: VBoxContainer) -> void:
	var manual := HBoxContainer.new()
	manual.add_theme_constant_override("separation", 6)
	col.add_child(manual)
	_ip_edit = LobbyTheme.make_line_edit(_font, "127.0.0.1")
	_ip_edit.text = "127.0.0.1"
	_ip_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ip_edit.custom_minimum_size = Vector2(0, 36)
	manual.add_child(_ip_edit)
	_port_edit = LobbyTheme.make_line_edit(_font, str(game_port))
	_port_edit.text = str(game_port)
	_port_edit.custom_minimum_size = Vector2(78, 36)
	manual.add_child(_port_edit)
	_join_button = _add_button(manual, "加 入", 14)
	LobbyTheme.apply_action_style(_join_button)
	_join_button.custom_minimum_size = Vector2(64, 36)
	_join_button.pressed.connect(_on_join_pressed)


func apply_ui(ui: float) -> void:
	_ui = ui
	for label in _labels:
		var base_size := float(label.get_meta("base_size", 13))
		label.add_theme_font_size_override("font_size", maxi(1, int(round(base_size * ui))))
	for button in _buttons:
		var base_size := float(button.get_meta("base_size", 15))
		button.add_theme_font_size_override("font_size", maxi(1, int(round(base_size * ui))))
	_rooms_scroll.custom_minimum_size = Vector2(0, 148.0 * ui)
	_room_name_edit.custom_minimum_size = Vector2(0, 38.0 * ui)
	_room_name_edit.add_theme_font_size_override("font_size", maxi(1, int(round(14.0 * ui))))
	_ip_edit.custom_minimum_size = Vector2(0, 36.0 * ui)
	_ip_edit.add_theme_font_size_override("font_size", maxi(1, int(round(14.0 * ui))))
	_port_edit.custom_minimum_size = Vector2(78.0 * ui, 36.0 * ui)
	_port_edit.add_theme_font_size_override("font_size", maxi(1, int(round(14.0 * ui))))
	_create_button.custom_minimum_size = Vector2(0, 42.0 * ui)
	_join_button.custom_minimum_size = Vector2(64.0 * ui, 36.0 * ui)


func set_rooms(rooms: Array) -> void:
	for child in _rooms_box.get_children():
		child.queue_free()

	_empty_rooms.visible = rooms.is_empty()
	_empty_rooms.text = _empty_rooms_text() if rooms.is_empty() else ""
	for room in rooms:
		var players := int(room.get("players", 1))
		var max_players := int(room.get("max_players", 2))
		var button := LobbyTheme.make_flat_button(_font)
		button.text = "%s  ·  %s  ·  %d/%d" % [
			str(room.get("room_name", "未命名房间")),
			str(room.get("host_name", "房主")),
			players,
			max_players,
		]
		LobbyTheme.apply_action_style(button)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size = Vector2(0, 36.0 * _ui)
		button.add_theme_font_size_override("font_size", maxi(1, int(round(13.0 * _ui))))
		button.disabled = players >= max_players
		var ip := str(room.get("ip", ""))
		var port := int(room.get("game_port", game_port))
		button.pressed.connect(_on_room_row_pressed.bind(ip, port))
		_rooms_box.add_child(button)


func set_enabled(enabled: bool) -> void:
	_create_button.disabled = not enabled
	_join_button.disabled = not enabled
	_refresh_button.disabled = not enabled


func set_empty_text(text_value: String) -> void:
	_empty_rooms.text = text_value


func _on_join_pressed() -> void:
	var port := int(_port_edit.text)
	if port <= 0 or port > 65535:
		validation_failed.emit("端口无效")
		return
	join_requested.emit(_ip_edit.text.strip_edges(), port)


func _on_room_row_pressed(ip: String, port: int) -> void:
	_ip_edit.text = ip
	_port_edit.text = str(port)
	join_requested.emit(ip, port)


func _add_label(parent: Node, text_value: String, base_size: int, color: Color) -> Label:
	var label := LobbyTheme.make_label(_font, text_value, base_size, color)
	label.set_meta("base_size", base_size)
	parent.add_child(label)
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


func _spacer(height: float) -> Control:
	var control := Control.new()
	control.custom_minimum_size = Vector2(0, height)
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return control
