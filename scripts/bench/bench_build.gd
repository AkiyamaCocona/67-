extends RefCounted

## 备战席格子的节点搭建：瓷砖、棋子/宝箱/锁视图与点击区。
## 由 bench_view.gd 调用；只建显示节点、接线信号，不处理规则。

const TILE_SCRIPT := preload("res://scripts/jade_tile.gd")
const BENCH_LAYOUT := preload("res://scripts/bench/bench_layout.gd")
const PIECE_VIEW_SCRIPT := preload("res://scripts/art/piece_view.gd")
const CHEST_VIEW_SCRIPT := preload("res://scripts/art/chest_view.gd")
const LOCK_VIEW_SCRIPT := preload("res://scripts/art/bench_lock_view.gd")


## view 是 bench_view.gd 实例；所有子节点与状态数组都挂在它身上。
static func build(view) -> void:
	if view._frame != null:
		return

	view._frame = ColorRect.new()
	view._frame.name = "BenchFrame"
	view._frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view._frame.visible = false
	var material := ShaderMaterial.new()
	view._frame.material = material
	view.add_child(view._frame)

	for row in BENCH_LAYOUT.ROWS:
		for col in BENCH_LAYOUT.COLS:
			var tile = TILE_SCRIPT.new()
			var index := row * BENCH_LAYOUT.COLS + col
			tile.name = "BenchTile_%d_%d" % [row, col]
			tile.index = index
			tile.grid_position = Vector2i(col, row)
			tile.dark_tile = (row + col) % 2 == 1
			tile.clicked.connect(
				func(pressed_index: int) -> void: view.slot_pressed.emit(pressed_index)
			)
			view.add_child(tile)
			view._tiles.append(tile)
			view._pieces.append("")

			var piece_view = PIECE_VIEW_SCRIPT.new()
			piece_view.name = "BenchPiece_%d" % index
			piece_view.setup({}, Color("#3f493f"), "", PIECE_VIEW_SCRIPT.Mode.TOKEN)
			piece_view.set_interactive(false)
			piece_view.visible = false
			view.add_child(piece_view)
			view._piece_views.append(piece_view)
			view._chest_flags.append(false)

			var chest = CHEST_VIEW_SCRIPT.new()
			chest.name = "BenchChest_%d" % index
			chest.visible = false
			view.add_child(chest)
			view._chest_views.append(chest)

			var lock = LOCK_VIEW_SCRIPT.new()
			lock.name = "BenchLock_%d" % index
			lock.visible = false
			view.add_child(lock)
			view._lock_views.append(lock)
			view._locked_flags.append(false)
			view._lock_costs.append(0)
			view._hidden_flags.append(false)

			var hit := Control.new()
			hit.name = "BenchHit_%d" % index
			hit.mouse_filter = Control.MOUSE_FILTER_STOP
			hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			hit.gui_input.connect(view._on_slot_input.bind(index))
			hit.mouse_entered.connect(func() -> void: view.slot_hovered.emit(index))
			hit.mouse_exited.connect(func() -> void: view.slot_unhovered.emit(index))
			view.add_child(hit)
			view._hits.append(hit)
