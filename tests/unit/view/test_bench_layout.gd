extends TestCase

## 备战席纯几何：验证 2×4 格子的尺寸/间隙与棋盘一致，边框只跟随有框样式。

const BenchLayout := preload("res://scripts/bench/bench_layout.gd")
const BoardScript := preload("res://scripts/board.gd")

const BOARD_SIZE := 985.0


func test_tiles_match_board_for_every_style() -> void:
	for style_index in range(6):
		var board_metrics: Dictionary = BoardScript.tile_metrics(style_index, BOARD_SIZE)
		var has_frame: bool = BoardScript.has_frame_for_style(style_index)
		var pad_ratio: float = BoardScript.frame_pad_ratio_for_style(style_index)
		var metrics: Dictionary = BenchLayout.metrics_for(board_metrics, has_frame, pad_ratio)

		assert_almost_eq(
			float(metrics["cell"]), float(board_metrics["cell"]), 0.0001,
			"cell pitch must match the board for style %d" % style_index
		)
		assert_almost_eq(
			float(metrics["gap"]), float(board_metrics["gap"]), 0.0001,
			"tile gap must match the board for style %d" % style_index
		)
		assert_almost_eq(
			float(metrics["tile"]), float(board_metrics["tile_size"]), 0.0001,
			"tile size must match the board for style %d" % style_index
		)

		var size: Vector2 = metrics["size"]
		var pad: float = metrics["pad"]
		assert_almost_eq(
			size.x, 4.0 * float(board_metrics["cell"]) + pad * 2.0, 0.0001,
			"four columns must fit inside the bench for style %d" % style_index
		)
		assert_almost_eq(
			size.y, 2.0 * float(board_metrics["cell"]) + pad * 2.0, 0.0001,
			"two rows must fit inside the bench for style %d" % style_index
		)


func test_frame_follows_board_style() -> void:
	var board_metrics: Dictionary = BoardScript.tile_metrics(0, BOARD_SIZE)
	var bare_metrics: Dictionary = BenchLayout.metrics_for(
		BoardScript.tile_metrics(1, BOARD_SIZE),
		BoardScript.has_frame_for_style(1),
		BoardScript.frame_pad_ratio_for_style(1)
	)
	assert_false(BoardScript.has_frame_for_style(1), "bare board has no frame")
	assert_almost_eq(float(bare_metrics["pad"]), 0.0, 0.0001, "bare bench must not add a frame band")

	var framed_metrics: Dictionary = BenchLayout.metrics_for(
		board_metrics,
		BoardScript.has_frame_for_style(0),
		BoardScript.frame_pad_ratio_for_style(0)
	)
	assert_true(BoardScript.has_frame_for_style(0), "framed board has a frame")
	assert_gt(float(framed_metrics["pad"]), 0.0, "framed bench needs a frame band")

	var size: Vector2 = framed_metrics["size"]
	var expected_k: float = BenchLayout.FRAME_WELL_MARGIN + BoardScript.frame_pad_ratio_for_style(0)
	assert_almost_eq(
		float(framed_metrics["pad"]) / size.y, expected_k, 0.0001,
		"frame band should align with the first/last row"
	)
