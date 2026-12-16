class_name BoardState
extends RefCounted

## 8x8 棋盘占用状态。纯逻辑，不依赖节点。
## _cells 记录 unit_id -> 格子；单位属性在 BattleUnit 里。
## _ground_treasures 记录落在地面上的中立宝器：Vector2i -> {treasure_id, enhancements}。
## 地面宝器像单位一样占据格子（is_occupied 为 true），但没有单位 id（unit_at 仍为空）。

var cols := 8
var rows := 8
var _cells: Dictionary = {}
var _ground_treasures: Dictionary = {}


func setup(p_cols := 8, p_rows := 8) -> void:
	cols = maxi(1, p_cols)
	rows = maxi(1, p_rows)
	_cells.clear()
	_ground_treasures.clear()


func clear() -> void:
	_cells.clear()
	_ground_treasures.clear()


func is_inside(pos: Vector2i) -> bool:
	return pos.x >= 0 and pos.x < cols and pos.y >= 0 and pos.y < rows


func unit_at(pos: Vector2i) -> String:
	if not _cells.has(pos):
		return ""
	return str(_cells[pos])


func is_occupied(pos: Vector2i) -> bool:
	return _cells.has(pos) or _ground_treasures.has(pos)


func place(unit_id: String, pos: Vector2i) -> bool:
	if unit_id == "" or not is_inside(pos) or is_occupied(pos):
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
	if is_occupied(to_pos):
		return false
	var unit_id := str(_cells[from_pos])
	_cells.erase(from_pos)
	_cells[to_pos] = unit_id
	return true


func all_cells() -> Dictionary:
	return _cells.duplicate()


# ---------------------------------------------------------------------------
# 地面宝器（中立占格，不可攻击/摧毁/移动）
# ---------------------------------------------------------------------------

func has_ground_treasure(pos: Vector2i) -> bool:
	return _ground_treasures.has(pos)


## 该格地面宝器条目深拷贝；没有返回空字典。
func ground_treasure_at(pos: Vector2i) -> Dictionary:
	if not _ground_treasures.has(pos):
		return {}
	var raw = _ground_treasures[pos]
	return (raw as Dictionary).duplicate(true) if typeof(raw) == TYPE_DICTIONARY else {}


## 在空格放置地面宝器；已有单位/宝器/越界失败。
func place_ground_treasure(treasure_id: String, pos: Vector2i, enhancements: Array = []) -> bool:
	if treasure_id == "" or not is_inside(pos) or is_occupied(pos):
		return false
	var stored: Array = []
	for value in enhancements:
		var text := str(value)
		if text != "" and not stored.has(text):
			stored.append(text)
	_ground_treasures[pos] = {"treasure_id": treasure_id, "enhancements": stored}
	return true


func remove_ground_treasure_at(pos: Vector2i) -> Dictionary:
	if not _ground_treasures.has(pos):
		return {}
	var entry = _ground_treasures[pos]
	_ground_treasures.erase(pos)
	return (entry as Dictionary).duplicate(true) if typeof(entry) == TYPE_DICTIONARY else {}


## 所有地面宝器：Vector2i -> {treasure_id, enhancements} 的深拷贝。
func ground_treasures() -> Dictionary:
	return _ground_treasures.duplicate(true)


## 快照恢复：整表覆盖。
func set_ground_treasures(values: Dictionary) -> void:
	_ground_treasures.clear()
	for key in values:
		var pos = key
		if typeof(pos) != TYPE_VECTOR2I:
			continue
		var entry = values[key]
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		place_ground_treasure(
			str((entry as Dictionary).get("treasure_id", "")),
			pos,
			(entry as Dictionary).get("enhancements", [])
		)


## 单位走到地面宝器格：移除地面宝器并把单位从 from_pos 移到 to_pos。
## 调用方负责校验该单位能否拾取；返回原地面宝器条目（成功）或空字典（失败）。
func move_onto_ground_treasure(from_pos: Vector2i, to_pos: Vector2i) -> Dictionary:
	if not is_inside(to_pos) or not _cells.has(from_pos):
		return {}
	if _cells.has(to_pos) or not _ground_treasures.has(to_pos):
		return {}
	var entry = _ground_treasures[to_pos]
	_ground_treasures.erase(to_pos)
	var unit_id := str(_cells[from_pos])
	_cells.erase(from_pos)
	_cells[to_pos] = unit_id
	return (entry as Dictionary).duplicate(true) if typeof(entry) == TYPE_DICTIONARY else {}
