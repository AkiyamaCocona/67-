extends RefCounted

## 技能瞄准：选定技能后按住左键拉箭，松开在合法目标上释放。
## 由 main.gd 持有；手势节点仍挂在 main 上，回合状态由它的流程提供。

const AbilityRulesScript := preload("res://core/rules/ability_rules.gd")
const HuoyanRulesScript := preload("res://core/rules/huoyan_rules.gd")
const QishierRulesScript := preload("res://core/rules/qishier_rules.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")
const ImmobilizeRulesScript := preload("res://core/rules/immobilize_rules.gd")
const TargetingFocusOverlay := preload("res://scripts/ui/targeting_focus_overlay.gd")
const SkillTargetCommit := preload("res://scripts/ui/skill_target_commit.gd")

var _m = null
## 选完目标后的本地/联机提交分支（叶子模块，保持本文件低于拆分阈值）。
var _commit = null


## main 是 main.gd 实例；手势节点与各系统状态都借用它。
func setup(main) -> void:
	_m = main
	_commit = SkillTargetCommit.new()
	_commit.setup(main, self)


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
		Callable(self, "can_skill_interact"),
		_m._targeting_focus
	)
	_m._skill_target_gesture.ability_targeted.connect(on_ability_targeted)
	_m._skill_target_gesture.target_blocked_by_shield.connect(
		_m._combat_visuals.on_target_blocked_by_shield
	)
	_m._skill_target_gesture.self_target_attempted.connect(on_self_target_attempted)
	setup_cloud_target_gesture()


func on_self_target_attempted(_caster_id: String) -> void:
	_m._show_toast("不 能 选 择 自 己")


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
		Callable(self, "can_skill_interact"),
		_m._targeting_focus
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


## 进入技能瞄准：英雄技能 / 火眼金睛共用；合法目标先亮红框。
func begin(caster_id: String, skill_id: String, carry_press := false) -> bool:
	var state = _m._current_match_state()
	if state == null:
		return false
	var caster = state.find_unit(caster_id)
	if caster == null or not caster.is_alive():
		return false
	var config = _m.get_node_or_null("/root/ConfigDB")
	if config == null:
		return false
	var ability: Dictionary = config.get_ability(skill_id)
	if ability.is_empty():
		return false

	var targets: Dictionary = {}
	var validator: Callable = Callable()
	var prompt_text := "请选择一个目标"
	var focus_kind := "skill"
	if ProtectionShieldRulesScript.is_shield_ability(ability):
		targets = ProtectionShieldRulesScript.targets(state, caster, ability)
		validator = func(target) -> bool:
			return ProtectionShieldRulesScript.can_target(state, caster, target, ability)
		prompt_text = "请选择一个友方目标"
		focus_kind = "ally"
	elif ImmobilizeRulesScript.is_immobilize_ability(ability):
		# 定身术：全图敌方目标（含英雄）；护罩内/未真视隐身由核心目标表排除，不亮框。
		targets = ImmobilizeRulesScript.targets(state, caster, ability)
		validator = func(target) -> bool:
			return ImmobilizeRulesScript.can_target(state, caster, target, ability)
		prompt_text = TargetingFocusOverlay.PROMPT_IMMOBILIZE_TEXT
		focus_kind = "immobilize"
	elif HuoyanRulesScript.is_mark_ability(ability):
		targets = HuoyanRulesScript.targets(state, caster, ability)
		validator = func(target) -> bool:
			return HuoyanRulesScript.can_target(state, caster, target, ability)
	elif QishierRulesScript.is_transform_ability(ability):
		targets = QishierRulesScript.targets(state, caster, ability)
		validator = func(target) -> bool:
			return QishierRulesScript.can_target(state, caster, target, ability)
	else:
		targets = AbilityRulesScript.targets(state, caster, ability)
		validator = func(target) -> bool:
			return AbilityRulesScript.can_target(state, caster, target, ability)
	if targets.is_empty():
		_m._show_toast("没 有 可 释 放 的 目 标")
		return false
	setup_skill_target_gesture()
	if not is_instance_valid(_m._skill_target_gesture):
		return false
	_m._clear_board_selection()
	_m._cancel_attack_gesture()
	_m._hide_piece_info()
	return _m._skill_target_gesture.begin(
		caster.battle_unit_id,
		ability,
		targets,
		carry_press,
		_m.get_global_mouse_position(),
		validator,
		prompt_text,
		focus_kind
	)


## 手势松手命中目标：提交分支委托叶子模块（本地/联机命令与公开事件回放）。
func on_ability_targeted(
	caster_id: String, ability_id: String, target_id: String
) -> void:
	if _commit == null:
		return
	_commit.commit(caster_id, ability_id, target_id)


func shield_error_text(code: String) -> String:
	match code:
		ProtectionShieldRulesScript.ERR_SHIELD_EXISTS:
			return "护 罩 仍 在 场 上"
		ProtectionShieldRulesScript.ERR_ALREADY_USED:
			return "本 回 合 已 用 过 画 地 为 牢"
		ProtectionShieldRulesScript.ERR_NOT_ENOUGH_GOLD:
			return "金 币 不 足"
		ProtectionShieldRulesScript.ERR_CANNOT_ACT:
			return "该 棋 子 本 回 合 已 行 动"
		ProtectionShieldRulesScript.ERR_NO_TARGET, ProtectionShieldRulesScript.ERR_INVALID_TARGET:
			return "目 标 不 合 法"
		ProtectionShieldRulesScript.ERR_NO_CASTER:
			return "施 法 者 不 在 场"
		ProtectionShieldRulesScript.ERR_NOT_YOUR_TURN, ProtectionShieldRulesScript.ERR_PHASE:
			return "现 在 不 是 你 的 回 合"
		_:
			return "无 法 使 用 画 地 为 牢"


func immobilize_error_text(code: String) -> String:
	match code:
		ImmobilizeRulesScript.ERR_ALREADY_USED:
			return "本 回 合 已 施 放 过 定 身 术"
		ImmobilizeRulesScript.ERR_CONSECUTIVE_TARGET:
			return "不 能 连 续 定 身 同 一 目 标"
		ImmobilizeRulesScript.ERR_NOT_ENOUGH_GOLD:
			return "金 币 不 足"
		ImmobilizeRulesScript.ERR_CANNOT_ACT:
			return "该 棋 子 本 回 合 已 行 动"
		ImmobilizeRulesScript.ERR_NO_TARGET, ImmobilizeRulesScript.ERR_INVALID_TARGET:
			return "没 有 可 选 的 敌 方 目 标"
		ImmobilizeRulesScript.ERR_PENDING_MERGE, ImmobilizeRulesScript.ERR_PENDING_CHEST:
			return "请 先 处 理 当 前 选 择"
		ImmobilizeRulesScript.ERR_NOT_YOUR_TURN, ImmobilizeRulesScript.ERR_PHASE:
			return "现 在 不 是 你 的 回 合"
		_:
			return "无 法 使 用 定 身 术"


func huoyan_error_text(code: String) -> String:
	match code:
		HuoyanRulesScript.ERR_ALREADY_USED:
			return "本 回 合 已 用 过 火 眼 金 睛"
		HuoyanRulesScript.ERR_NOT_ENOUGH_GOLD:
			return "金 币 不 足"
		HuoyanRulesScript.ERR_NO_TARGET, HuoyanRulesScript.ERR_INVALID_TARGET:
			return "目 标 不 合 法"
		HuoyanRulesScript.ERR_NO_CASTER:
			return "施 法 者 不 在 场"
		HuoyanRulesScript.ERR_NOT_YOUR_TURN, HuoyanRulesScript.ERR_PHASE:
			return "现 在 不 是 你 的 回 合"
		_:
			return "无 法 使 用 火 眼 金 睛"


func qishier_error_text(code: String) -> String:
	match code:
		QishierRulesScript.ERR_ALREADY_TRANSFORMED:
			return "变 身 中 · 不 能 再 次 释 放"
		QishierRulesScript.ERR_NOT_ENOUGH_GOLD:
			return "金 币 不 足"
		QishierRulesScript.ERR_CANNOT_ACT:
			return "该 棋 子 本 回 合 已 行 动"
		QishierRulesScript.ERR_NO_TARGET, QishierRulesScript.ERR_INVALID_TARGET:
			return "目 标 不 合 法"
		QishierRulesScript.ERR_NO_CASTER:
			return "施 法 者 不 在 场"
		QishierRulesScript.ERR_NOT_YOUR_TURN, QishierRulesScript.ERR_PHASE:
			return "现 在 不 是 你 的 回 合"
		_:
			return "无 法 使 用 七 十 二 变"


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
