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
## 多格占位（法天象地 3×3）：unit_id -> Array[Vector2i]。
## _cells 仍逐格写同一 unit_id，因此 unit_at/is_occupied 对 9 格都返回该单位；
## 本表只记录「整枚单位占哪些格」，供整枚一起释放/平移，且保证算 1 枚计棋盘上限。
var _footprints: Dictionary = {}


func setup(p_cols := 8, p_rows := 8) -> void:
	cols = maxi(1, p_cols)
	rows = maxi(1, p_rows)
	_cells.clear()
	_ground_treasures.clear()
	_footprints.clear()


func clear() -> void:
	_cells.clear()
	_ground_treasures.clear()
	_footprints.clear()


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
	_footprints.erase(unit_id)
	return true


## 整枚单位从棋盘释放（多格占位一次清空全部格）。返回被移除的 unit_id。
## 对普通 1 格单位行为与旧版完全一致。
func remove_at(pos: Vector2i) -> String:
	if not _cells.has(pos):
		return ""
	var unit_id := str(_cells[pos])
	for cell in footprint_of(unit_id):
		_cells.erase(cell)
	_footprints.erase(unit_id)
	return unit_id


func move(from_pos: Vector2i, to_pos: Vector2i) -> bool:
	if not is_inside(to_pos):
		return false
	if not _cells.has(from_pos):
		return false
	if is_occupied(to_pos):
		return false
	var unit_id := str(_cells[from_pos])
	# 多格占位单位不能走单格 move（会留下残留格）；由 move_footprint 负责。
	if _footprints.has(unit_id):
		return false
	_cells.erase(from_pos)
	_cells[to_pos] = unit_id
	return true


func all_cells() -> Dictionary:
	return _cells.duplicate()


# ---------------------------------------------------------------------------
# 多格占位（法天象地 3×3；通用 helper，半径/形状由调用方数据驱动）
# ---------------------------------------------------------------------------

## 该单位当前占的所有格；普通单位返回它所在的 1 格。
func footprint_of(unit_id: String) -> Array[Vector2i]:
	if unit_id == "":
		return []
	if _footprints.has(unit_id):
		var stored = _footprints[unit_id]
		if stored is Array:
			return (stored as Array).duplicate()
	for cell in _cells:
		if str(_cells[cell]) == unit_id:
			return [cell]
	return []


## 该单位是否以多格占位。
func has_footprint(unit_id: String) -> bool:
	return unit_id != "" and _footprints.has(unit_id)


## cells 是否都能被 unit_id 占据：全部在棋盘内、无其他单位/地面宝器。
## allow_self=true 时 unit_id 自己当前占的格视为可覆盖（平移时的新旧重叠格）。
## allowed_ground 是「即将被拾取而清空的地面宝器格」白名单（法天象地释放前置的可踩格）；
## 校验时这些格视为可占，随后由调用方拾取清空，落子时不再有地面物。默认空表＝一律阻挡。
func can_occupy_cells(
	unit_id: String, cells: Array, allow_self := true, allowed_ground: Dictionary = {}
) -> bool:
	if unit_id == "" or not (cells is Array):
		return false
	var self_cells: Dictionary = {}
	if allow_self:
		for cell in footprint_of(unit_id):
			self_cells[cell] = true
	for cell in cells:
		if not (cell is Vector2i) or not is_inside(cell):
			return false
		if self_cells.has(cell):
			continue
		if _cells.has(cell):
			return false
		if _ground_treasures.has(cell) and not allowed_ground.has(cell):
			return false
	return true


## 以整片格子落子（展开用）：cells 必须全部可占；unit_id 已占的格先释放。
func place_footprint(unit_id: String, cells: Array) -> bool:
	if unit_id == "" or not (cells is Array) or (cells as Array).is_empty():
		return false
	if not can_occupy_cells(unit_id, cells, true):
		return false
	for cell in footprint_of(unit_id):
		_cells.erase(cell)
	var stored: Array[Vector2i] = []
	for cell in cells:
		if not stored.has(cell):
			stored.append(cell)
		_cells[cell] = unit_id
	if stored.is_empty():
		return false
	_footprints[unit_id] = stored
	return true


## 整枚单位平移到新的格子集合（新旧重叠格自动可覆盖，失败不改变棋盘）。
func move_footprint(unit_id: String, cells: Array) -> bool:
	if not _footprints.has(unit_id) or not can_occupy_cells(unit_id, cells, true):
		return false
	for cell in footprint_of(unit_id):
		_cells.erase(cell)
	var stored: Array[Vector2i] = []
	for cell in cells:
		var pos: Vector2i = cell
		if not stored.has(pos):
			stored.append(pos)
		_cells[pos] = unit_id
	_footprints[unit_id] = stored
	return true


## 撤层：释放 9 格并落回单格 center（法天象地变回 1×1 用）。
func collapse_footprint(unit_id: String, center: Vector2i) -> bool:
	if not _footprints.has(unit_id) or not is_inside(center):
		return false
	for cell in footprint_of(unit_id):
		_cells.erase(cell)
	_footprints.erase(unit_id)
	_cells[center] = unit_id
	return true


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
