extends Control

## 英雄技能目标选择：
## - 选定技能后进入瞄准，合法目标格亮红框。
## - 按住左键拉出红色箭片，松开在合法目标上释放；松开在别处取消。
## - 右键 / Esc / 窗口失焦取消。
## 只做输入编排和预览；是否合法由 AbilityRules 校验，执行由 main/导演负责。

signal ability_targeted(caster_id: String, ability_id: String, target_id: String)
signal ability_cancelled
## 松手落在被保护罩（画地为牢）包裹的单位上（敌我技能同一反馈）：不提交技能。
signal target_blocked_by_shield(unit_id: String)
## 画地为牢等需要友方目标的技能点到自己：不提交，可选轻提示。
signal self_target_attempted(caster_id: String)
## 「续杯」1★ 英雄不是合法目标：松手/点击落到英雄上给出明确轻提示（不提交）。
signal heal_hero_not_allowed(caster_id: String)

const AbilityRulesScript := preload("res://core/rules/ability_rules.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")
const HealUnitRulesScript := preload("res://core/rules/heal_unit_rules.gd")

var _board = null
var _arrow = null
## 选目标聚焦层（压暗/目标高亮/呼吸提示）；可为 null。
var _focus = null
var _get_state: Callable
var _can_interact: Callable

var _active := false
var _pressed := false
var _caster_id := ""
var _ability: Dictionary = {}
var _targets: Dictionary = {}
## 可选的目标复核：由调用方按技能类型注入（英雄技能 / 火眼金睛 / 保护笼等）。
var _validator: Callable = Callable()
var _prompt_text := "请选择一个目标"
var _focus_kind := "skill"


func setup(board, arrow, get_state: Callable, can_interact: Callable, focus = null) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_board = board
	_arrow = arrow
	_get_state = get_state
	_can_interact = can_interact
	_focus = focus
	set_process_input(false)


func is_active() -> bool:
	return _active


## targets：cell -> unit_id，由 main 用 AbilityRules.targets() 预先算好。
## carry_press：技能按钮上的左键还按着时进入瞄准，直接拉箭并沿用手上这次按压。
## prompt_text / focus_kind：聚焦层中央提示与高亮语言（画地为牢 = 友方目标暖金框）。
func begin(
	caster_id: String,
	ability: Dictionary,
	targets: Dictionary,
	carry_press := false,
	global_pos := Vector2.ZERO,
	validator: Callable = Callable(),
	prompt_text := "请选择一个目标",
	focus_kind := "skill"
) -> bool:
	if _active:
		cancel()
	if caster_id == "" or ability.is_empty() or targets.is_empty():
		return false
	if not is_instance_valid(_board) or not is_instance_valid(_arrow):
		return false
	_caster_id = caster_id
	_ability = ability.duplicate(true)
	_targets = targets.duplicate(true)
	_validator = validator
	_prompt_text = prompt_text if prompt_text != "" else "请选择一个目标"
	_focus_kind = focus_kind if focus_kind != "" else "skill"
	_active = true
	_pressed = false
	_board.set_skill_targets(_targets.keys(), not is_instance_valid(_focus))
	if is_instance_valid(_focus):
		_focus.begin(
			_prompt_text, _board, _targets.keys(), _focus_kind, _arrow, _targets
		)
	set_process_input(true)
	if carry_press:
		press_at(global_pos)
	return true


func cancel() -> void:
	if not _active:
		return
	_active = false
	_pressed = false
	_validator = Callable()
	if is_instance_valid(_board):
		_board.clear_skill_targets()
	if is_instance_valid(_arrow):
		_arrow.stop()
	if is_instance_valid(_focus):
		_focus.end()
	set_process_input(false)
	ability_cancelled.emit()


## 测试/外部操作：模拟在 global_pos 按住左键开始瞄准。
func press_at(global_pos: Vector2) -> void:
	if not _active:
		return
	_pressed = true
	_begin_arrow()
	_update_aim(global_pos)
	if is_instance_valid(_focus):
		_focus.begin_selection()


## 测试/外部操作：模拟在 global_pos 松开左键；返回是否落在合法目标上。
func release_at(global_pos: Vector2) -> bool:
	if not _active or not _pressed:
		return false
	var cell: Vector2i = _board.cell_at_global(global_pos)
	var target_id := _valid_target_at(cell)
	if target_id == "":
		_report_blocked_attempt(cell)
	_finish_with(target_id)
	return target_id != ""


## 松手在非法目标上：若落在被罩单位上给拦截反馈；画地为牢点到自己在主场景轻提示。
func _report_blocked_attempt(cell: Vector2i) -> void:
	var state = _get_state.call()
	if state == null or not is_instance_valid(_board) or state.board == null:
		return
	var unit_id := str(state.board.unit_at(cell))
	if unit_id != "":
		var unit = state.find_unit(unit_id)
		if unit != null and ProtectionShieldRulesScript.blocks_targeting(unit):
			target_blocked_by_shield.emit(unit_id)
			return
	if ProtectionShieldRulesScript.is_shield_ability(_ability):
		if _board.unit_cell(_caster_id) == cell:
			self_target_attempted.emit(_caster_id)
		return
	if HealUnitRulesScript.is_heal_ability(_ability) and unit_id != "":
		var caster = state.find_unit(_caster_id)
		var target = state.find_unit(unit_id)
		if caster != null and target != null and bool(target.is_hero) \
			and target.is_alive() and str(target.side) == str(caster.side):
			heal_hero_not_allowed.emit(_caster_id)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		cancel()


func _input(event: InputEvent) -> void:
	if not _active or not _allowed():
		if _active:
			cancel()
		return

	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT:
			if button.pressed:
				press_at(_mouse_global())
			elif _pressed:
				release_at(_mouse_global())
			get_viewport().set_input_as_handled()
			return
		if button.button_index == MOUSE_BUTTON_RIGHT and button.pressed:
			cancel()
			get_viewport().set_input_as_handled()
			return

	if event is InputEventMouseMotion:
		if is_instance_valid(_focus) and is_instance_valid(_board):
			_focus.set_hover_cell(_board.cell_at_global(_mouse_global()))
		if _pressed:
			_update_aim(_mouse_global())
		return

	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
			cancel()
			get_viewport().set_input_as_handled()


func _begin_arrow() -> void:
	if not is_instance_valid(_arrow) or not is_instance_valid(_board):
		return
	_arrow.begin(
		_board.unit_global_center(_caster_id),
		func(direction: Vector2) -> Vector2:
			return _board.unit_edge_point(_caster_id, direction)
	)


func _update_aim(global_pos: Vector2) -> void:
	if not is_instance_valid(_arrow) or not is_instance_valid(_board):
		return
	var cell: Vector2i = _board.cell_at_global(global_pos)
	if is_instance_valid(_focus):
		_focus.set_hover_cell(cell)
	var target_id := _valid_target_at(cell)
	if target_id == "":
		_arrow.set_aim(global_pos, false)
		return
	_arrow.set_aim(
		global_pos,
		true,
		_board.cell_global_center(cell),
		_board.cell_global_rect(cell)
	)


## 目标必须仍在本次技能的目标表里，并且核心规则此刻仍判定合法。
func _valid_target_at(cell: Vector2i) -> String:
	var target_id := str(_targets.get(cell, ""))
	if target_id == "":
		return ""
	var state = _get_state.call()
	if state == null:
		return ""
	var caster = state.find_unit(_caster_id)
	var target = state.find_unit(target_id)
	if _validator.is_valid():
		return target_id if bool(_validator.call(target)) else ""
	if not AbilityRulesScript.can_target(state, caster, target, _ability):
		return ""
	return target_id


func _finish_with(target_id: String) -> void:
	var caster_id := _caster_id
	var ability_id := str(_ability.get("id", ""))
	_active = false
	_pressed = false
	_validator = Callable()
	if is_instance_valid(_board):
		_board.clear_skill_targets()
	if is_instance_valid(_arrow):
		_arrow.stop()
	if is_instance_valid(_focus):
		_focus.end()
	set_process_input(false)
	if target_id == "":
		ability_cancelled.emit()
		return
	ability_targeted.emit(caster_id, ability_id, target_id)


func _allowed() -> bool:
	if _can_interact.is_valid():
		return bool(_can_interact.call())
	return true


func _mouse_global() -> Vector2:
	return get_global_mouse_position()
