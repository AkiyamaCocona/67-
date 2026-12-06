extends Control

## 大厅左侧标题：竖排「弈」、墨玉棋局、朱印、诗句。

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")

var _title: Label
var _line: ColorRect
var _subtitle: Label
var _seal: Panel
var _seal_label: Label
var _poem: Label
var _caption: Label
var _intro: Label
var _font: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = LobbyTheme.make_font()
	_build()


func _build() -> void:
	_title = LobbyTheme.make_label(_font, "弈", 210, LobbyTheme.INK)
	add_child(_title)

	_line = LobbyTheme.make_gold_rule()
	_line.color = Color(LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, 0.56)
	add_child(_line)

	_subtitle = LobbyTheme.make_label(_font, "墨 玉 棋 局", 25, LobbyTheme.INK_SOFT)
	add_child(_subtitle)

	_seal = Panel.new()
	_seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_seal.rotation = -0.045
	_seal.add_theme_stylebox_override("panel", LobbyTheme.make_seal_style())
	add_child(_seal)

	_seal_label = LobbyTheme.make_label(_font, "联", 30, Color(0.955, 0.890, 0.770))
	_seal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_seal_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_seal_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_seal.add_child(_seal_label)

	_poem = LobbyTheme.make_label(_font, "一\n局\n山\n河", 17, Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.52))
	_poem.add_theme_constant_override("line_spacing", 8)
	add_child(_poem)

	_caption = LobbyTheme.make_label(_font, "六 十 七 · 回 合 战 棋", 12,
		Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.46))
	add_child(_caption)

	_intro = LobbyTheme.make_label(_font, "择 一 局 · 落 子 山 河", 15,
		Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.60))
	add_child(_intro)


func apply_ui(ui: float) -> void:
	_title.position = Vector2.ZERO
	_title.size = Vector2(250.0 * ui, 240.0 * ui)
	_title.add_theme_font_size_override("font_size", maxi(1, int(round(210.0 * ui))))

	_line.position = Vector2(196.0 * ui, 26.0 * ui)
	_line.size = Vector2(maxf(1.0, 1.2 * ui), 280.0 * ui)

	_subtitle.position = Vector2(6.0 * ui, 228.0 * ui)
	_subtitle.size = Vector2(330.0 * ui, 40.0 * ui)
	_subtitle.add_theme_font_size_override("font_size", maxi(1, int(round(25.0 * ui))))

	_seal.position = Vector2(6.0 * ui, 282.0 * ui)
	_seal.size = Vector2(62.0, 62.0) * ui
	_seal.pivot_offset = _seal.size * 0.5
	_seal_label.add_theme_font_size_override("font_size", maxi(1, int(round(30.0 * ui))))

	_poem.position = Vector2(86.0 * ui, 282.0 * ui)
	_poem.size = Vector2(34.0 * ui, 190.0 * ui)
	_poem.add_theme_font_size_override("font_size", maxi(1, int(round(17.0 * ui))))
	_poem.add_theme_constant_override("line_spacing", maxi(1, int(round(8.0 * ui))))

	_caption.position = Vector2(4.0 * ui, 486.0 * ui)
	_caption.size = Vector2(340.0 * ui, 24.0 * ui)
	_caption.add_theme_font_size_override("font_size", maxi(1, int(round(12.0 * ui))))

	_intro.position = Vector2(4.0 * ui, 514.0 * ui)
	_intro.size = Vector2(360.0 * ui, 30.0 * ui)
	_intro.add_theme_font_size_override("font_size", maxi(1, int(round(15.0 * ui))))
