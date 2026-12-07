extends RefCounted

## 备战席纯几何：2 行 × 4 列，格距/间隙直接沿用棋盘当前样式的数值。
##
## 备战席不参与规则，只是商店下方的空位视图；这里保持不依赖场景树，
## 方便单测验证「格子大小与左边大棋盘一致」。

const ROWS := 2
const COLS := 4
## board_frame 系 shader 的漆板外沿固定占 0.014 UV；备战席的边框内沿
## 与第一行格子对齐时，这个常量要一起算进边带宽。
const FRAME_WELL_MARGIN := 0.014


## board_metrics 由 board.gd 的 tile_metrics() 提供（cell/gap/tile_size）。
## has_frame / frame_pad_ratio 跟随当前盘面样式：无边框样式（素面）不加边带。
static func metrics_for(board_metrics: Dictionary, has_frame: bool, frame_pad_ratio: float) -> Dictionary:
	var cell := float(board_metrics.get("cell", 0.0))
	var gap := float(board_metrics.get("gap", 0.0))
	var tile_size := float(board_metrics.get("tile_size", 0.0))

	# 边带宽度按备战席自身高度反推：边框 shader 已按像素等比修正，
	# 上下/左右采用同一像素宽度。高度方向：k * (ROWS * cell + 2 * pad) = pad
	# -> pad = ROWS * cell * k / (1 - 2k)
	var pad := 0.0
	if has_frame and cell > 0.0:
		var k := clampf(FRAME_WELL_MARGIN + frame_pad_ratio, 0.0, 0.40)
		pad = (float(ROWS) * cell * k) / (1.0 - 2.0 * k)

	return {
		"cell": cell,
		"gap": gap,
		"tile": tile_size,
		"pad": pad,
		"size": Vector2(
			float(COLS) * cell + pad * 2.0,
			float(ROWS) * cell + pad * 2.0
		),
	}
