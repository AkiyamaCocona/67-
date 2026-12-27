extends Control

## 沙盒仓库的一行：棋子令牌 + 名称 + 稀有度/当前星级属性。
## 按住左键即请求开始拖拽；不执行规则。

signal drag_requested(piece_id: String)

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")
const ShopStyle := preload("res://scripts/shop/shop_style.gd")
const PIECE_VIEW_SCRIPT := preload("res://scripts/art/piece_view.gd")
const StarRulesScript := preload("res://core/rules/star_rules.gd")

var _font: Font
var _piece_id := ""
var _piece: Dictionary = {}
var _color := Color("#3f493f")
var _star := 1
var _scaling: Dictionary = {}
var _ui := 1.0
var _interactive := true

var _card: Panel
var _hover: Panel
var _art: Control
var _name_label: Label
var _meta_label: Label


func setup(
	font: Font,
	piece_id: String,
	piece: Dictionary,
	color: Color,
	star: int,
	scaling: Dictionary
) -> void:
	_font = font
	_piece_id = piece_id
	_piece = piece
	_color = color
	_star = clampi(star, 1, StarRulesScript.MAX_STAR)
	_scaling = scaling
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_build()
	_refresh()


func _build() -> void:
	if is_instance_valid(_card):
		return
	_card = Panel.new()
	_card.name = "Card"
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_theme_stylebox_override("panel", ShopStyle.make_card_style())
	add_child(_card)

	_hover = Panel.new()
	_hover.name = "HoverGlow"
	_hover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hover.visible = false
	_hover.add_theme_stylebox_override("panel", ShopStyle.make_hover_style(0.12))
	add_child(_hover)

	_art = PIECE_VIEW_SCRIPT.new()
	_art.name = "PieceToken"
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art.set_interactive(false)
	add_child(_art)

	_name_label = LobbyTheme.make_label(_font, "", 14, ShopStyle.ink(0.86))
	_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_name_label)

	_meta_label = LobbyTheme.make_label(_font, "", 10, ShopStyle.ink(0.52))
	_meta_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_meta_label)

	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)


func set_star(star: int, scaling: Dictionary) -> void:
	_star = clampi(star, 1, StarRulesScript.MAX_STAR)
	_scaling = scaling
	_refresh()


func set_interactive(value: bool) -> void:
	_interactive = value
	mouse_default_cursor_shape = (
		Control.CURSOR_POINTING_HAND if value else Control.CURSOR_ARROW
	)
	if not value:
		_hover.visible = false


func piece_id() -> String:
	return _piece_id


func rarity() -> int:
	return int(_piece.get("rarity", 1))


func _refresh() -> void:
	if not is_instance_valid(_art):
		return
	var stats := StarRulesScript.stats_for(_piece, _star, _scaling)
	var base_stats := StarRulesScript.base_stats_for(_piece, _star, _scaling)
	var rarity := int(_piece.get("rarity", 1))
	_art.setup(_piece, _color, "", PIECE_VIEW_SCRIPT.Mode.TOKEN)
	_art.set_star(_star)
	_art.set_stat_baseline(int(base_stats["hp"]), int(base_stats["atk"]))
	_art.set_hp(int(stats.get("hp", 0)), int(stats.get("hp", 0)))
	_art.set_atk(int(stats.get("atk", 0)))
	var name_key := str(_piece.get("name_key", ""))
	var display := str(TranslationServer.translate(name_key)) if name_key != "" else _piece_id
	if display == "" or display == name_key:
		display = _piece_id
	_name_label.text = display
	_meta_label.text = "稀 %s · 生命 %d · 攻击 %d" % [
		_rarity_char(rarity), int(stats.get("hp", 0)), int(stats.get("atk", 0))
	]
	_layout_children()


func _rarity_char(rarity: int) -> String:
	const CHARS := ["一", "二", "三", "四", "五"]
	return String(CHARS[clampi(rarity - 1, 0, CHARS.size() - 1)])


func apply_ui(ui: float) -> void:
	_ui = maxf(0.5, ui)
	custom_minimum_size = Vector2(0.0, 52.0 * _ui)
	_layout_children()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout_children()


func _layout_children() -> void:
	if not is_instance_valid(_card):
		return
	var w := size.x
	var h := size.y if size.y > 1.0 else 52.0 * _ui
	_card.position = Vector2.ZERO
	_card.size = Vector2(w, h)
	_hover.position = Vector2.ZERO
	_hover.size = Vector2(w, h)

	var pad := 6.0 * _ui
	var token := clampf(h - pad * 2.0, 24.0, 44.0 * _ui)
	_art.position = Vector2(pad, (h - token) * 0.5)
	_art.size = Vector2(token, token)
	_art.pivot_offset = _art.size * 0.5

	var text_x := pad + token + 8.0 * _ui
	var text_w := maxf(1.0, w - text_x - 8.0 * _ui)
	_name_label.position = Vector2(text_x, h * 0.12)
	_name_label.size = Vector2(text_w, h * 0.46)
	_name_label.add_theme_font_size_override("font_size", maxi(11, int(round(14.0 * _ui))))

	_meta_label.position = Vector2(text_x, h * 0.56)
	_meta_label.size = Vector2(text_w, h * 0.32)
	_meta_label.add_theme_font_size_override("font_size", maxi(8, int(round(10.0 * _ui))))


func _gui_input(event: InputEvent) -> void:
	if not _interactive:
		return
	if not (event is InputEventMouseButton):
		return
	var button := event as InputEventMouseButton
	if button.button_index != MOUSE_BUTTON_LEFT or not button.pressed:
		return
	_hover.visible = true
	drag_requested.emit(_piece_id)
	accept_event()


func _on_mouse_entered() -> void:
	if _interactive:
		_hover.visible = true


func _on_mouse_exited() -> void:
	_hover.visible = false
