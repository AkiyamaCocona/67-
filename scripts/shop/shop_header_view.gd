extends Control

## 商店面板页眉：只保留「商 肆」标题与右侧朱印「市」（2026-12-17 删掉「私 店 · 奇 货 可 居」
## 副题与下方金线菱形装饰，页眉压到 46ui 把纵向空间让给货位）。只做外观，不持有规则。

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")
const ShopStyle := preload("res://scripts/shop/shop_style.gd")
const ShopLayout := preload("res://scripts/shop/shop_layout.gd")

var _font: Font
var _ui := 1.0
var _built := false

var _title: Label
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
	_title.name = "ShopTitle"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_title)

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
	size = Vector2(width, ShopLayout.HEADER_HEIGHT * ui)

	_title.position = Vector2(0.0, 8.0 * ui)
	_title.size = Vector2(width, 34.0 * ui)
	_title.add_theme_font_size_override("font_size", maxi(22, int(round(26.0 * ui))))

	var seal_size := 32.0 * ui
	_seal.position = Vector2(width - 16.0 * ui - seal_size + 7.0 * ui, 9.0 * ui)
	_seal.size = Vector2(seal_size, seal_size)
	_seal.pivot_offset = _seal.size * 0.5
	_seal_label.add_theme_font_size_override("font_size", maxi(18, int(round(21.0 * ui))))
