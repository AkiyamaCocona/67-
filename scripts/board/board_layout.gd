extends RefCounted

## 棋盘的布局与样式应用：瓷砖摆放、坐标布局、盘面配色。
## 由 board.gd 持有；样式判断由调用方以布尔标志传入，避免复制 Style 枚举。

const TILE_SCRIPT := preload("res://scripts/jade_tile.gd")

var _b = null


## board 是 board.gd 实例；所有节点与格子数组都借用它。
func setup(board) -> void:
	_b = board


func build_tiles() -> void:
	for row in range(8):
		for col in range(8):
			var tile = TILE_SCRIPT.new()
			tile.name = "Tile_%d_%d" % [row, col]
			tile.index = row * 8 + col
			tile.grid_position = Vector2i(col, row)
			tile.dark_tile = (row + col) % 2 == 1
			tile.clicked.connect(_b._on_tile_clicked)
			tile.press_started.connect(_b._on_tile_press_started)
			tile.mouse_entered.connect(_b._on_tile_hovered.bind(tile.grid_position))
			tile.mouse_exited.connect(_b._on_tile_unhovered.bind(tile.grid_position))
			_b._grid_layer.add_child(tile)
			_b._tiles.append(tile)


## 按当前盘面样式刷新边框 shader、装饰显隐、坐标配色与瓷砖主题。
func apply_style(
	framed: bool,
	mural: bool,
	lotus: bool,
	splash: bool,
	splash_clean: bool
) -> void:
	if is_instance_valid(_b._frame):
		_b._frame.visible = _b.has_frame_for_style(_b.style)
		var frame_material = _b._frame.material as ShaderMaterial
		if frame_material:
			var target_shader: Shader = _b.frame_shader_for_style(_b.style)
			if frame_material.shader != target_shader:
				frame_material.shader = target_shader
			frame_material.set_shader_parameter(
				"inner_pad", _b.frame_pad_ratio_for_style(_b.style)
			)
			if target_shader == _b.SPLASH_FRAME_SHADER:
				frame_material.set_shader_parameter(
					"clean_amount", 1.0 if splash_clean else 0.0
				)
	if is_instance_valid(_b._ornaments):
		_b._ornaments.visible = framed
	if is_instance_valid(_b._mural_ornaments):
		_b._mural_ornaments.visible = mural
	if is_instance_valid(_b._coord_layer):
		_b._coord_layer.visible = framed or mural or splash or splash_clean

	_b._coordinates.apply_style(mural, splash or splash_clean)

	var tile_theme: int = _b.tile_theme_for_style(_b.style)
	for tile in _b._tiles:
		tile.set_tile_theme(tile_theme)


## 摆放 8×8 瓷砖与单位，再摆坐标；clean_coords 为净涂样式的细边框带布局。
func layout(clean_coords: bool, coords_visible: bool) -> void:
	var s = minf(_b.size.x, _b.size.y)
	if s < 120.0 or _b._tiles.is_empty():
		return

	_b.queue_redraw()
	var metrics: Dictionary = _b.tile_metrics(_b.style, s)
	var pad: float = metrics["pad"]
	var cell: float = metrics["cell"]
	var gap: float = metrics["gap"]
	var tile_size: float = metrics["tile_size"]
	var font_size := maxi(10, int(s * 0.0155))

	for tile in _b._tiles:
		var view_cell: Vector2i = _b._orientation.to_view(tile.grid_position)
		var col: int = view_cell.x
		var row: int = view_cell.y
		tile.position = Vector2(pad + col * cell + gap * 0.5, pad + row * cell + gap * 0.5)
		tile.size = Vector2(tile_size, tile_size)
		tile.set_wash_rect(Vector2(pad + col * cell, pad + row * cell) / s, cell / s)

	_b._units.layout_units()
	if _b._ground_treasures != null:
		_b._ground_treasures.layout_views()

	if not coords_visible:
		return

	_b._coordinates.layout(
		s, pad, cell, font_size, clean_coords, _b._orientation
	)
