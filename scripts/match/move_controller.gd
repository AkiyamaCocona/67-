extends RefCounted

## 通用棋子移动选择：本地/热座直接调用移动；联机只把命令交给权威方。
## 只负责“选中 → 显示可达格 → 提交目标”，不执行规则、不碰网络实现。

const ActionWindowScript := preload("res://core/rules/action_window.gd")
const MovementRulesScript := preload("res://core/rules/movement_rules.gd")

var selected_unit_id := ""

var _board = null
var _state = null
var _can_interact: Callable
var _commit_move: Callable


func setup(board, state, can_interact: Callable, commit_move: Callable) -> void:
	_board = board
	_state = state
	_can_interact = can_interact
	_commit_move = commit_move


## 重赛会替换 MatchState；清掉旧选中并绑定新状态。
func bind_state(state) -> void:
	clear()
	_state = state


## 点击棋子：可行动则显示可达格；不可行动/非己方/已行动则取消选择。
func select(unit_id: String) -> bool:
	if not _interaction_allowed():
		clear()
		return false
	var unit = _state.find_unit(unit_id)
	if unit == null or not ActionWindowScript.is_actionable(unit, _state.active_side):
		clear()
		return false

	var cells: Dictionary = MovementRulesScript.reachable_cells(_state.board, unit)
	if cells.is_empty():
		clear()
		return false

	selected_unit_id = unit_id
	if _board != null:
		_board.set_move_targets(cells.keys())
	return true


## 点击绿色目标格：交给调用方执行/发送命令；无论成败都结束本次选择。
func commit(cell: Vector2i) -> bool:
	if selected_unit_id == "" or not _commit_move.is_valid():
		clear()
		return false
	var unit_id := selected_unit_id
	var ok := bool(_commit_move.call(unit_id, cell))
	clear()
	return ok


func clear() -> void:
	selected_unit_id = ""
	if _board != null:
		_board.clear_move_targets()


func _interaction_allowed() -> bool:
	if _state == null:
		return false
	if _can_interact.is_valid():
		return bool(_can_interact.call())
	return not _state.is_match_over()
