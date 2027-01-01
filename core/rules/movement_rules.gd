class_name MovementRules
extends RefCounted

## BFS 移动。单位阻挡路径；不能停在已占用格。
## 地面宝器视为占据格：普通单位阻挡；猴哥可把该格作为落点（拾取）但不能穿过。
## 方向由单位的 move_pattern 决定：
## - orthogonal（默认）：上下左右 4 方向；
## - diagonal：四个斜向；
## - any：8 方向（切比雪夫距离）；
## - airwalk：凌空前向跳跃（只看落点，可跨越中间格）。

## 凌空（airwalk）：docs/prompts/新棋子设计卡-猴哥.md。
## - 朝对手英雄初始位置移动：player 向上（row-1），enemy 向下（row+1）。
## - 只看落点：落点可进入即可，中间格完全无视。
## - 1★ 正前 1–2 格；2★ 正前 1–3 格；3★ 前方 3 行 × 3 列（不含自己所在行）。
const TreasureRulesScript := preload("res://core/rules/treasure_rules.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")
const ActionRulesScript := preload("res://core/rules/action_rules.gd")
const FatianRulesDataScript := preload("res://core/rules/fatian_rules_data.gd")
const FatianRulesScript := preload("res://core/rules/fatian_rules.gd")
const MoveThresholdRulesScript := preload("res://core/rules/move_threshold_rules.gd")
const AIRWALK := "airwalk"
const AIRWALK_LINE_MAX_BY_STAR := [2, 3, 3]
const AIRWALK_BOX_STAR := 3
const AIRWALK_BOX_DEPTH := 3
const AIRWALK_BOX_HALF_WIDTH := 1

const ORTHOGONAL := [
	Vector2i(1, 0),
	Vector2i(-1, 0),
	Vector2i(0, 1),
	Vector2i(0, -1),
]
const DIAGONAL := [
	Vector2i(1, 1),
	Vector2i(1, -1),
	Vector2i(-1, 1),
	Vector2i(-1, -1),
]
const ANY := [
	Vector2i(1, 0),
	Vector2i(-1, 0),
	Vector2i(0, 1),
	Vector2i(0, -1),
	Vector2i(1, 1),
	Vector2i(1, -1),
	Vector2i(-1, 1),
	Vector2i(-1, -1),
]


static func directions_for(unit) -> Array:
	if unit == null:
		return ORTHOGONAL
	match str(unit.move_pattern):
		"diagonal":
			return DIAGONAL
		"any":
			return ANY
		_:
			return ORTHOGONAL


static func reachable_cells(board, unit, abilities: Dictionary = {}) -> Dictionary:
	var result: Dictionary = {}
	if board == null or unit == null or not unit.is_alive():
		return result
	if ActionRulesScript.is_frozen(unit):
		return result

	# 法天象地：绿格画内圈 8 格（方案乙），候选格的新 3×3 除自身占格外须全空且在盘内。
	if FatianRulesDataScript.is_active(unit):
		for candidate in FatianRulesDataScript.inner_ring_for(unit):
			var footprint: Array[Vector2i] = FatianRulesDataScript.square_cells(
				candidate,
				maxi(1, int(FatianRulesDataScript.form_of(unit).get(
					"footprint_radius", FatianRulesDataScript.DEFAULT_FOOTPRINT_RADIUS
				)))
			)
			if board.can_occupy_cells(unit.battle_unit_id, footprint, true):
				result[candidate] = true
		return result

	if str(unit.move_pattern) == AIRWALK:
		return _airwalk_cells(board, unit)

	var start: Vector2i = unit.pos
	var frontier: Array[Vector2i] = [start]
	var distance: Dictionary = {start: 0}
	var directions: Array = directions_for(unit)
	var max_steps: int = MoveThresholdRulesScript.effective_mov(unit, abilities)

	while not frontier.is_empty():
		var current: Vector2i = frontier.pop_front()
		var current_distance := int(distance[current])
		if current_distance >= max_steps:
			continue

		for direction in directions:
			var next_cell: Vector2i = current + direction
			if not board.is_inside(next_cell):
				continue
			if distance.has(next_cell):
				continue
			if board.has_wall(next_cell):
				# 安检墙：己方无视阻挡可穿过（计步、不可停）；敌方视为阻挡。
				if not _wall_transit_allowed(board, unit, next_cell):
					continue
				distance[next_cell] = current_distance + 1
				frontier.append(next_cell)
				continue
			if board.is_occupied(next_cell):
				# 地面宝器：普通单位视为阻挡；猴哥可以走上去拾取，但不能穿过。
				if _can_enter_ground_treasure(board, unit, next_cell):
					result[next_cell] = true
				continue

			distance[next_cell] = current_distance + 1
			result[next_cell] = true
			frontier.append(next_cell)

	result.erase(start)
	return result


static func find_path(
	board, unit, target: Vector2i, abilities: Dictionary = {}
) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	if board == null or unit == null or not unit.is_alive():
		return path
	if ActionRulesScript.is_frozen(unit):
		return path
	if not board.is_inside(target):
		return path
	var target_ground := _can_enter_ground_treasure(board, unit, target)
	if board.is_occupied(target) and not target_ground:
		return path

	var start: Vector2i = unit.pos
	if start == target:
		return path

	if str(unit.move_pattern) == AIRWALK:
		# 凌空是直接跳向落点，没有逐格路径；动画按 from → to 处理。
		if can_move_to(board, unit, target, abilities):
			path.append(target)
		return path

	var frontier: Array[Vector2i] = [start]
	var distance: Dictionary = {start: 0}
	var came_from: Dictionary = {start: start}
	var directions: Array = directions_for(unit)
	var max_steps: int = MoveThresholdRulesScript.effective_mov(unit, abilities)

	while not frontier.is_empty():
		var current: Vector2i = frontier.pop_front()
		var current_distance := int(distance[current])
		if current_distance >= max_steps:
			continue

		for direction in directions:
			var next_cell: Vector2i = current + direction
			if not board.is_inside(next_cell):
				continue
			if distance.has(next_cell):
				continue
			if board.has_wall(next_cell):
				# 安检墙：己方路径可穿过墙格（计入步数），敌方视为阻挡；落点已在入口拒绝墙格。
				if not _wall_transit_allowed(board, unit, next_cell):
					continue
				distance[next_cell] = current_distance + 1
				came_from[next_cell] = current
				frontier.append(next_cell)
				continue
			if board.is_occupied(next_cell):
				if next_cell == target and target_ground:
					var ground_path: Array[Vector2i] = [target]
					var ground_node: Vector2i = current
					while ground_node != start:
						ground_path.push_front(ground_node)
						ground_node = came_from[ground_node]
					return ground_path
				continue

			distance[next_cell] = current_distance + 1
			came_from[next_cell] = current

			if next_cell == target:
				var node: Vector2i = target
				while node != start:
					path.push_front(node)
					node = came_from[node]
				return path

			frontier.append(next_cell)

	return path


## 前方 = 朝对手英雄初始位置：player 向上（-1），enemy 向下（+1）。
static func forward_sign(unit) -> int:
	if unit != null and str(unit.side) == "enemy":
		return 1
	return -1


## 凌空可达格：只看落点是否可进入；中间格不参与判定。
static func _airwalk_cells(board, unit) -> Dictionary:
	var result: Dictionary = {}
	var forward := forward_sign(unit)
	var star := clampi(int(unit.star), 1, 3)
	if star >= AIRWALK_BOX_STAR:
		for depth in range(1, AIRWALK_BOX_DEPTH + 1):
			for lateral in range(-AIRWALK_BOX_HALF_WIDTH, AIRWALK_BOX_HALF_WIDTH + 1):
				_add_if_enterable(board, unit, result, unit.pos + Vector2i(lateral, forward * depth))
	else:
		var max_range: int = AIRWALK_LINE_MAX_BY_STAR[star - 1]
		for step in range(1, max_range + 1):
			_add_if_enterable(board, unit, result, unit.pos + Vector2i(0, forward * step))
	return result


static func _add_if_enterable(board, unit, result: Dictionary, cell: Vector2i) -> void:
	if not board.is_inside(cell):
		return
	if board.is_occupied(cell) and not _can_enter_ground_treasure(board, unit, cell):
		return
	result[cell] = true


static func _can_enter_ground_treasure(board, unit, cell: Vector2i) -> bool:
	return board != null and board.has_ground_treasure(cell) \
		and TreasureRulesScript.can_pick_up_ground(unit)


## 墙格能否作为通行节点（不可停）：己方按 ally_pass_through，敌方按 blocks_enemy_movement。
static func _wall_transit_allowed(board, unit, cell: Vector2i) -> bool:
	if board == null or unit == null:
		return false
	var wall_id: String = board.wall_at(cell)
	if wall_id == "":
		return false
	var info: Dictionary = board.wall_info(wall_id)
	if info.is_empty():
		return false
	var flags: Dictionary = board.wall_flags(wall_id)
	if str(info.get("owner_side", "")) == str(unit.side):
		return bool(flags.get("ally_pass_through", true))
	return not bool(flags.get("blocks_enemy_movement", true))


static func can_move_to(
	board, unit, target: Vector2i, abilities: Dictionary = {}
) -> bool:
	return reachable_cells(board, unit, abilities).has(target)


## 成功移动后（普通移动 / 凌空）若单位在护罩内则提前结束护罩（移动完成后整座消失）。
## state 可选：传入时记录公开 shield_events，不传也照常结束单位自身的护罩效果。
## 行动校验：普通移动类别不可用时拒绝（每回合一种行动 / 三头六臂移动额度已用 / 召唤失调）。
static func move_unit(
	board, unit, target: Vector2i, abilities: Dictionary = {}, state = null
) -> bool:
	# 法天象地的整片平移走 FatianRules（9 格一起搬、算普通移动、耗行动）。
	if FatianRulesDataScript.is_active(unit):
		if state == null:
			return false
		var result: Dictionary = FatianRulesScript.move(
			state, str(unit.battle_unit_id), target
		)
		return bool(result.get("ok", false))
	if not ActionRulesScript.can_move(unit):
		return false
	if not can_move_to(board, unit, target, abilities):
		return false
	var from_cell: Vector2i = unit.pos
	if board.has_ground_treasure(target):
		var picked: Dictionary = TreasureRulesScript.pickup_ground_treasure(
			board, unit, target, abilities
		)
		if not bool(picked.get("ok", false)):
			return false
		ProtectionShieldRulesScript.end_on_leave_cell(state, unit, from_cell, "moved")
		return true
	if not board.move(unit.pos, target):
		return false
	unit.pos = target
	ProtectionShieldRulesScript.end_on_leave_cell(state, unit, from_cell, "moved")
	return true
