class_name ShenwaiRulesData
extends RefCounted

## 身外化身数据叶子（2026-12-20，docs/decisions/0042）：效果读取 / 几何 / 取半取整 / 事件构造 / 只读查询。
## 不碰场景树 / 输入 / 网络 / 随机 / 文件 IO；缺省值集中于此，实际值以 abilities json 为准。

const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const FatianRulesDataScript := preload("res://core/rules/fatian_rules_data.gd")

const ENHANCEMENT_ID := "monkey_enhance_shenwaihuashen"
const EFFECT_TYPE := "shenwai_clones"
const CLONE_DEF_ID := "monkey_king_clone"
const PHASE_TURN_ACTIONS := "TURN_ACTIONS"

const DEFAULT_ENEMY_THRESHOLD := 5
const DEFAULT_COUNT_RADIUS := 3
const DEFAULT_ATTACK_RADIUS := 2
const DEFAULT_SUMMON_SHAPE := "front_band"
const DEFAULT_SUMMON_ROWS := 2
const DEFAULT_SUMMON_HALF_WIDTH := 2
const DEFAULT_SUMMON_SIDE_COLS := 2
const DEFAULT_MAX_CLONES := 4
const DEFAULT_DIVISOR := 2
const DEFAULT_ROUNDING := "ceil"
const DEFAULT_FORWARD_STEP := {"player": -1, "enemy": 1}
const DEFAULT_MOVE_BLOCKERS := [
	"bounds", "occupied", "ground_treasure", "protection_shield"
]
const DEFAULT_SUMMON_BLOCKERS := [
	"bounds", "occupied", "ground_treasure", "protection_shield", "fatian_footprint"
]
const DEFAULT_ENTRY_SEQ_ORDER := "front_to_back"

const ERR_NO_MATCH := "ERR_NO_MATCH"
const ERR_PHASE := "ERR_PHASE"
const ERR_NOT_YOUR_TURN := "ERR_NOT_YOUR_TURN"
const ERR_NO_CASTER := "ERR_NO_CASTER"
const ERR_NO_EFFECT := "ERR_NO_EFFECT"
const ERR_PENDING_MERGE := "ERR_PENDING_MERGE"
const ERR_PENDING_CHEST := "ERR_PENDING_CHEST"
const ERR_NOT_ENOUGH_GOLD := "ERR_NOT_ENOUGH_GOLD"
const ERR_ALREADY_USED := "ERR_ALREADY_USED"
const ERR_CANNOT_ACT := "ERR_CANNOT_ACT"
const ERR_NOT_ENOUGH_ENEMIES := "ERR_NOT_ENOUGH_ENEMIES"
const ERR_CLONES_ALIVE := "ERR_CLONES_ALIVE"
const ERR_FATIAN_ACTIVE := "ERR_FATIAN_ACTIVE"
const ERR_NO_EMPTY_CELL := "ERR_NO_EMPTY_CELL"

# --- 数据读取（缺省兼容，不按技能 id 判定机制） ---

static func clone_effect(ability: Dictionary) -> Dictionary:
	if typeof(ability) != TYPE_DICTIONARY or ability.is_empty():
		return {}
	var effects = ability.get("effects", [])
	if not (effects is Array):
		return {}
	for effect in effects:
		if typeof(effect) == TYPE_DICTIONARY \
			and str((effect as Dictionary).get("type", "")) == EFFECT_TYPE:
			return effect
	return {}

static func is_shenwai_ability(ability: Dictionary) -> bool:
	return not clone_effect(ability).is_empty()

static func clone_def_id(effect: Dictionary) -> String:
	var value := str(effect.get("clone_def_id", ""))
	return value if value != "" else CLONE_DEF_ID

static func enemy_threshold(effect: Dictionary) -> int:
	return maxi(1, int(effect.get("enemy_threshold", DEFAULT_ENEMY_THRESHOLD)))

static func count_radius(effect: Dictionary) -> int:
	return maxi(1, int(effect.get("count_radius", DEFAULT_COUNT_RADIUS)))

static func attack_radius(effect: Dictionary) -> int:
	return maxi(1, int(effect.get("attack_radius", DEFAULT_ATTACK_RADIUS)))

static func summon_shape(effect: Dictionary) -> String:
	var value := str(effect.get("summon_shape", DEFAULT_SUMMON_SHAPE))
	return value if value != "" else DEFAULT_SUMMON_SHAPE

static func summon_rows(effect: Dictionary) -> int:
	return maxi(1, int(effect.get("summon_rows", DEFAULT_SUMMON_ROWS)))

static func summon_half_width(effect: Dictionary) -> int:
	return maxi(0, int(effect.get("summon_half_width", DEFAULT_SUMMON_HALF_WIDTH)))

static func summon_side_cols(effect: Dictionary) -> int:
	return maxi(0, int(effect.get("summon_side_cols", DEFAULT_SUMMON_SIDE_COLS)))

static func respect_board_cap(effect: Dictionary) -> bool:
	return bool(effect.get("respect_board_cap", true))

static func entry_seq_order(effect: Dictionary) -> String:
	var value := str(effect.get("entry_seq_order", DEFAULT_ENTRY_SEQ_ORDER))
	return value if value != "" else DEFAULT_ENTRY_SEQ_ORDER

static func max_clones(effect: Dictionary) -> int:
	return maxi(1, int(effect.get("max_clones", DEFAULT_MAX_CLONES)))

static func divisor(effect: Dictionary, key: String) -> int:
	return maxi(1, int(effect.get(key, DEFAULT_DIVISOR)))

static func rounding(effect: Dictionary) -> String:
	var value := str(effect.get("rounding", DEFAULT_ROUNDING))
	return value if value != "" else DEFAULT_ROUNDING

static func once_per_turn(effect: Dictionary) -> bool:
	return bool(effect.get("once_per_turn", true))

static func one_batch_per_side(effect: Dictionary) -> bool:
	return bool(effect.get("one_batch_per_side", true))

static func forbid_fatian(effect: Dictionary) -> bool:
	return bool(effect.get("forbid_fatian", true))

static func flag(effect: Dictionary, key: String, fallback: bool) -> bool:
	if not effect.has(key):
		return fallback
	return bool(effect.get(key, fallback))

static func forward_steps(effect: Dictionary) -> Dictionary:
	var raw = effect.get("forward_step_by_side", null)
	if typeof(raw) != TYPE_DICTIONARY:
		return DEFAULT_FORWARD_STEP.duplicate()
	return raw

static func forward_step(effect: Dictionary, side: String) -> int:
	var steps := forward_steps(effect)
	return int(steps.get(side, DEFAULT_FORWARD_STEP.get(side, -1)))

static func move_blockers(effect: Dictionary) -> Array:
	return _blocker_list(effect, "move_blocked_by", DEFAULT_MOVE_BLOCKERS)

static func summon_blockers(effect: Dictionary) -> Array:
	return _blocker_list(effect, "summon_blocked_by", DEFAULT_SUMMON_BLOCKERS)

static func _blocker_list(effect: Dictionary, key: String, defaults: Array) -> Array:
	var raw = effect.get(key, null)
	if typeof(raw) != TYPE_ARRAY:
		return defaults.duplicate()
	var result: Array = []
	for value in raw:
		var text := str(value)
		if text != "" and not result.has(text):
			result.append(text)
	return result

# --- 数值 / 几何（纯函数） ---

## 取半向上取整：ceil(value / divisor)，最低 1。
static func halve(value: int, effect: Dictionary, key: String) -> int:
	var div := divisor(effect, key)
	var base := maxi(0, int(value))
	var result := int(ceil(float(base) / float(div)))
	return result if rounding(effect) == "ceil" else maxi(1, int(base / div))

static func square_cells(center: Vector2i, radius: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var r := maxi(0, radius)
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			result.append(center + Vector2i(dx, dy))
	return result

## 外圈（切比雪夫距离恰为 radius），不含中心格。
static func ring_cells(center: Vector2i, radius: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var r := maxi(0, radius)
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if maxi(absi(dx), absi(dy)) == r:
				result.append(center + Vector2i(dx, dy))
	return result

## 按 row、col 升序（id 分配与事件顺序都依赖它，不依赖字典遍历顺序）。
static func sorted_cells(cells: Array[Vector2i]) -> Array[Vector2i]:
	var result := cells.duplicate()
	result.sort_custom(func(a, b) -> bool:
		if a.y != b.y:
			return a.y < b.y
		return a.x < b.x
	)
	return result

static func cell_to_public(cell: Vector2i) -> Dictionary:
	return {"col": cell.x, "row": cell.y}

static func public_to_cell(value: Variant) -> Vector2i:
	if typeof(value) != TYPE_DICTIONARY:
		return Vector2i(-1, -1)
	var data: Dictionary = value
	return Vector2i(int(data.get("col", -1)), int(data.get("row", -1)))

# --- 公开事件构造（字段名为共享契约，不得改名） ---

static func summon_event(caster_id: String, clones: Array, count: int) -> Dictionary:
	return {"type": "shenwai_summon", "caster_id": caster_id, "clones": clones, "count": count}

static func clone_info(unit_id: String, cell: Vector2i, atk: int, max_hp: int) -> Dictionary:
	return {"unit_id": unit_id, "cell": cell_to_public(cell), "atk": atk, "max_hp": max_hp}

static func move_event(clone_id: String, from: Vector2i, to: Vector2i) -> Dictionary:
	return {"type": "shenwai_move", "clone_id": clone_id, "from": cell_to_public(from), "to": cell_to_public(to)}

static func attack_event(clone_id: String, target_id: String, target_cell: Vector2i, damage: int, target_died: bool) -> Dictionary:
	return {"type": "shenwai_attack", "clone_id": clone_id, "target_id": target_id,
		"target_cell": cell_to_public(target_cell), "damage": damage, "target_died": target_died}

static func dispel_event(clone_id: String, reason: String) -> Dictionary:
	return {"type": "shenwai_dispel", "clone_id": clone_id, "reason": reason}

# --- 只读状态查询 / 几何判定（下沉自 ShenwaiRules，签名与行为不变） ---

## 施法者本己方回合是否已成功施放（once_per_turn 判定）。
static func used_this_turn(state, player, caster) -> bool:
	var current := int(player.own_turn_index)
	if current <= 0:
		return false
	var records = state.shenwai_cast_turn
	if typeof(records) != TYPE_DICTIONARY:
		return false
	return int((records as Dictionary).get(str(caster.side), 0)) == current

## 中心 radius 内的存活棋盘敌方棋子数（含英雄 / 敌方分身，只算棋盘）。
static func enemy_count(state, caster, radius: int) -> int:
	var count := 0
	var center := Vector2i(caster.pos)
	for unit in state.units_by_entry():
		if unit == null or not unit.is_alive() or str(unit.side) == str(caster.side):
			continue
		if str(state.board.unit_at(unit.pos)) != str(unit.battle_unit_id):
			continue
		var delta: Vector2i = unit.pos - center
		if maxi(absi(delta.x), absi(delta.y)) <= radius:
			count += 1
	return count

## 召唤落点两组：前方 2×5 带（优先）+ 自身左右 2 格（补位）；核心坐标，已过滤阻挡。
static func summon_pools(state, center: Vector2i, side: String, effect: Dictionary) -> Dictionary:
	var front: Array[Vector2i] = []
	var sides: Array[Vector2i] = []
	if state == null or state.board == null:
		return {"front": front, "side": sides}
	var blockers := summon_blockers(effect)
	var step := forward_step(effect, side)
	if summon_shape(effect) == DEFAULT_SUMMON_SHAPE:
		for dr in range(1, summon_rows(effect) + 1):
			var row := center.y + step * dr
			for dc in range(-summon_half_width(effect), summon_half_width(effect) + 1):
				_add_if_open(state, front, Vector2i(center.x + dc, row), blockers)
		for dc in range(-summon_side_cols(effect), summon_side_cols(effect) + 1):
			if dc != 0:
				_add_if_open(state, sides, Vector2i(center.x + dc, center.y), blockers)
	return {"front": front, "side": sides}

static func _add_if_open(state, out: Array[Vector2i], cell: Vector2i, blockers: Array) -> void:
	if state.board.is_inside(cell) and not cell_blocked(state, cell, blockers):
		out.append(cell)

## 实际召唤数 = min(max_clones, 彻底空格数, cap 剩余名额)；任一为 0 则召唤 0 个（失败）。
static func summon_count(state, caster, effect: Dictionary, pools: Dictionary) -> int:
	var free: int = (pools.get("front", []) as Array).size() + (pools.get("side", []) as Array).size()
	var count := mini(max_clones(effect), free)
	if respect_board_cap(effect) and state != null and caster != null:
		var player = state.get_player(str(caster.side))
		if player != null:
			count = mini(count, maxi(0, player.board_piece_cap() - player.board_piece_count()))
	return maxi(0, count)

## 随机取格：先填满前方带，不够再从左右格取；rng 为空时按候选顺序（确定性回退）。
static func pick_summon_cells(pools: Dictionary, count: int, rng) -> Array[Vector2i]:
	var front: Array[Vector2i] = (pools.get("front", []) as Array).duplicate()
	var sides: Array[Vector2i] = (pools.get("side", []) as Array).duplicate()
	var result: Array[Vector2i] = []
	var need := maxi(0, count)
	var take := mini(need, front.size())
	result.append_array(pick_cells(front, take, rng))
	need -= take
	if need > 0:
		result.append_array(pick_cells(sides, need, rng))
	return result

## entry_seq 前→后：player 行升序 / enemy 行降序（由 forward_step 方向推导），同行 col 升序确定性 tiebreak。
static func order_entry_seq(cells: Array[Vector2i], side: String, effect: Dictionary) -> Array[Vector2i]:
	var result := cells.duplicate()
	if entry_seq_order(effect) != DEFAULT_ENTRY_SEQ_ORDER:
		return result
	var descending := forward_step(effect, side) > 0
	result.sort_custom(func(a, b) -> bool:
		if a.y != b.y:
			return a.y > b.y if descending else a.y < b.y
		return a.x < b.x
	)
	return result

## 移动落点是否被阻挡（越界 / 占用 / 地面宝器 / 护罩格），由 effect.move_blocked_by 驱动。
static func cell_blocked(state, cell: Vector2i, blockers: Array) -> bool:
	if state == null or state.board == null or not state.board.is_inside(cell):
		return true
	if blockers.has("occupied") and state.board.is_occupied(cell):
		return true
	if blockers.has("ground_treasure") and state.board.has_ground_treasure(cell):
		return true
	if blockers.has("protection_shield") and cell_shielded(state, cell):
		return true
	if blockers.has("fatian_footprint") and cell_in_fatian_footprint(state, cell):
		return true
	return false

## 该格是否存在生效中的画地为牢绑格护罩。
static func cell_shielded(state, cell: Vector2i) -> bool:
	for unit in state.units_by_entry():
		if unit == null or not unit.has_method("protection_shield_effect"):
			continue
		var effect = unit.protection_shield_effect()
		if typeof(effect) != TYPE_DICTIONARY or (effect as Dictionary).is_empty():
			continue
		var payload = (effect as Dictionary).get("payload", {})
		if typeof(payload) != TYPE_DICTIONARY:
			continue
		var raw = (payload as Dictionary).get("cell", unit.pos)
		if typeof(raw) == TYPE_VECTOR2I and raw == cell:
			return true
	return false

## 该格是否落在任一法天象地九宫 footprint 内（含自身中心格）。
static func cell_in_fatian_footprint(state, cell: Vector2i) -> bool:
	if state == null:
		return false
	for unit in state.units_by_entry():
		if unit == null or not FatianRulesDataScript.is_active(unit):
			continue
		if FatianRulesDataScript.footprint_cells_for(unit).has(cell):
			return true
	return false

static func clone_def(pieces: Dictionary, def_id: String) -> Dictionary:
	if def_id == "" or typeof(pieces) != TYPE_DICTIONARY or not pieces.has(def_id):
		return {}
	var value = pieces.get(def_id, {})
	return value if typeof(value) == TYPE_DICTIONARY else {}

static func clone_ids(infos: Array) -> Array:
	var result: Array = []
	for info in infos:
		result.append(str((info as Dictionary).get("unit_id", "")))
	return result

static func cast_records(state) -> Dictionary:
	var records = state.shenwai_cast_turn
	if typeof(records) != TYPE_DICTIONARY:
		records = {}
		state.shenwai_cast_turn = records
	return records

## 从候选中随机取 count 个不重复格；rng 为空时按候选顺序取（确定性回退，仅测试用）。
static func pick_cells(candidates: Array[Vector2i], count: int, rng) -> Array[Vector2i]:
	var pool := candidates.duplicate()
	var result: Array[Vector2i] = []
	for i in range(mini(count, pool.size())):
		var index := 0 if rng == null else int(rng.randi_range(0, pool.size() - 1))
		result.append(pool[index])
		pool.remove_at(index)
	return result

## 在 cell 生成一个分身：属性召唤时取半锁定，写公开绑定字段，落盘并入场。
static func summon_clone(
	state, caster, clone_def: Dictionary, effect: Dictionary, cell: Vector2i, ordinal: int
) -> Dictionary:
	var unit = BattleUnitScript.new()
	var clone_id := "shenwai_%s_%d" % [
		str(caster.battle_unit_id), int(state.shenwai_clone_seq) + ordinal
	]
	var atk := halve(int(caster.atk), effect, "atk_divisor")
	var max_hp := halve(int(caster.max_hp), effect, "hp_divisor")
	unit.setup_from_data(
		clone_id, clone_def_id(effect), clone_def,
		str(caster.side), cell, int(caster.star)
	)
	unit.atk = atk
	unit.max_hp = maxi(1, max_hp)
	unit.hp = unit.max_hp
	unit.shenwai_caster_id = str(caster.battle_unit_id)
	unit.shenwai_born_turn = int(state.get_player(str(caster.side)).own_turn_index)
	unit.entry_seq = state.next_entry_seq()
	state.board.place(clone_id, cell)
	state.get_player(str(caster.side)).add_unit(unit)
	return clone_info(clone_id, cell, atk, unit.max_hp)
