extends RefCounted

## 快照应用叶子：安检墙状态 / 事件恢复（2026-12-29 从 apply.gd 等价抽取，
## 控制 apply.gd 行数不增）：walls[] + wall_events[] + next_wall_serial。
## 只做镜像回放，不执行规则 / 不预测 / 不回滚。

const FORMAT := preload("res://core/net/match_snapshot_format.gd")


## 恢复公开墙状态（format 31）：cells {col,row} → Vector2i 后交给 board 墙层；
## 任一墙恢复失败返回 false（board 已按自身规则清空墙层）。
static func apply_walls(state, values: Variant) -> bool:
	if state == null or state.board == null:
		return false
	if typeof(values) != TYPE_ARRAY:
		return false
	var entries: Array = []
	for raw in values:
		if typeof(raw) != TYPE_DICTIONARY:
			return false
		var info: Dictionary = raw
		var cells_raw = info.get("cells", [])
		if typeof(cells_raw) != TYPE_ARRAY:
			return false
		var cells: Array = []
		for item in cells_raw:
			cells.append(wall_cell_vec(item))
		entries.append({
			"wall_id": str(info.get("wall_id", "")),
			"owner_id": str(info.get("owner_id", "")),
			"owner_side": str(info.get("owner_side", "")),
			"cells": cells,
			"hp": int(info.get("hp", 0)),
			"max_hp": int(info.get("max_hp", 0)),
		})
	if not state.board.set_walls_from_snapshot(entries):
		return false
	state.next_wall_serial = FORMAT.next_wall_serial(entries)
	return true


## 恢复公开墙事件（format 31）：cells / target_cell 公开 {col,row} → 内部 Vector2i，
## 只做镜像回放（缺省 [] / seq 0 覆盖即清残留）；客机不本地执行规则 / 不预测 / 不回滚。
static func apply_wall_events(state, values: Variant, seq: int) -> void:
	var out: Array = []
	if typeof(values) == TYPE_ARRAY:
		for raw in values:
			if typeof(raw) != TYPE_DICTIONARY:
				continue
			var info: Dictionary = raw
			var event_type := str(info.get("type", ""))
			if not FORMAT.WALL_EVENT_TYPES.has(event_type):
				continue
			var converted: Dictionary = {"type": event_type}
			converted["wall_id"] = str(info.get("wall_id", ""))
			converted["owner_id"] = str(info.get("owner_id", ""))
			converted["owner_side"] = str(info.get("owner_side", ""))
			if event_type == "damaged":
				converted["attacker_id"] = str(info.get("attacker_id", ""))
				converted["target_cell"] = wall_cell_vec(info.get("target_cell", null))
			converted["cells"] = wall_cells_vec(info.get("cells", []))
			if event_type == "spawn":
				converted["hp"] = int(info.get("hp", 0))
				converted["max_hp"] = int(info.get("max_hp", 0))
			elif event_type == "damaged":
				converted["damage"] = int(info.get("damage", 0))
				converted["hp"] = int(info.get("hp", 0))
				converted["max_hp"] = int(info.get("max_hp", 0))
				converted["ranged"] = bool(info.get("ranged", false))
			out.append(converted)
	FORMAT.set_wall_events(state, maxi(0, seq), out)


## 墙格公开 {col,row}（或 Vector2i）→ 内部 Vector2i；非法回落哨兵 (-1,-1)。
static func wall_cell_vec(value: Variant) -> Vector2i:
	if typeof(value) == TYPE_VECTOR2I:
		return value
	if typeof(value) != TYPE_DICTIONARY:
		return Vector2i(-1, -1)
	var cell: Dictionary = value
	var col = cell.get("col", null)
	var row = cell.get("row", null)
	if typeof(col) != TYPE_INT and typeof(col) != TYPE_FLOAT:
		return Vector2i(-1, -1)
	if typeof(row) != TYPE_INT and typeof(row) != TYPE_FLOAT:
		return Vector2i(-1, -1)
	return Vector2i(int(col), int(row))


static func wall_cells_vec(raw: Variant) -> Array:
	var out: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	for item in raw:
		var cell := wall_cell_vec(item)
		if cell != Vector2i(-1, -1):
			out.append(cell)
	return out
