extends Control

## 商店单个货位：默认显示「虚位」，等商店逻辑接入后在这里放棋子图标/名称/费用。
## 只负责外观与点击转发，不持有商店规则或玩家金币。

signal pressed(index: int)

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")
const ShopStyle := preload("res://scripts/shop/shop_style.gd")

const SLOT_INDEX_CHARS := ["壹", "贰", "叁", "肆", "伍"]

var _index := 0
var _ui := 1.0
var _font: Font
var _built := false

var _card: Panel
var _disc: Panel
var _disc_label: Label
var _name_label: Label
var _sub_label: Label
var _index_label: Label
var _hit: Button


func setup(index: int, font: Font) -> void:
	_index = index
	_font = font
	_build()


func _build() -> void:
	if _built:
		return
	_built = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_card = Panel.new()
	_card.name = "Card"
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_theme_stylebox_override("panel", ShopStyle.make_card_style())
	add_child(_card)

	_disc = Panel.new()
	_disc.name = "Disc"
	_disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_disc.add_theme_stylebox_override("panel", ShopStyle.make_disc_style())
	_card.add_child(_disc)

	_disc_label = LobbyTheme.make_label(_font, "虚", 14, ShopStyle.ink(0.40))
	_disc_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_disc_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_disc.add_child(_disc_label)

	_name_label = LobbyTheme.make_label(_font, "虚 位", 14, ShopStyle.ink(0.72))
	_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_card.add_child(_name_label)

	_sub_label = LobbyTheme.make_label(_font, "待 刷 新", 10, ShopStyle.ink(0.34))
	_sub_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_card.add_child(_sub_label)

	_index_label = LobbyTheme.make_label(_font, _slot_char(), 10, ShopStyle.gold(0.72))
	_index_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_index_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_card.add_child(_index_label)

	# 透明点击层：hover 给一点金色纸光，不改变货位内容。
	_hit = LobbyTheme.make_flat_button(_font)
	_hit.name = "Hit"
	_hit.text = ""
	_hit.focus_mode = Control.FOCUS_NONE
	_hit.tooltip_text = "商店货位"
	_hit.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	_hit.add_theme_stylebox_override("hover", ShopStyle.make_hover_style())
	_hit.add_theme_stylebox_override("pressed", ShopStyle.make_hover_style(0.16))
	_hit.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_hit.add_theme_stylebox_override("disabled", StyleBoxEmpty.new())
	_hit.pressed.connect(func() -> void: pressed.emit(_index))
	add_child(_hit)


## 未来接入具体棋子时使用；当前只保留确定性入口。
func set_piece(display_name: String, subtitle: String, cost_text: String) -> void:
	if not _built:
		return
	_name_label.text = display_name
	_sub_label.text = subtitle
	_index_label.text = cost_text
	_disc_label.text = "货"


func set_empty() -> void:
	if not _built:
		return
	_name_label.text = "虚 位"
	_sub_label.text = "待 刷 新"
	_index_label.text = _slot_char()
	_disc_label.text = "虚"


func set_interactive(value: bool) -> void:
	if not is_instance_valid(_hit):
		return
	_hit.disabled = not value


func layout_for(rect_size: Vector2, ui: float) -> void:
	_ui = ui
	size = rect_size
	_card.position = Vector2.ZERO
	_card.size = rect_size

	var h := rect_size.y
	var pad := 8.0 * ui
	var disc_size := clampf(minf(h - pad * 2.0, 34.0 * ui), 20.0 * ui, 42.0 * ui)
	_disc.position = Vector2(pad, (h - disc_size) * 0.5)
	_disc.size = Vector2(disc_size, disc_size)
	_disc_label.add_theme_font_size_override("font_size", maxi(12, int(round(14.0 * ui))))

	var text_x := _disc.position.x + disc_size + 10.0 * ui
	var text_w := rect_size.x - text_x - 26.0 * ui
	_name_label.position = Vector2(text_x, h * 0.14)
	_name_label.size = Vector2(text_w, h * 0.46)
	_name_label.add_theme_font_size_override("font_size", maxi(12, int(round(14.0 * ui))))

	_sub_label.position = Vector2(text_x, h * 0.55)
	_sub_label.size = Vector2(text_w, h * 0.36)
	_sub_label.add_theme_font_size_override("font_size", maxi(9, int(round(10.0 * ui))))

	_index_label.position = Vector2(rect_size.x - 22.0 * ui, 0.0)
	_index_label.size = Vector2(14.0 * ui, h)
	_index_label.add_theme_font_size_override("font_size", maxi(9, int(round(10.0 * ui))))

	_hit.position = Vector2.ZERO
	_hit.size = rect_size


func _slot_char() -> String:
	if _index >= 0 and _index < SLOT_INDEX_CHARS.size():
		return String(SLOT_INDEX_CHARS[_index])
	return str(_index + 1)
