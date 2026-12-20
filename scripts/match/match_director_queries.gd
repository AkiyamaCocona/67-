extends RefCounted

## 导演的查询域：可行动 / 绿框高亮 / 可 hover 的单位 id。
## 由 match_director.gd 持有并转发；只读状态，不改任何东西。

const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const ActionWindowScript := preload("res://core/rules/action_window.gd")
const AbilityRulesScript := preload("res://core/rules/ability_rules.gd")
const KeywordRulesScript := preload("res://core/rules/keyword_rules.gd")
const SHENWAI_ART := preload("res://scripts/art/shenwai_art.gd")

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
		# 身外化身分身不可操控：不进绿框高亮集合（介绍框 still 可 hover）。
		if SHENWAI_ART.is_clone(unit):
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
	# 筋斗云强化（火眼金睛等）挂在 enhancements 上，不在 abilities 里。
	for enhancement_id in unit.enhancements:
		var ability: Dictionary = config.get_ability(str(enhancement_id))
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
	var ids := _unit_ids_for_active_side()
	# 分身保留 hover（介绍框可悬停），但不点亮边框 / 不接收点击。
	var state_units = state.get_units() if state != null else []
	for unit in state_units:
		if unit == null or not unit.is_alive() or unit.side != state.active_side:
			continue
		if SHENWAI_ART.is_clone(unit):
			ids.append(str(unit.battle_unit_id))
	return ids


## 可操作单位 = 正常可行动 ∪ 还能追加普攻的单位（风怒第二击 / 移动后攻击 /
## 三头六臂剩余普攻额度）。追加普攻只让视图保持可点击，移动/技能仍由对应规则拒绝。
func _unit_ids_for_active_side() -> Array:
	var state = _d.state
	var actionable: Array = ActionWindowScript.get_actionable_units(state.get_units(), state.active_side)
	var ids: Array = []
	for unit in actionable:
		# 分身不是玩家可操控单位：不进可行动 / 绿框集合，长按不进攻击。
		if unit != null and SHENWAI_ART.is_clone(unit):
			continue
		ids.append(unit.battle_unit_id)
	for unit in state.get_units():
		if unit == null or not unit.is_alive() or unit.side != state.active_side \
			or SHENWAI_ART.is_clone(unit):
			continue
		var unit_id := str(unit.battle_unit_id)
		if ids.has(unit_id):
			continue
		if KeywordRulesScript.can_attack_extra(unit):
			ids.append(unit_id)
	return ids
