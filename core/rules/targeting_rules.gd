class_name TargetingRules
extends RefCounted

## 攻击范围：
## - attack_pattern = "any"：切比雪夫距离（1 星 rng=1 → 周围 8 格）
## - attack_pattern = "orthogonal"：曼哈顿距离（默认）
## - attack_pattern = "forward_arc"：正前方 rng 行 × 3 列（横向 ±1）
## 宝器可通过 TreasureRules.effective_attack 给有效 rng 加值（形状不变）。

const TreasureRulesScript := preload("res://core/rules/treasure_rules.gd")
const FatianRulesDataScript := preload("res://core/rules/fatian_rules_data.gd")

## 前方 = 朝对手英雄初始位置：player 向上（-1），enemy 向下（+1）。
const FORWARD_ARC := "forward_arc"
const FORWARD_ARC_HALF_WIDTH := 1

const ORTHOGONAL := [
	Vector2i(1, 0),
	Vector2i(-1, 0),
	Vector2i(0, 1),
	Vector2i(0, -1),
]


static func attack_cells(unit, treasures := {}) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if unit == null:
		return result
	# 法天象地：8 向切比雪夫，R 含宝器射程加成（默认 3 → 40 格，持定海神针 4 → 72 格）；
	# 自身 3×3 不是目标也不阻挡（无视线）。
	var fatian_cells := FatianRulesDataScript.attack_cells_for(unit, treasures)
	if not fatian_cells.is_empty():
		return fatian_cells
	var profile: Dictionary = TreasureRulesScript.effective_attack(unit, treasures)
	var pattern := str(profile.get("attack_pattern", "orthogonal"))
	var radius := maxi(1, int(profile.get("rng", 1)))

	if pattern == FORWARD_ARC:
		return _forward_arc_cells(unit, radius)

	if pattern == "any":
		for dx in range(-radius, radius + 1):
			for dy in range(-radius, radius + 1):
				if dx == 0 and dy == 0:
					continue
				if maxi(absi(dx), absi(dy)) <= radius:
					result.append(unit.pos + Vector2i(dx, dy))
	else:
		for dx in range(-radius, radius + 1):
			for dy in range(-radius, radius + 1):
				if dx == 0 and dy == 0:
					continue
				if absi(dx) + absi(dy) <= radius:
					result.append(unit.pos + Vector2i(dx, dy))

	return result


static func is_in_attack_range(attacker, target, treasures := {}) -> bool:
	if attacker == null or target == null:
		return false
	if not attacker.is_alive() or not target.is_alive():
		return false
	return is_in_attack_range_to_cell(attacker, target.pos, treasures)


## 只看攻击者射程与目标坐标，不检查目标是否存活。
## 联机动画需要根据快照反推“攻击了哪个已经被移除的单位”时使用。
static func is_in_attack_range_to_cell(attacker, target_pos: Vector2i, treasures := {}) -> bool:
	if attacker == null:
		return false
	if FatianRulesDataScript.is_active(attacker):
		return FatianRulesDataScript.in_attack_range(attacker, target_pos, treasures)
	var profile: Dictionary = TreasureRulesScript.effective_attack(attacker, treasures)
	var pattern := str(profile.get("attack_pattern", "orthogonal"))
	var radius := maxi(1, int(profile.get("rng", 1)))
	var delta: Vector2i = target_pos - attacker.pos
	if pattern == FORWARD_ARC:
		var depth: int = delta.y * forward_sign(attacker)
		if depth < 1 or depth > radius:
			return false
		return absi(delta.x) <= FORWARD_ARC_HALF_WIDTH
	if pattern == "any":
		return maxi(absi(delta.x), absi(delta.y)) <= radius
	return absi(delta.x) + absi(delta.y) <= radius


## 前方 = 朝对手英雄初始位置：player 向上（-1），enemy 向下（+1）。
static func forward_sign(unit) -> int:
	if unit != null and str(unit.side) == "enemy":
		return 1
	return -1


## 正前方 rng 行 × 3 列（横向 ±1）：rng=1 为前方三格，rng=2 为前方 2 行 × 3 列。
static func _forward_arc_cells(unit, radius := 1) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var forward := forward_sign(unit)
	var depth := maxi(1, radius)
	for step in range(1, depth + 1):
		for lateral in range(-FORWARD_ARC_HALF_WIDTH, FORWARD_ARC_HALF_WIDTH + 1):
			result.append(unit.pos + Vector2i(lateral, forward * step))
	return result


## 攻击指定格是否合法（敌方攻击多格法天象地单位时，按玩家悬停/点击的 footprint 格判射程）。
## cell 必须确属 target 当前 footprint（board.unit_at(cell) == target.battle_unit_id），
## 逐格判定：不按单位中心、不做「任一格在程内即整体命中」、不自动吸附最近格。
## 嘲讽 / 护罩 / 隐身 / 真视等过滤由 AttackRules 的单位级逻辑负责，本函数只做 footprint + 射程。
static func can_attack_cell(state, attacker, target, cell: Vector2i, treasures := {}) -> bool:
	if state == null or attacker == null or target == null:
		return false
	var board = state.board
	if board == null or not board.is_inside(cell):
		return false
	if str(board.unit_at(cell)) != str(target.battle_unit_id):
		return false
	# is_in_attack_range_to_cell 已支持任意目标格；「攻击者是法天象地」分支保持不动。
	return is_in_attack_range_to_cell(attacker, cell, treasures)


## target_cell = Vector2i(-1,-1) 哨兵 = 未指定：回退旧「单位中心格」行为，
## 保证 1×1 单位与所有未传参的内部调用完全不变。
static func can_attack_unit(
	attacker, target, treasures := {}, target_cell := Vector2i(-1, -1)
) -> bool:
	if attacker == null or target == null:
		return false
	if attacker.side == target.side:
		return false
	if target_cell != Vector2i(-1, -1):
		if not attacker.is_alive() or not target.is_alive():
			return false
		return is_in_attack_range_to_cell(attacker, target_cell, treasures)
	return is_in_attack_range(attacker, target, treasures)


static func enemy_cells_in_range(
	board, attacker, units_by_id: Dictionary, treasures := {}
) -> Dictionary:
	var result: Dictionary = {}
	for cell in attack_cells(attacker, treasures):
		if not board.is_inside(cell):
			continue
		var unit_id: String = board.unit_at(cell)
		if unit_id == "":
			continue
		var target = units_by_id.get(unit_id, null)
		if target != null and can_attack_unit(attacker, target, treasures):
			result[cell] = unit_id
	return result
