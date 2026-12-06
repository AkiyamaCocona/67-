extends VBoxContainer

## Steam 房间视图：成员、准备状态、房主开始、邀请、离开。

signal ready_requested
signal start_requested
signal invite_requested
signal leave_requested

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")

var _font: Font
var _room_title: Label
var _room_state: Label
var _members_box: VBoxContainer
var _ready_button: Button
var _start_button: Button
var _invite_button: Button
var _leave_button: Button
var _room_hint: Label
var _labels: Array[Label] = []
var _buttons: Array[Button] = []
var _ui := 1.0


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_font = LobbyTheme.make_font()
	_build()


func _build() -> void:
	_room_title = _add_label("好 友 房", 22, LobbyTheme.INK)
	_room_state = _add_label("等待好友加入…", 13, Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.56))

	_members_box = VBoxContainer.new()
	_members_box.add_theme_constant_override("separation", 5)
	_members_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_members_box)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	add_child(actions)
	_ready_button = _add_button(actions, "准 备", 15)
	LobbyTheme.apply_action_style(_ready_button)
	_ready_button.pressed.connect(func() -> void: ready_requested.emit())
	_start_button = _add_button(actions, "开 始 对 局", 15)
	LobbyTheme.apply_action_style(_start_button)
	_start_button.pressed.connect(func() -> void: start_requested.emit())
	_invite_button = _add_button(actions, "邀 请 好 友", 13)
	LobbyTheme.apply_action_style(_invite_button)
	_invite_button.pressed.connect(func() -> void: invite_requested.emit())
	_leave_button = _add_button(actions, "离 开 房 间", 13)
	LobbyTheme.apply_action_style(_leave_button)
	_leave_button.pressed.connect(func() -> void: leave_requested.emit())

	_room_hint = _add_label("双方准备后，由房主开始。", 12,
		Color(LobbyTheme.SEAL_RED.r, LobbyTheme.SEAL_RED.g, LobbyTheme.SEAL_RED.b, 0.78))


func apply_ui(ui: float) -> void:
	_ui = ui
	for label in _labels:
		var base_size := float(label.get_meta("base_size", 13))
		label.add_theme_font_size_override("font_size", maxi(1, int(round(base_size * ui))))
	for button in _buttons:
		var base_size := float(button.get_meta("base_size", 15))
		button.add_theme_font_size_override("font_size", maxi(1, int(round(base_size * ui))))


func refresh(state: Dictionary, is_host: bool, local_ready: bool, running: bool) -> void:
	var players: Array = state.get("players", [])
	_ready_button.text = "取 消 准 备" if local_ready else "准 备"
	_ready_button.disabled = players.size() < 2
	_start_button.visible = is_host
	_start_button.disabled = not bool(state.get("both_ready", false))
	_invite_button.visible = is_host

	_room_title.text = "好 友 房 · %s" % _host_name_of(players)
	if running:
		_room_state.text = "双方已准备，正在进入对局…"
		_room_hint.text = "正在开局…"
		_ready_button.disabled = true
		_start_button.disabled = true
	elif players.size() < 2:
		_room_state.text = "等待好友加入并完成握手…"
		_room_hint.text = "好友加入后，双方都点「准备」，房主再开始。"
	else:
		_room_state.text = "双方已就座"
		_room_hint.text = "双方准备后，由房主开始。"
	_refresh_members(state, players)


func _refresh_members(state: Dictionary, players: Array) -> void:
	for child in _members_box.get_children():
		child.queue_free()
	var members: Array = state.get("steam_members", [])
	if members.size() < players.size():
		members = players

	for member in members:
		var row := PanelContainer.new()
		var style := StyleBoxFlat.new()
		style.bg_color = Color(LobbyTheme.PAPER.r, LobbyTheme.PAPER.g, LobbyTheme.PAPER.b, 0.38)
		style.border_color = Color(LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, 0.28)
		style.border_width_bottom = 1
		style.content_margin_left = 14
		style.content_margin_right = 14
		style.content_margin_top = 8
		style.content_margin_bottom = 8
		row.add_theme_stylebox_override("panel", style)
		_members_box.add_child(row)
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 12)
		row.add_child(line)
		var name_label := _add_label_to(line, str(member.get("name", "棋手")), 16, LobbyTheme.INK)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var is_host := bool(member.get("is_host", false))
		var ready := _member_ready(state, member)
		var role_text := "房 主" if is_host else "客 机"
		var ready_text := "已 准 备" if ready else "未 准 备"
		_add_label_to(line, "%s · %s" % [role_text, ready_text], 12,
			Color(LobbyTheme.JADE.darkened(0.2), 0.95) if ready else Color(LobbyTheme.SEAL_RED.r, LobbyTheme.SEAL_RED.g, LobbyTheme.SEAL_RED.b, 0.82))


func _member_ready(state: Dictionary, member: Dictionary) -> bool:
	var wanted_host := bool(member.get("is_host", false))
	var players: Array = state.get("players", [])
	for player in players:
		if bool(player.get("is_host", false)) == wanted_host:
			return bool(player.get("ready", false))
	return false


func _host_name_of(players: Array) -> String:
	for player in players:
		if bool(player.get("is_host", false)):
			return str(player.get("name", "房主"))
	return "房主"


func _add_label(text_value: String, base_size: int, color: Color) -> Label:
	return _add_label_to(self, text_value, base_size, color)


func _add_label_to(parent: Node, text_value: String, base_size: int, color: Color) -> Label:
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
