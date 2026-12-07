class_name MovementRules
extends RefCounted

## BFS 移动。单位阻挡路径；不能停在已占用格。
## 方向由单位的 move_pattern 决定：
## - orthogonal（默认）：上下左右 4 方向；
## - diagonal：四个斜向；
## - any：8 方向（切比雪夫距离）。

const ORTHOGONAL := [
	Vector2i(1, 0),
	Vector2i(-1, 0),
	Vector2i(0, 1),
	Vector2i(0, -1),
]
const DIAGONAL := [
	Vector2i(1, 1),
	Vector2i(1, -1),
	Vector2i(-1, 1),
	Vector2i(-1, -1),
]
const ANY := [
	Vector2i(1, 0),
	Vector2i(-1, 0),
	Vector2i(0, 1),
	Vector2i(0, -1),
	Vector2i(1, 1),
	Vector2i(1, -1),
	Vector2i(-1, 1),
	Vector2i(-1, -1),
]


static func directions_for(unit) -> Array:
	if unit == null:
		return ORTHOGONAL
	match str(unit.move_pattern):
		"diagonal":
			return DIAGONAL
		"any":
			return ANY
		_:
			return ORTHOGONAL


static func reachable_cells(board, unit) -> Dictionary:
	var result: Dictionary = {}
	if board == null or unit == null or not unit.is_alive():
		return result

	var start: Vector2i = unit.pos
	var frontier: Array[Vector2i] = [start]
	var distance: Dictionary = {start: 0}
	var directions: Array = directions_for(unit)

	while not frontier.is_empty():
		var current: Vector2i = frontier.pop_front()
		var current_distance := int(distance[current])
		if current_distance >= unit.mov:
			continue

		for direction in directions:
			var next_cell: Vector2i = current + direction
			if not board.is_inside(next_cell):
				continue
			if distance.has(next_cell):
				continue
			if board.is_occupied(next_cell):
				continue

			distance[next_cell] = current_distance + 1
			result[next_cell] = true
			frontier.append(next_cell)

	result.erase(start)
	return result


static func find_path(board, unit, target: Vector2i) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	if board == null or unit == null or not unit.is_alive():
		return path
	if not board.is_inside(target) or board.is_occupied(target):
		return path

	var start: Vector2i = unit.pos
	if start == target:
		return path

	var frontier: Array[Vector2i] = [start]
	var distance: Dictionary = {start: 0}
	var came_from: Dictionary = {start: start}
	var directions: Array = directions_for(unit)

	while not frontier.is_empty():
		var current: Vector2i = frontier.pop_front()
		var current_distance := int(distance[current])
		if current_distance >= unit.mov:
			continue

		for direction in directions:
			var next_cell: Vector2i = current + direction
			if not board.is_inside(next_cell):
				continue
			if distance.has(next_cell):
				continue
			if board.is_occupied(next_cell):
				continue

			distance[next_cell] = current_distance + 1
			came_from[next_cell] = current

			if next_cell == target:
				var node: Vector2i = target
				while node != start:
					path.push_front(node)
					node = came_from[node]
				return path

			frontier.append(next_cell)

	return path


static func can_move_to(board, unit, target: Vector2i) -> bool:
	return reachable_cells(board, unit).has(target)


static func move_unit(board, unit, target: Vector2i) -> bool:
	if not can_move_to(board, unit, target):
		return false
	if not board.move(unit.pos, target):
		return false
	unit.pos = target
	return true
