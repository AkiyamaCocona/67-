extends VBoxContainer

## 局域网房间视图：双方座位、等待/开局提示、离开房间。

signal leave_requested

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")

var _font: Font
var _room_title: Label
var _room_state: Label
var _host_name: Label
var _host_state: Label
var _guest_name: Label
var _guest_state: Label
var _room_hint: Label
var _leave_button: Button
var _labels: Array[Label] = []
var _buttons: Array[Button] = []
var _ui := 1.0


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_font = LobbyTheme.make_font()
	_build()


func _build() -> void:
	_room_title = _add_label("房 间", 22, LobbyTheme.INK)
	_room_state = _add_label("等待对手加入…", 13, Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.56))

	var players := HBoxContainer.new()
	players.add_theme_constant_override("separation", 12)
	add_child(players)

	var host_card := _make_player_card(players, "房 主")
	_host_name = host_card[0]
	_host_state = host_card[1]
	var guest_card := _make_player_card(players, "客 机")
	_guest_name = guest_card[0]
	_guest_state = guest_card[1]

	add_child(_spacer(6))
	_room_hint = _add_label("满 2 人自动开局", 14,
		Color(LobbyTheme.SEAL_RED.r, LobbyTheme.SEAL_RED.g, LobbyTheme.SEAL_RED.b, 0.86))
	_leave_button = _add_button("解 散 房 间", 14)
	LobbyTheme.apply_action_style(_leave_button)
	_leave_button.pressed.connect(func() -> void: leave_requested.emit())


func apply_ui(ui: float) -> void:
	_ui = ui
	for label in _labels:
		var base_size := float(label.get_meta("base_size", 13))
		label.add_theme_font_size_override("font_size", maxi(1, int(round(base_size * ui))))
	for button in _buttons:
		var base_size := float(button.get_meta("base_size", 15))
		button.add_theme_font_size_override("font_size", maxi(1, int(round(base_size * ui))))
	_leave_button.custom_minimum_size = Vector2(190.0 * ui, 38.0 * ui)


func refresh(state: Dictionary, is_host: bool, running: bool) -> void:
	var players: Array = state.get("players", [])
	var host_player := {}
	var guest_player := {}
	for player in players:
		if bool(player.get("is_host", false)):
			host_player = player
		else:
			guest_player = player

	_room_title.text = "房 间 · %s" % str(state.get("room_name", "局域网棋局"))
	_host_name.text = str(host_player.get("name", "房主"))
	_host_state.text = "已 入 座"
	_guest_name.text = str(guest_player.get("name", "等待对手…"))
	_guest_state.text = "已 入 座" if not guest_player.is_empty() else "等 待 中"
	_leave_button.text = "解 散 房 间" if is_host else "离 开 房 间"

	if running:
		_room_state.text = "双方已到齐，正在进入对局…"
		_room_hint.text = "正在开局…"
		_leave_button.disabled = true
	elif players.size() >= 2:
		_room_state.text = "客机已入座，正在自动开局…"
		_room_hint.text = "满 2 人自动开局"
		_leave_button.disabled = false
	else:
		_room_state.text = "等待对手加入…"
		_room_hint.text = "满 2 人自动开局"
		_leave_button.disabled = false


func _make_player_card(parent: HBoxContainer, role_text: String) -> Array:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = Color(LobbyTheme.PAPER.r, LobbyTheme.PAPER.g, LobbyTheme.PAPER.b, 0.38)
	style.border_color = Color(LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, 0.30)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	card.add_theme_stylebox_override("panel", style)
	parent.add_child(card)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	card.add_child(box)
	_add_label_to(box, role_text, 12, Color(LobbyTheme.GOLD.darkened(0.25), 0.95))
	var name_label := _add_label_to(box, "—", 18, LobbyTheme.INK)
	var state_label := _add_label_to(box, "入座中", 12, Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.48))
	return [name_label, state_label]


func _add_label(text_value: String, base_size: int, color: Color) -> Label:
	return _add_label_to(self, text_value, base_size, color)


func _add_label_to(parent: Node, text_value: String, base_size: int, color: Color) -> Label:
	var label := LobbyTheme.make_label(_font, text_value, base_size, color)
	label.set_meta("base_size", base_size)
	parent.add_child(label)
	_labels.append(label)
	return label


func _add_button(text_value: String, base_size: int) -> Button:
	var button := LobbyTheme.make_flat_button(_font)
	button.text = text_value
	button.set_meta("base_size", base_size)
	button.add_theme_font_size_override("font_size", base_size)
	add_child(button)
	_buttons.append(button)
	return button


func _spacer(height: float) -> Control:
	var control := Control.new()
	control.custom_minimum_size = Vector2(0, height)
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return control
