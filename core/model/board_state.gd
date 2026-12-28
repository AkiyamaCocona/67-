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
## 安检墙平行层（非单位）：wall_id -> {wall_id, owner_id, owner_side, cells, hp, max_hp}；
## _wall_cells: Vector2i -> wall_id（墙不写 _cells，unit_at 仍只返回单位 id）；_wall_flags 为移动语义。
var _walls: Dictionary = {}
var _wall_cells: Dictionary = {}
var _wall_flags: Dictionary = {}


func setup(p_cols := 8, p_rows := 8) -> void:
	cols = maxi(1, p_cols)
	rows = maxi(1, p_rows)
	_cells.clear()
	_ground_treasures.clear()
	_footprints.clear()
	clear_walls()


func clear() -> void:
	_cells.clear()
	_ground_treasures.clear()
	_footprints.clear()
	clear_walls()


func clear_walls() -> void:
	_walls.clear()
	_wall_cells.clear()
	_wall_flags.clear()


func is_inside(pos: Vector2i) -> bool:
	return pos.x >= 0 and pos.x < cols and pos.y >= 0 and pos.y < rows


func unit_at(pos: Vector2i) -> String:
	if not _cells.has(pos):
		return ""
	return str(_cells[pos])


func is_occupied(pos: Vector2i) -> bool:
	return _cells.has(pos) or _ground_treasures.has(pos) or _wall_cells.has(pos)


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
		if _wall_cells.has(cell):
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


# 安检墙平行层（非单位实体；不写进 _cells，unit_at 对墙格仍返回 ""）

func has_wall(pos: Vector2i) -> bool:
	return _wall_cells.has(pos)
func wall_at(pos: Vector2i) -> String:
	return str(_wall_cells.get(pos, ""))
func wall_owner_side(pos: Vector2i) -> String:
	return str(wall_info(wall_at(pos)).get("owner_side", ""))
func wall_ids() -> Array[String]:
	var ids: Array[String] = []
	for wall_id in _walls:
		ids.append(str(wall_id))
	return ids
func wall_info(wall_id: String) -> Dictionary:
	var raw = _walls.get(wall_id, null)
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	return (raw as Dictionary).duplicate(true)
func walls() -> Dictionary:
	return _walls.duplicate(true)
func all_walls() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for wall_id in _walls:
		var raw = _walls[wall_id]
		if typeof(raw) == TYPE_DICTIONARY:
			result.append((raw as Dictionary).duplicate(true))
	return result
## 墙移动语义 flags（缺省所有字段 true；不进快照）。
func wall_flags(wall_id: String) -> Dictionary:
	var result := {"blocks_enemy_movement": true, "ally_pass_through": true}
	var raw = _wall_flags.get(wall_id, null)
	if typeof(raw) != TYPE_DICTIONARY:
		return result
	for key in result:
		if (raw as Dictionary).has(key):
			result[key] = bool((raw as Dictionary)[key])
	return result

## 放置一面墙：cells 非空、盘内、互不重复且完全空格；wall_id 唯一；hp 1..max_hp。
func place_wall(
	wall_id: String, owner_id: String, owner_side: String, cells: Array,
	hp: int, max_hp: int, blocks_enemy := true, ally_pass := true
) -> bool:
	if wall_id == "" or _walls.has(wall_id):
		return false
	if owner_side != "player" and owner_side != "enemy":
		return false
	if typeof(cells) != TYPE_ARRAY or (cells as Array).is_empty():
		return false
	if max_hp < 1 or hp < 1 or hp > max_hp:
		return false
	var stored: Array[Vector2i] = []
	for cell in cells:
		if not (cell is Vector2i):
			return false
		var pos: Vector2i = cell
		if not is_inside(pos) or is_occupied(pos) or stored.has(pos):
			return false
		stored.append(pos)
	_walls[wall_id] = {"wall_id": wall_id, "owner_id": owner_id,
		"owner_side": owner_side, "cells": stored, "hp": hp, "max_hp": max_hp}
	for pos in stored:
		_wall_cells[pos] = wall_id
	_wall_flags[wall_id] = {"blocks_enemy_movement": bool(blocks_enemy),
		"ally_pass_through": bool(ally_pass)}
	return true
## 写墙血量（钳到 0..max_hp；允许写 0，随后由规则决定摧毁）。
func set_wall_hp(wall_id: String, hp: int) -> bool:
	var raw = _walls.get(wall_id, null)
	if typeof(raw) != TYPE_DICTIONARY:
		return false
	var entry: Dictionary = raw
	entry["hp"] = clampi(hp, 0, maxi(0, int(entry.get("max_hp", 0))))
	return true
## 移除整面墙（释放全部格），返回删除前条目深拷贝；没有返回 {}。
func remove_wall(wall_id: String) -> Dictionary:
	var entry := wall_info(wall_id)
	if entry.is_empty():
		return {}
	_walls.erase(wall_id)
	_wall_flags.erase(wall_id)
	for pos in _wall_cells.keys():
		if str(_wall_cells[pos]) == wall_id:
			_wall_cells.erase(pos)
	return entry
func rebind_wall_owner(wall_id: String, new_owner_id: String) -> bool:
	var raw = _walls.get(wall_id, null)
	if typeof(raw) != TYPE_DICTIONARY or new_owner_id == "":
		return false
	(raw as Dictionary)["owner_id"] = new_owner_id
	return true
## 某个 owner_id 名下的墙 id 列表（创建顺序）。
func walls_owner_walls(owner_id: String) -> Array[String]:
	var ids: Array[String] = []
	if owner_id == "":
		return ids
	for wall_id in _walls:
		var raw = _walls[wall_id]
		if typeof(raw) == TYPE_DICTIONARY \
			and str((raw as Dictionary).get("owner_id", "")) == owner_id:
			ids.append(str(wall_id))
	return ids
## 快照恢复：先清空墙层再逐条恢复（cells 为 Vector2i）；任何条目非法则整体失败并清空。
func set_walls_from_snapshot(entries: Array) -> bool:
	clear_walls()
	if typeof(entries) != TYPE_ARRAY:
		return false
	for raw in entries:
		if typeof(raw) != TYPE_DICTIONARY:
			clear_walls()
			return false
		var entry: Dictionary = raw
		var cells_raw = entry.get("cells", [])
		if typeof(cells_raw) != TYPE_ARRAY:
			clear_walls()
			return false
		var cells: Array = []
		for cell in cells_raw:
			if not (cell is Vector2i):
				clear_walls()
				return false
			cells.append(cell)
		if not place_wall(str(entry.get("wall_id", "")), str(entry.get("owner_id", "")),
				str(entry.get("owner_side", "")), cells, int(entry.get("hp", 0)),
				int(entry.get("max_hp", 0))):
			clear_walls()
			return false
	return true
