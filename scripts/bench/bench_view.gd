extends Control

## 备战席（2 行 × 4 列，共 8 格）：贴在商店面板下沿。
##
## 只看图与转发输入：格子复用棋盘的 jade_tile 材质，尺寸/间隙/是否有边框都
## 跟随当前盘面样式。空格接受商店拖拽；有棋子的格子按下即开始拖到友方区域。

signal slot_pressed(index: int)
signal drag_started(index: int, piece_id: String)

const TILE_SCRIPT := preload("res://scripts/jade_tile.gd")
const BOARD_SCRIPT := preload("res://scripts/board.gd")
const BENCH_LAYOUT := preload("res://scripts/bench/bench_layout.gd")
const PIECE_VIEW_SCRIPT := preload("res://scripts/art/piece_view.gd")

const ENTRANCE_DELAY := 0.40

var _frame: ColorRect
var _tiles: Array = []
var _piece_views: Array = []
var _hits: Array = []
var _pieces: Array[String] = []
var _metrics: Dictionary = {}
var _style := 0
var _has_frame := false
var _entrance_tween: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 1200
	_build()
	play_entrance()


func _build() -> void:
	if _frame != null:
		return

	_frame = ColorRect.new()
	_frame.name = "BenchFrame"
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.visible = false
	var material := ShaderMaterial.new()
	_frame.material = material
	add_child(_frame)

	for row in BENCH_LAYOUT.ROWS:
		for col in BENCH_LAYOUT.COLS:
			var tile = TILE_SCRIPT.new()
			var index := row * BENCH_LAYOUT.COLS + col
			tile.name = "BenchTile_%d_%d" % [row, col]
			tile.index = index
			tile.grid_position = Vector2i(col, row)
			tile.dark_tile = (row + col) % 2 == 1
			tile.clicked.connect(func(pressed_index: int) -> void: slot_pressed.emit(pressed_index))
			add_child(tile)
			_tiles.append(tile)
			_pieces.append("")

			var view = PIECE_VIEW_SCRIPT.new()
			view.name = "BenchPiece_%d" % index
			view.setup({}, Color("#3f493f"), "", PIECE_VIEW_SCRIPT.Mode.TOKEN)
			view.set_interactive(false)
			view.visible = false
			add_child(view)
			_piece_views.append(view)

			var hit := Control.new()
			hit.name = "BenchHit_%d" % index
			hit.mouse_filter = Control.MOUSE_FILTER_STOP
			hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			hit.gui_input.connect(_on_slot_input.bind(index))
			add_child(hit)
			_hits.append(hit)


func _on_slot_input(event: InputEvent, index: int) -> void:
	if not (event is InputEventMouseButton) or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if not event.pressed:
		return
	var piece_id := bench_piece(index)
	if piece_id == "":
		slot_pressed.emit(index)
		return
	drag_started.emit(index, piece_id)
	accept_event()


## 备战席几何（未缩放）：外框尺寸与内边带宽度。main 用它计算对齐/兜底缩放。
static func metrics_for(board_size: float, style_value: int) -> Dictionary:
	var board_metrics: Dictionary = BOARD_SCRIPT.tile_metrics(style_value, board_size)
	var has_frame: bool = BOARD_SCRIPT.has_frame_for_style(style_value)
	var pad_ratio: float = BOARD_SCRIPT.frame_pad_ratio_for_style(style_value)
	var metrics: Dictionary = BENCH_LAYOUT.metrics_for(board_metrics, has_frame, pad_ratio)
	metrics["has_frame"] = has_frame
	return metrics


## 备战席外框尺寸（未缩放）。main 用它计算是否需要在窄屏上等比缩小。
static func size_for(board_size: float, style_value: int) -> Vector2:
	return metrics_for(board_size, style_value)["size"]


## 以左上角为锚点重排：格子仍保持与棋盘相同的格距与瓷砖尺寸。
func layout_for(origin: Vector2, board_size: float, style_value: int) -> void:
	if _tiles.is_empty():
		return

	_style = style_value
	_metrics = metrics_for(board_size, style_value)
	_has_frame = bool(_metrics["has_frame"])

	position = origin
	var bench_size: Vector2 = _metrics["size"]
	size = bench_size
	pivot_offset = Vector2.ZERO

	_frame.visible = _has_frame
	if _has_frame:
		var bench_pad: float = _metrics["pad"]
		_frame.position = Vector2.ZERO
		_frame.size = bench_size
		_apply_frame_style(bench_pad)

	_layout_tiles()
	queue_redraw()


func _apply_frame_style(bench_pad: float) -> void:
	var material := _frame.material as ShaderMaterial
	if material == null:
		return
	var shader: Shader = BOARD_SCRIPT.frame_shader_for_style(_style)
	if material.shader != shader:
		material.shader = shader
	var height := maxf(1.0, size.y)
	# 边框 shader 以高度为统一比例做像素等比修正；inner_pad 计入外侧 0.014 的
	# 透明边，使漆框内沿正好落在第一行/最后一行的格子边缘（与大棋盘一致）。
	material.set_shader_parameter("frame_aspect", maxf(0.05, size.x / height))
	material.set_shader_parameter("inner_pad", clampf(bench_pad / height, 0.0, 0.45))
	if shader == BOARD_SCRIPT.SPLASH_FRAME_SHADER:
		material.set_shader_parameter(
			"clean_amount",
			1.0 if _style == BOARD_SCRIPT.Style.SPLASH_CLEAN else 0.0
		)


func _layout_tiles() -> void:
	var cell: float = _metrics["cell"]
	var gap: float = _metrics["gap"]
	var tile_size: float = _metrics["tile"]
	var pad: float = _metrics["pad"]
	var width: float = size.x
	var tile_theme: int = BOARD_SCRIPT.tile_theme_for_style(_style)

	for tile in _tiles:
		var col: int = tile.grid_position.x
		var row: int = tile.grid_position.y
		tile.position = Vector2(
			pad + col * cell + gap * 0.5,
			pad + row * cell + gap * 0.5
		)
		tile.size = Vector2(tile_size, tile_size)
		tile.set_tile_theme(tile_theme)
		if tile_theme == BOARD_SCRIPT.TILE_THEME_INK:
			# 素面盘面的墨洗按整块棋盘连续铺开；备战席用自己的格距做同样处理。
			tile.set_wash_rect(
				Vector2(pad + col * cell, pad + row * cell) / width,
				cell / width
			)

	for i in _piece_views.size():
		var tile = _tiles[i]
		var piece_size: Vector2 = tile.size * 0.96
		var view = _piece_views[i]
		view.position = tile.position + (tile.size - piece_size) * 0.5
		view.size = piece_size
		view.pivot_offset = piece_size * 0.5

	for i in _hits.size():
		var tile = _tiles[i]
		var hit = _hits[i]
		hit.position = tile.position
		hit.size = tile.size


# ---------------------------------------------------------------------------
# Contents
# ---------------------------------------------------------------------------

## entries: 8 个 {empty, piece, color, star, hp, atk}（piece 为 ConfigDB 棋子字典）。
func set_slots(entries: Array) -> void:
	for i in _piece_views.size():
		var view = _piece_views[i]
		var entry = entries[i] if i < entries.size() else {}
		var piece: Dictionary = entry.get("piece", {}) if typeof(entry) == TYPE_DICTIONARY else {}
		var piece_id := str(entry.get("piece_id", "")) if typeof(entry) == TYPE_DICTIONARY else ""
		if piece.is_empty() or piece_id == "":
			_pieces[i] = ""
			view.visible = false
			continue
		_pieces[i] = piece_id
		view.setup(piece, entry.get("color", Color("#3f493f")), "", PIECE_VIEW_SCRIPT.Mode.TOKEN)
		view.set_star(int(entry.get("star", 1)))
		if entry.has("hp"):
			view.set_hp(int(entry.get("hp", 0)), int(entry.get("max_hp", entry.get("hp", 0))))
		if entry.has("atk"):
			view.set_atk(int(entry.get("atk", 0)))
		view.set_sick(bool(entry.get("sick", false)))
		view.visible = true


func bench_piece(index: int) -> String:
	if index < 0 or index >= _pieces.size():
		return ""
	return str(_pieces[index])


func piece_view_at(index: int):
	if index < 0 or index >= _piece_views.size():
		return null
	return _piece_views[index]


## 某格中心的全局坐标；三合动画用来把棋子吸向目标格。
func slot_global_center(index: int) -> Vector2:
	if index < 0 or index >= _tiles.size():
		return get_global_transform() * (size * 0.5)
	var tile: Control = _tiles[index]
	return get_global_transform() * (tile.position + tile.size * 0.5)


func slot_at_global(global_pos: Vector2) -> int:
	var local := get_global_transform().affine_inverse() * global_pos
	for i in _hits.size():
		var hit: Control = _hits[i]
		if Rect2(hit.position, hit.size).has_point(local):
			return i
	return -1


## 拖拽时给所有空位（或指定格）加金色高亮。
func set_drop_highlights(indices: Array) -> void:
	var wanted: Dictionary = {}
	for index in indices:
		wanted[int(index)] = true
	for i in _tiles.size():
		_tiles[i].set_place_highlight(wanted.has(i))


func clear_drop_highlights() -> void:
	for tile in _tiles:
		tile.set_place_highlight(false)


func play_entrance() -> void:
	if _tiles.is_empty():
		return
	modulate.a = 0.0
	if is_instance_valid(_entrance_tween) and _entrance_tween.is_valid():
		_entrance_tween.kill()
	_entrance_tween = create_tween()
	_entrance_tween.tween_property(self, "modulate:a", 1.0, 0.42) \
		.set_delay(ENTRANCE_DELAY).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func finish_entrance() -> void:
	if is_instance_valid(_entrance_tween) and _entrance_tween.is_valid():
		_entrance_tween.kill()
	modulate.a = 1.0


func _draw() -> void:
	if size.x < 8.0:
		return
	# 与棋盘同样的「浮起漆板」外阴影：近边深、向外快速衰减。
	# 以备战席长边为基准，保证在默认分辨率下与左侧棋盘的阴影范围观感一致。
	# 阴影会向商店方向延伸，但商店 z_index 更高，会盖在阴影之上。
	var s := maxf(size.x, size.y)
	var base := Rect2(Vector2.ZERO, size)
	var radius := maxi(2, int(s * 0.032))
	var layers := 9
	for i in range(layers - 1, -1, -1):
		var grow := float(i) * s * 0.0055 + s * 0.0035
		var falloff := 1.0 - float(i) / float(layers)
		var alpha := 0.075 * falloff * falloff
		var rect := base.grow(grow)
		rect.position.y += s * 0.004 + grow * 0.15
		draw_style_box(
			_make_box(Color(0.012, 0.018, 0.013, alpha), radius + i * 2),
			rect
		)


func _make_box(color: Color, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.corner_radius_top_left = radius
	box.corner_radius_top_right = radius
	box.corner_radius_bottom_left = radius
	box.corner_radius_bottom_right = radius
	box.anti_aliasing = true
	box.anti_aliasing_size = 1.0
	return box
