extends RefCounted

## 沙盒调整面板的视觉样式叶子：宣纸底金框风格的按钮 / 输入框样式与节点工厂。
## 只造控件与 StyleBox，不持有规则或状态。

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")
const ShopStyle := preload("res://scripts/shop/shop_style.gd")

const GOLD := Color("#b8975d")
const SEAL_RED := Color("#a64230")
const STEP_DELTAS := [-5, -1, 1, 5]
const STEP_LABELS := ["−5", "−1", "+1", "+5"]


static func button_style(border_alpha: float, bg_alpha: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(GOLD.r, GOLD.g, GOLD.b, bg_alpha)
	style.border_color = Color(GOLD.r, GOLD.g, GOLD.b, border_alpha)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 2
	style.corner_radius_top_right = 2
	style.corner_radius_bottom_left = 2
	style.corner_radius_bottom_right = 2
	return style


static func edit_style(focused: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(1.0, 0.98, 0.92, 0.96)
	style.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.92 if focused else 0.42)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 2
	style.corner_radius_top_right = 2
	style.corner_radius_bottom_left = 2
	style.corner_radius_bottom_right = 2
	style.content_margin_left = 2.0
	style.content_margin_right = 2.0
	return style


static func make_label(parent: Control, font: Font, node_name: String, text: String, color: Color) -> Label:
	var label := LobbyTheme.make_label(font, text, 13, color)
	label.name = node_name
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	parent.add_child(label)
	return label


static func make_button(parent: Control, font: Font, node_name: String, text: String) -> Button:
	var button: Button = LobbyTheme.make_flat_button(font)
	button.name = node_name
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_stylebox_override("normal", button_style(0.30, 0.0))
	button.add_theme_stylebox_override("hover", button_style(0.80, 0.13))
	button.add_theme_stylebox_override("pressed", button_style(1.0, 0.22))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_color_override("font_color", ShopStyle.ink(0.86))
	button.add_theme_color_override("font_hover_color", SEAL_RED)
	button.add_theme_color_override("font_pressed_color", SEAL_RED)
	parent.add_child(button)
	return button


## 一行 4 个步进按钮（−5 / −1 / +1 / +5）；handler 绑定 (stat, delta)。
static func make_steps(
	parent: Control, font: Font, prefix: String, stat: String, handler: Callable
) -> Array:
	var buttons: Array = []
	for i in STEP_DELTAS.size():
		var button := make_button(
			parent, font, "%sStep%d" % [prefix, i], str(STEP_LABELS[i])
		)
		button.pressed.connect(handler.bind(stat, int(STEP_DELTAS[i])))
		buttons.append(button)
	return buttons


## 当前值按钮（点击进入内联输入）。
static func make_value_button(
	parent: Control, font: Font, node_name: String, stat: String, handler: Callable
) -> Button:
	var button := make_button(parent, font, node_name, "0")
	button.tooltip_text = "点击输入数值"
	button.add_theme_stylebox_override("normal", button_style(0.46, 0.05))
	button.add_theme_color_override("font_color", ShopStyle.ink(0.95))
	button.pressed.connect(handler.bind(stat))
	return button
