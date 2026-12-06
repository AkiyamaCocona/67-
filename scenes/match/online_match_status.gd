extends Control

## 联机对局状态浮层：双方名称/阵营、连接方式、掉线横幅。
## 只负责显示，不改对局状态。

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")

var _font: SystemFont
var _panel: Panel
var _title: Label
var _local: Label
var _remote: Label
var _state: Label
var _note: Label
var _banner: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_font = LobbyTheme.make_font()
	_build()


func _build() -> void:
	_panel = Panel.new()
	_panel.name = "OnlinePanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := LobbyTheme.make_paper_style()
	style.shadow_size = 16
	style.shadow_offset = Vector2(0, 6)
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)

	_title = LobbyTheme.make_label(_font, "联 机 对 局", 16,
		Color(LobbyTheme.GOLD.darkened(0.28), 0.96))
	_local = LobbyTheme.make_label(_font, "", 13, LobbyTheme.INK)
	_remote = LobbyTheme.make_label(_font, "", 13, Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.80))
	_state = LobbyTheme.make_label(_font, "", 11, Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.50))
	_note = LobbyTheme.make_label(_font, "联机操作同步接入前 · 棋盘暂锁定", 10,
		Color(LobbyTheme.SEAL_RED.r, LobbyTheme.SEAL_RED.g, LobbyTheme.SEAL_RED.b, 0.72))
	_panel.add_child(_title)
	_panel.add_child(_local)
	_panel.add_child(_remote)
	_panel.add_child(_state)
	_panel.add_child(_note)

	_banner = LobbyTheme.make_label(_font, "", 15, LobbyTheme.SEAL_RED)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_banner.visible = false
	_banner.z_index = 40
	add_child(_banner)


func set_info(info: Dictionary) -> void:
	var local_name := str(info.get("local_name", "你"))
	var remote_name := str(info.get("remote_name", "对手"))
	var is_host := bool(info.get("is_host", false))
	var local_side := str(info.get("local_side", "player"))
	var mode_text := str(info.get("mode_text", "联机"))
	var match_id := str(info.get("match_id", ""))

	_local.text = "你：%s　%s" % [local_name, "房主 · 先手" if is_host else "客机"]
	_remote.text = "对手：%s　%s" % [remote_name, "客机" if is_host else "房主 · 先手"]
	var side_text := "player" if local_side == "player" else "enemy"
	_state.text = "%s · 阵营 %s · 对局 %s" % [mode_text, side_text, match_id]


func show_banner(text_value: String) -> void:
	_banner.text = text_value
	_banner.visible = true


func hide_banner() -> void:
	_banner.visible = false


func layout_for(screen_size: Vector2) -> void:
	var ui := clampf(minf(screen_size.x / 1600.0, screen_size.y / 1000.0), 0.62, 2.2)
	var panel_w := clampf(430.0 * ui, 280.0, maxf(280.0, screen_size.x - 48.0))
	var panel_h := 108.0 * ui
	_panel.size = Vector2(panel_w, panel_h)
	# 放在右下、离开按钮上方：避开棋盘、书法和右上角按钮。
	_panel.position = Vector2(
		screen_size.x - panel_w - 26.0 * ui,
		screen_size.y - 172.0 * ui
	)
	_panel.pivot_offset = _panel.size * 0.5

	var pad := 20.0 * ui
	_title.position = Vector2(pad, 8.0 * ui)
	_title.size = Vector2(panel_w - pad * 2.0, 22.0 * ui)
	_title.add_theme_font_size_override("font_size", maxi(1, int(round(16.0 * ui))))
	_local.position = Vector2(pad, 31.0 * ui)
	_local.size = Vector2(panel_w - pad * 2.0, 19.0 * ui)
	_local.add_theme_font_size_override("font_size", maxi(1, int(round(13.0 * ui))))
	_remote.position = Vector2(pad, 50.0 * ui)
	_remote.size = Vector2(panel_w - pad * 2.0, 19.0 * ui)
	_remote.add_theme_font_size_override("font_size", maxi(1, int(round(13.0 * ui))))
	_state.position = Vector2(pad, 69.0 * ui)
	_state.size = Vector2(panel_w - pad * 2.0, 16.0 * ui)
	_state.add_theme_font_size_override("font_size", maxi(1, int(round(11.0 * ui))))
	_note.position = Vector2(pad, 86.0 * ui)
	_note.size = Vector2(panel_w - pad * 2.0, 15.0 * ui)
	_note.add_theme_font_size_override("font_size", maxi(1, int(round(10.0 * ui))))

	_banner.position = Vector2(0, screen_size.y * 0.5 - 24.0 * ui)
	_banner.size = Vector2(screen_size.x, 48.0 * ui)
	_banner.add_theme_font_size_override("font_size", maxi(1, int(round(15.0 * ui))))
