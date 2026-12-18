extends RefCounted

## 大厅统一视觉：纸、墨、金、朱、玉。
## 只提供字体/颜色/样式工厂，不持有节点。

const PAPER_SHADER := preload("res://shaders/settings_paper.gdshader")

const INK := Color("#242b24")
const INK_SOFT := Color("#3f493f")
const INK_FAINT := Color("#64705f")
const GOLD := Color("#b8975d")
const GOLD_LIGHT := Color("#d8bd7a")
const SEAL_RED := Color("#a64230")
const PAPER := Color("#f3ecd7")
const PAPER_DEEP := Color("#e3d5b6")
const JADE := Color("#6d9a80")
const JADE_LIGHT := Color("#e4ead6")
## 商店区域仿宋轻加粗量（FontVariation.variation_embolden）。
## 仿宋笔画偏细，加粗量比旧楷体 0.75 略小、避免笔画糊在一起。
const FANG_SONG_EMBOLDEN := 0.58


static func make_font() -> SystemFont:
	var font := SystemFont.new()
	font.font_names = PackedStringArray([
		"KaiTi", "STKaiti", "楷体", "Microsoft YaHei UI", "Microsoft YaHei", "SimSun",
	])
	font.font_weight = 500
	font.allow_system_fallback = true
	return font


## 商店区域系统仿宋（只走 SystemFont 族名，不把微软 simfang.ttf 拷进仓库；
## 正式版内置打包字体后续另定）。缺仿宋时按楷体/雅黑/宋体回退。
static func make_fang_song_font() -> SystemFont:
	var font := SystemFont.new()
	font.font_names = PackedStringArray([
		"FangSong", "仿宋", "STKaiti", "KaiTi", "Microsoft YaHei UI", "Microsoft YaHei", "SimSun",
	])
	font.font_weight = 500
	font.allow_system_fallback = true
	return font


## 把基础字体包一层 FontVariation 轻加粗（商店面板、金币牌、货位宽卡共用同一量级）。
static func make_emboldened_font(base: Font, embolden: float = FANG_SONG_EMBOLDEN) -> FontVariation:
	var bold := FontVariation.new()
	bold.base_font = base
	bold.variation_embolden = embolden
	return bold


static func make_label(font: Font, text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0.92, 0.87, 0.73, 0.18))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	return label


static func make_flat_button(font: Font) -> Button:
	var button := Button.new()
	button.flat = true
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", font)

	var empty := StyleBoxEmpty.new()
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.10)
	hover.corner_radius_top_left = 2
	hover.corner_radius_top_right = 2
	hover.corner_radius_bottom_left = 2
	hover.corner_radius_bottom_right = 2

	var pressed := StyleBoxFlat.new()
	pressed.bg_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.17)
	pressed.corner_radius_top_left = 2
	pressed.corner_radius_top_right = 2
	pressed.corner_radius_bottom_left = 2
	pressed.corner_radius_bottom_right = 2

	var focus := StyleBoxFlat.new()
	focus.bg_color = Color(0, 0, 0, 0)
	focus.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.60)
	focus.border_width_left = 1
	focus.border_width_top = 1
	focus.border_width_right = 1
	focus.border_width_bottom = 1
	focus.corner_radius_top_left = 2
	focus.corner_radius_top_right = 2
	focus.corner_radius_bottom_left = 2
	focus.corner_radius_bottom_right = 2

	button.add_theme_stylebox_override("normal", empty)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", focus)
	button.add_theme_stylebox_override("disabled", empty)
	button.add_theme_color_override("font_color", Color(INK.r, INK.g, INK.b, 0.82))
	button.add_theme_color_override("font_hover_color", GOLD.darkened(0.12))
	button.add_theme_color_override("font_pressed_color", INK)
	button.add_theme_color_override("font_focus_color", INK)
	button.add_theme_color_override("font_disabled_color", Color(INK.r, INK.g, INK.b, 0.28))
	return button


static func apply_action_style(button: Button) -> void:
	button.flat = false
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(PAPER.r, PAPER.g, PAPER.b, 0.50)
	normal.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.46)
	normal.border_width_left = 1
	normal.border_width_top = 1
	normal.border_width_right = 1
	normal.border_width_bottom = 1
	normal.corner_radius_top_left = 2
	normal.corner_radius_top_right = 2
	normal.corner_radius_bottom_left = 2
	normal.corner_radius_bottom_right = 2
	normal.content_margin_left = 12
	normal.content_margin_right = 12
	normal.content_margin_top = 5
	normal.content_margin_bottom = 5

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(PAPER.r, PAPER.g, PAPER.b, 0.78)
	hover.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.85)

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.22)

	var focus := normal.duplicate() as StyleBoxFlat
	focus.bg_color = Color(PAPER.r, PAPER.g, PAPER.b, 0.62)
	focus.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.95)

	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(PAPER.r, PAPER.g, PAPER.b, 0.16)
	disabled.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.20)

	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", focus)
	button.add_theme_stylebox_override("disabled", disabled)
	button.add_theme_color_override("font_color", INK)
	button.add_theme_color_override("font_hover_color", GOLD.darkened(0.15))
	button.add_theme_color_override("font_pressed_color", INK)
	button.add_theme_color_override("font_focus_color", INK)
	button.add_theme_color_override("font_disabled_color", Color(INK.r, INK.g, INK.b, 0.30))


static func make_line_edit(font: Font, placeholder := "") -> LineEdit:
	var edit := LineEdit.new()
	edit.placeholder_text = placeholder
	edit.add_theme_font_override("font", font)
	edit.add_theme_color_override("font_color", INK)
	edit.add_theme_color_override("font_placeholder_color", Color(INK.r, INK.g, INK.b, 0.36))
	edit.add_theme_color_override("caret_color", GOLD.darkened(0.15))
	edit.add_theme_color_override("selection_color", Color(GOLD.r, GOLD.g, GOLD.b, 0.28))

	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(PAPER.r, PAPER.g, PAPER.b, 0.34)
	normal.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.34)
	normal.border_width_bottom = 1
	normal.content_margin_left = 10
	normal.content_margin_right = 10
	normal.content_margin_top = 6
	normal.content_margin_bottom = 6

	var focus := normal.duplicate() as StyleBoxFlat
	focus.bg_color = Color(PAPER.r, PAPER.g, PAPER.b, 0.55)
	focus.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.82)

	edit.add_theme_stylebox_override("normal", normal)
	edit.add_theme_stylebox_override("focus", focus)
	edit.add_theme_stylebox_override("read_only", normal)
	return edit


static func make_paper_style(bg := PAPER) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = Color(0.286, 0.247, 0.176, 0.92)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 3
	style.corner_radius_top_right = 3
	style.corner_radius_bottom_left = 3
	style.corner_radius_bottom_right = 3
	style.shadow_color = Color(0.020, 0.030, 0.020, 0.42)
	style.shadow_size = 26
	style.shadow_offset = Vector2(0, 12)
	return style


static func make_inner_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0)
	style.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.52)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 1
	style.corner_radius_top_right = 1
	style.corner_radius_bottom_left = 1
	style.corner_radius_bottom_right = 1
	return style


static func make_seal_style(size := 44.0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = SEAL_RED
	style.border_color = Color(0.480, 0.160, 0.110, 0.85)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 2
	style.corner_radius_top_right = 2
	style.corner_radius_bottom_left = 2
	style.corner_radius_bottom_right = 2
	style.content_margin_left = 2
	style.content_margin_right = 2
	style.content_margin_top = 2
	style.content_margin_bottom = 2
	if size > 0.0:
		style.expand_margin_left = 0
	return style


static func make_paper_rect(paper_color := PAPER) -> ColorRect:
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = PAPER_SHADER
	material.set_shader_parameter("paper_color", paper_color)
	material.set_shader_parameter("paper_shadow", PAPER_DEEP)
	material.set_shader_parameter("ink_color", INK)
	material.set_shader_parameter("wash_strength", 0.78)
	rect.material = material
	return rect


static func make_gold_rule() -> ColorRect:
	var rule := ColorRect.new()
	rule.color = Color(GOLD.r, GOLD.g, GOLD.b, 0.46)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rule
