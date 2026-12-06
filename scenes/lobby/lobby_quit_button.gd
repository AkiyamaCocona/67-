extends Button

## 大厅右下角退出按钮：朱色描边，按下立即关闭游戏。

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")


func _ready() -> void:
	_build()


func _build() -> void:
	text = "退 出 游 戏"
	tooltip_text = "立即关闭游戏"
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	add_theme_font_override("font", LobbyTheme.make_font())
	LobbyTheme.apply_action_style(self)
	add_theme_color_override("font_color",
		Color(LobbyTheme.SEAL_RED.r, LobbyTheme.SEAL_RED.g, LobbyTheme.SEAL_RED.b, 0.92))
	add_theme_color_override("font_hover_color", LobbyTheme.SEAL_RED)
	add_theme_color_override("font_pressed_color", LobbyTheme.SEAL_RED.darkened(0.18))
	add_theme_color_override("font_focus_color", LobbyTheme.SEAL_RED)
	pressed.connect(_on_pressed)


func apply_ui(ui: float) -> void:
	custom_minimum_size = Vector2(156.0 * ui, 42.0 * ui)
	add_theme_font_size_override("font_size", maxi(1, int(round(13.0 * ui))))


func _on_pressed() -> void:
	NetSession.leave_session()
	get_tree().quit(0)
