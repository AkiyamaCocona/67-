class_name TargetingRules
extends RefCounted

## 攻击范围：
## - attack_pattern = "any"：切比雪夫距离（1 星 rng=1 → 周围 8 格）
## - attack_pattern = "orthogonal"：曼哈顿距离（默认）
## - attack_pattern = "forward_arc"：只打正前方三格（左上/正前/右上），目前按 rng=1 定义

## 前方 = 朝对手英雄初始位置：player 向上（-1），enemy 向下（+1）。
const FORWARD_ARC := "forward_arc"
const FORWARD_ARC_HALF_WIDTH := 1

const ORTHOGONAL := [
	Vector2i(1, 0),
	Vector2i(-1, 0),
	Vector2i(0, 1),
	Vector2i(0, -1),
]


static func attack_cells(unit) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if unit == null:
		return result

	if str(unit.attack_pattern) == FORWARD_ARC:
		return _forward_arc_cells(unit)

	var radius := maxi(1, unit.rng)
	if unit.attack_pattern == "any":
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


static func is_in_attack_range(attacker, target) -> bool:
	if attacker == null or target == null:
		return false
	if not attacker.is_alive() or not target.is_alive():
		return false
	return is_in_attack_range_to_cell(attacker, target.pos)


## 只看攻击者射程与目标坐标，不检查目标是否存活。
## 联机动画需要根据快照反推“攻击了哪个已经被移除的单位”时使用。
static func is_in_attack_range_to_cell(attacker, target_pos: Vector2i) -> bool:
	if attacker == null:
		return false
	var delta: Vector2i = target_pos - attacker.pos
	if str(attacker.attack_pattern) == FORWARD_ARC:
		return delta.y == forward_sign(attacker) and absi(delta.x) <= FORWARD_ARC_HALF_WIDTH
	var radius := maxi(1, attacker.rng)
	if attacker.attack_pattern == "any":
		return maxi(absi(delta.x), absi(delta.y)) <= radius
	return absi(delta.x) + absi(delta.y) <= radius


## 前方 = 朝对手英雄初始位置：player 向上（-1），enemy 向下（+1）。
static func forward_sign(unit) -> int:
	if unit != null and str(unit.side) == "enemy":
		return 1
	return -1


## 前方三格（rng=1）；目前 forward_arc 不支持更大射程。
static func _forward_arc_cells(unit) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var forward := forward_sign(unit)
	for lateral in range(-FORWARD_ARC_HALF_WIDTH, FORWARD_ARC_HALF_WIDTH + 1):
		result.append(unit.pos + Vector2i(lateral, forward))
	return result


static func can_attack_unit(attacker, target) -> bool:
	if attacker == null or target == null:
		return false
	if attacker.side == target.side:
		return false
	return is_in_attack_range(attacker, target)


static func enemy_cells_in_range(board, attacker, units_by_id: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for cell in attack_cells(attacker):
		if not board.is_inside(cell):
			continue
		var unit_id: String = board.unit_at(cell)
		if unit_id == "":
			continue
		var target = units_by_id.get(unit_id, null)
		if target != null and can_attack_unit(attacker, target):
			result[cell] = unit_id
	return result
