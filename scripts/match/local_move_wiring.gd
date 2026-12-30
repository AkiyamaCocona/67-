extends RefCounted

## 本地/热座移动接线：选中棋子、显示可达格、提交移动。
## 由 local_turn_flow.gd 创建；规则校验仍走 ActionGateRules，状态由 MatchDirector 改。

const MOVE_CONTROLLER_SCRIPT := preload("res://scripts/match/move_controller.gd")
const ActionGateRulesScript := preload("res://core/rules/action_gate_rules.gd")

var _board: Control = null
var _director = null
var _gate: Callable = Callable()
var _controller = null


## gate 是 local_turn_flow 的守卫函数：gate(command, arg) -> 错误码（空串 = 可执行）。
func setup(board: Control, director, gate: Callable) -> void:
	_board = board
	_director = director
	_gate = gate
	_controller = MOVE_CONTROLLER_SCRIPT.new()
	_controller.setup(
		_board,
		director.state,
		Callable(self, "_can_move"),
		Callable(self, "_commit_move"),
		director.abilities
	)
	if is_instance_valid(_board):
		_board.unit_pressed.connect(select)
		_board.move_target_pressed.connect(commit)
		_board.selection_cancelled.connect(clear)


func bind_state(state) -> void:
	if _controller != null:
		_controller.bind_state(state)


func select(unit_id: String) -> void:
	if _controller != null:
		_controller.select(unit_id)


func commit(cell: Vector2i) -> void:
	if _controller != null:
		_controller.commit(cell)


func clear() -> void:
	if _controller != null:
		_controller.clear()
	elif is_instance_valid(_board):
		_board.clear_move_targets()


func _can_move() -> bool:
	return _gate_error(ActionGateRulesScript.CMD_MOVE) == ""


func _commit_move(unit_id: String, cell: Vector2i) -> bool:
	if _gate_error(ActionGateRulesScript.CMD_MOVE) != "":
		return false
	var result: Dictionary = _director.move_unit(unit_id, cell)
	if not result.ok:
		return false
	if is_instance_valid(_board):
		_board.move_unit(unit_id, cell)
		_board.set_actionable_units(
			_director.actionable_unit_ids(), _director.highlightable_unit_ids()
		)
		_board.sync_ground_treasures(_director.state.board.ground_treasures())
	return true


func _gate_error(command: String, arg := -1) -> String:
	if not _gate.is_valid():
		return ActionGateRulesScript.ERR_NO_MATCH
	return str(_gate.call(command, arg))
