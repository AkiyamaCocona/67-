extends Control

## 猴哥筋斗云的落点选择：
## - 进入后把己方两行空格点亮为可落点（复用移动绿色高亮）。
## - 左键点合法格 → 释放；点其他位置 → 取消。
## - 右键 / Esc / 窗口失焦取消。
## 只做输入编排与预览；是否合法由 CloudRules 校验，执行由 main/导演负责。

signal cloud_targeted(caster_id: String, ability_id: String, cell: Vector2i)
signal cloud_cancelled

const CloudRulesScript := preload("res://core/rules/cloud_rules.gd")

var _board = null
## 选目标聚焦层（压暗/目标高亮/呼吸提示）；可为 null。
var _focus = null
var _get_state: Callable
var _can_interact: Callable

var _active := false
var _caster_id := ""
var _ability: Dictionary = {}
var _cells: Dictionary = {}
## 左键按下后等松开再落点：避免松开事件漏到棋盘/棋子视图触发移动选择。
var _pending_cell := Vector2i(-1, -1)


func setup(board, get_state: Callable, can_interact: Callable, focus = null) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_board = board
	_get_state = get_state
	_can_interact = can_interact
	_focus = focus
	set_process_input(false)


func is_active() -> bool:
	return _active


func caster_id() -> String:
	return _caster_id


## cells：CloudRules.target_cells() 预先算好的己方空格。
func begin(caster_id_value: String, ability: Dictionary, cells: Array) -> bool:
	if _active:
		cancel()
	if caster_id_value == "" or ability.is_empty() or cells.is_empty():
		return false
	if not is_instance_valid(_board):
		return false
	_caster_id = caster_id_value
	_ability = ability.duplicate(true)
	_cells.clear()
	_pending_cell = Vector2i(-1, -1)
	var highlights: Array = []
	for cell in cells:
		var pos := Vector2i(cell)
		_cells[pos] = true
		highlights.append(pos)
	_board.set_move_targets(highlights)
	_active = true
	if is_instance_valid(_focus):
		_focus.begin("请选择一个目标", _board, highlights, "move")
	set_process_input(true)
	return true


func cancel() -> void:
	if not _active:
		return
	_active = false
	_caster_id = ""
	_cells.clear()
	_pending_cell = Vector2i(-1, -1)
	if is_instance_valid(_board):
		_board.clear_move_targets()
	if is_instance_valid(_focus):
		_focus.end()
	set_process_input(false)
	cloud_cancelled.emit()


## 测试/外部操作：模拟在 global_pos 左键点击；返回是否落在合法落点。
func select_at(global_pos: Vector2) -> bool:
	if not _active or not is_instance_valid(_board):
		return false
	var cell: Vector2i = _board.cell_at_global(global_pos)
	if not _valid_cell(cell):
		cancel()
		return false
	_finish_with(cell)
	return true


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		cancel()


func _input(event: InputEvent) -> void:
	if not _active:
		return
	if not _allowed():
		cancel()
		return

	if event is InputEventMouseMotion:
		# 悬停到合法落点即视为正式开始选择：收起中央提示。
		if is_instance_valid(_focus) and is_instance_valid(_board):
			_focus.set_hover_cell(_board.cell_at_global(get_global_mouse_position()))
		return

	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT:
			if button.pressed:
				var cell: Vector2i = _board.cell_at_global(get_global_mouse_position())
				if _valid_cell(cell):
					_pending_cell = cell
					if is_instance_valid(_focus):
						_focus.set_hover_cell(cell)
				else:
					cancel()
				get_viewport().set_input_as_handled()
				return
			if _pending_cell != Vector2i(-1, -1):
				_finish_with(_pending_cell)
				get_viewport().set_input_as_handled()
				return
		if button.button_index == MOUSE_BUTTON_RIGHT and button.pressed:
			cancel()
			get_viewport().set_input_as_handled()
			return

	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
			cancel()
			get_viewport().set_input_as_handled()


## 落点必须仍在本次预览表里，并且核心此刻仍判定合法。
func _valid_cell(cell: Vector2i) -> bool:
	if not _cells.has(cell):
		return false
	var state = _get_state.call()
	if state == null:
		return false
	var caster = state.find_unit(_caster_id)
	if caster == null:
		return false
	return CloudRulesScript.can_target_cell(state, caster, cell, _ability)


func _finish_with(cell: Vector2i) -> void:
	var caster_id_value := _caster_id
	var ability_id := str(_ability.get("id", ""))
	_active = false
	_caster_id = ""
	_cells.clear()
	_pending_cell = Vector2i(-1, -1)
	if is_instance_valid(_board):
		_board.clear_move_targets()
	if is_instance_valid(_focus):
		_focus.end()
	set_process_input(false)
	cloud_targeted.emit(caster_id_value, ability_id, cell)


func _allowed() -> bool:
	if _can_interact.is_valid():
		return bool(_can_interact.call())
	return true
