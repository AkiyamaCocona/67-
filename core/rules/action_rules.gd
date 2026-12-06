class_name ActionRules
extends RefCounted

## 行动规则（H2 已确认部分）：
## - 召唤失调：新上阵/新召唤当回合不能行动。
## - 四选一：移动/普攻/主动技能/待机。
## - 默认不反击（反击不在这里实现）。
## - 没有速度队列；行动顺序由玩家决定。


static func is_summoning_sick(unit) -> bool:
	return unit != null and unit.entered_board_this_turn


## 单位自身是否还能行动（不检查阵营；阵营由 ActionWindow 检查）。
static func can_act(unit) -> bool:
	if unit == null:
		return false
	if not unit.is_alive():
		return false
	if unit.has_acted_this_turn:
		return false
	if unit.entered_board_this_turn:
		return false
	return true


## 旧名兼容：不再表示“激活队列”，只表示单位还能行动。
static func can_activate(unit) -> bool:
	return can_act(unit)


static func available_actions(unit) -> Array[String]:
	var result: Array[String] = []
	if not can_act(unit):
		return result
	result.append("move")
	result.append("attack")
	result.append("ability")
	result.append("wait")
	return result


static func can_move(unit) -> bool:
	return can_act(unit)


static func can_attack(unit) -> bool:
	return can_act(unit)


static func can_use_ability(unit) -> bool:
	return can_act(unit)


static func can_wait(unit) -> bool:
	return can_act(unit)
