class_name BoardState
extends RefCounted

## 8x8 棋盘占用状态。纯逻辑，不依赖节点。
## 只记录 unit_id -> 格子；单位属性在 BattleUnit 里。

var cols := 8
var rows := 8
var _cells: Dictionary = {}


func setup(p_cols := 8, p_rows := 8) -> void:
	cols = maxi(1, p_cols)
	rows = maxi(1, p_rows)
	_cells.clear()


func clear() -> void:
	_cells.clear()


func is_inside(pos: Vector2i) -> bool:
	return pos.x >= 0 and pos.x < cols and pos.y >= 0 and pos.y < rows


func unit_at(pos: Vector2i) -> String:
	if not _cells.has(pos):
		return ""
	return str(_cells[pos])


func is_occupied(pos: Vector2i) -> bool:
	return _cells.has(pos)


func place(unit_id: String, pos: Vector2i) -> bool:
	if unit_id == "" or not is_inside(pos) or _cells.has(pos):
		return false
	_cells[pos] = unit_id
	return true


func remove_at(pos: Vector2i) -> String:
	if not _cells.has(pos):
		return ""
	var unit_id := str(_cells[pos])
	_cells.erase(pos)
	return unit_id


func move(from_pos: Vector2i, to_pos: Vector2i) -> bool:
	if not is_inside(to_pos):
		return false
	if not _cells.has(from_pos):
		return false
	if _cells.has(to_pos):
		return false
	var unit_id := str(_cells[from_pos])
	_cells.erase(from_pos)
	_cells[to_pos] = unit_id
	return true


func all_cells() -> Dictionary:
	return _cells.duplicate()
