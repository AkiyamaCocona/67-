extends RefCounted

## 通用棋子移动选择：本地/热座直接调用移动；联机只把命令交给权威方。
## 只负责“选中 → 显示可达格 → 提交目标”，不执行规则、不碰网络实现。

const ActionRulesScript := preload("res://core/rules/action_rules.gd")
const MovementRulesScript := preload("res://core/rules/movement_rules.gd")

var selected_unit_id := ""

var _board = null
var _state = null
var _can_interact: Callable
var _commit_move: Callable
## 全部能力表（供 core MoveThresholdRules 计算有效移动：胖子「减肥」hp ≤ 50% 移动 +2）。
var _abilities: Dictionary = {}


func setup(
	board, state, can_interact: Callable, commit_move: Callable,
	abilities: Dictionary = {}
) -> void:
	_board = board
	_state = state
	_can_interact = can_interact
	_commit_move = commit_move
	_abilities = abilities if typeof(abilities) == TYPE_DICTIONARY else {}


## 重赛会替换 MatchState；清掉旧选中并绑定新状态。
func bind_state(state) -> void:
	clear()
	_state = state


## 点击棋子：普通移动/凌空可用则显示可达格；不可行动/非己方/移动额度已用则取消选择。
## 三头六臂猴哥在普攻/耗行动技能后仍可移动；移动后不再显示可达格。
func select(unit_id: String) -> bool:
	if not _interaction_allowed():
		clear()
		return false
	var unit = _state.find_unit(unit_id)
	if unit == null or unit.side != _state.active_side \
		or not ActionRulesScript.can_move(unit):
		clear()
		return false

	var cells: Dictionary = MovementRulesScript.reachable_cells(
		_state.board, unit, _abilities
	)
	if cells.is_empty():
		clear()
		return false

	selected_unit_id = unit_id
	if _board != null:
		# 传 owner 供法天象地高亮层判门控：只有形态单位自己的落点才叠特殊样式。
		_board.set_move_targets(cells.keys(), unit_id)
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
