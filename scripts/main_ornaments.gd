extends RefCounted

## 主界面装饰构建：左侧书法块、右侧竖排名与底部「ESC 设置 + 齿轮」提示行。
## 由 main.gd 的 _ready() 调用；只建显示节点。

var _m = null


## main 是 main.gd 实例；所有节点都挂在它身上。
func setup(main) -> void:
	_m = main


func build_left() -> void:
	_m._left_group = Control.new()
	_m._left_group.name = "Calligraphy"
	_m._left_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_m._left_group.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_m._left_group.modulate = Color(1, 1, 1, 0)
	_m.add_child(_m._left_group)

	_m._title_char_a = _m._make_chinese_label("玉", 66, _m.INK)
	_m._title_char_a.position = Vector2(0, 0)
	_m._title_char_a.size = Vector2(86, 82)
	_m._left_group.add_child(_m._title_char_a)

	_m._title_char_b = _m._make_chinese_label("弈", 66, _m.INK)
	_m._title_char_b.position = Vector2(0, 65)
	_m._title_char_b.size = Vector2(86, 82)
	_m._left_group.add_child(_m._title_char_b)

	_m._title_rule = ColorRect.new()
	_m._title_rule.position = Vector2(6, 151)
	_m._title_rule.size = Vector2(132, 1)
	_m._title_rule.color = Color(_m.GOLD.r, _m.GOLD.g, _m.GOLD.b, 0.46)
	_m._title_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_m._left_group.add_child(_m._title_rule)

	_m._title_rule_dot = Panel.new()
	_m._title_rule_dot.position = Vector2(139, 147)
	_m._title_rule_dot.size = Vector2(8, 8)
	_m._title_rule_dot.rotation = PI * 0.25
	_m._title_rule_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dot_style := StyleBoxFlat.new()
	dot_style.bg_color = Color(_m.GOLD.r, _m.GOLD.g, _m.GOLD.b, 0.75)
	dot_style.corner_radius_top_left = 1
	dot_style.corner_radius_top_right = 1
	dot_style.corner_radius_bottom_left = 1
	dot_style.corner_radius_bottom_right = 1
	_m._title_rule_dot.add_theme_stylebox_override("panel", dot_style)
	_m._left_group.add_child(_m._title_rule_dot)

	_m._subtitle = _m._make_chinese_label("墨 玉 棋 局", 18, _m.INK_SOFT)
	_m._subtitle.position = Vector2(4, 163)
	_m._subtitle.size = Vector2(220, 28)
	_m._left_group.add_child(_m._subtitle)

	_m._seal_panel = Panel.new()
	_m._seal_panel.position = Vector2(4, 207)
	_m._seal_panel.size = Vector2(43, 43)
	_m._seal_panel.pivot_offset = _m._seal_panel.size * 0.5
	_m._seal_panel.rotation = -0.045
	_m._seal_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var seal_style := StyleBoxFlat.new()
	seal_style.bg_color = _m.SEAL_RED
	seal_style.border_color = Color(0.480, 0.160, 0.110, 0.85)
	seal_style.border_width_left = 1
	seal_style.border_width_top = 1
	seal_style.border_width_right = 1
	seal_style.border_width_bottom = 1
	seal_style.corner_radius_top_left = 2
	seal_style.corner_radius_top_right = 2
	seal_style.corner_radius_bottom_left = 2
	seal_style.corner_radius_bottom_right = 2
	_m._seal_panel.add_theme_stylebox_override("panel", seal_style)
	_m._left_group.add_child(_m._seal_panel)

	_m._seal_label = _m._make_chinese_label("弈", 25, Color(0.955, 0.890, 0.770))
	_m._seal_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_m._seal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_m._seal_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_m._seal_panel.add_child(_m._seal_label)

	_m._poem = _m._make_chinese_label("一\n局\n山\n河", 17, Color(_m.INK.r, _m.INK.g, _m.INK.b, 0.54))
	_m._poem.position = Vector2(74, 207)
	_m._poem.size = Vector2(28, 150)
	_m._poem.add_theme_constant_override("line_spacing", 7)
	_m._left_group.add_child(_m._poem)

	_m._style_control.update_theme_text()


func build_right() -> void:
	_m._right_group = Control.new()
	_m._right_group.name = "SideNamesGroup"
	_m._right_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_m._right_group.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_m._right_group.modulate = Color(1, 1, 1, 0)
	_m._right_group.z_index = _m.UiLayers.RIGHT_COLUMN
	_m.add_child(_m._right_group)

	_m._side_names = _m.SIDE_NAMES_SCRIPT.new()
	_m._side_names.name = "SideNames"
	_m._side_names.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_m._side_names.setup(_m._kai_font)
	_m._right_group.add_child(_m._side_names)


func build_hint() -> void:
	_m._hint_group = Control.new()
	_m._hint_group.name = "SettingsHint"
	_m._hint_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_m._hint_group.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_m._hint_group.modulate = Color(1, 1, 1, 0)
	_m.add_child(_m._hint_group)

	_m._hint = _m._make_chinese_label(
		"G 仓 库 · E S C 设 置" if _m._sandbox_mode else "E S C   设 置",
		12,
		Color(_m.INK.r, _m.INK.g, _m.INK.b, 0.46)
	)
	_m._hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_m._hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_m._hint_group.add_child(_m._hint)

	_m._gear_button = _m.GEAR_ICON_SCRIPT.new()
	_m._gear_button.name = "SettingsGear"
	_m._gear_button.tooltip_text = "设置（ESC）"
	_m._gear_button.pressed.connect(_m._open_settings)
	_m._hint_group.add_child(_m._gear_button)
