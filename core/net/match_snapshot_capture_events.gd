extends RefCounted

## 快照捕获叶子：既有公开事件 / 墙状态的捕获实现（2026-12-29 从 capture.gd 等价抽取，
## 控制 capture.gd 行数不增）：攻击 / 身外化身 / 卵神抛硬币 / 反击 / 安检墙。
## 只读权威状态的公开事件与墙层，不碰节点 / RPC / 文件。

const FORMAT := preload("res://core/net/match_snapshot_format.gd")


## 攻击公开事件（format 27）：逻辑层 Vector2i → 公开 {col,row}；每次攻击一条。
static func capture_attack_events(state) -> Array:
	var out: Array = []
	for raw in FORMAT.attack_events_of(state):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = raw
		var cell_raw = info.get(FORMAT.ATTACK_CELL_FIELD, null)
		var cell: Vector2i = cell_raw if typeof(cell_raw) == TYPE_VECTOR2I else Vector2i(-1, -1)
		out.append({
			"attacker_id": str(info.get("attacker_id", "")),
			"target_id": str(info.get("target_id", "")),
			FORMAT.ATTACK_CELL_FIELD: {"col": cell.x, "row": cell.y},
		})
	return out


## 身外化身公开事件（format 28）：逻辑层格子 Vector2i / {col,row} → 统一 {col,row}；
## 四类事件字段以 decisions/0042 §8 为准，全部公开棋盘信息，无隐藏信息。
static func capture_shenwai_events(state) -> Array:
	var out: Array = []
	for raw in FORMAT.shenwai_events_of(state):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = raw
		var event_type := str(info.get("type", ""))
		if not FORMAT.SHENWAI_EVENT_TYPES.has(event_type):
			continue
		var captured: Dictionary = {"type": event_type}
		match event_type:
			"shenwai_summon":
				captured["caster_id"] = str(info.get("caster_id", ""))
				var clones: Array = []
				for raw_clone in info.get("clones", []):
					if typeof(raw_clone) != TYPE_DICTIONARY:
						continue
					var clone: Dictionary = raw_clone
					clones.append({
						"unit_id": str(clone.get("unit_id", "")),
						"cell": shenwai_cell(clone.get("cell", null)),
						"atk": int(clone.get("atk", 0)),
						"max_hp": int(clone.get("max_hp", 0)),
					})
				captured["clones"] = clones
				captured["count"] = int(info.get("count", clones.size()))
			"shenwai_move":
				captured["clone_id"] = str(info.get("clone_id", ""))
				captured["from"] = shenwai_cell(info.get("from", null))
				captured["to"] = shenwai_cell(info.get("to", null))
			"shenwai_attack":
				captured["clone_id"] = str(info.get("clone_id", ""))
				captured["target_id"] = str(info.get("target_id", ""))
				captured["target_cell"] = shenwai_cell(info.get("target_cell", null))
				captured["damage"] = int(info.get("damage", 0))
				captured["target_died"] = bool(info.get("target_died", false))
			"shenwai_dispel":
				captured["clone_id"] = str(info.get("clone_id", ""))
				captured["reason"] = str(info.get("reason", ""))
		out.append(captured)
	return out


## 身外化身事件格子：Vector2i 或 {col,row} 都收敛为公开 {col,row}。
static func shenwai_cell(raw) -> Dictionary:
	if typeof(raw) == TYPE_DICTIONARY:
		var info: Dictionary = raw
		return {"col": int(info.get("col", -1)), "row": int(info.get("row", -1))}
	var cell: Vector2i = raw if typeof(raw) == TYPE_VECTOR2I else Vector2i(-1, -1)
	return {"col": cell.x, "row": cell.y}


## 卵神抛硬币公开事件（format 29）：字段表取 FORMAT.COINFLIP_* 常量，
## 逻辑层 cell {col,row} 直接透传（兼容 Vector2i），全是公开结算信息，无隐藏信息。
static func capture_coinflip_events(state) -> Array:
	var out: Array = []
	for raw in FORMAT.coinflip_events_of(state):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = raw
		var event_type := str(info.get("type", ""))
		if not FORMAT.COINFLIP_EVENT_TYPES.has(event_type):
			continue
		var captured: Dictionary = {"type": event_type}
		for field in FORMAT.COINFLIP_STRING_FIELDS:
			captured[field] = str(info.get(field, ""))
		for field in FORMAT.COINFLIP_NUMERIC_FIELDS:
			captured[field] = int(info.get(field, 0))
		captured[FORMAT.COINFLIP_CELL_FIELD] = coinflip_cell(
			info.get(FORMAT.COINFLIP_CELL_FIELD, null)
		)
		out.append(captured)
	return out


## 反击公开事件（format 30）：白名单恰好 12 个字段（字段表取 FORMAT.COUNTERATTACK_*），
## 逻辑层 cell / target_cell（Vector2i 或 {col,row}）收敛为公开 {col,row}；
## 全部为公开结算结果，无新隐藏信息、不执行规则。
static func capture_counterattack_events(state) -> Array:
	var out: Array = []
	for raw in FORMAT.counterattack_events_of(state):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = raw
		var event_type := str(info.get("type", ""))
		if not FORMAT.COUNTERATTACK_EVENT_TYPES.has(event_type):
			continue
		var captured: Dictionary = {"type": event_type}
		for field in FORMAT.COUNTERATTACK_STRING_FIELDS:
			captured[field] = str(info.get(field, ""))
		for field in FORMAT.COUNTERATTACK_NUMERIC_FIELDS:
			captured[field] = int(info.get(field, 0))
		for field in FORMAT.COUNTERATTACK_BOOL_FIELDS:
			captured[field] = bool(info.get(field, false))
		for field in FORMAT.COUNTERATTACK_CELL_FIELDS:
			captured[field] = coinflip_cell(info.get(field, null))
		out.append(captured)
	return out


## 安检墙公开状态（format 31）：活跃墙按创建顺序（board.all_walls() 插入序），
## 每条白名单恰好 6 字段 {wall_id, owner_id, owner_side, cells, hp, max_hp}；
## cells 每项 Vector2i → 公开 {col,row}（已按 col 升序，保持原序）。
static func capture_walls(state) -> Array:
	var out: Array = []
	if state == null or state.board == null:
		return out
	for raw in state.board.all_walls():
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = raw
		out.append({
			"wall_id": str(info.get("wall_id", "")),
			"owner_id": str(info.get("owner_id", "")),
			"owner_side": str(info.get("owner_side", "")),
			"cells": wall_cells_public(info.get("cells", [])),
			"hp": int(info.get("hp", 0)),
			"max_hp": int(info.get("max_hp", 0)),
		})
	return out


## 安检墙公开事件（format 31）：字段表取 FORMAT.WALL_EVENT_FIELDS（按 type 白名单），
## 逻辑层 cells / target_cell（Vector2i 或 {col,row}）收敛为公开 {col,row}；
## 全部为公开棋盘信息，无隐藏信息、不执行规则。
static func capture_wall_events(state) -> Array:
	var out: Array = []
	for raw in FORMAT.wall_events_of(state):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = raw
		var event_type := str(info.get("type", ""))
		if not FORMAT.WALL_EVENT_TYPES.has(event_type):
			continue
		var captured: Dictionary = {"type": event_type}
		captured["wall_id"] = str(info.get("wall_id", ""))
		captured["owner_id"] = str(info.get("owner_id", ""))
		captured["owner_side"] = str(info.get("owner_side", ""))
		if event_type == "damaged":
			captured["attacker_id"] = str(info.get("attacker_id", ""))
			captured["target_cell"] = coinflip_cell(info.get("target_cell", null))
		captured["cells"] = wall_cells_public(info.get("cells", []))
		if event_type == "spawn":
			captured["hp"] = int(info.get("hp", 0))
			captured["max_hp"] = int(info.get("max_hp", 0))
		elif event_type == "damaged":
			captured["damage"] = int(info.get("damage", 0))
			captured["hp"] = int(info.get("hp", 0))
			captured["max_hp"] = int(info.get("max_hp", 0))
			captured["ranged"] = bool(info.get("ranged", false))
		out.append(captured)
	return out


## 墙格列表公开化：逐项 Vector2i / {col,row} → {col,row}（缺省 -1,-1 由校验拒绝）。
static func wall_cells_public(raw) -> Array:
	var out: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	for item in raw:
		out.append(coinflip_cell(item))
	return out


## 抛硬币事件格：Vector2i 或 {col,row} 都收敛为公开 {col,row}（缺省 -1,-1 由校验拒绝）。
static func coinflip_cell(raw) -> Dictionary:
	if typeof(raw) == TYPE_DICTIONARY:
		var info: Dictionary = raw
		return {"col": int(info.get("col", -1)), "row": int(info.get("row", -1))}
	var cell: Vector2i = raw if typeof(raw) == TYPE_VECTOR2I else Vector2i(-1, -1)
	return {"col": cell.x, "row": cell.y}
