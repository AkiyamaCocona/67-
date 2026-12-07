extends Control

## 商店面板页眉：标题、私店副题、金线、朱印。只做外观，不持有规则。

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")
const ShopStyle := preload("res://scripts/shop/shop_style.gd")

var _font: Font
var _ui := 1.0
var _built := false

var _title: Label
var _subtitle: Label
var _rule: ColorRect
var _rule_dot: Panel
var _seal: Panel
var _seal_label: Label


func setup(font: Font) -> void:
	_font = font
	_build()


func _build() -> void:
	if _built:
		return
	_built = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_title = LobbyTheme.make_label(_font, "商 肆", 26, LobbyTheme.INK)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_title)

	_subtitle = LobbyTheme.make_label(_font, "私 店 · 奇 货 可 居", 10, ShopStyle.ink(0.52))
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_subtitle)

	_rule = LobbyTheme.make_gold_rule()
	_rule.color = ShopStyle.gold(0.46)
	add_child(_rule)

	_rule_dot = Panel.new()
	_rule_dot.rotation = PI * 0.25
	_rule_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rule_dot.add_theme_stylebox_override("panel", _make_dot_style())
	add_child(_rule_dot)

	_seal = Panel.new()
	_seal.name = "ShopSeal"
	_seal.rotation = -0.05
	_seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_seal.add_theme_stylebox_override("panel", ShopStyle.make_seal_style())
	add_child(_seal)

	_seal_label = LobbyTheme.make_label(_font, "市", 21, Color(0.955, 0.890, 0.770))
	_seal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_seal_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_seal_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_seal.add_child(_seal_label)


func layout_for(width: float, ui: float) -> void:
	if not _built:
		return
	_ui = ui
	size = Vector2(width, 74.0 * ui)

	_title.position = Vector2(0.0, 10.0 * ui)
	_title.size = Vector2(width, 34.0 * ui)
	_title.add_theme_font_size_override("font_size", maxi(22, int(round(26.0 * ui))))

	_subtitle.position = Vector2(0.0, 43.0 * ui)
	_subtitle.size = Vector2(width, 15.0 * ui)
	_subtitle.add_theme_font_size_override("font_size", maxi(9, int(round(10.0 * ui))))

	var rule_w := width * 0.30
	_rule.position = Vector2((width - rule_w) * 0.5, 64.0 * ui)
	_rule.size = Vector2(rule_w, maxf(1.0, 1.0 * ui))
	_rule_dot.position = Vector2((width + rule_w) * 0.5 + 4.0 * ui, 61.0 * ui)
	_rule_dot.size = Vector2(6.0, 6.0) * ui

	var seal_size := 32.0 * ui
	_seal.position = Vector2(width - 16.0 * ui - seal_size + 7.0 * ui, 11.0 * ui)
	_seal.size = Vector2(seal_size, seal_size)
	_seal.pivot_offset = _seal.size * 0.5
	_seal_label.add_theme_font_size_override("font_size", maxi(18, int(round(21.0 * ui))))


func _make_dot_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = ShopStyle.gold(0.72)
	return style
