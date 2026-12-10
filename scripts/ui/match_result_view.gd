extends Control

## 对局结算层：一轴水墨立轴，胜/负/平 + 再来一局 + 返回大厅。
## 只做展示和按钮信号，不直接改对局状态；重赛由 main / turn flow 处理。

signal rematch_pressed()
signal return_pressed()

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")
const PAPER_SHADER := preload("res://shaders/settings_paper.gdshader")
const RESULT_INK_SHADER := preload("res://shaders/result_ink.gdshader")

const PANEL_WIDTH := 660.0
const PANEL_HEIGHT := 446.0

var _font: SystemFont
var _dim: ColorRect
var _scroll: Control
var _shadow: Panel
var _paper: ColorRect
var _frame_outer: Panel
var _frame_inner: Panel
var _top_roller: Panel
var _bottom_roller: Panel
var _roller_caps: Array[Panel] = []
var _watermark: Label
var _side_text: Label
var _side_rule: ColorRect
var _seal: Panel
var _seal_label: Label
var _title: Label
var _divider: ColorRect
var _divider_dot: Panel
var _subtitle: Label
var _status: Label
var _button_rule: ColorRect
var _rematch_button: Button
var _return_button: Button
var _showing := false
var _tween: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 3500
	_font = LobbyTheme.make_font()
	_build()
	visible = false


func _build() -> void:
	_dim = ColorRect.new()
	_dim.name = "InkVeil"
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.color = Color.WHITE
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	var veil_material := ShaderMaterial.new()
	veil_material.shader = RESULT_INK_SHADER
	veil_material.set_shader_parameter("strength", 0.92)
	_dim.material = veil_material
	add_child(_dim)

	_scroll = Control.new()
	_scroll.name = "HangingScroll"
	_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_scroll)

	_shadow = Panel.new()
	_shadow.name = "ScrollShadow"
	_shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shadow_style := StyleBoxFlat.new()
	shadow_style.bg_color = Color(0.024, 0.032, 0.026, 0.07)
	shadow_style.corner_radius_top_left = 2
	shadow_style.corner_radius_top_right = 2
	shadow_style.corner_radius_bottom_left = 2
	shadow_style.corner_radius_bottom_right = 2
	shadow_style.shadow_color = Color(0.012, 0.018, 0.014, 0.52)
	shadow_style.shadow_size = 34
	shadow_style.shadow_offset = Vector2(0, 16)
	_shadow.add_theme_stylebox_override("panel", shadow_style)
	_scroll.add_child(_shadow)

	_paper = ColorRect.new()
	_paper.name = "RicePaper"
	_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paper_material := ShaderMaterial.new()
	paper_material.shader = PAPER_SHADER
	paper_material.set_shader_parameter("wash_strength", 0.55)
	_paper.material = paper_material
	_scroll.add_child(_paper)

	_frame_outer = Panel.new()
	_frame_outer.name = "InkFrame"
	_frame_outer.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	_frame_outer.add_theme_stylebox_override("panel", outer_style)
	_scroll.add_child(_frame_outer)

	_frame_inner = Panel.new()
	_frame_inner.name = "GoldFrame"
	_frame_inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var inner_style := StyleBoxFlat.new()
	inner_style.bg_color = Color(0, 0, 0, 0)
	inner_style.border_color = Color(LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, 0.62)
	inner_style.border_width_left = 1
	inner_style.border_width_top = 1
	inner_style.border_width_right = 1
	inner_style.border_width_bottom = 1
	_frame_inner.add_theme_stylebox_override("panel", inner_style)
	_scroll.add_child(_frame_inner)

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

	_top_roller = Panel.new()
	_top_roller.name = "TopRoller"
	_top_roller.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_roller.add_theme_stylebox_override("panel", roller_style.duplicate())
	_scroll.add_child(_top_roller)

	_bottom_roller = Panel.new()
	_bottom_roller.name = "BottomRoller"
	_bottom_roller.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom_roller.add_theme_stylebox_override("panel", roller_style.duplicate())
	_scroll.add_child(_bottom_roller)

	var cap_style := StyleBoxFlat.new()
	cap_style.bg_color = Color(LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, 0.82)
	cap_style.corner_radius_top_left = 3
	cap_style.corner_radius_top_right = 3
	cap_style.corner_radius_bottom_left = 3
	cap_style.corner_radius_bottom_right = 3
	for i in 4:
		var cap := Panel.new()
		cap.name = "RollerCap%d" % i
		cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cap.add_theme_stylebox_override("panel", cap_style.duplicate())
		_scroll.add_child(cap)
		_roller_caps.append(cap)

	_watermark = LobbyTheme.make_label(_font, "胜", 280, Color(
		LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.045
	))
	_watermark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_watermark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_watermark.rotation = deg_to_rad(-8.0)
	_scroll.add_child(_watermark)

	_side_rule = ColorRect.new()
	_side_rule.name = "SideRule"
	_side_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_side_rule.color = Color(LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, 0.34)
	_scroll.add_child(_side_rule)

	_side_text = LobbyTheme.make_label(_font, "胜\n负\n已\n分", 13, Color(
		LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.48
	))
	_side_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_side_text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_scroll.add_child(_side_text)

	_seal = Panel.new()
	_seal.name = "ResultSeal"
	_seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_seal.add_theme_stylebox_override("panel", LobbyTheme.make_seal_style(58.0))
	_scroll.add_child(_seal)

	_seal_label = LobbyTheme.make_label(_font, "胜", 24, LobbyTheme.PAPER)
	_seal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_seal_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_seal.add_child(_seal_label)

	_title = LobbyTheme.make_label(_font, "", 64, LobbyTheme.INK)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.add_theme_color_override("font_shadow_color", Color(0.16, 0.17, 0.13, 0.20))
	_title.add_theme_constant_override("shadow_offset_x", 2)
	_title.add_theme_constant_override("shadow_offset_y", 3)
	_scroll.add_child(_title)

	_divider = ColorRect.new()
	_divider.name = "TitleRule"
	_divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_divider.color = Color(LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, 0.62)
	_scroll.add_child(_divider)

	_divider_dot = Panel.new()
	_divider_dot.name = "TitleRuleDot"
	_divider_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dot_style := StyleBoxFlat.new()
	dot_style.bg_color = Color(LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, 0.82)
	dot_style.corner_radius_top_left = 1
	dot_style.corner_radius_top_right = 1
	dot_style.corner_radius_bottom_left = 1
	dot_style.corner_radius_bottom_right = 1
	_divider_dot.add_theme_stylebox_override("panel", dot_style)
	_divider_dot.rotation = deg_to_rad(45.0)
	_scroll.add_child(_divider_dot)

	_subtitle = LobbyTheme.make_label(_font, "", 16, Color(
		LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.64
	))
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_scroll.add_child(_subtitle)

	_status = LobbyTheme.make_label(_font, "", 13, Color(
		LobbyTheme.SEAL_RED.r, LobbyTheme.SEAL_RED.g, LobbyTheme.SEAL_RED.b, 0.92
	))
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_scroll.add_child(_status)

	_button_rule = ColorRect.new()
	_button_rule.name = "ButtonRule"
	_button_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_button_rule.color = Color(LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, 0.26)
	_scroll.add_child(_button_rule)

	_rematch_button = LobbyTheme.make_flat_button(_font)
	_rematch_button.name = "RematchButton"
	_rematch_button.text = "再 来 一 局"
	LobbyTheme.apply_action_style(_rematch_button)
	_tint_button_border(_rematch_button, Color(
		LobbyTheme.SEAL_RED.r, LobbyTheme.SEAL_RED.g, LobbyTheme.SEAL_RED.b, 0.48
	))
	_rematch_button.add_theme_color_override(
		"font_color", Color(LobbyTheme.SEAL_RED.r, LobbyTheme.SEAL_RED.g, LobbyTheme.SEAL_RED.b, 0.92)
	)
	_rematch_button.pressed.connect(func() -> void: rematch_pressed.emit())
	_scroll.add_child(_rematch_button)

	_return_button = LobbyTheme.make_flat_button(_font)
	_return_button.name = "ReturnButton"
	_return_button.text = "返 回 大 厅"
	LobbyTheme.apply_action_style(_return_button)
	_tint_button_border(_return_button, Color(
		LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, 0.30
	))
	_return_button.add_theme_color_override(
		"font_color", Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.68)
	)
	_return_button.pressed.connect(func() -> void: return_pressed.emit())
	_scroll.add_child(_return_button)


func _tint_button_border(button: Button, color: Color) -> void:
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var style = button.get_theme_stylebox(state)
		if style is StyleBoxFlat:
			var copy := style.duplicate() as StyleBoxFlat
			copy.border_color = color
			button.add_theme_stylebox_override(state, copy)


func is_showing() -> bool:
	return _showing


func show_result(data: Dictionary) -> void:
	var winner := str(data.get("winner", ""))
	var online := bool(data.get("online", false))
	var local_side := str(data.get("local_side", "player"))
	var round_value := int(data.get("round", 1))
	var max_rounds := int(data.get("max_rounds", 30))
	var mark := _result_mark(winner, online, local_side)

	_title.text = _result_title(winner, online, local_side)
	_subtitle.text = _result_subtitle(winner, round_value, max_rounds)
	_watermark.text = mark
	_seal_label.text = mark
	_side_text.text = "胜\n负\n已\n分" if winner != "draw" else "胜\n负\n未\n分"
	_status.text = ""
	_rematch_button.text = "再 来 一 局"
	_rematch_button.disabled = false
	_showing = true
	visible = true
	_play_entrance()
	_rematch_button.grab_focus()


func hide_result() -> void:
	_showing = false
	visible = false
	_status.text = ""
	modulate.a = 1.0
	if is_instance_valid(_scroll):
		_scroll.scale = Vector2.ONE
	if is_instance_valid(_tween) and _tween.is_valid():
		_tween.kill()


func set_rematch_status(status: Dictionary) -> void:
	if not _showing:
		return
	if status.has("error"):
		_status.text = str(status.get("error", "重赛失败"))
		_rematch_button.disabled = false
		_rematch_button.text = "再 来 一 局"
		return

	var local_want := bool(status.get("local_want", false))
	var remote_want := bool(status.get("remote_want", false))
	_rematch_button.disabled = local_want
	_rematch_button.text = "已 准 备" if local_want else "再 来 一 局"
	if local_want and remote_want:
		_status.text = "双方已准备，正在开始…"
	elif local_want:
		_status.text = "已准备 · 等待对手"
	elif remote_want:
		_status.text = "对手已准备"
	else:
		_status.text = ""


func _play_entrance() -> void:
	modulate.a = 0.0
	_scroll.scale = Vector2(0.955, 0.955)
	_scroll.pivot_offset = _scroll.size * 0.5
	if is_instance_valid(_tween) and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.tween_property(self, "modulate:a", 1.0, 0.28) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_scroll, "scale", Vector2.ONE, 0.42) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _result_title(winner: String, online: bool, local_side: String) -> String:
	if winner == "draw":
		return "平 局"
	if online:
		return "你 胜 利" if winner == local_side else "你 败 北"
	if winner == "player":
		return "墨 庭 胜"
	if winner == "enemy":
		return "玉 庭 胜"
	return "对 局 结 束"


func _result_subtitle(winner: String, round_value: int, max_rounds: int) -> String:
	if winner == "draw":
		if round_value >= max_rounds:
			return "三十回合已尽"
		return "双方俱损"
	return "英雄陨落"


func _result_mark(winner: String, online: bool, local_side: String) -> String:
	if winner == "draw":
		return "和"
	if online:
		return "胜" if winner == local_side else "负"
	return "胜" if winner == "player" else "负"


func layout_for(screen_size: Vector2) -> void:
	if not is_instance_valid(_scroll):
		return
	var ui := clampf(minf(screen_size.x / 1600.0, screen_size.y / 1000.0), 0.62, 2.2)
	var panel_size := Vector2(
		minf(PANEL_WIDTH * ui, screen_size.x * 0.88),
		minf(PANEL_HEIGHT * ui, screen_size.y * 0.82)
	)
	var panel_w := panel_size.x
	var panel_h := panel_size.y

	_scroll.position = (screen_size - panel_size) * 0.5
	_scroll.size = panel_size
	_scroll.pivot_offset = panel_size * 0.5

	_shadow.position = Vector2.ZERO
	_shadow.size = panel_size
	_paper.position = Vector2.ZERO
	_paper.size = panel_size

	var inset := 10.0 * ui
	_frame_outer.position = Vector2(inset, inset)
	_frame_outer.size = panel_size - Vector2(inset, inset) * 2.0
	_frame_inner.position = Vector2(inset * 2.0, inset * 2.0)
	_frame_inner.size = panel_size - Vector2(inset * 4.0, inset * 4.0)

	var roller_w := panel_w + 40.0 * ui
	var roller_h := 13.0 * ui
	_top_roller.position = Vector2(-20.0 * ui, -19.0 * ui)
	_top_roller.size = Vector2(roller_w, roller_h)
	_bottom_roller.position = Vector2(-20.0 * ui, panel_h + 6.0 * ui)
	_bottom_roller.size = Vector2(roller_w, roller_h)

	var cap_size := Vector2(5.0 * ui, 21.0 * ui)
	var cap_y := [-23.0 * ui, panel_h + 2.0 * ui]
	for i in _roller_caps.size():
		var cap := _roller_caps[i]
		var cap_row := 0 if i < 2 else 1
		cap.size = cap_size
		cap.position = Vector2(
			-22.0 * ui if i % 2 == 0 else panel_w + 17.0 * ui,
			cap_y[cap_row]
		)

	_watermark.position = Vector2(-10.0 * ui, 12.0 * ui)
	_watermark.size = Vector2(panel_w + 20.0 * ui, panel_h * 0.58)
	_watermark.pivot_offset = _watermark.size * 0.5
	_watermark.add_theme_font_size_override(
		"font_size", maxi(1, int(round(minf(300.0 * ui, panel_h * 0.56))))
	)

	_side_rule.position = Vector2(54.0 * ui, panel_h * 0.12)
	_side_rule.size = Vector2(1.0 * ui, panel_h * 0.34)
	_side_text.position = Vector2(22.0 * ui, panel_h * 0.12)
	_side_text.size = Vector2(28.0 * ui, panel_h * 0.34)
	_side_text.add_theme_font_size_override(
		"font_size", maxi(1, int(round(13.0 * ui)))
	)

	var seal_size := 58.0 * ui
	_seal.position = Vector2(panel_w - seal_size - 32.0 * ui, panel_h * 0.105)
	_seal.size = Vector2(seal_size, seal_size)
	_seal.pivot_offset = Vector2(seal_size, seal_size) * 0.5
	_seal.rotation = deg_to_rad(-5.0)
	_seal_label.position = Vector2.ZERO
	_seal_label.size = _seal.size
	_seal_label.add_theme_font_size_override(
		"font_size", maxi(1, int(round(24.0 * ui)))
	)

	_title.position = Vector2(70.0 * ui, panel_h * 0.065)
	_title.size = Vector2(
		panel_w - 70.0 * ui - seal_size - 42.0 * ui,
		panel_h * 0.22
	)
	_title.add_theme_font_size_override(
		"font_size", maxi(1, int(round(minf(64.0 * ui, panel_h * 0.17))))
	)

	var rule_w := minf(220.0 * ui, panel_w * 0.42)
	_divider.position = Vector2((panel_w - rule_w) * 0.5, panel_h * 0.335)
	_divider.size = Vector2(rule_w, 1.0 * ui)
	_divider_dot.size = Vector2(7.0 * ui, 7.0 * ui)
	_divider_dot.pivot_offset = _divider_dot.size * 0.5
	_divider_dot.position = Vector2(
		panel_w * 0.5 - _divider_dot.size.x * 0.5,
		panel_h * 0.335 - _divider_dot.size.y * 0.5 + 0.5 * ui
	)

	_subtitle.position = Vector2(0.0, panel_h * 0.365)
	_subtitle.size = Vector2(panel_w, panel_h * 0.065)
	_subtitle.add_theme_font_size_override(
		"font_size", maxi(1, int(round(16.0 * ui)))
	)

	_status.position = Vector2(0.0, panel_h * 0.435)
	_status.size = Vector2(panel_w, panel_h * 0.06)
	_status.add_theme_font_size_override(
		"font_size", maxi(1, int(round(13.0 * ui)))
	)

	var button_w := 190.0 * ui
	var button_h := clampf(44.0 * ui, 34.0, 64.0)
	var gap := 20.0 * ui
	_button_rule.position = Vector2(
		(panel_w - minf(300.0 * ui, panel_w * 0.5)) * 0.5,
		panel_h * 0.715
	)
	_button_rule.size = Vector2(minf(300.0 * ui, panel_w * 0.5), 1.0 * ui)

	var buttons_y := panel_h * 0.775
	_rematch_button.position = Vector2(panel_w * 0.5 - button_w - gap * 0.5, buttons_y)
	_rematch_button.size = Vector2(button_w, button_h)
	_rematch_button.add_theme_font_size_override(
		"font_size", maxi(1, int(round(15.0 * ui)))
	)

	_return_button.position = Vector2(panel_w * 0.5 + gap * 0.5, buttons_y)
	_return_button.size = Vector2(button_w, button_h)
	_return_button.add_theme_font_size_override(
		"font_size", maxi(1, int(round(15.0 * ui)))
	)
