extends RefCounted

## 棋盘格高亮面板（移动/放置/交换/技能/攻击范围）：统一的面板工厂。
## 由 jade_tile.gd 调用；只建纯显示节点，不处理输入。


static func make(
	parent: Control, panel_name: String, bg: Color, border: Color, border_width: int = 2
) -> Panel:
	var panel := Panel.new()
	panel.name = panel_name
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.visible = false
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.border_width_left = border_width
	style.border_width_top = border_width
	style.border_width_right = border_width
	style.border_width_bottom = border_width
	style.corner_radius_top_left = 4
	style.corner_radius_top_right = 4
	style.corner_radius_bottom_left = 4
	style.corner_radius_bottom_right = 4
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)
	return panel
