extends RefCounted

## 逻辑坐标 ↔ 视图坐标的纯映射。
## 在线对局中客机做 180° 旋转，让己方显示在下方；单机/热座不翻转。
## 只换算格子，不改核心坐标、不旋转棋子贴图。

var cols := 8
var rows := 8
var flip := false


func setup(board_cols: int, board_rows: int, should_flip: bool) -> void:
	cols = maxi(1, board_cols)
	rows = maxi(1, board_rows)
	flip = should_flip


func to_view(core_cell: Vector2i) -> Vector2i:
	if not flip:
		return core_cell
	return Vector2i(cols - 1 - core_cell.x, rows - 1 - core_cell.y)


func to_core(view_cell: Vector2i) -> Vector2i:
	# 180° 旋转是自反映射，与 to_view 相同。
	return to_view(view_cell)
