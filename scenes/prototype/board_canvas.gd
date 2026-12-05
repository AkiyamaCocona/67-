extends Control

## 棋盘绘制层：只画格子/高亮/坐标，不处理输入。
## 放在背景之上、棋子之下。

const GOLD := Color("#c8a45e")
const BOARD_DARK := Color("#2a2f28")
const CELL_LIGHT := Color("#e4ead6")
const CELL_DARK := Color("#6d9a80")

var board_origin := Vector2.ZERO
var board_size := 0.0
var cell_size := 0.0
var reachable: Dictionary = {}
var attackable: Dictionary = {}
var hover_cell := Vector2i(-1, -1)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_layout(origin: Vector2, size_value: float, cell_value: float) -> void:
	board_origin = origin
	board_size = size_value
	cell_size = cell_value
	queue_redraw()


func set_highlights(reachable_cells: Dictionary, attackable_cells: Dictionary, hover: Vector2i) -> void:
	reachable = reachable_cells
	attackable = attackable_cells
	hover_cell = hover
	queue_redraw()


func _draw() -> void:
	if board_size < 10.0:
		return

	var outer := Rect2(board_origin - Vector2(14, 14), Vector2(board_size + 28, board_size + 28))
	draw_rect(outer.grow(9), Color(0, 0, 0, 0.18))
	draw_rect(outer, BOARD_DARK)
	draw_rect(outer.grow(-4), Color(GOLD.r, GOLD.g, GOLD.b, 0.38), false, 1.0)

	for row in range(8):
		for col in range(8):
			var rect := Rect2(
				board_origin + Vector2(col, row) * cell_size + Vector2(2, 2),
				Vector2(cell_size - 4, cell_size - 4)
			)
			var light := (row + col) % 2 == 0
			draw_rect(rect, CELL_LIGHT if light else CELL_DARK)
			draw_rect(rect, Color(0, 0, 0, 0.10), false, 1.0)

	for cell in reachable:
		_draw_cell_overlay(cell, Color(0.55, 0.85, 0.65, 0.40), Color(0.65, 1.0, 0.78, 1.0))
	for cell in attackable:
		_draw_cell_overlay(cell, Color(0.85, 0.25, 0.20, 0.42), Color(0.95, 0.55, 0.45, 1.0))

	if _is_inside_cell(hover_cell):
		_draw_cell_overlay(hover_cell, Color(0, 0, 0, 0.0), Color(GOLD.r, GOLD.g, GOLD.b, 0.9))

	var font: Font = ThemeDB.fallback_font
	for col in range(8):
		draw_string(
			font,
			Vector2(board_origin.x + col * cell_size + cell_size * 0.42, board_origin.y - 10),
			String.chr(65 + col),
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			12,
			Color(GOLD.r, GOLD.g, GOLD.b, 0.75)
		)
	for row in range(8):
		draw_string(
			font,
			Vector2(board_origin.x - 18, board_origin.y + row * cell_size + cell_size * 0.62),
			str(8 - row),
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			12,
			Color(GOLD.r, GOLD.g, GOLD.b, 0.75)
		)


func _draw_cell_overlay(cell: Vector2i, fill: Color, border: Color) -> void:
	var rect := Rect2(
		board_origin + Vector2(cell) * cell_size + Vector2(3, 3),
		Vector2(cell_size - 6, cell_size - 6)
	)
	if fill.a > 0.0:
		draw_rect(rect, fill)
	draw_rect(rect, border, false, 2.0)
	# 小菱形标记，让高亮在深色格上也更明显。
	if fill.a > 0.0:
		draw_circle(rect.get_center(), maxf(2.0, cell_size * 0.045), Color(border.r, border.g, border.b, 0.55))


func _is_inside_cell(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.x < 8 and cell.y >= 0 and cell.y < 8
