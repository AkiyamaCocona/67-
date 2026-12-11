extends RefCounted

## 沙盒仓库选择按钮（星级/阵营/立即行动）的选中/未选中样式。
## 只返回/应用 StyleBox，不持有节点，不参与规则。

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")
const ShopStyle := preload("res://scripts/shop/shop_style.gd")


static func apply(button: Button, active: bool) -> void:
	if button == null:
		return
	if active:
		var style := StyleBoxFlat.new()
		style.bg_color = ShopStyle.gold(0.18)
		style.border_color = ShopStyle.gold(0.82)
		style.border_width_left = 1
		style.border_width_top = 1
		style.border_width_right = 1
		style.border_width_bottom = 1
		style.corner_radius_top_left = 2
		style.corner_radius_top_right = 2
		style.corner_radius_bottom_left = 2
		style.corner_radius_bottom_right = 2
		button.add_theme_stylebox_override("normal", style)
		button.add_theme_color_override("font_color", LobbyTheme.INK)
	else:
		button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		button.add_theme_color_override("font_color", ShopStyle.ink(0.52))
