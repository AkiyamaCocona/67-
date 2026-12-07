extends Control

## 联机对局状态条：双方名称/角色、连接方式、对局号。
## 紧凑地放在「结束回合」按钮左侧；掉线横幅仍在屏幕中央。
## 只负责显示，不改对局状态。

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")

const BUTTON_WIDTH := 150.0
const BUTTON_RIGHT := 28.0
const BUTTON_GAP := 16.0
const PANEL_WIDTH := 390.0
const PANEL_HEIGHT := 42.0

var _font: SystemFont
var _panel: Panel
var _line1: Label
var _line2: Label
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
	_panel.add_theme_stylebox_override("panel", _make_panel_style())
	add_child(_panel)

	_line1 = LobbyTheme.make_label(_font, "", 11, Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.90))
	_line1.clip_text = true
	_line2 = LobbyTheme.make_label(_font, "", 9, Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.48))
	_line2.clip_text = true
	_panel.add_child(_line1)
	_panel.add_child(_line2)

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

	var local_role := "房主·先手" if is_host else "客机"
	var remote_role := "客机" if is_host else "房主·先手"
	_line1.text = "%s · 你 %s(%s)　敌 %s(%s)" % [
		mode_text, local_name, local_role, remote_name, remote_role,
	]
	_line2.text = "对局 %s · 阵营 %s" % [match_id, local_side]


func show_banner(text_value: String) -> void:
	_banner.text = text_value
	_banner.visible = true


func hide_banner() -> void:
	_banner.visible = false


## 屏幕尺寸 -> 状态条几何。抽成静态函数，便于验证它始终在结束回合按钮左侧。
static func metrics_for(screen_size: Vector2) -> Dictionary:
	var ui := clampf(minf(screen_size.x / 1600.0, screen_size.y / 1000.0), 0.62, 2.2)
	var panel_w := clampf(PANEL_WIDTH * ui, 240.0, maxf(240.0, screen_size.x * 0.34))
	var panel_h := PANEL_HEIGHT * ui
	var button_left := screen_size.x - (BUTTON_WIDTH + BUTTON_RIGHT) * ui
	var panel_x := button_left - BUTTON_GAP * ui - panel_w
	return {
		"ui": ui,
		"panel": Rect2(Vector2(panel_x, 22.0 * ui), Vector2(panel_w, panel_h)),
		"button_left": button_left,
	}


func layout_for(screen_size: Vector2) -> void:
	var metrics := metrics_for(screen_size)
	var ui: float = metrics["ui"]
	var panel_rect: Rect2 = metrics["panel"]
	_panel.position = panel_rect.position
	_panel.size = panel_rect.size
	_panel.pivot_offset = _panel.size * 0.5

	var pad := 12.0 * ui
	_line1.position = Vector2(pad, 4.0 * ui)
	_line1.size = Vector2(panel_rect.size.x - pad * 2.0, 18.0 * ui)
	_line1.add_theme_font_size_override("font_size", maxi(10, int(round(11.0 * ui))))

	_line2.position = Vector2(pad, 23.0 * ui)
	_line2.size = Vector2(panel_rect.size.x - pad * 2.0, 14.0 * ui)
	_line2.add_theme_font_size_override("font_size", maxi(8, int(round(9.0 * ui))))

	_banner.position = Vector2(0, screen_size.y * 0.5 - 24.0 * ui)
	_banner.size = Vector2(screen_size.x, 48.0 * ui)
	_banner.add_theme_font_size_override("font_size", maxi(1, int(round(15.0 * ui))))


func _make_panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(LobbyTheme.PAPER.r, LobbyTheme.PAPER.g, LobbyTheme.PAPER.b, 0.86)
	style.border_color = Color(LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, 0.45)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 2
	style.corner_radius_top_right = 2
	style.corner_radius_bottom_left = 2
	style.corner_radius_bottom_right = 2
	style.shadow_color = Color(0.020, 0.030, 0.020, 0.22)
	style.shadow_size = 8
	style.shadow_offset = Vector2(0, 3)
	return style
