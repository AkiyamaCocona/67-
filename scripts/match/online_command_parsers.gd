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
	return {"attacker": attacker_id, "target": target_id}


static func parse_ability(payload: Dictionary) -> Dictionary:
	var caster_id := str(payload.get("caster", ""))
	var ability_id := str(payload.get("ability", ""))
	var target_id := str(payload.get("target", ""))
	if caster_id == "" or ability_id == "" or target_id == "" or caster_id == target_id:
		return {}
	return {"caster": caster_id, "ability": ability_id, "target": target_id}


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
