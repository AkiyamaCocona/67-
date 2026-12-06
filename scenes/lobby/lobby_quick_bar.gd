extends HBoxContainer

## 大厅快速联机条：F1 建房 / F2 加入本机。

signal host_requested
signal join_requested

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")

var _label: Label
var _host_button: Button
var _join_button: Button


func _ready() -> void:
	add_theme_constant_override("separation", 8)
	_build()


func _build() -> void:
	var font := LobbyTheme.make_font()
	_label = LobbyTheme.make_label(font, "快 速 联 机", 12, Color(LobbyTheme.GOLD.darkened(0.18), 0.95))
	_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_child(_label)

	_host_button = LobbyTheme.make_flat_button(font)
	_host_button.text = "F 1   快 速 建 房"
	LobbyTheme.apply_action_style(_host_button)
	_host_button.tooltip_text = "创建局域网房间（默认 27015），自动打开房间面板"
	_host_button.pressed.connect(func() -> void: host_requested.emit())
	add_child(_host_button)

	_join_button = LobbyTheme.make_flat_button(font)
	_join_button.text = "F 2   加 入 本 机"
	LobbyTheme.apply_action_style(_join_button)
	_join_button.tooltip_text = "连接 127.0.0.1:27015；同机双实例测试用"
	_join_button.pressed.connect(func() -> void: join_requested.emit())
	add_child(_join_button)


func apply_ui(ui: float) -> void:
	add_theme_constant_override("separation", maxi(2, int(round(8.0 * ui))))
	_label.custom_minimum_size = Vector2(72.0 * ui, 32.0 * ui)
	_label.add_theme_font_size_override("font_size", maxi(1, int(round(12.0 * ui))))
	_host_button.add_theme_font_size_override("font_size", maxi(1, int(round(12.0 * ui))))
	_host_button.custom_minimum_size = Vector2(190.0 * ui, 32.0 * ui)
	_join_button.add_theme_font_size_override("font_size", maxi(1, int(round(12.0 * ui))))
	_join_button.custom_minimum_size = Vector2(230.0 * ui, 32.0 * ui)
