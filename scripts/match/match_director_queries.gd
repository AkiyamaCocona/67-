extends RefCounted

## 导演的查询域：可行动 / 绿框高亮 / 可 hover 的单位 id。
## 由 match_director.gd 持有并转发；只读状态，不改任何东西。

const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const ActionWindowScript := preload("res://core/rules/action_window.gd")
const AbilityRulesScript := preload("res://core/rules/ability_rules.gd")

var _d = null


## director 是 match_director.gd 实例；只读它的 state 与配置。
func setup(director) -> void:
	_d = director


## 当前方可行动单位 id（ActionWindow：无队列、无排序）。
func actionable_unit_ids() -> Array:
	var state = _d.state
	if state == null or state.is_pending_merge() or state.is_pending_chest():
		return []
	return _unit_ids_for_active_side()


## 绿框高亮集合：普通可行动 ∪ 还有可释放的免费技能（不消耗行动）。
## 只做显示；左键选择/移动仍只认 actionable_unit_ids()。
func highlightable_unit_ids() -> Array:
	var ids: Array = actionable_unit_ids()
	var state = _d.state
	if state == null or state.is_match_over() \
		or state.phase != MatchFlowScript.PHASE_TURN_ACTIONS \
		or state.is_pending_merge() or state.is_pending_chest():
		return ids
	for unit in state.get_units():
		if unit == null or not unit.is_alive() or unit.side != state.active_side:
			continue
		var unit_id := str(unit.battle_unit_id)
		if ids.has(unit_id):
			continue
		if _has_free_ability_available(unit):
			ids.append(unit_id)
	return ids


## 该单位是否有「不消耗行动」且此刻可释放的技能（数据驱动，按效果类型分发）。
func _has_free_ability_available(unit) -> bool:
	var config = _d.get_node_or_null("/root/ConfigDB")
	if config == null or unit == null:
		return false
	for ability_id in unit.abilities:
		var ability: Dictionary = config.get_ability(str(ability_id))
		if ability.is_empty():
			continue
		if AbilityRulesScript.can_use_free(_d.state, unit, ability):
			return true
	return false


## 宝箱强制选择期间仍可 hover 的单位：与“若无宝箱时可行动”一致，但不点亮边框、不接点击。
func hoverable_unit_ids() -> Array:
	var state = _d.state
	if state == null or state.is_match_over() \
		or state.phase != MatchFlowScript.PHASE_TURN_ACTIONS \
		or state.is_pending_merge():
		return []
	return _unit_ids_for_active_side()


func _unit_ids_for_active_side() -> Array:
	var state = _d.state
	var actionable: Array = ActionWindowScript.get_actionable_units(state.get_units(), state.active_side)
	var ids: Array = []
	for unit in actionable:
		ids.append(unit.battle_unit_id)
	return ids
