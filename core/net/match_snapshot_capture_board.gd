extends RefCounted

## 快照捕获旧叶（从 match_snapshot_capture.gd 等价抽取，保持主文件 <=400 行）：
## 地面宝器、保护罩、商店货位与逐格占用表（均为既有 format 公开字段，语义不变）。

const FORMAT := preload("res://core/net/match_snapshot_format.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")


## 地面宝器（定海神针亡语留下的中立占格）：公开信息，按格子排序。
static func capture_ground_treasures(board) -> Array:
	var out: Array = []
	if board == null:
		return out
	var grounds: Dictionary = board.ground_treasures()
	var cells: Array = grounds.keys()
	cells.sort_custom(func(a, b) -> bool:
		if int(a.y) != int(b.y):
			return int(a.y) < int(b.y)
		return int(a.x) < int(b.x)
	)
	for key in cells:
		var cell: Vector2i = key
		var entry = grounds[key]
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		out.append({
			"col": cell.x,
			"row": cell.y,
			"treasure_id": str((entry as Dictionary).get("treasure_id", "")),
			"enhancements": FORMAT.string_array((entry as Dictionary).get("enhancements", [])),
		})
	return out


## 活跃保护罩：公开字段 + 绑格坐标（col/row，与 units/ground_treasures 风格一致）。
static func capture_protection_shields(state) -> Array:
	var out: Array = []
	for raw in ProtectionShieldRulesScript.all_active_shields(state):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = raw
		var cell_raw = info.get("cell", Vector2i.ZERO)
		var cell: Vector2i = cell_raw if typeof(cell_raw) == TYPE_VECTOR2I else Vector2i.ZERO
		out.append({
			"caster_id": str(info.get("caster_id", "")),
			"side": str(info.get("side", info.get("owner_side", ""))),
			"owner_side": str(info.get("owner_side", info.get("side", ""))),
			"target_id": str(info.get("target_id", "")),
			"target_side": str(info.get("target_side", "")),
			"col": cell.x,
			"row": cell.y,
			"remaining_turns": int(info.get("remaining_turns", 0)),
			"max_turns": int(info.get("max_turns", 0)),
			"is_hero_shield": bool(info.get("is_hero_shield", false)),
			"enhancement_id": str(info.get("enhancement_id", "")),
			"effect_id": int(info.get("effect_id", -1)),
		})
	return out


static func capture_shop_slots(slots: Array) -> Array:
	var out: Array = []
	for slot in slots:
		if typeof(slot) == TYPE_DICTIONARY and not slot.is_empty():
			out.append({
				"piece_id": str(slot.get("piece_id", "")),
				"star": int(slot.get("star", 1)),
			})
		else:
			out.append({})
	return out


## 逐格占用表（format 25）：法天象地 9 格写同一 unit_id，带 fatian 标记；
## 地面宝器仍由 ground_treasures[] 单独携带，不在此表。格子按 row/col 排序保证确定性。
static func capture_board_cells(board) -> Array:
	var out: Array = []
	if board == null:
		return out
	var cells: Dictionary = board.all_cells()
	var keys: Array = cells.keys()
	keys.sort_custom(func(a, b) -> bool:
		if int(a.y) != int(b.y):
			return int(a.y) < int(b.y)
		return int(a.x) < int(b.x)
	)
	for key in keys:
		var cell: Vector2i = key
		var unit_id := str(cells[key])
		out.append({
			"col": cell.x,
			"row": cell.y,
			"unit_id": unit_id,
			"fatian": board.has_footprint(unit_id),
		})
	return out
