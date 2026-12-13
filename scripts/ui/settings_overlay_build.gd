extends RefCounted

## 设置浮层的节点搭建：遮罩、宣纸面板、金框、标题、样式按钮、返回大厅与退出。
## 由 settings_overlay.gd 的 _build() 调用；只建显示节点并接线信号。

const SETTINGS_PAPER_SHADER := preload("res://shaders/settings_paper.gdshader")


## host 是 settings_overlay.gd 实例；节点挂在它身上，信号也由它发出。
static func build(host) -> void:
	host._dim = ColorRect.new()
	host._dim.name = "InkDim"
	host._dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host._dim.color = Color(0.040, 0.050, 0.040, 0.0)
	host._dim.mouse_filter = Control.MOUSE_FILTER_STOP
	host._dim.gui_input.connect(host._on_dim_input)
	host.add_child(host._dim)

	host._panel = Panel.new()
	host._panel.name = "SettingsPanel"
	host._panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color("#f3ecd7")
	panel_style.border_color = Color(0.286, 0.247, 0.176, 0.95)
	panel_style.border_width_left = 1
	panel_style.border_width_top = 1
	panel_style.border_width_right = 1
	panel_style.border_width_bottom = 1
	panel_style.corner_radius_top_left = 3
	panel_style.corner_radius_top_right = 3
	panel_style.corner_radius_bottom_left = 3
	panel_style.corner_radius_bottom_right = 3
	panel_style.shadow_color = Color(0.020, 0.030, 0.020, 0.42)
	panel_style.shadow_size = 26
	panel_style.shadow_offset = Vector2(0, 12)
	host._panel.add_theme_stylebox_override("panel", panel_style)
	host.add_child(host._panel)

	# Rice-paper + ink-wash ground, drawn behind the gold frame and content.
	host._paper = ColorRect.new()
	host._paper.name = "InkWashPaper"
	host._paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paper_material := ShaderMaterial.new()
	paper_material.shader = SETTINGS_PAPER_SHADER
	paper_material.set_shader_parameter("paper_color", Color("#f3ecd7"))
	paper_material.set_shader_parameter("paper_shadow", Color("#e0d4b8"))
	paper_material.set_shader_parameter("ink_color", Color("#2a2f28"))
	paper_material.set_shader_parameter("wash_strength", 0.85)
	host._paper.material = paper_material
	host._panel.add_child(host._paper)

	host._inner = Panel.new()
	host._inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var inner_style := StyleBoxFlat.new()
	inner_style.bg_color = Color(0, 0, 0, 0)
	inner_style.border_color = Color(host._gold.r, host._gold.g, host._gold.b, 0.52)
	inner_style.border_width_left = 1
	inner_style.border_width_top = 1
	inner_style.border_width_right = 1
	inner_style.border_width_bottom = 1
	inner_style.corner_radius_top_left = 1
	inner_style.corner_radius_top_right = 1
	inner_style.corner_radius_bottom_left = 1
	inner_style.corner_radius_bottom_right = 1
	host._inner.add_theme_stylebox_override("panel", inner_style)
	host._panel.add_child(host._inner)

	host._title = _make_label(host, "设  置", 34, host._ink)
	host._title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	host._title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	host._panel.add_child(host._title)

	host._subtitle = _make_label(
		host, "棋 局 设 置", 13, Color(host._ink.r, host._ink.g, host._ink.b, 0.55)
	)
	host._subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	host._subtitle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	host._panel.add_child(host._subtitle)

	host._rule = ColorRect.new()
	host._rule.color = Color(host._gold.r, host._gold.g, host._gold.b, 0.50)
	host._rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host._panel.add_child(host._rule)

	host._rule_dot = Panel.new()
	host._rule_dot.rotation = PI * 0.25
	host._rule_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dot_style := StyleBoxFlat.new()
	dot_style.bg_color = Color(host._gold.r, host._gold.g, host._gold.b, 0.72)
	dot_style.corner_radius_top_left = 1
	dot_style.corner_radius_top_right = 1
	dot_style.corner_radius_bottom_left = 1
	dot_style.corner_radius_bottom_right = 1
	host._rule_dot.add_theme_stylebox_override("panel", dot_style)
	host._panel.add_child(host._rule_dot)

	host._seal = Panel.new()
	host._seal.rotation = -0.05
	host._seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var seal_style := StyleBoxFlat.new()
	seal_style.bg_color = host._seal_red
	seal_style.border_color = Color(0.480, 0.160, 0.110, 0.85)
	seal_style.border_width_left = 1
	seal_style.border_width_top = 1
	seal_style.border_width_right = 1
	seal_style.border_width_bottom = 1
	seal_style.corner_radius_top_left = 2
	seal_style.corner_radius_top_right = 2
	seal_style.corner_radius_bottom_left = 2
	seal_style.corner_radius_bottom_right = 2
	host._seal.add_theme_stylebox_override("panel", seal_style)
	host._panel.add_child(host._seal)

	host._seal_label = _make_label(host, "弈", 25, Color(0.955, 0.890, 0.770))
	host._seal_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host._seal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	host._seal_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	host._seal.add_child(host._seal_label)

	host._section = _make_label(host, "盘 面 样 式", 13, Color(0.420, 0.310, 0.180, 0.95))
	host._section.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	host._panel.add_child(host._section)

	var empty := StyleBoxEmpty.new()
	var hover_box := StyleBoxFlat.new()
	hover_box.bg_color = Color(host._gold.r, host._gold.g, host._gold.b, 0.10)
	hover_box.corner_radius_top_left = 2
	hover_box.corner_radius_top_right = 2
	hover_box.corner_radius_bottom_left = 2
	hover_box.corner_radius_bottom_right = 2
	var pressed_box := StyleBoxFlat.new()
	pressed_box.bg_color = Color(host._gold.r, host._gold.g, host._gold.b, 0.16)
	pressed_box.corner_radius_top_left = 2
	pressed_box.corner_radius_top_right = 2
	pressed_box.corner_radius_bottom_left = 2
	pressed_box.corner_radius_bottom_right = 2
	for i in host._styles.size():
		var button := Button.new()
		button.name = "Style%d" % i
		button.text = String(host._styles[i]["label"])
		button.flat = true
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.add_theme_font_override("font", host._font)
		button.add_theme_stylebox_override("normal", empty)
		button.add_theme_stylebox_override("hover", hover_box)
		button.add_theme_stylebox_override("pressed", pressed_box)
		button.add_theme_stylebox_override("focus", empty)
		button.add_theme_stylebox_override("disabled", empty)
		button.pressed.connect(func() -> void: host.style_selected.emit(i))
		host._panel.add_child(button)

		var underline := ColorRect.new()
		underline.color = Color(host._gold.r, host._gold.g, host._gold.b, 0.90)
		underline.mouse_filter = Control.MOUSE_FILTER_IGNORE
		underline.visible = false
		host._panel.add_child(underline)

		host._style_items.append([button, underline])

	host._footer = _make_label(
		host,
		"E S C   关 闭      ·      点 击 样 式 实 时 切 换", 11,
		Color(host._ink.r, host._ink.g, host._ink.b, 0.45)
	)
	host._footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	host._footer.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	host._panel.add_child(host._footer)

	var quit_hover := StyleBoxFlat.new()
	quit_hover.bg_color = Color(host._seal_red.r, host._seal_red.g, host._seal_red.b, 0.10)
	quit_hover.corner_radius_top_left = 2
	quit_hover.corner_radius_top_right = 2
	quit_hover.corner_radius_bottom_left = 2
	quit_hover.corner_radius_bottom_right = 2
	var quit_pressed := StyleBoxFlat.new()
	quit_pressed.bg_color = Color(host._seal_red.r, host._seal_red.g, host._seal_red.b, 0.18)
	quit_pressed.corner_radius_top_left = 2
	quit_pressed.corner_radius_top_right = 2
	quit_pressed.corner_radius_bottom_left = 2
	quit_pressed.corner_radius_bottom_right = 2
	host._quit_button = Button.new()
	host._quit_button.name = "QuitButton"
	host._quit_button.text = "退 出 游 戏"
	host._quit_button.flat = true
	host._quit_button.focus_mode = Control.FOCUS_NONE
	host._quit_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	host._quit_button.add_theme_font_override("font", host._font)
	host._quit_button.add_theme_color_override(
		"font_color", Color(host._seal_red.r, host._seal_red.g, host._seal_red.b, 0.88)
	)
	host._quit_button.add_theme_color_override("font_hover_color", host._seal_red)
	host._quit_button.add_theme_color_override("font_pressed_color", host._seal_red)
	host._quit_button.add_theme_stylebox_override("normal", empty)
	host._quit_button.add_theme_stylebox_override("hover", quit_hover)
	host._quit_button.add_theme_stylebox_override("pressed", quit_pressed)
	host._quit_button.add_theme_stylebox_override("focus", empty)
	host._quit_button.add_theme_stylebox_override("disabled", empty)
	host._quit_button.pressed.connect(func() -> void: host.quit_requested.emit())
	host._panel.add_child(host._quit_button)

	var lobby_hover := StyleBoxFlat.new()
	lobby_hover.bg_color = Color(host._gold.r, host._gold.g, host._gold.b, 0.10)
	lobby_hover.corner_radius_top_left = 2
	lobby_hover.corner_radius_top_right = 2
	lobby_hover.corner_radius_bottom_left = 2
	lobby_hover.corner_radius_bottom_right = 2
	var lobby_pressed := StyleBoxFlat.new()
	lobby_pressed.bg_color = Color(host._gold.r, host._gold.g, host._gold.b, 0.17)
	lobby_pressed.corner_radius_top_left = 2
	lobby_pressed.corner_radius_top_right = 2
	lobby_pressed.corner_radius_bottom_left = 2
	lobby_pressed.corner_radius_bottom_right = 2
	host._lobby_button = Button.new()
	host._lobby_button.name = "ReturnToLobbyButton"
	host._lobby_button.text = "返 回 大 厅   F 1 0"
	host._lobby_button.flat = true
	host._lobby_button.focus_mode = Control.FOCUS_NONE
	host._lobby_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	host._lobby_button.add_theme_font_override("font", host._font)
	host._lobby_button.add_theme_color_override(
		"font_color", Color(host._ink.r, host._ink.g, host._ink.b, 0.72)
	)
	host._lobby_button.add_theme_color_override("font_hover_color", host._gold.darkened(0.18))
	host._lobby_button.add_theme_color_override("font_pressed_color", host._ink)
	host._lobby_button.add_theme_stylebox_override("normal", empty)
	host._lobby_button.add_theme_stylebox_override("hover", lobby_hover)
	host._lobby_button.add_theme_stylebox_override("pressed", lobby_pressed)
	host._lobby_button.add_theme_stylebox_override("focus", empty)
	host._lobby_button.add_theme_stylebox_override("disabled", empty)
	host._lobby_button.pressed.connect(func() -> void: host.lobby_requested.emit())
	host._panel.add_child(host._lobby_button)


static func _make_label(host, text_value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text_value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", host._font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0.92, 0.87, 0.73, 0.16))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	return label
