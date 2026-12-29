extends RefCounted

## 快照校验叶子：既有公开事件 / 安检墙校验（2026-12-29 从 validate.gd 等价抽取，
## 控制 validate.gd 行数不增）：卵神抛硬币 / 反击 / 安检墙状态与事件。
## 只校验形状与取值，不执行规则 / 不本地判定 / 不预测。

const FORMAT := preload("res://core/net/match_snapshot_format.gd")

## 抛硬币事件全局累积上限（防御性；正常对局远低于此）。
## 30 回合 × 风怒/镜像同批最多 2 条/次也仅数百条，4096 足以覆盖全量累积，
## 同时挡住恶意超长数组（DoS），不与 0044 §8 的「全量累积」契约冲突。
const COINFLIP_EVENTS_MAX := 4096


static func is_valid_coinflip_events(value: Variant) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	if (value as Array).size() > COINFLIP_EVENTS_MAX:
		return false
	for raw in value:
		if typeof(raw) != TYPE_DICTIONARY:
			return false
		var info: Dictionary = raw
		if not FORMAT.COINFLIP_EVENT_TYPES.has(str(info.get("type", ""))):
			return false
		if not FORMAT.COINFLIP_RESULTS.has(str(info.get("result", ""))):
			return false
		for field in ["caster_id", "source_id", "target_id"]:
			var text = info.get(field, null)
			if typeof(text) != TYPE_STRING or str(text) == "" or str(text).length() > 64:
				return false
		for field in FORMAT.COINFLIP_NUMERIC_FIELDS:
			var amount = info.get(field, null)
			if not _is_number(amount):
				return false
			if field == "multiplier_num" or field == "multiplier_den":
				if int(amount) < 1:
					return false
			elif int(amount) < 0:
				return false
		if not is_valid_coinflip_cell(info.get(FORMAT.COINFLIP_CELL_FIELD, null)):
			return false
		if info.has("side") and not FORMAT.SIDES.has(str(info.get("side", ""))):
			return false
	return true


## 反击公开事件（format 30）：每条必须携带恰好 12 个公开字段且类型/取值合法：
##   type == counterattack、trigger ∈ attack/skill/thorns、attacker_id/target_id 非空字符串(<=64)、
##   damage/hp_lost/target_hp/reflected 为 >= 0 的数字、blocked/ranged 为 bool、
##   cell/target_cell 必须在 8×8 棋盘内（col/row 0..7，越界拒绝）。
## 未知额外字段前向兼容不拒；全量累积上限 4096（挡恶意超长数组）。
## 只校验形状与取值，不执行规则 / 不本地判定反击 / 不预测。
static func is_valid_counterattack_events(value: Variant) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	if (value as Array).size() > FORMAT.COUNTERATTACK_EVENTS_MAX:
		return false
	for raw in value:
		if typeof(raw) != TYPE_DICTIONARY:
			return false
		var info: Dictionary = raw
		# 12 个公开字段必填（字段表取 FORMAT.COUNTERATTACK_EVENT_FIELDS，与 capture 白名单同源）。
		for field in FORMAT.COUNTERATTACK_EVENT_FIELDS:
			if not info.has(field):
				return false
		if str(info.get("type", "")) != "counterattack":
			return false
		for field in ["attacker_id", "target_id"]:
			var text = info.get(field, null)
			if typeof(text) != TYPE_STRING or str(text) == "" or str(text).length() > 64:
				return false
		if not FORMAT.COUNTERATTACK_TRIGGERS.has(str(info.get("trigger", ""))):
			return false
		for field in FORMAT.COUNTERATTACK_NUMERIC_FIELDS:
			var amount = info.get(field, null)
			if not _is_number(amount) or int(amount) < 0:
				return false
		for field in FORMAT.COUNTERATTACK_BOOL_FIELDS:
			if typeof(info.get(field, null)) != TYPE_BOOL:
				return false
		for field in FORMAT.COUNTERATTACK_CELL_FIELDS:
			if not is_counterattack_cell(info.get(field, null)):
				return false
	return true


## 安检墙公开状态（format 31）：Array（≤ WALLS_MAX）；每条 6 公开字段齐全、wall_id 唯一、
## owner_side 合法、cells 1..WALL_CELLS_MAX(5) 且同 row 连续（2★ 1..3 / 3★ 1..5）、
## hp 1..max_hp、max_hp ≥ 1。
## cells 不得与 seen_cells（units + board_cells 已占格）重叠，同快照内两面墙也不得共享格。
## 只校验形状与取值，不执行规则 / 不本地判定。
static func is_valid_walls(value: Variant, seen_cells: Dictionary = {}) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	var list: Array = value
	if list.size() > FORMAT.WALLS_MAX:
		return false
	var seen_ids: Dictionary = {}
	var wall_cells: Dictionary = {}
	for raw in list:
		if typeof(raw) != TYPE_DICTIONARY:
			return false
		var info: Dictionary = raw
		for field in FORMAT.WALL_FIELDS:
			if not info.has(field):
				return false
		var wall_id = info.get("wall_id", null)
		if typeof(wall_id) != TYPE_STRING or str(wall_id) == "" \
			or str(wall_id).length() > FORMAT.WALL_ID_MAX_LEN:
			return false
		if seen_ids.has(str(wall_id)):
			return false
		seen_ids[str(wall_id)] = true
		if not is_wall_owner_fields_ok(info):
			return false
		if not is_valid_wall_cells(info.get("cells", null)):
			return false
		for item in info.get("cells", []):
			var wall_cell := wall_cell_vec(item)
			var key := "%d,%d" % [wall_cell.x, wall_cell.y]
			if seen_cells.has(key) or wall_cells.has(key):
				return false
			wall_cells[key] = true
		if not is_wall_hp_fields_ok(info, 1):
			return false
	return true


## 安检墙公开事件（format 31）：Array（≤ WALL_EVENTS_MAX）；type ∈ spawn/damaged/destroyed，
## 按 type 必填字段齐全；wall_id 非空 ≤32、owner_side 合法；cells 1..WALL_CELLS_MAX(5)
## 同 row 连续（2★ 1..3 / 3★ 1..5）；spawn 校验 hp 1..max_hp（生成即满血，不接受 0）；
## damaged 校验 hp 0..max_hp，另校验 attacker_id 非空、target_cell 合法 8×8、
## damage ≥ 1、ranged 为 bool；max_hp ≥ 1。未知额外字段前向兼容不拒。
static func is_valid_wall_events(value: Variant) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	var list: Array = value
	if list.size() > FORMAT.WALL_EVENTS_MAX:
		return false
	for raw in list:
		if typeof(raw) != TYPE_DICTIONARY:
			return false
		var info: Dictionary = raw
		var event_type := str(info.get("type", ""))
		if not FORMAT.WALL_EVENT_TYPES.has(event_type):
			return false
		for field in FORMAT.WALL_EVENT_FIELDS[event_type]:
			if not info.has(field):
				return false
		var wall_id = info.get("wall_id", null)
		if typeof(wall_id) != TYPE_STRING or str(wall_id) == "" \
			or str(wall_id).length() > FORMAT.WALL_ID_MAX_LEN:
			return false
		if not is_wall_owner_fields_ok(info):
			return false
		if not is_valid_wall_cells(info.get("cells", null)):
			return false
		if event_type == "destroyed":
			continue
		# spawn 必须 hp >= 1；damaged 允许 hp == 0（被摧毁当刻）。
		if not is_wall_hp_fields_ok(info, 1 if event_type == "spawn" else 0):
			return false
		if event_type == "damaged":
			var attacker_id = info.get("attacker_id", null)
			if typeof(attacker_id) != TYPE_STRING or str(attacker_id) == "" \
				or str(attacker_id).length() > 64:
				return false
			if wall_cell_vec(info.get("target_cell", null)) == Vector2i(-1, -1):
				return false
			var damage = info.get("damage", null)
			if not _is_number(damage) or int(damage) < 1:
				return false
			if typeof(info.get("ranged", null)) != TYPE_BOOL:
				return false
	return true


## 墙 owner 字段：owner_id 非空 String（≤64）、owner_side ∈ player/enemy。
static func is_wall_owner_fields_ok(info: Dictionary) -> bool:
	var owner_id = info.get("owner_id", null)
	if typeof(owner_id) != TYPE_STRING or str(owner_id) == "" \
		or str(owner_id).length() > 64:
		return false
	var owner_side = info.get("owner_side", null)
	return typeof(owner_side) == TYPE_STRING and FORMAT.SIDES.has(str(owner_side))


## 墙血量字段：max_hp 1..WALL_MAX_HP；hp 为 min_hp..max_hp（活跃墙 / spawn 1，damaged 0）。
static func is_wall_hp_fields_ok(info: Dictionary, min_hp: int) -> bool:
	var hp_value = info.get("hp", null)
	var max_hp_value = info.get("max_hp", null)
	if not _is_number(hp_value) or not _is_number(max_hp_value):
		return false
	var hp_amount := int(hp_value)
	var max_amount := int(max_hp_value)
	if max_amount < 1 or max_amount > FORMAT.WALL_MAX_HP:
		return false
	if hp_amount < min_hp or hp_amount > max_amount:
		return false
	return true


## 墙格列表：Array 1..WALL_CELLS_MAX(5) 项、合法 8×8 格、互不重复、同一 row 且列连续
## （max-min+1 == 项数）；2★ 1..3 / 3★ 1..5，walls[] 与 wall_events[].cells 共用本校验。
static func is_valid_wall_cells(value: Variant) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	var list: Array = value
	if list.size() < 1 or list.size() > FORMAT.WALL_CELLS_MAX:
		return false
	var seen: Dictionary = {}
	var row := -1
	var min_col := FORMAT.WALL_CELL_MAX + 1
	var max_col := -1
	for item in list:
		var cell := wall_cell_vec(item)
		if cell == Vector2i(-1, -1):
			return false
		if row == -1:
			row = cell.y
		elif cell.y != row:
			return false
		var key := "%d,%d" % [cell.x, cell.y]
		if seen.has(key):
			return false
		seen[key] = true
		min_col = mini(min_col, cell.x)
		max_col = maxi(max_col, cell.x)
	return (max_col - min_col + 1) == list.size()


## 墙单格：Vector2i 或 {col,row}，必须在 8×8 棋盘内；非法返回哨兵 (-1,-1)。
static func wall_cell_vec(value: Variant) -> Vector2i:
	if typeof(value) == TYPE_VECTOR2I:
		var vec: Vector2i = value
		if vec.x >= 0 and vec.y >= 0 \
			and vec.x <= FORMAT.WALL_CELL_MAX and vec.y <= FORMAT.WALL_CELL_MAX:
			return vec
		return Vector2i(-1, -1)
	if typeof(value) != TYPE_DICTIONARY:
		return Vector2i(-1, -1)
	var cell: Dictionary = value
	var col = cell.get("col", null)
	var row = cell.get("row", null)
	if not _is_number(col) or not _is_number(row):
		return Vector2i(-1, -1)
	var cx := int(col)
	var cy := int(row)
	if cx < 0 or cy < 0 or cx > FORMAT.WALL_CELL_MAX or cy > FORMAT.WALL_CELL_MAX:
		return Vector2i(-1, -1)
	return Vector2i(cx, cy)


## 反击事件格：Vector2i 或 {col,row}，必须在 8×8 棋盘内（含边界）。
static func is_counterattack_cell(value: Variant) -> bool:
	if typeof(value) == TYPE_VECTOR2I:
		var cell: Vector2i = value
		return cell.x >= 0 and cell.y >= 0 \
			and cell.x <= FORMAT.COUNTERATTACK_CELL_MAX \
			and cell.y <= FORMAT.COUNTERATTACK_CELL_MAX
	if typeof(value) != TYPE_DICTIONARY:
		return false
	var cell_info: Dictionary = value
	for axis in ["col", "row"]:
		if not _is_number(cell_info.get(axis, null)):
			return false
		var amount := int(cell_info.get(axis, -1))
		if amount < 0 or amount > FORMAT.COUNTERATTACK_CELL_MAX:
			return false
	return true


## 抛硬币事件格：Vector2i 或 {col,row}，必须在 8×8 棋盘内（含边界）。
static func is_valid_coinflip_cell(value: Variant) -> bool:
	if typeof(value) == TYPE_VECTOR2I:
		var cell: Vector2i = value
		return cell.x >= 0 and cell.y >= 0 \
			and cell.x <= FORMAT.COINFLIP_CELL_MAX and cell.y <= FORMAT.COINFLIP_CELL_MAX
	if typeof(value) != TYPE_DICTIONARY:
		return false
	var cell: Dictionary = value
	for axis in ["col", "row"]:
		if not _is_number(cell.get(axis, null)):
			return false
		var amount := int(cell.get(axis, -1))
		if amount < 0 or amount > FORMAT.COINFLIP_CELL_MAX:
			return false
	return true


static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT
