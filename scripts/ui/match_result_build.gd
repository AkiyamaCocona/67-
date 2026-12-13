extends RefCounted

## 结算立轴的节点搭建：水墨纱、宣纸、内外框、卷轴杆、水印、朱印、标题与按钮。
## 由 match_result_view.gd 调用；只建纯显示节点，不读对局状态。

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")
const PAPER_SHADER := preload("res://shaders/settings_paper.gdshader")
const RESULT_INK_SHADER := preload("res://shaders/result_ink.gdshader")


## 在 host 上搭好整轴，返回所有节点引用（键名与视图成员一一对应）。
static func build(host: Control, font: SystemFont) -> Dictionary:
	var refs: Dictionary = {}

	var dim := ColorRect.new()
	dim.name = "InkVeil"
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color.WHITE
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	var veil_material := ShaderMaterial.new()
	veil_material.shader = RESULT_INK_SHADER
	veil_material.set_shader_parameter("strength", 0.92)
	dim.material = veil_material
	host.add_child(dim)
	refs["dim"] = dim

	var scroll := Control.new()
	scroll.name = "HangingScroll"
	scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	host.add_child(scroll)
	refs["scroll"] = scroll

	var shadow := Panel.new()
	shadow.name = "ScrollShadow"
	shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shadow_style := StyleBoxFlat.new()
	shadow_style.bg_color = Color(0.024, 0.032, 0.026, 0.07)
	shadow_style.corner_radius_top_left = 2
	shadow_style.corner_radius_top_right = 2
	shadow_style.corner_radius_bottom_left = 2
	shadow_style.corner_radius_bottom_right = 2
	shadow_style.shadow_color = Color(0.012, 0.018, 0.014, 0.52)
	shadow_style.shadow_size = 34
	shadow_style.shadow_offset = Vector2(0, 16)
	shadow.add_theme_stylebox_override("panel", shadow_style)
	scroll.add_child(shadow)
	refs["shadow"] = shadow

	var paper := ColorRect.new()
	paper.name = "RicePaper"
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paper_material := ShaderMaterial.new()
	paper_material.shader = PAPER_SHADER
	paper_material.set_shader_parameter("wash_strength", 0.55)
	paper.material = paper_material
	scroll.add_child(paper)
	refs["paper"] = paper

	var frame_outer := Panel.new()
	frame_outer.name = "InkFrame"
	frame_outer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var outer_style := StyleBoxFlat.new()
	outer_style.bg_color = Color(0, 0, 0, 0)
	outer_style.border_color = Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.72)
	outer_style.border_width_left = 2
	outer_style.border_width_top = 2
	outer_style.border_width_right = 2
	outer_style.border_width_bottom = 2
	outer_style.corner_radius_top_left = 2
	outer_style.corner_radius_top_right = 2
	outer_style.corner_radius_bottom_left = 2
	outer_style.corner_radius_bottom_right = 2
	frame_outer.add_theme_stylebox_override("panel", outer_style)
	scroll.add_child(frame_outer)
	refs["frame_outer"] = frame_outer

	var frame_inner := Panel.new()
	frame_inner.name = "GoldFrame"
	frame_inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var inner_style := StyleBoxFlat.new()
	inner_style.bg_color = Color(0, 0, 0, 0)
	inner_style.border_color = Color(LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, 0.62)
	inner_style.border_width_left = 1
	inner_style.border_width_top = 1
	inner_style.border_width_right = 1
	inner_style.border_width_bottom = 1
	frame_inner.add_theme_stylebox_override("panel", inner_style)
	scroll.add_child(frame_inner)
	refs["frame_inner"] = frame_inner

	var roller_style := StyleBoxFlat.new()
	roller_style.bg_color = Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.92)
	roller_style.border_color = Color(LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, 0.54)
	roller_style.border_width_left = 1
	roller_style.border_width_top = 1
	roller_style.border_width_right = 1
	roller_style.border_width_bottom = 1
	roller_style.corner_radius_top_left = 7
	roller_style.corner_radius_top_right = 7
	roller_style.corner_radius_bottom_left = 7
	roller_style.corner_radius_bottom_right = 7

	var top_roller := Panel.new()
	top_roller.name = "TopRoller"
	top_roller.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_roller.add_theme_stylebox_override("panel", roller_style.duplicate())
	scroll.add_child(top_roller)
	refs["top_roller"] = top_roller

	var bottom_roller := Panel.new()
	bottom_roller.name = "BottomRoller"
	bottom_roller.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_roller.add_theme_stylebox_override("panel", roller_style.duplicate())
	scroll.add_child(bottom_roller)
	refs["bottom_roller"] = bottom_roller

	var cap_style := StyleBoxFlat.new()
	cap_style.bg_color = Color(LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, 0.82)
	cap_style.corner_radius_top_left = 3
	cap_style.corner_radius_top_right = 3
	cap_style.corner_radius_bottom_left = 3
	cap_style.corner_radius_bottom_right = 3
	var roller_caps: Array[Panel] = []
	for i in 4:
		var cap := Panel.new()
		cap.name = "RollerCap%d" % i
		cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cap.add_theme_stylebox_override("panel", cap_style.duplicate())
		scroll.add_child(cap)
		roller_caps.append(cap)
	refs["roller_caps"] = roller_caps

	var watermark := LobbyTheme.make_label(font, "胜", 280, Color(
		LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.045
	))
	watermark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	watermark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	watermark.rotation = deg_to_rad(-8.0)
	scroll.add_child(watermark)
	refs["watermark"] = watermark

	var side_rule := ColorRect.new()
	side_rule.name = "SideRule"
	side_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	side_rule.color = Color(LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, 0.34)
	scroll.add_child(side_rule)
	refs["side_rule"] = side_rule

	var side_text := LobbyTheme.make_label(font, "胜\n负\n已\n分", 13, Color(
		LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.48
	))
	side_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	side_text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	scroll.add_child(side_text)
	refs["side_text"] = side_text

	var seal := Panel.new()
	seal.name = "ResultSeal"
	seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	seal.add_theme_stylebox_override("panel", LobbyTheme.make_seal_style(58.0))
	scroll.add_child(seal)
	refs["seal"] = seal

	var seal_label := LobbyTheme.make_label(font, "胜", 24, LobbyTheme.PAPER)
	seal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	seal_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	seal.add_child(seal_label)
	refs["seal_label"] = seal_label

	var title := LobbyTheme.make_label(font, "", 64, LobbyTheme.INK)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_shadow_color", Color(0.16, 0.17, 0.13, 0.20))
	title.add_theme_constant_override("shadow_offset_x", 2)
	title.add_theme_constant_override("shadow_offset_y", 3)
	scroll.add_child(title)
	refs["title"] = title

	var divider := ColorRect.new()
	divider.name = "TitleRule"
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	divider.color = Color(LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, 0.62)
	scroll.add_child(divider)
	refs["divider"] = divider

	var divider_dot := Panel.new()
	divider_dot.name = "TitleRuleDot"
	divider_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dot_style := StyleBoxFlat.new()
	dot_style.bg_color = Color(LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, 0.82)
	dot_style.corner_radius_top_left = 1
	dot_style.corner_radius_top_right = 1
	dot_style.corner_radius_bottom_left = 1
	dot_style.corner_radius_bottom_right = 1
	divider_dot.add_theme_stylebox_override("panel", dot_style)
	divider_dot.rotation = deg_to_rad(45.0)
	scroll.add_child(divider_dot)
	refs["divider_dot"] = divider_dot

	var subtitle := LobbyTheme.make_label(font, "", 16, Color(
		LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.64
	))
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	scroll.add_child(subtitle)
	refs["subtitle"] = subtitle

	var status := LobbyTheme.make_label(font, "", 13, Color(
		LobbyTheme.SEAL_RED.r, LobbyTheme.SEAL_RED.g, LobbyTheme.SEAL_RED.b, 0.92
	))
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	scroll.add_child(status)
	refs["status"] = status

	var button_rule := ColorRect.new()
	button_rule.name = "ButtonRule"
	button_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button_rule.color = Color(LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, 0.26)
	scroll.add_child(button_rule)
	refs["button_rule"] = button_rule

	var rematch_button := LobbyTheme.make_flat_button(font)
	rematch_button.name = "RematchButton"
	rematch_button.text = "再 来 一 局"
	LobbyTheme.apply_action_style(rematch_button)
	_tint_button_border(rematch_button, Color(
		LobbyTheme.SEAL_RED.r, LobbyTheme.SEAL_RED.g, LobbyTheme.SEAL_RED.b, 0.48
	))
	rematch_button.add_theme_color_override(
		"font_color", Color(LobbyTheme.SEAL_RED.r, LobbyTheme.SEAL_RED.g, LobbyTheme.SEAL_RED.b, 0.92)
	)
	rematch_button.pressed.connect(func() -> void: host.rematch_pressed.emit())
	scroll.add_child(rematch_button)
	refs["rematch_button"] = rematch_button

	var return_button := LobbyTheme.make_flat_button(font)
	return_button.name = "ReturnButton"
	return_button.text = "返 回 大 厅"
	LobbyTheme.apply_action_style(return_button)
	_tint_button_border(return_button, Color(
		LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, 0.30
	))
	return_button.add_theme_color_override(
		"font_color", Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.68)
	)
	return_button.pressed.connect(func() -> void: host.return_pressed.emit())
	scroll.add_child(return_button)
	refs["return_button"] = return_button

	return refs


static func _tint_button_border(button: Button, color: Color) -> void:
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var style = button.get_theme_stylebox(state)
		if style is StyleBoxFlat:
			var copy := style.duplicate() as StyleBoxFlat
			copy.border_color = color
			button.add_theme_stylebox_override(state, copy)
