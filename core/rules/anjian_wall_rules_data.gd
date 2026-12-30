class_name AnjianWallRulesData
extends RefCounted

## 保安安检技能「安检墙」纯数据叶子（decisions/0046）：
## 常量、错误码、数据解析、几何、伤害与事件构造；不做状态变更 / 不碰场景树 / 无随机。
## 全部数值与形状来自技能数据 effect `wall_placement`（不按 id 硬编码）：
##   wall_cells / wall_cells_by_star（基字段 1/3/5 默认 3；2★ 1×3 / 3★ 1×5）/
##   hp_per_cell / hp_per_cell_by_star（基 30；2★ 30 / 3★ 60）/
##   max_active_per_caster（默认 1）/ blocks_enemy_movement / ally_pass_through
##   （当前仅支持 true；快照 walls[] 不携带移动 flags，false 待未来格式支持后再开放）。
## 运行时按星取映射后连续截断：中格起向左右逐格延伸，遇占用/越界即停（不跨格、不分散）。
## 核心内部事件 cells 为 Vector2i；联机 capture 时再转公开 {col,row}。

const EFFECT_KIND := "wall_placement"
const ACTION_COST_ACTION := "action"
const TARGET_SELECTOR_EMPTY := "empty_cell"
const TARGET_PATTERN_CHEBYSHEV := "chebyshev"
const PHASE_TURN_ACTIONS := "TURN_ACTIONS"

const DEFAULT_TARGET_RANGE := 4
const MAX_TARGET_RANGE := 7
const DEFAULT_WALL_CELLS := 3
const MAX_WALL_CELLS := 5
const DEFAULT_HP_PER_CELL := 30
const MAX_HP_PER_CELL := 9999
const DEFAULT_MAX_ACTIVE_PER_CASTER := 1
const MAX_ACTIVE_PER_CASTER := 16
const MAX_GOLD_COST := 99

const EVENT_SPAWN := "spawn"
const EVENT_DAMAGED := "damaged"
const EVENT_DESTROYED := "destroyed"
const WALL_EVENTS_MAX := 4096
const WALLS_MAX := 128
const CELL_MAX := 7

const ERR_NO_MATCH := "ERR_NO_MATCH"
const ERR_PHASE := "ERR_PHASE"
const ERR_NOT_YOUR_TURN := "ERR_NOT_YOUR_TURN"
const ERR_PENDING_MERGE := "ERR_PENDING_MERGE"
const ERR_PENDING_CHEST := "ERR_PENDING_CHEST"
const ERR_NO_CASTER := "ERR_NO_CASTER"
const ERR_NO_ABILITY := "ERR_NO_ABILITY"
const ERR_NO_EFFECT := "ERR_NO_EFFECT"
const ERR_CANNOT_ACT := "ERR_CANNOT_ACT"
const ERR_NOT_ENOUGH_GOLD := "ERR_NOT_ENOUGH_GOLD"
const ERR_WALL_EXISTS := "ERR_WALL_EXISTS"
const ERR_INVALID_CELL := "ERR_INVALID_CELL"
const ERR_OCCUPIED := "ERR_OCCUPIED"
const ERR_NO_EMPTY_CELL := "ERR_NO_EMPTY_CELL"
const ERR_WALL_NOT_FOUND := "ERR_WALL_NOT_FOUND"
const ERR_FRIENDLY_WALL := "ERR_FRIENDLY_WALL"
const ERR_OUT_OF_RANGE := "ERR_OUT_OF_RANGE"
const ERR_INVALID_TARGET := "ERR_INVALID_TARGET"
const ERR_CANNOT_ATTACK := "ERR_CANNOT_ATTACK"

const AttackDamageRulesScript := preload("res://core/rules/attack_damage_rules.gd")
const TreasureRulesScript := preload("res://core/rules/treasure_rules.gd")


## 数据里 type == wall_placement 的效果字典；没有返回 {}。
static func wall_effect(ability: Dictionary) -> Dictionary:
	if typeof(ability) != TYPE_DICTIONARY or ability.is_empty():
		return {}
	var effects = ability.get("effects", [])
	if typeof(effects) != TYPE_ARRAY:
		return {}
	for item in effects:
		if typeof(item) == TYPE_DICTIONARY \
			and str((item as Dictionary).get("type", "")) == EFFECT_KIND:
			return item
	return {}


static func is_anjian_ability(ability: Dictionary) -> bool:
	return not wall_effect(ability).is_empty()


## 施放前置支持范围（ConfigDB 已校验）：active + action + empty_cell + chebyshev + range 1..7。
static func is_supported_cast_ability(ability: Dictionary) -> bool:
	if wall_effect(ability).is_empty():
		return false
	if str(ability.get("type", "")) != "active":
		return false
	if str(ability.get("action_cost", "")) != ACTION_COST_ACTION:
		return false
	var target := target_config(ability)
	var selector := str(target.get("selector", TARGET_SELECTOR_EMPTY))
	var pattern := str(target.get("pattern", TARGET_PATTERN_CHEBYSHEV))
	if selector != TARGET_SELECTOR_EMPTY or pattern != TARGET_PATTERN_CHEBYSHEV:
		return false
	var raw_range = target.get("range", DEFAULT_TARGET_RANGE)
	if typeof(raw_range) != TYPE_INT and typeof(raw_range) != TYPE_FLOAT:
		return false
	var range_value := int(raw_range)
	return range_value >= 1 and range_value <= MAX_TARGET_RANGE


static func effect_value(effect: Dictionary, key: String, default_value = null):
	if typeof(effect) != TYPE_DICTIONARY or not effect.has(key):
		return default_value
	return effect.get(key)


static func target_config(ability: Dictionary) -> Dictionary:
	var raw = ability.get("target", {})
	return raw if typeof(raw) == TYPE_DICTIONARY else {}


static func target_range(ability: Dictionary) -> int:
	var raw = target_config(ability).get("range", DEFAULT_TARGET_RANGE)
	if typeof(raw) != TYPE_INT and typeof(raw) != TYPE_FLOAT:
		return DEFAULT_TARGET_RANGE
	return clampi(int(raw), 1, MAX_TARGET_RANGE)


static func gold_cost_for(ability: Dictionary) -> int:
	var raw = ability.get("gold_cost", 0)
	if typeof(raw) != TYPE_INT and typeof(raw) != TYPE_FLOAT:
		return 0
	return clampi(int(raw), 0, MAX_GOLD_COST)


static func action_cost_for(ability: Dictionary) -> String:
	return str(ability.get("action_cost", ACTION_COST_ACTION))


## 按星级覆盖取值：by_star_key 表命中 str(star)（兼容 int 键）用覆盖值，否则回退基字段。
static func _star_value(
	effect: Dictionary, base_key: String, by_star_key: String, star: int, default_value
):
	if typeof(effect) == TYPE_DICTIONARY:
		var raw_table = effect.get(by_star_key, null)
		if typeof(raw_table) == TYPE_DICTIONARY:
			var table: Dictionary = raw_table
			var key := clampi(star, 1, 3)
			if table.has(str(key)):
				return table[str(key)]
			if table.has(key):
				return table[key]
	return effect_value(effect, base_key, default_value)


static func wall_cells_count(effect: Dictionary, star := 1) -> int:
	var raw = _star_value(effect, "wall_cells", "wall_cells_by_star", star, DEFAULT_WALL_CELLS)
	if typeof(raw) != TYPE_INT and typeof(raw) != TYPE_FLOAT:
		return DEFAULT_WALL_CELLS
	var count := clampi(int(raw), 1, MAX_WALL_CELLS)
	if count % 2 == 0:
		count = maxi(1, count - 1)
	return count


static func hp_per_cell(effect: Dictionary, star := 1) -> int:
	var raw = _star_value(effect, "hp_per_cell", "hp_per_cell_by_star", star, DEFAULT_HP_PER_CELL)
	if typeof(raw) != TYPE_INT and typeof(raw) != TYPE_FLOAT:
		return DEFAULT_HP_PER_CELL
	return clampi(int(raw), 1, MAX_HP_PER_CELL)


static func max_active_per_caster(effect: Dictionary) -> int:
	var raw = effect_value(effect, "max_active_per_caster", DEFAULT_MAX_ACTIVE_PER_CASTER)
	if typeof(raw) != TYPE_INT and typeof(raw) != TYPE_FLOAT:
		return DEFAULT_MAX_ACTIVE_PER_CASTER
	return clampi(int(raw), 1, MAX_ACTIVE_PER_CASTER)


static func wall_movement_flags(effect: Dictionary) -> Dictionary:
	return {
		"blocks_enemy_movement": _bool_value(effect, "blocks_enemy_movement", true),
		"ally_pass_through": _bool_value(effect, "ally_pass_through", true),
	}


static func _bool_value(data: Dictionary, key: String, default_value: bool) -> bool:
	if typeof(data) != TYPE_DICTIONARY or not data.has(key):
		return default_value
	var value = data[key]
	if typeof(value) == TYPE_BOOL:
		return bool(value)
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		return int(value) != 0
	return default_value


## 候选格：中格 + 左右（wall_cells 1/3/5），顺序从左到右（col 升序）；不含边界/占用过滤。
static func candidate_cells(center: Vector2i, effect: Dictionary, star := 1) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var half := (wall_cells_count(effect, star) - 1) / 2
	for offset in range(-half, half + 1):
		cells.append(Vector2i(center.x + offset, center.y))
	return cells


## 实际生成格（连续截断）：中格必须在盘内且完全空格（非法返回 []）；
## 从中心向左右逐格延伸最多 half 格，遇越界/占用立即停止（严禁跳过占用格取更远格）；
## 结果按 col 升序：左侧从远到近 + 中格 + 右侧从近到远（1×1 .. 1×5）。
static func wall_cells_at(
	board, center: Vector2i, effect: Dictionary, star := 1
) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if board == null or not board.is_inside(center) or board.is_occupied(center):
		return result
	var half := (wall_cells_count(effect, star) - 1) / 2
	var left: Array[Vector2i] = []
	for k in range(1, half + 1):
		var left_cell: Vector2i = center + Vector2i(-k, 0)
		if not board.is_inside(left_cell) or board.is_occupied(left_cell):
			break
		left.append(left_cell)
	left.reverse()
	result.append_array(left)
	result.append(center)
	for k in range(1, half + 1):
		var right_cell: Vector2i = center + Vector2i(k, 0)
		if not board.is_inside(right_cell) or board.is_occupied(right_cell):
			break
		result.append(right_cell)
	return result


static func wall_hp_for(cell_count: int, effect: Dictionary, star := 1) -> int:
	return maxi(1, cell_count) * hp_per_cell(effect, star)


## 技能描述键按星覆盖：description_key_by_star[str(clamp(star,1,3))] 非空优先，
## 否则回退 description_key；通用逻辑，不硬编码技能/棋子 id（ConfigDB 校验同键）。
static func description_key_for_star(ability: Dictionary, star: int) -> String:
	var fallback := str(ability.get("description_key", ""))
	var raw_table = ability.get("description_key_by_star", null)
	if typeof(raw_table) != TYPE_DICTIONARY:
		return fallback
	var table: Dictionary = raw_table
	var key := clampi(star, 1, 3)
	for candidate in [str(key), key]:
		if table.has(candidate):
			var value := str(table[candidate])
			if value != "":
				return value
	return fallback


static func wall_id_for(serial: int, _effect: Dictionary = {}) -> String:
	return "wall_%d" % serial


## 攻击墙的原始伤害：
## - 英雄：当前商店等级星级点数（AttackDamageRules.hero_damage_for）。
## - 普通棋子：max(1, floor(atk * (1 + damage_bonus)))（无目标侧减伤/易伤/暴击；真伤同值）。
static func wall_damage_for(state, attacker, _treasures: Dictionary = {}) -> int:
	if attacker == null:
		return 0
	if bool(attacker.is_hero):
		return maxi(1, int(AttackDamageRulesScript.hero_damage_for(state, attacker)))
	var base := float(attacker.atk) * (1.0 + float(attacker.damage_bonus))
	return maxi(1, int(floor(base)))


## 攻击墙的表现是否按远程（弹道）播放：口径对齐现有普攻 ranged（有效 rng > 1）。
static func wall_damaged_ranged(attacker, treasures: Dictionary = {}) -> bool:
	if attacker == null:
		return false
	if bool(attacker.is_hero):
		return maxi(1, int(attacker.rng)) > 1
	var profile: Dictionary = TreasureRulesScript.effective_attack(attacker, treasures)
	return maxi(1, int(profile.get("rng", attacker.rng))) > 1


static func make_spawn_event(
	wall_id: String, owner_id: String, owner_side: String,
	cells: Array, hp: int, max_hp: int
) -> Dictionary:
	return {
		"type": EVENT_SPAWN,
		"wall_id": wall_id,
		"owner_id": owner_id,
		"owner_side": owner_side,
		"cells": cells.duplicate(true),
		"hp": hp,
		"max_hp": max_hp,
	}


static func make_damaged_event(
	wall_id: String, owner_id: String, owner_side: String, attacker_id: String,
	target_cell: Vector2i, cells: Array, damage: int, hp: int, max_hp: int, ranged: bool
) -> Dictionary:
	return {
		"type": EVENT_DAMAGED,
		"wall_id": wall_id,
		"owner_id": owner_id,
		"owner_side": owner_side,
		"attacker_id": attacker_id,
		"target_cell": target_cell,
		"cells": cells.duplicate(true),
		"damage": damage,
		"hp": hp,
		"max_hp": max_hp,
		"ranged": ranged,
	}


static func make_destroyed_event(
	wall_id: String, owner_id: String, owner_side: String, cells: Array
) -> Dictionary:
	return {
		"type": EVENT_DESTROYED,
		"wall_id": wall_id,
		"owner_id": owner_id,
		"owner_side": owner_side,
		"cells": cells.duplicate(true),
	}


## 三合待放置（head + 队列）已预留的 unit_id；reserve_merge_unit_id 避让防重号。
static func pending_reserved_ids(state) -> Dictionary:
	var ids: Dictionary = {}
	if state == null:
		return ids
	var queue: Array = state.pending_merge_queue if "pending_merge_queue" in state else []
	var head = state.pending_merge if "pending_merge" in state else {}
	for pending in ([head] + queue):
		if typeof(pending) == TYPE_DICTIONARY:
			var uid := str((pending as Dictionary).get("unit_id", ""))
			if uid != "":
				ids[uid] = true
	return ids


## 生成避让 reserved / 已存在单位的新 unit_id（自增 player.unit_serial）。
static func reserve_unique_unit_id(player, piece_id: String, reserved: Dictionary) -> String:
	if player == null:
		return ""
	player.unit_serial = int(player.unit_serial) + 1
	var unit_id := "%s_%s_%d" % [str(player.side), piece_id, int(player.unit_serial)]
	while reserved.has(unit_id) or player.get_unit(unit_id) != null:
		player.unit_serial = int(player.unit_serial) + 1
		unit_id = "%s_%s_%d" % [str(player.side), piece_id, int(player.unit_serial)]
	return unit_id
