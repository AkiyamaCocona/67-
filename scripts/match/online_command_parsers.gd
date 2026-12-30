extends RefCounted

## 联机命令负载解析：把客机发来的 Dictionary 收窄成可信字段。
## 由 online_turn_flow.gd 的房主命令分发调用；纯函数，不读对局状态。


static func parse_buy(payload: Dictionary) -> Dictionary:
	var slot = payload.get("slot", null)
	if not _is_number(slot):
		return {}
	var kind := str(payload.get("kind", ""))
	if kind == "bench":
		var bench_index = payload.get("index", null)
		if not _is_number(bench_index):
			return {}
		return {
			"slot": int(slot),
			"target": {"kind": "bench", "index": int(bench_index)},
		}
	if kind == "board":
		var col = payload.get("col", null)
		var row = payload.get("row", null)
		if not _is_number(col) or not _is_number(row):
			return {}
		return {
			"slot": int(slot),
			"target": {"kind": "board", "cell": Vector2i(int(col), int(row))},
		}
	return {}


static func parse_deploy(payload: Dictionary) -> Dictionary:
	var bench_index = payload.get("bench", null)
	var col = payload.get("col", null)
	var row = payload.get("row", null)
	if not _is_number(bench_index) or not _is_number(col) or not _is_number(row):
		return {}
	return {
		"bench": int(bench_index),
		"cell": Vector2i(int(col), int(row)),
	}


static func parse_cloud(payload: Dictionary) -> Dictionary:
	var caster := str(payload.get("caster", ""))
	var col = payload.get("col", null)
	var row = payload.get("row", null)
	if caster == "" or not _is_number(col) or not _is_number(row):
		return {}
	return {
		"caster": caster,
		"cell": Vector2i(int(col), int(row)),
	}


static func parse_move_bench(payload: Dictionary) -> Dictionary:
	var from_value = payload.get("from", null)
	var to_value = payload.get("to", null)
	if not _is_number(from_value) or not _is_number(to_value):
		return {}
	var from_index := int(from_value)
	var to_index := int(to_value)
	if from_index < 0 or from_index >= 8 or to_index < 0 or to_index >= 8:
		return {}
	if from_index == to_index:
		return {}
	return {"from": from_index, "to": to_index}


static func parse_unlock_bench(payload: Dictionary) -> Dictionary:
	var index = payload.get("index", null)
	if not _is_number(index) or int(index) < 0 or int(index) >= 8:
		return {}
	return {"index": int(index)}


static func parse_open_chest(payload: Dictionary) -> Dictionary:
	var index = payload.get("index", null)
	if not _is_number(index) or int(index) < 0:
		return {}
	return {"index": int(index)}


static func parse_choose_chest(payload: Dictionary) -> Dictionary:
	var index = payload.get("index", null)
	var choice = payload.get("choice", null)
	if not _is_number(index) or int(index) < 0:
		return {}
	if not _is_number(choice) or int(choice) < 0:
		return {}
	return {"index": int(index), "choice": int(choice)}


static func parse_place_merged(payload: Dictionary) -> Dictionary:
	var col = payload.get("col", null)
	var row = payload.get("row", null)
	if not _is_number(col) or not _is_number(row):
		return {}
	return {"cell": Vector2i(int(col), int(row))}


static func parse_sell_unit(payload: Dictionary) -> Dictionary:
	var unit_id := str(payload.get("unit_id", ""))
	if unit_id == "":
		return {}
	return {"unit_id": unit_id}


static func parse_sell_bench(payload: Dictionary) -> Dictionary:
	var index = payload.get("index", null)
	if not _is_number(index) or int(index) < 0:
		return {}
	return {"index": int(index)}


static func parse_attack(payload: Dictionary) -> Dictionary:
	var attacker_id := str(payload.get("attacker", ""))
	var target_id := str(payload.get("target", ""))
	if attacker_id == "" or target_id == "" or attacker_id == target_id:
		return {}
	# target_cell 是玩家悬停/点击的那枚 footprint 格（公开棋盘坐标）。
	# 逻辑层用 Vector2i，命令负载用 {"col":int,"row":int}；缺字段 / 非法形状回退哨兵
	# Vector2i(-1,-1)，让房主按单位中心格走旧行为（兼容老客户端）。真正的射程 /
	# footprint 合法性由房主 core AttackRules 校验，这里只做形状收窄。
	var target_cell := Vector2i(-1, -1)
	if payload.has("target_cell") and typeof(payload["target_cell"]) == TYPE_DICTIONARY:
		var cell: Dictionary = payload["target_cell"]
		var col = cell.get("col", null)
		var row = cell.get("row", null)
		if _is_number(col) and _is_number(row):
			target_cell = Vector2i(int(col), int(row))
	return {
		"attacker": attacker_id,
		"target": target_id,
		"target_cell": target_cell,
	}


## 主动技能（英雄技能 / 普通棋子主动技能如「安检」/「续杯」）：
## target 允许缺省 / 空串（安检等选格技能传 ""），也允许 target == caster（奶茶妹
## 「续杯」可治疗自己）；规则合法性（目标阵营 / 英雄 / 已用 / 半径等）由房主核心权威校验，
## 非法会被核心拒绝并 resync，解析层只做形状收窄；target_cell 可选（缺省哨兵
## Vector2i(-1,-1)），出现时必须是 {col:int,row:int}，否则丢弃整条命令（房主 resync）。
static func parse_ability(payload: Dictionary) -> Dictionary:
	var caster_id := str(payload.get("caster", ""))
	var ability_id := str(payload.get("ability", ""))
	var target_id := str(payload.get("target", ""))
	if caster_id == "" or ability_id == "":
		return {}
	var target_cell := Vector2i(-1, -1)
	if payload.has("target_cell"):
		var cell = _parse_cell_value(payload.get("target_cell"))
		if typeof(cell) != TYPE_VECTOR2I:
			return {}
		target_cell = cell
	return {
		"caster": caster_id,
		"ability": ability_id,
		"target": target_id,
		"target_cell": target_cell,
	}


## 普通攻击安检墙（attack_wall）：attacker / wall 必填非空；target_cell 可选
## （缺省哨兵 Vector2i(-1,-1) 由房主 core 回退墙中间格），出现时形状非法 → 丢弃整条命令。
static func parse_attack_wall(payload: Dictionary) -> Dictionary:
	var attacker_id := str(payload.get("attacker", ""))
	var wall_id := str(payload.get("wall", ""))
	if attacker_id == "" or wall_id == "":
		return {}
	var target_cell := Vector2i(-1, -1)
	if payload.has("target_cell"):
		var cell = _parse_cell_value(payload.get("target_cell"))
		if typeof(cell) != TYPE_VECTOR2I:
			return {}
		target_cell = cell
	return {
		"attacker": attacker_id,
		"wall": wall_id,
		"target_cell": target_cell,
	}


## 可选格坐标解析：{col:int,row:int} → Vector2i；形状非法返回 {}（调用方据此丢弃命令）。
static func _parse_cell_value(value: Variant) -> Variant:
	if typeof(value) != TYPE_DICTIONARY:
		return {}
	var cell: Dictionary = value
	var col = cell.get("col", null)
	var row = cell.get("row", null)
	if not _is_number(col) or not _is_number(row):
		return {}
	return Vector2i(int(col), int(row))


static func parse_enhancement(payload: Dictionary) -> Dictionary:
	var caster_id := str(payload.get("caster", ""))
	var enhancement_id := str(payload.get("enhancement", ""))
	if caster_id == "" or enhancement_id == "":
		return {}
	return {
		"caster": caster_id,
		"enhancement": enhancement_id,
		"target": str(payload.get("target", "")),
	}


static func parse_move(payload: Dictionary) -> Dictionary:
	var unit_id := str(payload.get("unit_id", ""))
	var to = payload.get("to", null)
	if unit_id == "" or typeof(to) != TYPE_DICTIONARY:
		return {}
	var col = to.get("col", null)
	var row = to.get("row", null)
	if not _is_number(col) or not _is_number(row):
		return {}
	return {
		"unit_id": unit_id,
		"cell": Vector2i(int(col), int(row)),
	}


static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT
