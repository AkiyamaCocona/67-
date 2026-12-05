class_name ActivationQueue
extends RefCounted

## 当前回合方的激活队列：排除对方、死亡、召唤失调、已行动单位。
## 排序：spd 降序 → battle_unit_id 升序。

static func build(units: Array, active_side: String) -> Array:
	var result: Array = []
	for unit in units:
		if unit == null:
			continue
		if unit.side != active_side:
			continue
		if not unit.is_alive():
			continue
		if unit.entered_board_this_turn:
			continue
		if unit.has_acted_this_turn:
			continue
		result.append(unit)

	result.sort_custom(func(a, b):
		if a.spd != b.spd:
			return a.spd > b.spd
		return a.battle_unit_id < b.battle_unit_id
	)
	return result
