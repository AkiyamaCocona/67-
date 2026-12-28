extends Control

## 全单位攻击手势：
## - 在当前可行动棋子上按住左键 200ms → 进入红色箭头瞄准。
## - 松开在可攻击的敌方单位格 → 发出 attack_requested。
## - 松开在别处 / 右键 / Esc → 取消，不移动。
## 只做输入编排和目标预览；是否合法由 AttackRules 校验，执行由 main/导演负责。

## target_cell = 玩家松手时鼠标真正悬停的格子（多格单位如法天象地的 footprint 格）。
## 逻辑层一律用 Vector2i；命令/事件边界才转 {col,row}。哨兵 (-1,-1) = 未指定。
signal attack_requested(attacker_id: String, target_id: String, target_cell: Vector2i)
## 松手的目标本来合法，但射程内有生效嘲讽：给 UI 解释原因，不发起攻击。
signal attack_blocked_by_taunt(attacker_id: String, target_id: String)
## 松手落在被保护罩（画地为牢）包裹的单位上：不发起攻击，罩框亮一下 + 小字提示。
signal attack_blocked_by_shield(attacker_id: String, target_id: String)
## 松手落在可攻击的敌方安检墙格：发出墙攻击请求（与单位目标并存，不套嘲讽）。
signal wall_attack_requested(attacker_id: String, wall_id: String, target_cell: Vector2i)
signal attack_cancelled

const HOLD_DELAY := 0.2
const AttackRulesScript := preload("res://core/rules/attack_rules.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")
const AnjianWallRulesScript := preload("res://core/rules/anjian_wall_rules.gd")

var _board = null
var _state = null
var _arrow = null
var _treasures: Dictionary = {}
var _can_interact: Callable
var _clear_selection: Callable

var _candidate_id := ""
var _press_token := 0
var _aiming := false


func setup(
	board,
	state,
	arrow,
	can_interact: Callable,
	clear_selection: Callable,
	treasures: Dictionary = {}
) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_board = board
	_state = state
	_arrow = arrow
	_treasures = treasures
	_can_interact = can_interact
	_clear_selection = clear_selection
	if is_instance_valid(_board) and not _board.unit_press_started.is_connected(_on_unit_press_started):
		_board.unit_press_started.connect(_on_unit_press_started)
	set_process_input(false)


func is_aiming() -> bool:
	return _aiming


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if _aiming or _candidate_id != "":
			cancel()


func cancel() -> void:
	if _aiming:
		_stop_aim()
		attack_cancelled.emit()
	else:
		_cancel_pending()


## 供测试/外部操作直接结束一次瞄准；normal 鼠标松手也走这里。
func finish_aim_at(global_pos: Vector2) -> bool:
	if not _aiming:
		return false
	var attacker_id := _candidate_id
	var info := _target_info(global_pos)
	# 保真：从悬停格一路带到房主/客机，绝不吸附到单位中心或系统另挑的格。
	var target_cell: Vector2i = info.get("cell", Vector2i(-1, -1))
	var target_id := ""
	var wall_id := ""
	var taunt_blocked := false
	var shield_blocked := false
	if bool(info.get("valid", false)):
		target_id = str(info.get("target_id", ""))
		wall_id = str(info.get("wall_id", ""))
	elif bool(info.get("shield_blocked", false)):
		shield_blocked = true
		target_id = str(info.get("target_id", ""))
	elif bool(info.get("taunt_blocked", false)):
		taunt_blocked = true
		target_id = str(info.get("target_id", ""))
	_stop_aim()
	if attacker_id != "" and wall_id != "" and target_id == "":
		wall_attack_requested.emit(attacker_id, wall_id, target_cell)
		return true
	if attacker_id != "" and target_id != "":
		if shield_blocked:
			attack_blocked_by_shield.emit(attacker_id, target_id)
			attack_cancelled.emit()
			return false
		if taunt_blocked:
			attack_blocked_by_taunt.emit(attacker_id, target_id)
			attack_cancelled.emit()
			return false
		attack_requested.emit(attacker_id, target_id, target_cell)
		return true
	attack_cancelled.emit()
	return false


func _on_unit_press_started(unit_id: String) -> void:
	if not _allowed():
		return
	if not AttackRulesScript.can_start_attack(_state, unit_id):
		return
	_candidate_id = unit_id
	_press_token += 1
	var token := _press_token
	set_process_input(true)
	_wait_for_hold(token)


func _wait_for_hold(token: int) -> void:
	await get_tree().create_timer(HOLD_DELAY).timeout
	if not is_inside_tree() or token != _press_token or _candidate_id == "":
		return
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_cancel_pending()
		return
	if not _allowed() or not AttackRulesScript.can_start_attack(_state, _candidate_id):
		_cancel_pending()
		return
	_begin_aim()


func _begin_aim() -> void:
	if _aiming or _candidate_id == "":
		return
	if not _allowed() or not AttackRulesScript.can_start_attack(_state, _candidate_id):
		_cancel_pending()
		return
	_aiming = true
	var attacker_id := _candidate_id
	if _clear_selection.is_valid():
		_clear_selection.call()
	if is_instance_valid(_board):
		_board.cancel_unit_press(attacker_id)
		_show_attack_range(attacker_id)
	if is_instance_valid(_arrow):
		_arrow.begin(
			_board.unit_global_center(attacker_id),
			func(direction: Vector2) -> Vector2:
				return _board.unit_edge_point(attacker_id, direction)
		)
	_update_aim(_mouse_global())


## 拉出箭头的瞬间给攻击者射程内的棋盘格铺淡红底色；纯显示、不参与目标校验。
func _show_attack_range(attacker_id: String) -> void:
	if not is_instance_valid(_board) or _state == null:
		return
	var attacker = _state.find_unit(attacker_id)
	if attacker == null:
		return
	# 传 owner 供法天象地高亮层判门控：只有形态单位自己的攻击格才叠特殊红格。
	_board.set_attack_range_cells(
		AttackRulesScript.attack_range_cells(_state, attacker, _treasures),
		attacker_id
	)


func _update_aim(global_pos: Vector2) -> void:
	if not _aiming or not is_instance_valid(_arrow):
		return
	var info := _target_info(global_pos)
	if info.is_empty():
		_arrow.set_aim(global_pos, false)
		return
	var center: Vector2 = info.get("center", Vector2.ZERO)
	var rect: Rect2 = info.get("rect", Rect2())
	_arrow.set_aim(global_pos, bool(info.get("valid", false)), center, rect)


func _target_info(global_pos: Vector2) -> Dictionary:
	if not is_instance_valid(_board) or _state == null:
		return {}
	var cell: Vector2i = _board.cell_at_global(global_pos)
	if cell == Vector2i(-1, -1):
		return {}
	var target_id: String = _state.board.unit_at(cell)
	if target_id == "":
		return _wall_target_info(cell)
	var attacker = _state.find_unit(_candidate_id)
	var target = _state.find_unit(target_id)
	var shield_blocked := target != null and ProtectionShieldRulesScript.blocks_targeting(target)
	# 按「鼠标当前悬停的这一格」判合法：多格单位（法天象地 footprint）里只有该格
	# 在射程内才亮准星/可攻击；同一单位别的格在射程内也不自动吸附、不替玩家选格。
	var valid := not shield_blocked \
		and AttackRulesScript.can_attack(_state, attacker, target, _treasures, cell)
	var taunt_blocked := false
	if not valid and not shield_blocked:
		taunt_blocked = AttackRulesScript.blocked_by_taunt(_state, attacker, target, _treasures)
	return {
		"cell": cell,
		"target_id": target_id,
		"valid": valid,
		"shield_blocked": shield_blocked,
		"taunt_blocked": taunt_blocked,
		"center": _board.cell_global_center(cell),
		"rect": _board.cell_global_rect(cell),
	}


## 安检墙目标：只有当前方可普攻者的射程内敌方墙格有效（不套嘲讽；墙不是单位）。
## 返回与单位目标同构的 info（wall_id 非空、target_id 为空），复用同一准星/细红框。
func _wall_target_info(cell: Vector2i) -> Dictionary:
	if _state.board == null or not _state.board.has_wall(cell):
		return {}
	var attacker = _state.find_unit(_candidate_id)
	if attacker == null:
		return {}
	var wall_targets: Dictionary = AnjianWallRulesScript.attackable_wall_targets(
		_state, attacker, _treasures
	)
	if not wall_targets.has(cell):
		return {}
	return {
		"cell": cell,
		"target_id": "",
		"wall_id": str(wall_targets[cell]),
		"valid": true,
		"shield_blocked": false,
		"taunt_blocked": false,
		"center": _board.cell_global_center(cell),
		"rect": _board.cell_global_rect(cell),
	}


func _finish_aim_from_input() -> void:
	finish_aim_at(_mouse_global())


func _mouse_global() -> Vector2:
	return get_global_mouse_position()


func _stop_aim() -> void:
	_aiming = false
	_candidate_id = ""
	_press_token += 1
	if is_instance_valid(_board):
		_board.clear_attack_range_cells()
	if is_instance_valid(_arrow):
		_arrow.stop()
	set_process_input(false)


## clear_press=false 用于“短按松开”：先让英雄视图收到松开并弹出移动格，
## 不在这里提前清掉 _pressing，否则视图不会发出选中信号。
func _cancel_pending(clear_press := true) -> void:
	if clear_press and _candidate_id != "" and is_instance_valid(_board):
		_board.cancel_unit_press(_candidate_id)
	_candidate_id = ""
	_press_token += 1
	set_process_input(false)


func _allowed() -> bool:
	if _state == null or not is_instance_valid(_board) or not is_instance_valid(_arrow):
		return false
	if _can_interact.is_valid():
		return bool(_can_interact.call())
	return true


func _input(event: InputEvent) -> void:
	if not _aiming and _candidate_id == "":
		return

	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT and not button.pressed:
			if _aiming:
				_finish_aim_from_input()
				get_viewport().set_input_as_handled()
			else:
				_cancel_pending(false)
			return
		if _aiming and button.button_index == MOUSE_BUTTON_LEFT and button.pressed:
			get_viewport().set_input_as_handled()
			return
		if _aiming and button.button_index == MOUSE_BUTTON_RIGHT and button.pressed:
			cancel()
			get_viewport().set_input_as_handled()
			return

	if event is InputEventMouseMotion and _aiming:
		_update_aim(_mouse_global())
		return

	if event is InputEventKey and _aiming:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
			cancel()
			get_viewport().set_input_as_handled()
