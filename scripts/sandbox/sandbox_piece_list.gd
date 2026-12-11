extends Control

## 沙盒仓库的棋子列表：滚动区 + 按稀有度分组的行。
## 只显示与转发拖拽意图；不执行规则。

signal drag_requested(piece_id: String)

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")
const ShopStyle := preload("res://scripts/shop/shop_style.gd")
const ROW_SCRIPT := preload("res://scripts/sandbox/sandbox_piece_row.gd")

const RARITY_CHARS := ["一", "二", "三", "四", "五"]

var _font: Font
var _pieces: Dictionary = {}
var _scaling: Dictionary = {}
var _star := 1
var _ui := 1.0
var _rows: Array = []
var _scroll: ScrollContainer
var _list: VBoxContainer
var _built := false


func setup(
	font: Font,
	pieces: Dictionary,
	scaling: Dictionary,
	star: int
) -> void:
	_font = font
	_pieces = pieces
	_scaling = scaling
	_star = clampi(star, 1, 3)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()


func _build() -> void:
	if _built:
		return
	_built = true

	_scroll = ScrollContainer.new()
	_scroll.name = "PieceScroll"
	_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	add_child(_scroll)

	_list = VBoxContainer.new()
	_list.name = "PieceList"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 4)
	_scroll.add_child(_list)

	_build_rows()


func _build_rows() -> void:
	var ids: Array = []
	for piece_id in _pieces:
		var piece = _pieces[piece_id]
		if typeof(piece) != TYPE_DICTIONARY or bool(piece.get("is_hero", false)):
			continue
		ids.append(str(piece_id))
	ids.sort_custom(func(a, b) -> bool:
		var pa: Dictionary = _pieces[a]
		var pb: Dictionary = _pieces[b]
		var ra := int(pa.get("rarity", 1))
		var rb := int(pb.get("rarity", 1))
		if ra != rb:
			return ra < rb
		return a < b
	)

	var config = get_node_or_null("/root/ConfigDB")
	var last_rarity := -1
	for piece_id in ids:
		var piece: Dictionary = _pieces[piece_id]
		var rarity := int(piece.get("rarity", 1))
		if rarity != last_rarity:
			last_rarity = rarity
			var header := LobbyTheme.make_label(
				_font,
				"稀 有 度 · %s" % String(RARITY_CHARS[clampi(rarity - 1, 0, 4)]),
				11,
				ShopStyle.gold(0.72)
			)
			_list.add_child(header)
		var color := Color("#3f493f")
		var faction_id := str(piece.get("faction", ""))
		if config != null and config.factions.has(faction_id):
			var color_text := str(config.factions[faction_id].get("color", ""))
			if Color.html_is_valid(color_text):
				color = Color(color_text)
		var row = ROW_SCRIPT.new()
		row.name = "Row_" + piece_id
		row.setup(_font, piece_id, piece, color, _star, _scaling)
		row.drag_requested.connect(func(id: String) -> void: drag_requested.emit(id))
		_list.add_child(row)
		_rows.append(row)


func rows() -> Array:
	return _rows


func set_star(star: int, scaling: Dictionary) -> void:
	_star = clampi(star, 1, 3)
	_scaling = scaling
	for row in _rows:
		if is_instance_valid(row):
			row.set_star(_star, _scaling)


func set_interactive(value: bool) -> void:
	for row in _rows:
		if is_instance_valid(row):
			row.set_interactive(value)


func layout_for(rect: Rect2, ui: float) -> void:
	_ui = maxf(0.5, ui)
	position = rect.position
	size = rect.size
	if is_instance_valid(_scroll):
		_scroll.position = Vector2.ZERO
		_scroll.size = rect.size
	for row in _rows:
		if is_instance_valid(row):
			row.apply_ui(_ui)
	for child in _list.get_children():
		if child is Label:
			(child as Label).custom_minimum_size = Vector2(0.0, 20.0 * _ui)
			(child as Label).add_theme_font_size_override(
				"font_size", maxi(9, int(round(11.0 * _ui)))
			)
