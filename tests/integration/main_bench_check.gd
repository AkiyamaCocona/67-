extends SceneTree

## Headless check: 商店下方的 2×4 备战席已接入 main.tscn，
## 格子尺寸/样式跟随左侧大棋盘，且与商店、棋盘保持间距不出屏。
## 用法：godot --headless --path . -s tests/integration/main_bench_check.gd

const BOARD_SCRIPT := preload("res://scripts/board.gd")

const SCREEN := Vector2(1600, 1000)


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var host := Control.new()
	host.size = SCREEN
	root.add_child(host)

	var main = load("res://scripts/main.gd").new()
	main.size = SCREEN
	host.add_child(main)
	await process_frame
	await process_frame

	if not is_instance_valid(main._bench):
		_fail("main did not build the bench view")
		return
	var bench = main._bench
	if bench._tiles.size() != 8:
		_fail("expected 8 bench tiles (2x4), got %d" % bench._tiles.size())
		return

	var shop_rect: Rect2 = main._shop.panel_rect()
	if bench.position.y <= shop_rect.end.y:
		_fail("bench must sit below the shop: bench_y=%.1f shop_bottom=%.1f" % [
			bench.position.y, shop_rect.end.y,
		])
		return

	var board_right: float = main._board.position.x + main._board.size.x
	if bench.position.x <= board_right:
		_fail("bench must not touch the board: bench_x=%.1f board_right=%.1f" % [
			bench.position.x, board_right,
		])
		return

	if not bench._frame.visible:
		_fail("the default board style is framed, so the bench needs a visible frame")
		return

	if main._shop.z_index <= bench.z_index:
		_fail("shop must render above the bench shadow: shop_z=%d bench_z=%d" % [
			main._shop.z_index, bench.z_index,
		])
		return

	_check_tiles_match_board(bench, main._board, main._style_index)
	_check_inside(bench)

	for style_index in [1, 2, 3, 4, 5]:
		main._set_board_style(style_index, false)
		await process_frame
		if bench._frame.visible != BOARD_SCRIPT.has_frame_for_style(style_index):
			_fail("bench frame visibility does not follow board style %d" % style_index)
			return
		_check_tiles_match_board(bench, main._board, style_index)
		_check_inside(bench)

	print("main bench check: OK")
	quit(0)


func _check_tiles_match_board(bench, board, style_index: int) -> void:
	var metrics: Dictionary = BOARD_SCRIPT.tile_metrics(style_index, board.size.x)
	var expected_tile: float = float(metrics["tile_size"])
	var expected_cell: float = float(metrics["cell"])
	var pad: float = float(bench._metrics["pad"])
	var tile = bench._tiles[0]
	if not is_equal_approx(tile.size.x, expected_tile):
		_fail("bench tile size %.2f != board tile %.2f for style %d" % [
			tile.size.x, expected_tile, style_index,
		])
		return
	if not is_equal_approx(float(bench._metrics["cell"]), expected_cell):
		_fail("bench cell pitch does not match the board for style %d" % style_index)
		return
	if not is_equal_approx(bench.size.x, expected_cell * 4.0 + pad * 2.0):
		_fail("bench width is not four cells plus frame for style %d" % style_index)
		return
	if not is_equal_approx(bench.size.y, expected_cell * 2.0 + pad * 2.0):
		_fail("bench height is not two cells plus frame for style %d" % style_index)
		return

	var expected_top: float = board.position.y + float(metrics["pad"]) \
		+ expected_cell * 6.0 + float(metrics["gap"]) * 0.5
	var actual_top: float = bench.position.y + float(tile.position.y) * bench.scale.y
	if absf(actual_top - expected_top) > 0.5:
		_fail("bench rows are not aligned with the board's last two rows for style %d: %.1f vs %.1f" % [
			style_index, actual_top, expected_top,
		])
		return


func _check_inside(bench) -> void:
	var scaled := Rect2(bench.position, bench.size * bench.scale)
	if scaled.end.x > SCREEN.x + 0.5 or scaled.end.y > SCREEN.y + 0.5:
		_fail("bench overflows the screen: %s" % str(scaled))


func _fail(message: String) -> void:
	printerr("main bench check FAIL: " + message)
	quit(1)
