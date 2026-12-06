extends Button

## 大厅模式卡：宣纸条 + 朱印编号 + 金线 hover。

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")

var mode_index := 0
var _font: Font
var _number := ""
var _title_text := ""
var _subtitle_text := ""
var _ui := 1.0

var _seal: Panel
var _number_label: Label
var _title_label: Label
var _subtitle_label: Label
var _arrow: Label
var _underline: ColorRect
var _accent: ColorRect
var _hovered := false
var _scale_tween: Tween


func setup(index: int, number_text: String, title_text: String, subtitle_text: String, font: Font) -> void:
	mode_index = index
	_number = number_text
	_title_text = title_text
	_subtitle_text = subtitle_text
	_font = font
	_build()


func _build() -> void:
	text = ""
	flat = true
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	clip_contents = false
	add_theme_font_override("font", _font)
	_build_styles()
	_build_content()
	_connect_signals()
	resized.connect(_layout)
	_layout()


func _build_styles() -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(LobbyTheme.PAPER.r, LobbyTheme.PAPER.g, LobbyTheme.PAPER.b, 0.12)
	normal.border_color = Color(LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, 0.16)
	normal.border_width_bottom = 1
	normal.corner_radius_top_left = 2
	normal.corner_radius_top_right = 2
	normal.corner_radius_bottom_left = 2
	normal.corner_radius_bottom_right = 2

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(LobbyTheme.PAPER.r, LobbyTheme.PAPER.g, LobbyTheme.PAPER.b, 0.44)
	hover.border_color = Color(LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, 0.55)

	var pressed := hover.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(LobbyTheme.PAPER.r, LobbyTheme.PAPER.g, LobbyTheme.PAPER.b, 0.58)

	var focus := normal.duplicate() as StyleBoxFlat
	focus.bg_color = Color(LobbyTheme.PAPER.r, LobbyTheme.PAPER.g, LobbyTheme.PAPER.b, 0.28)
	focus.border_color = Color(LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, 0.58)

	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(LobbyTheme.PAPER.r, LobbyTheme.PAPER.g, LobbyTheme.PAPER.b, 0.06)

	add_theme_stylebox_override("normal", normal)
	add_theme_stylebox_override("hover", hover)
	add_theme_stylebox_override("pressed", pressed)
	add_theme_stylebox_override("focus", focus)
	add_theme_stylebox_override("disabled", disabled)
	add_theme_color_override("font_color", Color(0, 0, 0, 0))
	add_theme_color_override("font_hover_color", Color(0, 0, 0, 0))
	add_theme_color_override("font_pressed_color", Color(0, 0, 0, 0))
	add_theme_color_override("font_focus_color", Color(0, 0, 0, 0))


func _build_content() -> void:
	_accent = ColorRect.new()
	_accent.color = Color(LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, 0.0)
	_accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_accent)

	_seal = Panel.new()
	_seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_seal.add_theme_stylebox_override("panel", LobbyTheme.make_seal_style())
	add_child(_seal)

	_number_label = LobbyTheme.make_label(_font, _number, 26, Color(0.955, 0.890, 0.770))
	_number_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_number_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_seal.add_child(_number_label)

	_title_label = LobbyTheme.make_label(_font, _title_text, 28, Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.90))
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_title_label)

	_subtitle_label = LobbyTheme.make_label(_font, _subtitle_text, 14, Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.62))
	add_child(_subtitle_label)

	_arrow = LobbyTheme.make_label(_font, "›", 30, Color(LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, 0.48))
	_arrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_arrow)

	_underline = LobbyTheme.make_gold_rule()
	_underline.color = Color(LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, 0.0)
	add_child(_underline)


func _connect_signals() -> void:
	mouse_entered.connect(_set_hovered.bind(true))
	mouse_exited.connect(_set_hovered.bind(false))
	focus_entered.connect(_set_hovered.bind(true))
	focus_exited.connect(_set_hovered.bind(false))


func apply_ui(ui: float) -> void:
	_ui = ui
	_layout()


func _layout() -> void:
	if not is_instance_valid(_title_label):
		return
	var ui := _ui
	var h := size.y
	var w := size.x
	var seal_size := clampf(58.0 * ui, 38.0, h - 20.0)
	_seal.position = Vector2(20.0 * ui, (h - seal_size) * 0.5)
	_seal.size = Vector2(seal_size, seal_size)
	_number_label.add_theme_font_size_override("font_size", maxi(1, int(round(26.0 * ui))))

	var text_x := _seal.position.x + seal_size + 20.0 * ui
	var text_w := maxf(120.0, w - text_x - 62.0 * ui)
	_title_label.position = Vector2(text_x, h * 0.22)
	_title_label.size = Vector2(text_w, 40.0 * ui)
	_title_label.add_theme_font_size_override("font_size", maxi(1, int(round(28.0 * ui))))

	_subtitle_label.position = Vector2(text_x + 2.0 * ui, h * 0.22 + 38.0 * ui)
	_subtitle_label.size = Vector2(text_w, 24.0 * ui)
	_subtitle_label.add_theme_font_size_override("font_size", maxi(1, int(round(14.0 * ui))))

	_arrow.position = Vector2(w - 52.0 * ui, 0.0)
	_arrow.size = Vector2(34.0 * ui, h)
	_arrow.add_theme_font_size_override("font_size", maxi(1, int(round(30.0 * ui))))

	var line_h := maxf(1.0, 1.4 * ui)
	_underline.position = Vector2(text_x, h - 12.0 * ui)
	_underline.size = Vector2(text_w, line_h)

	_accent.position = Vector2(0.0, h * 0.20)
	_accent.size = Vector2(maxf(1.0, 2.0 * ui), h * 0.60)


func _set_hovered(value: bool) -> void:
	if _hovered == value:
		return
	_hovered = value
	var gold_alpha := 0.88 if value else 0.0
	_underline.color = Color(LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, gold_alpha)
	_accent.color = Color(LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, 0.62 if value else 0.0)
	_title_label.add_theme_color_override("font_color",
		Color(LobbyTheme.GOLD.darkened(0.18), 0.94) if value else Color(LobbyTheme.INK, 0.90))
	_arrow.add_theme_color_override(
		"font_color",
		Color(LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, 0.95 if value else 0.48)
	)

	pivot_offset = size * 0.5
	if is_instance_valid(_scale_tween) and _scale_tween.is_valid():
		_scale_tween.kill()
	_scale_tween = create_tween()
	_scale_tween.tween_property(self, "scale", Vector2(1.012, 1.012) if value else Vector2.ONE, 0.16) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
