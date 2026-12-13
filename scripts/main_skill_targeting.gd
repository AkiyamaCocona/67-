extends RefCounted

## 技能瞄准：选定技能后按住左键拉箭，松开在合法目标上释放。
## 由 main.gd 持有；手势节点仍挂在 main 上，回合状态由它的流程提供。

const AbilityRulesScript := preload("res://core/rules/ability_rules.gd")

var _m = null


## main 是 main.gd 实例；手势节点与各系统状态都借用它。
func setup(main) -> void:
	_m = main


func setup_skill_target_gesture() -> void:
	if is_instance_valid(_m._skill_target_gesture):
		return
	if not is_instance_valid(_m._board) or not is_instance_valid(_m._attack_arrow):
		return
	_m._skill_target_gesture = _m.SKILL_TARGET_GESTURE_SCRIPT.new()
	_m._skill_target_gesture.name = "SkillTargetGesture"
	_m.add_child(_m._skill_target_gesture)
	_m._skill_target_gesture.setup(
		_m._board,
		_m._attack_arrow,
		Callable(_m, "_current_match_state"),
		Callable(self, "can_skill_interact")
	)
	_m._skill_target_gesture.ability_targeted.connect(on_ability_targeted)
	setup_cloud_target_gesture()


func setup_cloud_target_gesture() -> void:
	if is_instance_valid(_m._cloud_target_gesture):
		return
	if not is_instance_valid(_m._board):
		return
	_m._cloud_target_gesture = _m.CLOUD_TARGET_GESTURE_SCRIPT.new()
	_m._cloud_target_gesture.name = "CloudTargetGesture"
	_m.add_child(_m._cloud_target_gesture)
	_m._cloud_target_gesture.setup(
		_m._board,
		Callable(_m, "_current_match_state"),
		Callable(self, "can_skill_interact")
	)
	_m._cloud_target_gesture.cloud_targeted.connect(_m._cloud_wiring.on_targeted)


func can_skill_interact() -> bool:
	return _m._can_place_now()


func is_active() -> bool:
	return is_instance_valid(_m._skill_target_gesture) \
		and _m._skill_target_gesture.is_active()


func cancel() -> void:
	if is_instance_valid(_m._skill_target_gesture):
		_m._skill_target_gesture.cancel()


## 进入技能瞄准：合法目标先亮红框；没有目标时不进入。
func begin(side: String, skill_id: String, carry_press := false) -> bool:
	var state = _m._current_match_state()
	if state == null:
		return false
	var hero = state.get_hero(side)
	if hero == null or not hero.is_alive():
		return false
	var config = _m.get_node_or_null("/root/ConfigDB")
	if config == null:
		return false
	var ability: Dictionary = config.get_ability(skill_id)
	if ability.is_empty():
		return false
	var targets: Dictionary = AbilityRulesScript.targets(state, hero, ability)
	if targets.is_empty():
		_m._show_toast("没 有 可 释 放 的 目 标")
		return false
	setup_skill_target_gesture()
	if not is_instance_valid(_m._skill_target_gesture):
		return false
	_m._clear_board_selection()
	_m._cancel_attack_gesture()
	return _m._skill_target_gesture.begin(
		hero.battle_unit_id,
		ability,
		targets,
		carry_press,
		_m.get_global_mouse_position()
	)


func on_ability_targeted(
	caster_id: String, ability_id: String, target_id: String
) -> void:
	if _m._online:
		if is_instance_valid(_m._online_turn_flow) \
			and not _m._online_turn_flow.request_use_ability(caster_id, ability_id, target_id):
			_m._show_toast("无 法 释 放 技 能")
		return
	if is_instance_valid(_m._local_turn_flow):
		var result: Dictionary = _m._local_turn_flow.use_ability(caster_id, ability_id, target_id)
		if not bool(result.get("ok", false)):
			_m._show_toast(error_text(str(result.get("error_code", ""))))
			_m._sync_all()


func error_text(code: String) -> String:
	match code:
		AbilityRulesScript.ERR_NOT_ENOUGH_GOLD:
			return "金 币 不 足"
		AbilityRulesScript.ERR_CANNOT_ACT:
			return "该 棋 子 本 回 合 已 行 动"
		AbilityRulesScript.ERR_INVALID_TARGET, AbilityRulesScript.ERR_NO_TARGET:
			return "目 标 不 合 法"
		AbilityRulesScript.ERR_NOT_YOUR_TURN, AbilityRulesScript.ERR_PHASE:
			return "现 在 不 是 你 的 回 合"
		_:
			return "无 法 释 放 技 能"
