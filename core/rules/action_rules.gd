class_name ActionRules
extends RefCounted

## 行动规则（H2 已确认部分）：
## - 召唤失调：新上阵/新召唤当回合不能激活。
## - 四选一：移动/普攻/主动技能/待机。
## - 默认不反击（反击不在这里实现）。


static func is_summoning_sick(unit) -> bool:
	return unit != null and unit.entered_board_this_turn


static func can_activate(unit) -> bool:
	if unit == null:
		return false
	if not unit.is_alive():
		return false
	if unit.has_acted_this_turn:
		return false
	if unit.entered_board_this_turn:
		return false
	return true


static func available_actions(unit) -> Array[String]:
	var result: Array[String] = []
	if not can_activate(unit):
		return result
	result.append("move")
	result.append("attack")
	result.append("ability")
	result.append("wait")
	return result


static func can_move(unit) -> bool:
	return can_activate(unit)


static func can_attack(unit) -> bool:
	return can_activate(unit)


static func can_use_ability(unit) -> bool:
	return can_activate(unit)


static func can_wait(unit) -> bool:
	return can_activate(unit)
