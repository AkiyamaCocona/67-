extends Control

## 大厅底部：昵称输入、版本/协议。

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")

var _nickname_label: Label
var _nickname_edit: LineEdit
var _version_label: Label
var _font: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	_font = LobbyTheme.make_font()
	_build()
	NetSession.profile_changed.connect(_on_profile_changed)


func _build() -> void:
	_nickname_label = LobbyTheme.make_label(_font, "棋 手", 12,
		Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.52))
	add_child(_nickname_label)

	_nickname_edit = LobbyTheme.make_line_edit(_font, "输入昵称")
	_nickname_edit.text = NetSession.get_profile_name()
	_nickname_edit.max_length = 16
	_nickname_edit.custom_minimum_size = Vector2(220, 38)
	_nickname_edit.text_submitted.connect(_on_nickname_submitted)
	_nickname_edit.focus_exited.connect(_save_nickname)
	_nickname_edit.text_changed.connect(_on_nickname_changed)
	add_child(_nickname_edit)

	_version_label = LobbyTheme.make_label(
		_font,
		"v%s · 联机大厅 · 协议 v%d" % [NetSession.GAME_VERSION, NetSession.Protocol.VERSION],
		11,
		Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.40)
	)
	add_child(_version_label)


func apply_ui(ui: float, _width: float) -> void:
	_nickname_label.position = Vector2(20.0 * ui, 0)
	_nickname_label.size = Vector2(50.0 * ui, 38.0 * ui)
	_nickname_label.add_theme_font_size_override("font_size", maxi(1, int(round(12.0 * ui))))

	_nickname_edit.position = Vector2(72.0 * ui, 0)
	_nickname_edit.size = Vector2(220.0 * ui, 38.0 * ui)
	_nickname_edit.add_theme_font_size_override("font_size", maxi(1, int(round(14.0 * ui))))

	_version_label.position = Vector2(312.0 * ui, 0)
	_version_label.size = Vector2(300.0 * ui, 38.0 * ui)
	_version_label.add_theme_font_size_override("font_size", maxi(1, int(round(11.0 * ui))))


func _save_nickname() -> void:
	NetSession.set_player_name(_nickname_edit.text)
	_nickname_edit.text = NetSession.get_profile_name()


func _on_nickname_changed(text_value: String) -> void:
	# 未提交（未回车/未失焦）也立即同步，避免 F1/F2 快速建房/加入用旧昵称。
	NetSession.update_player_name(text_value)


func _on_nickname_submitted(_text: String) -> void:
	_save_nickname()
	_nickname_edit.release_focus()


func _on_profile_changed(display_name: String) -> void:
	if not _nickname_edit.has_focus():
		_nickname_edit.text = display_name
