extends RefCounted

## 火眼金睛标记的半回合倒计与失效清理。
## 独立文件，避免 MatchFlow ↔ HuoyanRules 的循环 preload。
## 纯逻辑：不读配置、不碰节点/网络/文件。


## 每进入一个半回合（任意一方）调用：所有标记倒计 1，并清理失效目标。
static func tick_all(state) -> Array:
	var expired: Array = []
	if state == null:
		return expired
	for unit in state.get_units():
		if unit == null:
			continue
		if not unit.has_mark():
			if unit.mark_half_turns <= 0:
				unit.clear_mark()
			continue
		var target = state.find_unit(str(unit.mark_target))
		if target == null or not target.is_alive() or target.side == unit.side:
			unit.clear_mark()
			expired.append(str(unit.battle_unit_id))
			continue
		unit.mark_half_turns -= 1
		if unit.mark_half_turns <= 0:
			unit.clear_mark()
			expired.append(str(unit.battle_unit_id))
	return expired
