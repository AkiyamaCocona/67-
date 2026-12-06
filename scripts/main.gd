extends Control

const BACKGROUND_SHADER := preload("res://shaders/ink_background.gdshader")
const BOARD_SCRIPT := preload("res://scripts/board.gd")
const SETTINGS_PAPER_SHADER := preload("res://shaders/settings_paper.gdshader")
const ONLINE_STATUS_SCRIPT := preload("res://scenes/match/online_match_status.gd")
const LOCAL_TURN_FLOW_SCRIPT := preload("res://scripts/match/local_turn_flow.gd")
const ONLINE_TURN_FLOW_SCRIPT := preload("res://scripts/match/online_turn_flow.gd")
const LOBBY_SCENE := "res://scenes/lobby/Lobby.tscn"

const INK := Color("#242b24")
const INK_SOFT := Color("#3f493f")
const GOLD := Color("#b8975d")
const SEAL_RED := Color("#a64230")

var _background: ColorRect
var _board: Control
var _left_group: Control
var _right_group: Control
var _hint: Label
var _lobby_button: Button

var _title_char_a: Label
var _title_char_b: Label
var _subtitle: Label
var _poem: Label
var _right_text: Label
var _seal_panel: Panel
var _seal_label: Label
var _title_rule: ColorRect
var _title_rule_dot: Panel
var _right_mark: Panel
var _kai_font: SystemFont
var _did_select := false

const REFERENCE_BOARD_SIZE := 783.0

# Board display variants.  The order mirrors board.gd's Style enum.
const BOARD_STYLES := [
	{"label": "墨 框", "width": 0.640, "height": 0.940},
	{"label": "素 面", "width": 0.720, "height": 0.960},
	{"label": "敦 煌", "width": 0.655, "height": 0.940},
	{"label": "墨 莲", "width": 0.700, "height": 0.950},
	{"label": "厚 涂", "width": 0.655, "height": 0.940},
	{"label": "净 涂", "width": 0.760, "height": 0.985},
]

var _style_items: Array = []
# 进入游戏默认使用「净涂」(SPLASH_CLEAN)。
var _style_index := 5
var _style_tween: Tween
var _scale_tween: Tween
var _entrance_tween: Tween

# ESC settings overlay (classical ink-wash dialog), built procedurally
# over a rice-paper + ink-wash shader ground.
var _settings_layer: Control
var _settings_dim: ColorRect
var _settings_panel: Panel
var _settings_paper: ColorRect
var _settings_inner: Panel
var _settings_title: Label
var _settings_subtitle: Label
var _settings_rule: ColorRect
var _settings_rule_dot: Panel
var _settings_seal: Panel
var _settings_seal_label: Label
var _settings_section: Label
var _settings_footer: Label
var _settings_quit_button: Button
var _settings_open := false
var _settings_tween: Tween

var _net = null
var _online := false
var _local_turn_flow = null
var _online_turn_flow = null
var _online_status: Control
var _online_leaving := false
var _peer_left_pending := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_fonts()
	_build_background()
	_build_board()
	_board.set_style(_style_index)
	_build_left_ornament()
	_build_right_ornament()
	_build_hint()
	_build_settings()
	_build_lobby_button()

	_net = get_node_or_null("/root/NetSession")
	if _net != null and _net.is_online() and bool(_net.match_running):
		_setup_online()
	else:
		_build_local_turn_flow()

	resized.connect(_layout)
	_layout()
	_play_entrance()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			_toggle_settings()
			get_viewport().set_input_as_handled()
			return
		if _settings_open:
			return
		if event.keycode == KEY_F10:
			_return_to_lobby()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_F11:
			var mode := DisplayServer.window_get_mode()
			if mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			else:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_B:
			_set_board_style(_style_index + 1)
			get_viewport().set_input_as_handled()


func _build_fonts() -> void:
	_kai_font = SystemFont.new()
	_kai_font.font_names = PackedStringArray(["KaiTi", "STKaiti", "楷体", "Microsoft YaHei UI", "Microsoft YaHei", "SimSun"])
	_kai_font.font_weight = 500
	_kai_font.allow_system_fallback = true


func _build_background() -> void:
	_background = ColorRect.new()
	_background.name = "InkPaperBackground"
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var material := ShaderMaterial.new()
	material.shader = BACKGROUND_SHADER
	_background.material = material
	add_child(_background)


func _build_board() -> void:
	_board = BOARD_SCRIPT.new()
	_board.name = "JadeBoard"
	_board.modulate = Color(1, 1, 1, 0)
	_board.tile_selected.connect(_on_tile_selected)
	add_child(_board)


func _build_left_ornament() -> void:
	_left_group = Control.new()
	_left_group.name = "Calligraphy"
	_left_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left_group.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_left_group.modulate = Color(1, 1, 1, 0)
	add_child(_left_group)

	_title_char_a = _make_chinese_label("玉", 66, INK)
	_title_char_a.position = Vector2(0, 0)
	_title_char_a.size = Vector2(86, 82)
	_left_group.add_child(_title_char_a)

	_title_char_b = _make_chinese_label("弈", 66, INK)
	_title_char_b.position = Vector2(0, 65)
	_title_char_b.size = Vector2(86, 82)
	_left_group.add_child(_title_char_b)

	_title_rule = ColorRect.new()
	_title_rule.position = Vector2(6, 151)
	_title_rule.size = Vector2(132, 1)
	_title_rule.color = Color(GOLD.r, GOLD.g, GOLD.b, 0.46)
	_title_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left_group.add_child(_title_rule)

	_title_rule_dot = Panel.new()
	_title_rule_dot.position = Vector2(139, 147)
	_title_rule_dot.size = Vector2(8, 8)
	_title_rule_dot.rotation = PI * 0.25
	_title_rule_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dot_style := StyleBoxFlat.new()
	dot_style.bg_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.75)
	dot_style.corner_radius_top_left = 1
	dot_style.corner_radius_top_right = 1
	dot_style.corner_radius_bottom_left = 1
	dot_style.corner_radius_bottom_right = 1
	_title_rule_dot.add_theme_stylebox_override("panel", dot_style)
	_left_group.add_child(_title_rule_dot)

	_subtitle = _make_chinese_label("墨 玉 棋 局", 18, INK_SOFT)
	_subtitle.position = Vector2(4, 163)
	_subtitle.size = Vector2(220, 28)
	_left_group.add_child(_subtitle)

	_seal_panel = Panel.new()
	_seal_panel.position = Vector2(4, 207)
	_seal_panel.size = Vector2(43, 43)
	_seal_panel.pivot_offset = _seal_panel.size * 0.5
	_seal_panel.rotation = -0.045
	_seal_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var seal_style := StyleBoxFlat.new()
	seal_style.bg_color = SEAL_RED
	seal_style.border_color = Color(0.480, 0.160, 0.110, 0.85)
	seal_style.border_width_left = 1
	seal_style.border_width_top = 1
	seal_style.border_width_right = 1
	seal_style.border_width_bottom = 1
	seal_style.corner_radius_top_left = 2
	seal_style.corner_radius_top_right = 2
	seal_style.corner_radius_bottom_left = 2
	seal_style.corner_radius_bottom_right = 2
	_seal_panel.add_theme_stylebox_override("panel", seal_style)
	_left_group.add_child(_seal_panel)

	_seal_label = _make_chinese_label("弈", 25, Color(0.955, 0.890, 0.770))
	_seal_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_seal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_seal_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_seal_panel.add_child(_seal_label)

	_poem = _make_chinese_label("一\n局\n山\n河", 17, Color(INK.r, INK.g, INK.b, 0.54))
	_poem.position = Vector2(74, 207)
	_poem.size = Vector2(28, 150)
	_poem.add_theme_constant_override("line_spacing", 7)
	_left_group.add_child(_poem)

	_update_theme_text()


func _build_right_ornament() -> void:
	_right_group = Control.new()
	_right_group.name = "RightMark"
	_right_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_right_group.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_right_group.modulate = Color(1, 1, 1, 0)
	add_child(_right_group)

	_right_text = _make_chinese_label("八\n八\n之\n局", 15, Color(INK.r, INK.g, INK.b, 0.40))
	_right_text.size = Vector2(28, 112)
	_right_text.add_theme_constant_override("line_spacing", 8)
	_right_group.add_child(_right_text)

	var mark := Panel.new()
	mark.position = Vector2(8, 126)
	mark.size = Vector2(7, 7)
	mark.rotation = PI * 0.25
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mark_style := StyleBoxFlat.new()
	mark_style.bg_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.60)
	mark.add_theme_stylebox_override("panel", mark_style)
	_right_group.add_child(mark)
	_right_mark = mark


func _build_hint() -> void:
	_hint = _make_chinese_label("点 击 棋 子\nE S C   设 置", 12, Color(INK.r, INK.g, INK.b, 0.46))
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_hint.add_theme_constant_override("line_spacing", 4)
	_hint.modulate = Color(1, 1, 1, 0)
	_left_group.add_child(_hint)


func _build_lobby_button() -> void:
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

	_lobby_button = Button.new()
	_lobby_button.name = "ReturnToLobby"
	_lobby_button.text = "返 回 大 厅   F 1 0"
	_lobby_button.flat = true
	_lobby_button.focus_mode = Control.FOCUS_NONE
	_lobby_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_lobby_button.add_theme_font_override("font", _kai_font)
	_lobby_button.add_theme_color_override("font_color", Color(INK.r, INK.g, INK.b, 0.58))
	_lobby_button.add_theme_color_override("font_hover_color", GOLD.darkened(0.18))
	_lobby_button.add_theme_color_override("font_pressed_color", INK)
	_lobby_button.add_theme_stylebox_override("normal", empty)
	_lobby_button.add_theme_stylebox_override("hover", hover)
	_lobby_button.add_theme_stylebox_override("pressed", pressed)
	_lobby_button.add_theme_stylebox_override("focus", empty)
	_lobby_button.pressed.connect(_return_to_lobby)
	_lobby_button.z_index = 30
	add_child(_lobby_button)


func _build_settings() -> void:
	_settings_layer = Control.new()
	_settings_layer.name = "SettingsOverlay"
	_settings_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_settings_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	_settings_layer.visible = false
	_settings_layer.z_index = 4000
	add_child(_settings_layer)

	_settings_dim = ColorRect.new()
	_settings_dim.name = "InkDim"
	_settings_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_settings_dim.color = Color(0.040, 0.050, 0.040, 0.0)
	_settings_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_settings_dim.gui_input.connect(_on_settings_dim_input)
	_settings_layer.add_child(_settings_dim)

	_settings_panel = Panel.new()
	_settings_panel.name = "SettingsPanel"
	_settings_panel.mouse_filter = Control.MOUSE_FILTER_STOP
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
	_settings_panel.add_theme_stylebox_override("panel", panel_style)
	_settings_layer.add_child(_settings_panel)

	# Rice-paper + ink-wash ground, drawn behind the gold frame and content.
	_settings_paper = ColorRect.new()
	_settings_paper.name = "InkWashPaper"
	_settings_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paper_material := ShaderMaterial.new()
	paper_material.shader = SETTINGS_PAPER_SHADER
	paper_material.set_shader_parameter("paper_color", Color("#f3ecd7"))
	paper_material.set_shader_parameter("paper_shadow", Color("#e0d4b8"))
	paper_material.set_shader_parameter("ink_color", Color("#2a2f28"))
	paper_material.set_shader_parameter("wash_strength", 0.85)
	_settings_paper.material = paper_material
	_settings_panel.add_child(_settings_paper)

	_settings_inner = Panel.new()
	_settings_inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var inner_style := StyleBoxFlat.new()
	inner_style.bg_color = Color(0, 0, 0, 0)
	inner_style.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.52)
	inner_style.border_width_left = 1
	inner_style.border_width_top = 1
	inner_style.border_width_right = 1
	inner_style.border_width_bottom = 1
	inner_style.corner_radius_top_left = 1
	inner_style.corner_radius_top_right = 1
	inner_style.corner_radius_bottom_left = 1
	inner_style.corner_radius_bottom_right = 1
	_settings_inner.add_theme_stylebox_override("panel", inner_style)
	_settings_panel.add_child(_settings_inner)

	_settings_title = _make_chinese_label("设  置", 34, INK)
	_settings_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_settings_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_settings_panel.add_child(_settings_title)

	_settings_subtitle = _make_chinese_label("棋 局 设 置", 13, Color(INK.r, INK.g, INK.b, 0.55))
	_settings_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_settings_subtitle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_settings_panel.add_child(_settings_subtitle)

	_settings_rule = ColorRect.new()
	_settings_rule.color = Color(GOLD.r, GOLD.g, GOLD.b, 0.50)
	_settings_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_settings_panel.add_child(_settings_rule)

	_settings_rule_dot = Panel.new()
	_settings_rule_dot.rotation = PI * 0.25
	_settings_rule_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dot_style := StyleBoxFlat.new()
	dot_style.bg_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.72)
	dot_style.corner_radius_top_left = 1
	dot_style.corner_radius_top_right = 1
	dot_style.corner_radius_bottom_left = 1
	dot_style.corner_radius_bottom_right = 1
	_settings_rule_dot.add_theme_stylebox_override("panel", dot_style)
	_settings_panel.add_child(_settings_rule_dot)

	_settings_seal = Panel.new()
	_settings_seal.rotation = -0.05
	_settings_seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var seal_style := StyleBoxFlat.new()
	seal_style.bg_color = SEAL_RED
	seal_style.border_color = Color(0.480, 0.160, 0.110, 0.85)
	seal_style.border_width_left = 1
	seal_style.border_width_top = 1
	seal_style.border_width_right = 1
	seal_style.border_width_bottom = 1
	seal_style.corner_radius_top_left = 2
	seal_style.corner_radius_top_right = 2
	seal_style.corner_radius_bottom_left = 2
	seal_style.corner_radius_bottom_right = 2
	_settings_seal.add_theme_stylebox_override("panel", seal_style)
	_settings_panel.add_child(_settings_seal)

	_settings_seal_label = _make_chinese_label("弈", 25, Color(0.955, 0.890, 0.770))
	_settings_seal_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_settings_seal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_settings_seal_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_settings_seal.add_child(_settings_seal_label)

	_settings_section = _make_chinese_label("盘 面 样 式", 13, Color(0.420, 0.310, 0.180, 0.95))
	_settings_section.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_settings_panel.add_child(_settings_section)

	var empty := StyleBoxEmpty.new()
	var hover_box := StyleBoxFlat.new()
	hover_box.bg_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.10)
	hover_box.corner_radius_top_left = 2
	hover_box.corner_radius_top_right = 2
	hover_box.corner_radius_bottom_left = 2
	hover_box.corner_radius_bottom_right = 2
	var pressed_box := StyleBoxFlat.new()
	pressed_box.bg_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.16)
	pressed_box.corner_radius_top_left = 2
	pressed_box.corner_radius_top_right = 2
	pressed_box.corner_radius_bottom_left = 2
	pressed_box.corner_radius_bottom_right = 2
	for i in BOARD_STYLES.size():
		var button := Button.new()
		button.name = "Style%d" % i
		button.text = String(BOARD_STYLES[i]["label"])
		button.flat = true
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.add_theme_font_override("font", _kai_font)
		button.add_theme_stylebox_override("normal", empty)
		button.add_theme_stylebox_override("hover", hover_box)
		button.add_theme_stylebox_override("pressed", pressed_box)
		button.add_theme_stylebox_override("focus", empty)
		button.add_theme_stylebox_override("disabled", empty)
		button.pressed.connect(_set_board_style.bind(i))
		_settings_panel.add_child(button)

		var underline := ColorRect.new()
		underline.color = Color(GOLD.r, GOLD.g, GOLD.b, 0.90)
		underline.mouse_filter = Control.MOUSE_FILTER_IGNORE
		underline.visible = false
		_settings_panel.add_child(underline)

		_style_items.append([button, underline])

	_settings_footer = _make_chinese_label("E S C   关 闭      ·      点 击 样 式 实 时 切 换", 11,
		Color(INK.r, INK.g, INK.b, 0.45))
	_settings_footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_settings_footer.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_settings_panel.add_child(_settings_footer)

	var quit_hover := StyleBoxFlat.new()
	quit_hover.bg_color = Color(SEAL_RED.r, SEAL_RED.g, SEAL_RED.b, 0.10)
	quit_hover.corner_radius_top_left = 2
	quit_hover.corner_radius_top_right = 2
	quit_hover.corner_radius_bottom_left = 2
	quit_hover.corner_radius_bottom_right = 2
	var quit_pressed := StyleBoxFlat.new()
	quit_pressed.bg_color = Color(SEAL_RED.r, SEAL_RED.g, SEAL_RED.b, 0.18)
	quit_pressed.corner_radius_top_left = 2
	quit_pressed.corner_radius_top_right = 2
	quit_pressed.corner_radius_bottom_left = 2
	quit_pressed.corner_radius_bottom_right = 2
	_settings_quit_button = Button.new()
	_settings_quit_button.name = "QuitButton"
	_settings_quit_button.text = "退 出 游 戏"
	_settings_quit_button.flat = true
	_settings_quit_button.focus_mode = Control.FOCUS_NONE
	_settings_quit_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_settings_quit_button.add_theme_font_override("font", _kai_font)
	_settings_quit_button.add_theme_color_override("font_color", Color(SEAL_RED.r, SEAL_RED.g, SEAL_RED.b, 0.88))
	_settings_quit_button.add_theme_color_override("font_hover_color", SEAL_RED)
	_settings_quit_button.add_theme_color_override("font_pressed_color", SEAL_RED)
	_settings_quit_button.add_theme_stylebox_override("normal", empty)
	_settings_quit_button.add_theme_stylebox_override("hover", quit_hover)
	_settings_quit_button.add_theme_stylebox_override("pressed", quit_pressed)
	_settings_quit_button.add_theme_stylebox_override("focus", empty)
	_settings_quit_button.add_theme_stylebox_override("disabled", empty)
	_settings_quit_button.pressed.connect(_on_quit_pressed)
	_settings_panel.add_child(_settings_quit_button)

	_update_style_buttons()


func _make_chinese_label(text_value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text_value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", _kai_font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0.92, 0.87, 0.73, 0.16))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	return label


func _layout() -> void:
	if not is_instance_valid(_board):
		return
	var s := size
	if s.x < 2.0 or s.y < 2.0:
		return

	# The board is height-led and hugs the left edge of the screen; the
	# calligraphy column moves to its right, and the small seal mark is pinned
	# to the far right.  The bare variant has no border band, so it can claim
	# more of the canvas.
	var style_cfg: Dictionary = BOARD_STYLES[_style_index]
	var board_size := clampf(
		minf(s.x * float(style_cfg["width"]), s.y * float(style_cfg["height"])),
		360.0,
		4000.0
	)
	# Left gap matches the top/bottom gaps so the board sits flush in the
	# corner instead of floating with a wider margin on the left.
	var board_y := (s.y - board_size) * 0.5 - s.y * 0.002
	var board_x := maxf(board_y, 0.0)
	_board.size = Vector2(board_size, board_size)
	_board.position = Vector2(board_x, board_y)
	_board.pivot_offset = _board.size * 0.5

	# Scale the peripheral art direction together with the board.  This keeps
	# the composition identical at 900p, 1080p, 1440p and 4K instead of making
	# the calligraphy look smaller as the display grows.
	var ui := clampf(board_size / REFERENCE_BOARD_SIZE, 0.72, 2.8)

	_title_char_a.position = Vector2(0, 0) * ui
	_title_char_a.size = Vector2(86, 82) * ui
	_set_label_size(_title_char_a, 66, ui)

	_title_char_b.position = Vector2(0, 65) * ui
	_title_char_b.size = Vector2(86, 82) * ui
	_set_label_size(_title_char_b, 66, ui)

	_title_rule.position = Vector2(6, 151) * ui
	_title_rule.size = Vector2(132 * ui, maxf(1.0, ui))
	_title_rule_dot.position = Vector2(139, 147) * ui
	_title_rule_dot.size = Vector2(8, 8) * ui

	_subtitle.position = Vector2(4, 163) * ui
	_subtitle.size = Vector2(220, 28) * ui
	_set_label_size(_subtitle, 18, ui)

	_seal_panel.position = Vector2(4, 207) * ui
	_seal_panel.size = Vector2(43, 43) * ui
	_seal_panel.pivot_offset = _seal_panel.size * 0.5
	_set_label_size(_seal_label, 25, ui)

	_poem.position = Vector2(74, 207) * ui
	_poem.size = Vector2(28, 150) * ui
	_set_label_size(_poem, 17, ui)
	_poem.add_theme_constant_override("line_spacing", maxi(1, int(round(7.0 * ui))))

	var free_space := s.x - (board_x + board_size)
	var left_col_gap := clampf(free_space * 0.16, 18.0, 90.0)
	var left_col_x := board_x + board_size + left_col_gap
	_left_group.visible = s.x - left_col_x > 200.0 * ui
	if _left_group.visible:
		_left_group.position = Vector2(left_col_x, board_y + 32.0 * ui)

	_right_text.size = Vector2(28, 112) * ui
	_set_label_size(_right_text, 15, ui)
	_right_text.add_theme_constant_override("line_spacing", maxi(1, int(round(8.0 * ui))))
	_right_mark.position = Vector2(8, 126) * ui
	_right_mark.size = Vector2(7, 7) * ui

	var right_space := s.x - (left_col_x + 220.0 * ui)
	_right_group.visible = _left_group.visible and right_space > 44.0 + 28.0 * ui + 10.0
	if _right_group.visible:
		_right_group.position = Vector2(s.x - 32.0 - 28.0 * ui, board_y + 90.0 * ui)

	_hint.position = Vector2(4, 366) * ui
	_hint.size = Vector2(190, 72) * ui
	_set_label_size(_hint, 12, ui)
	_hint.add_theme_constant_override("line_spacing", maxi(1, int(round(4.0 * ui))))

	if is_instance_valid(_lobby_button):
		var lobby_x := s.x - 200.0 * ui - 28.0
		if is_instance_valid(_local_turn_flow):
			lobby_x -= LOCAL_TURN_FLOW_SCRIPT.RESERVED_WIDTH * ui
		elif is_instance_valid(_online_turn_flow):
			lobby_x -= ONLINE_TURN_FLOW_SCRIPT.RESERVED_WIDTH * ui
		_lobby_button.position = Vector2(lobby_x, 22.0 * ui)
		_lobby_button.size = Vector2(200.0 * ui, 40.0 * ui)
		_lobby_button.add_theme_font_size_override("font_size", maxi(1, int(round(13.0 * ui))))

	if is_instance_valid(_local_turn_flow):
		_local_turn_flow.layout_for(s)

	if is_instance_valid(_online_turn_flow):
		_online_turn_flow.layout_for(s)

	if is_instance_valid(_online_status):
		_online_status.layout_for(s)

	_layout_settings()


func _layout_settings() -> void:
	if not is_instance_valid(_settings_panel):
		return
	var s := size
	if s.x < 2.0 or s.y < 2.0:
		return

	var ui := clampf(minf(s.x / 1600.0, s.y / 1000.0), 0.62, 2.2)
	var panel_w := clampf(470.0 * ui, 320.0, maxf(320.0, s.x - 36.0))
	var panel_h := clampf(560.0 * ui, 360.0, maxf(360.0, s.y - 36.0))
	_settings_panel.size = Vector2(panel_w, panel_h)
	_settings_panel.position = (s - _settings_panel.size) * 0.5
	_settings_panel.pivot_offset = _settings_panel.size * 0.5

	var paper_inset := maxf(1.0, 1.0 * ui)
	_settings_paper.position = Vector2(paper_inset, paper_inset)
	_settings_paper.size = _settings_panel.size - Vector2(paper_inset * 2.0, paper_inset * 2.0)

	var margin := 34.0 * ui
	var inner_pad := 11.0 * ui
	_settings_inner.position = Vector2(inner_pad, inner_pad)
	_settings_inner.size = _settings_panel.size - Vector2(inner_pad * 2.0, inner_pad * 2.0)

	var title_h := 44.0 * ui
	var sub_h := 22.0 * ui
	var y := 28.0 * ui

	_settings_title.position = Vector2(0.0, y)
	_settings_title.size = Vector2(panel_w, title_h)
	_set_label_size(_settings_title, 34, ui)

	y += title_h - 2.0 * ui
	_settings_subtitle.position = Vector2(0.0, y)
	_settings_subtitle.size = Vector2(panel_w, sub_h)
	_set_label_size(_settings_subtitle, 13, ui)

	y += sub_h + 12.0 * ui
	var rule_w := panel_w * 0.34
	_settings_rule.position = Vector2((panel_w - rule_w) * 0.5, y)
	_settings_rule.size = Vector2(rule_w, maxf(1.0, 1.1 * ui))
	_settings_rule_dot.position = Vector2((panel_w + rule_w) * 0.5 + 5.0 * ui, y - 3.0 * ui)
	_settings_rule_dot.size = Vector2(7.0, 7.0) * ui

	var seal_size := 44.0 * ui
	_settings_seal.size = Vector2(seal_size, seal_size)
	_settings_seal.pivot_offset = _settings_seal.size * 0.5
	_settings_seal.position = Vector2(panel_w - margin - seal_size + 8.0 * ui, 26.0 * ui)
	_set_label_size(_settings_seal_label, 25, ui)

	y += 26.0 * ui
	_settings_section.position = Vector2(margin, y)
	_settings_section.size = Vector2(panel_w - margin * 2.0, 22.0 * ui)
	_set_label_size(_settings_section, 13, ui)

	y += 22.0 * ui + 8.0 * ui
	var row_h := 40.0 * ui
	var row_gap := 5.0 * ui
	var row_x := margin
	var row_w := panel_w - margin * 2.0
	for i in _style_items.size():
		var button: Button = _style_items[i][0]
		var underline: ColorRect = _style_items[i][1]
		var top := y + i * (row_h + row_gap)
		button.position = Vector2(row_x, top)
		button.size = Vector2(row_w, row_h)
		button.add_theme_font_size_override("font_size", maxi(1, int(round(18.0 * ui))))
		var line_h := maxf(1.0, 1.4 * ui)
		underline.position = Vector2(row_x + row_w * 0.30, top + row_h - line_h - 2.0 * ui)
		underline.size = Vector2(row_w * 0.40, line_h)

	var footer_h := 20.0 * ui
	_settings_footer.position = Vector2(0.0, panel_h - margin - footer_h + 2.0 * ui)
	_settings_footer.size = Vector2(panel_w, footer_h)
	_set_label_size(_settings_footer, 11, ui)

	var quit_h := 34.0 * ui
	var quit_w := minf(row_w, 220.0 * ui)
	_settings_quit_button.position = Vector2((panel_w - quit_w) * 0.5, _settings_footer.position.y - quit_h - 10.0 * ui)
	_settings_quit_button.size = Vector2(quit_w, quit_h)
	_settings_quit_button.add_theme_font_size_override("font_size", maxi(1, int(round(15.0 * ui))))


func _toggle_settings() -> void:
	if _settings_open:
		_close_settings()
	else:
		_open_settings()


func _open_settings() -> void:
	if _settings_open:
		return
	_settings_open = true
	_finish_entrance()
	_layout_settings()
	_settings_layer.visible = true
	_settings_dim.color = Color(0.040, 0.050, 0.040, 0.0)
	_settings_panel.modulate = Color(1, 1, 1, 0)
	_settings_panel.scale = Vector2(0.965, 0.965)
	_settings_panel.pivot_offset = _settings_panel.size * 0.5

	if is_instance_valid(_settings_tween) and _settings_tween.is_valid():
		_settings_tween.kill()
	_settings_tween = create_tween()
	_settings_tween.tween_property(_settings_panel, "modulate:a", 1.0, 0.20) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_settings_tween.parallel().tween_property(_settings_dim, "color:a", 0.46, 0.22) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_settings_tween.parallel().tween_property(_settings_panel, "scale", Vector2.ONE, 0.30) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _close_settings() -> void:
	if not _settings_open:
		return
	_settings_open = false
	if is_instance_valid(_settings_tween) and _settings_tween.is_valid():
		_settings_tween.kill()
	_settings_tween = create_tween()
	_settings_tween.tween_property(_settings_panel, "modulate:a", 0.0, 0.16) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_settings_tween.parallel().tween_property(_settings_dim, "color:a", 0.0, 0.18) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_settings_tween.parallel().tween_property(_settings_panel, "scale", Vector2(0.97, 0.97), 0.20) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_settings_tween.tween_callback(_hide_settings)


func _hide_settings() -> void:
	_settings_layer.visible = false


func _on_settings_dim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_close_settings()


func _on_quit_pressed() -> void:
	_finish_entrance()
	get_tree().quit()


func _return_to_lobby() -> void:
	_finish_entrance()
	if _online:
		_leave_online_to_lobby()
		return
	get_tree().change_scene_to_file(LOBBY_SCENE)


# ---------------------------------------------------------------------------
# Local turn flow
# ---------------------------------------------------------------------------

func _build_local_turn_flow() -> void:
	_local_turn_flow = LOCAL_TURN_FLOW_SCRIPT.new()
	_local_turn_flow.name = "LocalTurnFlow"
	add_child(_local_turn_flow)
	if not _local_turn_flow.setup(_board):
		push_warning("[main] local turn flow setup failed; board stays display-only")


# ---------------------------------------------------------------------------
# Online session
# ---------------------------------------------------------------------------

func is_online_match() -> bool:
	return _online


func _setup_online() -> void:
	_online = true
	var is_host := bool(_net.is_host())
	# 在线客机 180° 旋转显示，让己方在下方；单机/热座保持不翻转。
	_board.set_board_flip(str(_net.local_side) == "enemy")
	# 命令/快照同步尚未接入，先锁定本地操作，避免两端棋盘各自变化。
	_board.set_locked(true)
	_lobby_button.text = "离 开 对 局   F 1 0"

	_online_status = ONLINE_STATUS_SCRIPT.new()
	_online_status.name = "OnlineStatus"
	add_child(_online_status)
	_online_status.set_info({
		"local_name": str(_net.player_name),
		"remote_name": str(_net.remote_name) if str(_net.remote_name) != "" else "对手",
		"is_host": is_host,
		"local_side": str(_net.local_side),
		"mode_text": str(_net.mode_label()),
		"match_id": str(_net.match_id),
	})

	_online_turn_flow = ONLINE_TURN_FLOW_SCRIPT.new()
	_online_turn_flow.name = "OnlineTurnFlow"
	add_child(_online_turn_flow)
	if not _online_turn_flow.setup(_board):
		push_warning("[main] online turn flow setup failed")

	_net.peer_left.connect(_on_online_peer_left)
	_net.session_ended.connect(_on_online_session_ended)


func _leave_online_to_lobby() -> void:
	if _online_leaving:
		return
	_online_leaving = true
	if _net != null:
		_net.leave_session()
	get_tree().change_scene_to_file(LOBBY_SCENE)


func _on_online_peer_left(reason: String) -> void:
	if _online_leaving or _peer_left_pending:
		return
	_peer_left_pending = true
	if is_instance_valid(_online_status):
		_online_status.show_banner("%s · 2 秒后返回大厅" % reason)
	_lobby_button.disabled = true
	await get_tree().create_timer(2.0).timeout
	if not is_inside_tree():
		return
	_return_to_lobby()


func _on_online_session_ended() -> void:
	if _online_leaving or _peer_left_pending:
		return
	_return_to_lobby()


func _set_board_style(index: int, animate := true) -> void:
	index = wrapi(index, 0, BOARD_STYLES.size())
	if index == _style_index:
		return
	_style_index = index
	_update_style_buttons()
	_update_theme_text()

	if not animate:
		_board.set_style(_style_index)
		_layout()
		return

	_finish_entrance()
	if is_instance_valid(_style_tween) and _style_tween.is_valid():
		_style_tween.kill()

	_style_tween = create_tween()
	_style_tween.tween_property(_board, "modulate:a", 0.0, 0.10) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_style_tween.tween_callback(_apply_style_change)
	_style_tween.tween_property(_board, "modulate:a", 1.0, 0.24) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _apply_style_change() -> void:
	_board.set_style(_style_index)
	_layout()
	_board.pivot_offset = _board.size * 0.5
	_board.scale = Vector2(0.986, 0.986)
	if is_instance_valid(_scale_tween) and _scale_tween.is_valid():
		_scale_tween.kill()
	_scale_tween = create_tween()
	_scale_tween.tween_property(_board, "scale", Vector2.ONE, 0.34) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _update_style_buttons() -> void:
	for i in _style_items.size():
		var button: Button = _style_items[i][0]
		var underline: ColorRect = _style_items[i][1]
		var active := i == _style_index
		var ink_alpha := 0.92 if active else 0.54
		button.add_theme_color_override("font_color", Color(INK.r, INK.g, INK.b, ink_alpha))
		button.add_theme_color_override("font_hover_color", Color(GOLD.darkened(0.24), 1.0))
		button.add_theme_color_override("font_pressed_color", Color(INK.r, INK.g, INK.b, 1.0))
		button.add_theme_color_override("font_focus_color", Color(INK.r, INK.g, INK.b, ink_alpha))
		underline.visible = active


func _update_theme_text() -> void:
	if not is_instance_valid(_subtitle):
		return
	if _style_index == 3:
		_subtitle.text = "墨 莲 棋 局"
		_subtitle.add_theme_color_override("font_color", Color("#6d4b2b"))
	elif _style_index == 4:
		_subtitle.text = "厚 涂 棋 局"
		_subtitle.add_theme_color_override("font_color", Color("#6b3a2f"))
	elif _style_index == 5:
		_subtitle.text = "净 涂 棋 局"
		_subtitle.add_theme_color_override("font_color", Color("#5a4a3a"))
	elif _style_index == 2:
		_subtitle.text = "敦 煌 棋 局"
		_subtitle.add_theme_color_override("font_color", Color("#8c4b2b"))
	else:
		_subtitle.text = "墨 玉 棋 局"
		_subtitle.add_theme_color_override("font_color", INK_SOFT)


func _set_label_size(label: Label, base_size: float, ui: float) -> void:
	label.add_theme_font_size_override("font_size", maxi(1, int(round(base_size * ui))))


func _play_entrance() -> void:
	_board.scale = Vector2(0.972, 0.972)
	_board.pivot_offset = _board.size * 0.5

	_entrance_tween = create_tween().set_parallel(true)
	_entrance_tween.tween_property(_board, "modulate:a", 1.0, 0.55) \
		.set_delay(0.04).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_entrance_tween.tween_property(_board, "scale", Vector2.ONE, 0.82) \
		.set_delay(0.04).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_entrance_tween.tween_property(_left_group, "modulate:a", 1.0, 0.72) \
		.set_delay(0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_entrance_tween.tween_property(_right_group, "modulate:a", 1.0, 0.72) \
		.set_delay(0.30).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_entrance_tween.tween_property(_hint, "modulate:a", 1.0, 0.55) \
		.set_delay(0.58).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _finish_entrance() -> void:
	if is_instance_valid(_entrance_tween) and _entrance_tween.is_valid():
		_entrance_tween.kill()
	_board.modulate.a = 1.0
	_board.scale = Vector2.ONE
	_left_group.modulate.a = 1.0
	_right_group.modulate.a = 1.0
	_hint.modulate.a = 0.0 if _did_select else 1.0


func _on_tile_selected(_index: int) -> void:
	if _did_select:
		return
	_did_select = true
	var tween := create_tween()
	tween.tween_property(_hint, "modulate:a", 0.0, 0.55) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
