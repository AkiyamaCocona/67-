extends RefCounted

## 备战席的外框与格子布局应用：边框 shader、格子/棋子/宝箱/锁/点击区定位。
## 由 bench_view.gd 持有；几何数值来自 bench_layout.gd。

const BOARD_SCRIPT := preload("res://scripts/board.gd")

var _b = null


## bench_view 是 bench_view.gd 实例；布局状态仍写在它身上。
func setup(bench_view) -> void:
	_b = bench_view


## 以左上角为锚点重排：格子仍保持与棋盘相同的格距与瓷砖尺寸。
func layout_for(origin: Vector2, board_size: float, style_value: int) -> void:
	if _b._tiles.is_empty():
		return

	_b._style = style_value
	_b._metrics = _b.metrics_for(board_size, style_value)
	_b._has_frame = bool(_b._metrics["has_frame"])

	_b.position = origin
	var bench_size: Vector2 = _b._metrics["size"]
	_b.size = bench_size
	_b.pivot_offset = Vector2.ZERO

	_b._frame.visible = _b._has_frame
	if _b._has_frame:
		var bench_pad: float = _b._metrics["pad"]
		_b._frame.position = Vector2.ZERO
		_b._frame.size = bench_size
		_apply_frame_style(bench_pad)

	_layout_tiles()
	_b.queue_redraw()


func _apply_frame_style(bench_pad: float) -> void:
	var material = _b._frame.material as ShaderMaterial
	if material == null:
		return
	var shader: Shader = BOARD_SCRIPT.frame_shader_for_style(_b._style)
	if material.shader != shader:
		material.shader = shader
	var height = maxf(1.0, _b.size.y)
	# 边框 shader 以高度为统一比例做像素等比修正；inner_pad 计入外侧 0.014 的
	# 透明边，使漆框内沿正好落在第一行/最后一行的格子边缘（与大棋盘一致）。
	material.set_shader_parameter("frame_aspect", maxf(0.05, _b.size.x / height))
	material.set_shader_parameter("inner_pad", clampf(bench_pad / height, 0.0, 0.45))
	if shader == BOARD_SCRIPT.SPLASH_FRAME_SHADER:
		material.set_shader_parameter(
			"clean_amount",
			1.0 if _b._style == BOARD_SCRIPT.Style.SPLASH_CLEAN else 0.0
		)


func _layout_tiles() -> void:
	var cell: float = _b._metrics["cell"]
	var gap: float = _b._metrics["gap"]
	var tile_size: float = _b._metrics["tile"]
	var pad: float = _b._metrics["pad"]
	var width: float = _b.size.x
	var tile_theme: int = BOARD_SCRIPT.tile_theme_for_style(_b._style)

	for tile in _b._tiles:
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

	for i in _b._piece_views.size():
		var tile = _b._tiles[i]
		var piece_size: Vector2 = tile.size * 0.96
		var view = _b._piece_views[i]
		view.position = tile.position + (tile.size - piece_size) * 0.5
		view.size = piece_size
		view.pivot_offset = piece_size * 0.5

		var chest = _b._chest_views[i]
		var chest_size: Vector2 = tile.size * 0.94
		chest.position = tile.position + (tile.size - chest_size) * 0.5
		chest.size = chest_size
		chest.pivot_offset = chest_size * 0.5
		chest.queue_redraw()

		var lock = _b._lock_views[i]
		var lock_size: Vector2 = tile.size * 0.98
		lock.position = tile.position + (tile.size - lock_size) * 0.5
		lock.size = lock_size
		lock.pivot_offset = lock_size * 0.5
		lock.queue_redraw()

	for i in _b._hits.size():
		var tile = _b._tiles[i]
		var hit = _b._hits[i]
		hit.position = tile.position
		hit.size = tile.size
