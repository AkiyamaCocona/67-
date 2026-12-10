extends Control

## 联机对局状态条：双方角色、连接方式、对局号。
## 名字已竖排在棋盘右侧窄缝；这里只保留“其余内容”，放在画面右下角。
## 只负责显示，不改对局状态。

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")

const PANEL_WIDTH := 390.0
const PANEL_HEIGHT := 32.0
const RIGHT_MARGIN := 28.0
const BOTTOM_MARGIN := 2.0

var _font: SystemFont
var _panel: Panel
var _line1: Label
var _line2: Label
var _banner: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 1600
	_font = LobbyTheme.make_font()
	_build()


func _build() -> void:
	_panel = Panel.new()
	_panel.name = "OnlinePanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_theme_stylebox_override("panel", _make_panel_style())
	add_child(_panel)

	_line1 = LobbyTheme.make_label(_font, "", 10, Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.62))
	_line1.clip_text = true
	_line1.add_theme_color_override("font_shadow_color", Color(0.92, 0.87, 0.73, 0.10))
	_line1.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_line2 = LobbyTheme.make_label(_font, "", 8, Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.34))
	_line2.clip_text = true
	_line2.add_theme_color_override("font_shadow_color", Color(0.92, 0.87, 0.73, 0.08))
	_line2.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_panel.add_child(_line1)
	_panel.add_child(_line2)

	_banner = LobbyTheme.make_label(_font, "", 15, LobbyTheme.SEAL_RED)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_banner.visible = false
	_banner.z_index = 40
	add_child(_banner)


func set_info(info: Dictionary) -> void:
	var is_host := bool(info.get("is_host", false))
	var local_side := str(info.get("local_side", "player"))
	var mode_text := str(info.get("mode_text", "联机"))
	var match_id := str(info.get("match_id", ""))

	var local_role := "房主·先手" if is_host else "客机"
	var remote_role := "客机" if is_host else "房主·先手"
	_line1.text = "%s · 你 %s · 敌 %s" % [
		mode_text, local_role, remote_role,
	]
	_line2.text = "对局 %s · 阵营 %s" % [match_id, local_side]


func show_banner(text_value: String) -> void:
	_banner.text = text_value
	_banner.visible = true


func hide_banner() -> void:
	_banner.visible = false


## 屏幕尺寸 -> 右下角状态条几何。抽成静态函数，便于验证它始终贴在画面右下角。
static func metrics_for(screen_size: Vector2) -> Dictionary:
	var ui := clampf(minf(screen_size.x / 1600.0, screen_size.y / 1000.0), 0.62, 2.2)
	var panel_w := clampf(PANEL_WIDTH * ui, 240.0, maxf(240.0, screen_size.x * 0.4))
	var panel_h := PANEL_HEIGHT * ui
	var panel := Rect2(
		Vector2(
			screen_size.x - RIGHT_MARGIN * ui - panel_w,
			screen_size.y - BOTTOM_MARGIN * ui - panel_h
		),
		Vector2(panel_w, panel_h)
	)
	return {
		"ui": ui,
		"panel": panel,
	}


func layout_for(screen_size: Vector2) -> void:
	var metrics := metrics_for(screen_size)
	var ui: float = metrics["ui"]
	var panel_rect: Rect2 = metrics["panel"]
	_panel.position = panel_rect.position
	_panel.size = panel_rect.size
	_panel.pivot_offset = _panel.size * 0.5

	var pad := 10.0 * ui
	_line1.position = Vector2(pad, 1.0 * ui)
	_line1.size = Vector2(panel_rect.size.x - pad * 2.0, 16.0 * ui)
	_line1.add_theme_font_size_override("font_size", maxi(9, int(round(11.0 * ui))))

	_line2.position = Vector2(pad, 17.0 * ui)
	_line2.size = Vector2(panel_rect.size.x - pad * 2.0, 13.0 * ui)
	_line2.add_theme_font_size_override("font_size", maxi(7, int(round(9.0 * ui))))

	_banner.position = Vector2(0, screen_size.y * 0.5 - 24.0 * ui)
	_banner.size = Vector2(screen_size.x, 48.0 * ui)
	_banner.add_theme_font_size_override("font_size", maxi(1, int(round(15.0 * ui))))


func _make_panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(LobbyTheme.PAPER.r, LobbyTheme.PAPER.g, LobbyTheme.PAPER.b, 0.12)
	style.border_color = Color(LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, 0.10)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 2
	style.corner_radius_top_right = 2
	style.corner_radius_bottom_left = 2
	style.corner_radius_bottom_right = 2
	style.shadow_color = Color(0, 0, 0, 0)
	style.shadow_size = 0
	style.shadow_offset = Vector2(0, 0)
	return style
