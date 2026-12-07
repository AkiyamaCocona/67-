extends Control

## 本地（单机/热座）回合流程接线：MatchDirector + TurnHud + 棋盘高亮 + 通用移动选择。
## main.tscn 只负责实例化它；联机模式不创建它。

const DIRECTOR_SCRIPT := preload("res://scripts/match/match_director.gd")
const HUD_SCRIPT := preload("res://scripts/match/turn_hud.gd")
const MOVE_CONTROLLER_SCRIPT := preload("res://scripts/match/move_controller.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")

## 右上角为「结束回合」预留的宽度（按钮 150 + 间距 16，未乘 ui）。
const RESERVED_WIDTH := 166.0

var director = null
var hud = null
var _board: Control = null
var _move_controller = null


## 建立对局与 HUD；失败返回 false。
func setup(board: Control) -> bool:
	_board = board
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	if is_instance_valid(_board):
		_board.unit_pressed.connect(_on_unit_pressed)
		_board.move_target_pressed.connect(_on_move_target_pressed)
		_board.selection_cancelled.connect(_on_selection_cancelled)

	director = DIRECTOR_SCRIPT.new()
	director.name = "MatchDirector"
	add_child(director)
	if not director.setup():
		director.queue_free()
		director = null
		return false

	_move_controller = MOVE_CONTROLLER_SCRIPT.new()
	_move_controller.setup(
		_board,
		director.state,
		Callable(self, "_can_move"),
		Callable(self, "_commit_move")
	)

	hud = HUD_SCRIPT.new()
	hud.name = "TurnHud"
	add_child(hud)
	hud.end_turn_pressed.connect(_on_end_turn_pressed)
	director.turn_started.connect(_on_turn_started)
	director.match_ended.connect(_on_match_ended)

	_on_turn_started(director.state.active_side, director.state.round)
	return true


func layout_for(screen_size: Vector2) -> void:
	if is_instance_valid(hud):
		hud.layout_for(screen_size)


func _on_end_turn_pressed() -> void:
	if director == null:
		return
	_clear_selection()
	var result: Dictionary = director.end_turn()
	if not result.ok:
		push_warning("[LocalTurnFlow] end_turn rejected: " + str(result.get("error_code", "")))


func _on_turn_started(side: String, round: int) -> void:
	_clear_selection()
	if not is_instance_valid(hud):
		return
	hud.set_turn(side, round)
	hud.show_banner("你 的 回 合")
	if is_instance_valid(_board) and director != null:
		_board.set_actionable_units(director.actionable_unit_ids())


func _on_match_ended(winner: String) -> void:
	_clear_selection()
	if is_instance_valid(_board):
		_board.set_actionable_units([])
	if not is_instance_valid(hud):
		return
	hud.show_result(winner)


# ---------------------------------------------------------------------------
# Generic movement (local / hot-seat)
# ---------------------------------------------------------------------------

func _on_unit_pressed(unit_id: String) -> void:
	if _move_controller != null:
		_move_controller.select(unit_id)


func _on_move_target_pressed(cell: Vector2i) -> void:
	if _move_controller != null:
		_move_controller.commit(cell)


func _on_selection_cancelled() -> void:
	_clear_selection()


func _can_move() -> bool:
	if director == null or director.state == null:
		return false
	return not director.state.is_match_over() and director.state.phase == MatchFlowScript.PHASE_TURN_ACTIONS


func _commit_move(unit_id: String, cell: Vector2i) -> bool:
	if director == null:
		return false
	var result: Dictionary = director.move_unit(unit_id, cell)
	if not result.ok:
		return false
	if is_instance_valid(_board):
		_board.move_unit(unit_id, cell)
		_board.set_actionable_units(director.actionable_unit_ids())
	return true


func _clear_selection() -> void:
	if _move_controller != null:
		_move_controller.clear()
	else:
		if is_instance_valid(_board):
			_board.clear_move_targets()
