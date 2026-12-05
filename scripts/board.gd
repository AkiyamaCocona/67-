extends Control

signal tile_selected(index: int)

const FRAME_SHADER := preload("res://shaders/board_frame.gdshader")
const MURAL_FRAME_SHADER := preload("res://shaders/dunhuang_frame.gdshader")
const LOTUS_FRAME_SHADER := preload("res://shaders/lotus_frame.gdshader")
const SPLASH_FRAME_SHADER := preload("res://shaders/splash_frame.gdshader")
const TILE_SCRIPT := preload("res://scripts/jade_tile.gd")
const ORNAMENT_SCRIPT := preload("res://scripts/board_ornaments.gd")
const MURAL_ORNAMENT_SCRIPT := preload("res://scripts/dunhuang_ornaments.gd")
const RIPPLE_SCRIPT := preload("res://scripts/ink_ripple.gd")
const BATTLE_UNIT_SCRIPT := preload("res://core/model/battle_unit.gd")
const BOARD_STATE_SCRIPT := preload("res://core/model/board_state.gd")
const MOVEMENT_RULES := preload("res://core/rules/movement_rules.gd")
const PIECE_VIEW_SCRIPT := preload("res://scenes/prototype/piece_view.gd")

const FRAME_RATIO := 0.0923
const LOTUS_PAD_RATIO := 0.040
const TILE_GAP_RATIO := 0.050
const BARE_GAP_RATIO := 0.058
const LOTUS_GAP_RATIO := 0.013
# 净涂 (SPLASH_CLEAN): a slim gold frame and tight grooves so the playfield
# reads as one big painted slab instead of a bordered inset.
const CLEAN_PAD_RATIO := 0.038
const CLEAN_GAP_RATIO := 0.030
const FILE_LETTERS := ["A", "B", "C", "D", "E", "F", "G", "H"]

# Mirrors jade_tile.gd's TileTheme enum; passed as an int to set_tile_theme().
const TILE_THEME_JADE := 0
const TILE_THEME_INK := 1
const TILE_THEME_MURAL := 2
const TILE_THEME_LOTUS := 3
const TILE_THEME_SPLASH := 4
const TILE_THEME_SPLASH_CLEAN := 5

# Display variants (driven by the Style enum).  FRAMED keeps the carved ink-stone border and coordinates;
# BARE drops both so the 8x8 playfield can fill the whole board rectangle;
# DUNHUANG swaps in the painted mural frame and mineral-pigment tiles;
# LOTUS uses a plain thin border and a cycle of monochrome ink-lotus tiles;
# SPLASH paints a dark-fantasy oil-impasto board with splattered pigment;
# SPLASH_CLEAN keeps the impasto but calms the noise and the splatter.
enum Style { FRAMED, BARE, DUNHUANG, LOTUS, SPLASH, SPLASH_CLEAN }

var style := Style.FRAMED

var _frame: ColorRect
var _ornaments: Control
var _mural_ornaments: Control
var _grid_layer: Control
var _coord_layer: Control
var _fx_layer: Control
var _tiles: Array = []
var _coord_labels: Array = []
var _coord_font: SystemFont
var _selected_index := -1

var _piece_unit
var _piece_view
var _piece_board
var _piece_selected := false
var _piece_reachable: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_frame = ColorRect.new()
	_frame.name = "InkStoneFrame"
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame_material := ShaderMaterial.new()
	frame_material.shader = FRAME_SHADER
	frame_material.set_shader_parameter("inner_pad", FRAME_RATIO)
	_frame.material = frame_material
	add_child(_frame)

	_ornaments = ORNAMENT_SCRIPT.new()
	_ornaments.name = "CarvedOrnaments"
	_ornaments.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_ornaments)

	_mural_ornaments = MURAL_ORNAMENT_SCRIPT.new()
	_mural_ornaments.name = "MuralOrnaments"
	_mural_ornaments.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_mural_ornaments.visible = false
	add_child(_mural_ornaments)

	_coord_layer = Control.new()
	_coord_layer.name = "Coordinates"
	_coord_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_coord_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_coord_layer)

	_grid_layer = Control.new()
	_grid_layer.name = "JadeGrid"
	_grid_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grid_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_grid_layer)

	_fx_layer = Control.new()
	_fx_layer.name = "TileEffects"
	_fx_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx_layer.z_index = 1000
	_fx_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_fx_layer)

	_coord_font = SystemFont.new()
	_coord_font.font_names = PackedStringArray(["Georgia", "Times New Roman", "Palatino Linotype"])

	_build_tiles()
	_build_piece()
	_build_coordinates()
	_apply_style()
	resized.connect(_layout)
	_layout()


func set_style(new_style: int) -> void:
	if style == new_style:
		return
	style = new_style as Style
	_apply_style()
	_layout()
	queue_redraw()


func _apply_style() -> void:
	var framed := style == Style.FRAMED
	var mural := style == Style.DUNHUANG
	var lotus := style == Style.LOTUS
	var splash := style == Style.SPLASH
	var splash_clean := style == Style.SPLASH_CLEAN
	var framed_like := framed or mural or lotus or splash or splash_clean
	if is_instance_valid(_frame):
		_frame.visible = framed_like
		var frame_material := _frame.material as ShaderMaterial
		if frame_material:
			var target_shader := FRAME_SHADER
			if mural:
				target_shader = MURAL_FRAME_SHADER
			elif lotus:
				target_shader = LOTUS_FRAME_SHADER
			elif splash or splash_clean:
				target_shader = SPLASH_FRAME_SHADER
			if frame_material.shader != target_shader:
				frame_material.shader = target_shader
			var pad_ratio := FRAME_RATIO
			if lotus:
				pad_ratio = LOTUS_PAD_RATIO
			elif splash_clean:
				pad_ratio = CLEAN_PAD_RATIO
			frame_material.set_shader_parameter("inner_pad", pad_ratio)
			if target_shader == SPLASH_FRAME_SHADER:
				frame_material.set_shader_parameter("clean_amount", 1.0 if splash_clean else 0.0)
	if is_instance_valid(_ornaments):
		_ornaments.visible = framed
	if is_instance_valid(_mural_ornaments):
		_mural_ornaments.visible = mural
	if is_instance_valid(_coord_layer):
		_coord_layer.visible = framed or mural or splash or splash_clean

	var coord_color := Color(0.800, 0.675, 0.425, 0.50)
	var coord_shadow := Color(0.02, 0.03, 0.02, 0.30)
	var coord_outline := Color(0, 0, 0, 0)
	var outline_size := 0
	if mural:
		coord_color = Color(0.965, 0.900, 0.730, 0.94)
		coord_shadow = Color(0.090, 0.030, 0.018, 0.75)
		coord_outline = Color(0.110, 0.038, 0.022, 0.90)
		outline_size = 3
	elif splash or splash_clean:
		coord_color = Color(0.860, 0.740, 0.500, 0.82)
		coord_shadow = Color(0.050, 0.040, 0.030, 0.70)
		coord_outline = Color(0.070, 0.055, 0.040, 0.80)
		outline_size = 2
	for entry in _coord_labels:
		var first: Label = entry[0]
		var second: Label = entry[1]
		first.add_theme_color_override("font_color", coord_color)
		second.add_theme_color_override("font_color", coord_color)
		first.add_theme_color_override("font_shadow_color", coord_shadow)
		second.add_theme_color_override("font_shadow_color", coord_shadow)
		first.add_theme_color_override("font_outline_color", coord_outline)
		second.add_theme_color_override("font_outline_color", coord_outline)
		first.add_theme_constant_override("outline_size", outline_size)
		second.add_theme_constant_override("outline_size", outline_size)

	var tile_theme := TILE_THEME_JADE
	if lotus:
		tile_theme = TILE_THEME_LOTUS
	elif mural:
		tile_theme = TILE_THEME_MURAL
	elif splash:
		tile_theme = TILE_THEME_SPLASH
	elif splash_clean:
		tile_theme = TILE_THEME_SPLASH_CLEAN
	elif not framed:
		tile_theme = TILE_THEME_INK
	for tile in _tiles:
		tile.set_tile_theme(tile_theme)


func _build_tiles() -> void:
	for row in range(8):
		for col in range(8):
			var tile = TILE_SCRIPT.new()
			tile.name = "Tile_%d_%d" % [row, col]
			tile.index = row * 8 + col
			tile.grid_position = Vector2i(col, row)
			tile.dark_tile = (row + col) % 2 == 1
			tile.clicked.connect(_on_tile_clicked)
			_grid_layer.add_child(tile)
			_tiles.append(tile)


func _build_piece() -> void:
	_piece_board = BOARD_STATE_SCRIPT.new()
	_piece_board.setup(8, 8)

	var piece_data: Dictionary = {}
	var config_db = get_node_or_null("/root/ConfigDB")
	if config_db != null:
		piece_data = config_db.get_piece("ink_blade")
	if piece_data.is_empty():
		piece_data = {
			"stats": {"hp": 70, "atk": 12, "def": 3, "res": 3, "spd": 6, "mov": 3, "rng": 1},
			"rarity": 1,
			"faction": "ink_court",
			"attack_pattern": "any",
			"move_pattern": "orthogonal",
			"tags": ["melee"],
			"abilities": [],
		}

	_piece_unit = BATTLE_UNIT_SCRIPT.new()
	_piece_unit.setup_from_data("board_piece", "ink_blade", piece_data, "player", Vector2i(3, 5))
	_piece_board.place(_piece_unit.battle_unit_id, _piece_unit.pos)

	_piece_view = PIECE_VIEW_SCRIPT.new()
	_piece_view.name = "BoardPiece"
	_piece_view.setup(_piece_unit, true)
	_piece_view.z_index = 900
	_piece_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_piece_view)


func _layout_piece(animate := false) -> void:
	if not is_instance_valid(_piece_view) or _piece_unit == null:
		return
	var index: int = _piece_unit.pos.y * 8 + _piece_unit.pos.x
	if index < 0 or index >= _tiles.size():
		return
	var tile = _tiles[index]
	var target_size: Vector2 = tile.size * 0.82
	_piece_view.size = target_size
	_piece_view.pivot_offset = target_size * 0.5
	var target_position: Vector2 = tile.position + (tile.size - target_size) * 0.5
	if animate:
		_piece_view.play_move(target_position, 0.16)
	else:
		_piece_view.position = target_position


func _select_piece(index: int) -> void:
	if _selected_index >= 0 and _selected_index < _tiles.size():
		_tiles[_selected_index].set_selected(false)
	_selected_index = -1

	_piece_selected = true
	_piece_reachable = MOVEMENT_RULES.reachable_cells(_piece_board, _piece_unit)
	for tile in _tiles:
		tile.set_move_highlight(_piece_reachable.has(tile.grid_position))
	_piece_view.set_selected(true)
	_spawn_ripple(index)
	tile_selected.emit(index)


func _clear_piece_selection() -> void:
	_piece_selected = false
	_piece_reachable.clear()
	for tile in _tiles:
		tile.set_move_highlight(false)
	if is_instance_valid(_piece_view):
		_piece_view.set_selected(false)


func _move_piece_to(cell: Vector2i) -> void:
	if not MOVEMENT_RULES.move_unit(_piece_board, _piece_unit, cell):
		return
	_clear_piece_selection()
	_layout_piece(true)
	_spawn_ripple(cell.y * 8 + cell.x)


func _build_coordinates() -> void:
	for i in range(8):
		var letter: String = FILE_LETTERS[i]
		var top_label := _make_coord_label(letter)
		var bottom_label := _make_coord_label(letter)
		_coord_layer.add_child(top_label)
		_coord_layer.add_child(bottom_label)
		_coord_labels.append([top_label, bottom_label, "letter", i])

		var rank := str(8 - i)
		var left_label := _make_coord_label(rank)
		var right_label := _make_coord_label(rank)
		_coord_layer.add_child(left_label)
		_coord_layer.add_child(right_label)
		_coord_labels.append([left_label, right_label, "rank", i])


func _make_coord_label(text_value: String) -> Label:
	var label := Label.new()
	label.text = text_value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", _coord_font)
	label.add_theme_color_override("font_color", Color(0.800, 0.675, 0.425, 0.50))
	label.add_theme_color_override("font_shadow_color", Color(0.02, 0.03, 0.02, 0.30))
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 1)
	return label


func _layout() -> void:
	var s := minf(size.x, size.y)
	if s < 120.0 or _tiles.is_empty():
		return

	queue_redraw()
	var pad := s * FRAME_RATIO
	var gap_ratio := TILE_GAP_RATIO
	if style == Style.BARE:
		pad = 0.0
		gap_ratio = BARE_GAP_RATIO
	elif style == Style.LOTUS:
		pad = s * LOTUS_PAD_RATIO
		gap_ratio = LOTUS_GAP_RATIO
	elif style == Style.SPLASH_CLEAN:
		pad = s * CLEAN_PAD_RATIO
		gap_ratio = CLEAN_GAP_RATIO
	var grid_size := s - pad * 2.0
	var cell := grid_size / 8.0
	var gap := cell * gap_ratio
	var tile_size := cell - gap
	var font_size := maxi(10, int(s * 0.0155))

	for tile in _tiles:
		var col: int = tile.grid_position.x
		var row: int = tile.grid_position.y
		tile.position = Vector2(pad + col * cell + gap * 0.5, pad + row * cell + gap * 0.5)
		tile.size = Vector2(tile_size, tile_size)
		tile.set_wash_rect(Vector2(pad + col * cell, pad + row * cell) / s, cell / s)

	_layout_piece(false)

	if style != Style.FRAMED and style != Style.DUNHUANG and style != Style.SPLASH and style != Style.SPLASH_CLEAN:
		return

	for entry in _coord_labels:
		var first: Label = entry[0]
		var second: Label = entry[1]
		var kind: String = entry[2]
		var index: int = entry[3]
		first.add_theme_font_size_override("font_size", font_size)
		second.add_theme_font_size_override("font_size", font_size)
		if style == Style.SPLASH_CLEAN:
			# The slim frame band is too shallow for the default offsets, so
			# centre the coordinates inside it instead of hanging them beside
			# the playfield.
			var band := pad
			var band_label_h := maxf(12.0, minf(font_size + 4.0, band * 0.80))
			if kind == "letter":
				var bx := pad + index * cell
				first.position = Vector2(bx, (band - band_label_h) * 0.5)
				first.size = Vector2(cell, band_label_h)
				second.position = Vector2(bx, s - pad + (band - band_label_h) * 0.5)
				second.size = Vector2(cell, band_label_h)
			else:
				var by := pad + index * cell
				var band_w := minf(cell, band * 0.72)
				first.position = Vector2((band - band_w) * 0.5, by)
				first.size = Vector2(band_w, cell)
				second.position = Vector2(s - pad + (band - band_w) * 0.5, by)
				second.size = Vector2(band_w, cell)
			continue
		var label_w := cell
		var label_h := maxf(font_size + 4.0, 14.0)
		if kind == "letter":
			var x := pad + index * cell
			first.position = Vector2(x, pad - label_h - maxf(3.0, pad * 0.18))
			first.size = Vector2(cell, label_h)
			second.position = Vector2(x, s - pad + maxf(3.0, pad * 0.10))
			second.size = Vector2(cell, label_h)
		else:
			var y := pad + index * cell
			var rank_w := pad * 0.5
			first.position = Vector2(pad * 0.24, y)
			first.size = Vector2(rank_w, cell)
			second.position = Vector2(s - pad * 0.74, y)
			second.size = Vector2(rank_w, cell)


func _on_tile_clicked(index: int) -> void:
	var cell: Vector2i = _tiles[index].grid_position

	# 1 星棋子：点击棋子选中；点击绿色可达格移动。
	if _piece_unit != null and cell == _piece_unit.pos:
		if _piece_selected:
			_clear_piece_selection()
		else:
			_select_piece(index)
		return
	if _piece_selected and _piece_reachable.has(cell):
		_move_piece_to(cell)
		return
	if _piece_selected:
		_clear_piece_selection()

	# Clicking the already-selected tile toggles it off; clicking another tile
	# moves the selection across.
	if _selected_index == index:
		_tiles[index].set_selected(false)
		_selected_index = -1
		tile_selected.emit(-1)
		return

	if _selected_index >= 0 and _selected_index < _tiles.size():
		_tiles[_selected_index].set_selected(false)

	_selected_index = index
	_tiles[index].set_selected(true)
	_spawn_ripple(index)
	tile_selected.emit(index)


func _spawn_ripple(index: int) -> void:
	var tile = _tiles[index]
	var tile_size: float = tile.size.x
	var diameter := tile_size * 2.7
	var ripple = RIPPLE_SCRIPT.new()
	ripple.size = Vector2(diameter, diameter)
	ripple.position = tile.position + tile.size * 0.5 - ripple.size * 0.5
	_fx_layer.add_child(ripple)
	ripple.play(tile_size * 1.15, 0.70)


func selected_index() -> int:
	return _selected_index


func _make_shadow_box(color: Color, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.corner_radius_top_left = radius
	box.corner_radius_top_right = radius
	box.corner_radius_bottom_left = radius
	box.corner_radius_bottom_right = radius
	box.anti_aliasing = true
	box.anti_aliasing_size = 1.0
	return box


func _draw() -> void:
	var s := minf(size.x, size.y)
	if s < 120.0:
		return

	# Wide, soft contact shadow.  Tight enough to survive the board now filling
	# almost the entire vertical canvas, including on 16:9 displays.
	var base := Rect2(Vector2.ZERO, size)
	var radius := int(s * 0.032)
	var layers := 9
	for i in range(layers - 1, -1, -1):
		var grow := float(i) * s * 0.0035 + s * 0.0025
		var falloff := 1.0 - float(i) / float(layers)
		var alpha := 0.075 * falloff * falloff
		var rect := base.grow(grow)
		rect.position.y += s * 0.008 + grow * 0.20
		draw_style_box(_make_shadow_box(Color(0.012, 0.018, 0.013, alpha), radius + i * 2), rect)

	# The bare board has no lacquer slab, so the shadow layers above also become
	# the dark grooves between tiles.  There is nothing else to draw.
	if style == Style.BARE:
		return

	draw_style_box(
		_make_shadow_box(Color(0.010, 0.016, 0.012, 0.24), radius + 1),
		Rect2(Vector2(1.0, 1.0), size - Vector2(2.0, 2.0)).grow(s * 0.002)
	)

	# Warm reflected light at the very edge of the lacquer.
	draw_style_box(_make_shadow_box(Color(0.82, 0.67, 0.36, 0.030), radius + 5), base.grow(s * 0.006))
