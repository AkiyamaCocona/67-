extends Control

## 联机回合接线：房主执行 MatchFlow/MovementRules，客机只发移动/结束回合命令并应用快照。
## 所有棋子移动都走同一套 unit_id + 目标格命令；房主广播完整单位快照。

const DIRECTOR_SCRIPT := preload("res://scripts/match/match_director.gd")
const HUD_SCRIPT := preload("res://scripts/match/turn_hud.gd")
const MOVE_CONTROLLER_SCRIPT := preload("res://scripts/match/move_controller.gd")
const SNAPSHOT_SCRIPT := preload("res://core/net/match_snapshot.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")

const RESERVED_WIDTH := 166.0
const COMMAND_END_TURN := "end_turn"
const COMMAND_MOVE_UNIT := "move_unit"

var director = null
var hud = null
var _board: Control = null
var _net = null
var _host := false
var _local_side := ""
var _was_local_turn := false
var _pending := false
var _move_controller = null


func setup(board: Control) -> bool:
	_board = board
	_net = get_node_or_null("/root/NetSession")
	if _net == null:
		return false
	_host = bool(_net.is_host())
	_local_side = str(_net.local_side)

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
	hud.set_local_side(_local_side)
	hud.end_turn_pressed.connect(_on_end_turn_pressed)

	if _host:
		_net.match_command_received.connect(_on_command_received)
		director.turn_started.connect(_on_host_turn_started)
		director.match_ended.connect(_on_host_match_ended)
		_net.broadcast_match_snapshot(SNAPSHOT_SCRIPT.capture(director.state))
	else:
		_net.match_snapshot_received.connect(_on_snapshot_received)
		var cached: Dictionary = _net.last_match_snapshot
		if not cached.is_empty():
			SNAPSHOT_SCRIPT.apply(cached, director.state)

	_refresh(true)
	return true


func layout_for(screen_size: Vector2) -> void:
	if is_instance_valid(hud):
		hud.layout_for(screen_size)


func _refresh(announce := true) -> void:
	if director == null or director.state == null:
		return
	var state = director.state
	var over: bool = state.is_match_over()
	var local_turn: bool = not over and state.active_side == _local_side

	hud.set_turn(state.active_side, state.round)
	hud.set_enabled(local_turn and not _pending)
	if is_instance_valid(_board):
		_board.sync_unit_cells(_unit_cells(state))
		_board.set_actionable_units(director.actionable_unit_ids())

	if over:
		hud.show_result(state.winner)
	elif announce and local_turn and not _was_local_turn:
		hud.show_banner("你 的 回 合")

	_was_local_turn = local_turn


func _on_end_turn_pressed() -> void:
	if director == null or director.state == null or _pending:
		return
	var state = director.state
	if state.is_match_over() or state.active_side != _local_side:
		return
	_clear_selection()

	if _host:
		director.end_turn()
		return

	if _net.send_match_command(COMMAND_END_TURN):
		_pending = true
		hud.set_enabled(false)
		hud.set_status("已提交 · 等待房主")


# ---------------------------------------------------------------------------
# Generic movement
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
	if _pending or director == null or director.state == null:
		return false
	var state = director.state
	return not state.is_match_over() \
		and state.phase == MatchFlowScript.PHASE_TURN_ACTIONS \
		and state.active_side == _local_side


func _commit_move(unit_id: String, cell: Vector2i) -> bool:
	if _host:
		var result: Dictionary = director.move_unit(unit_id, cell)
		if not result.ok:
			return false
		if is_instance_valid(_board):
			_board.move_unit(unit_id, cell)
		_net.broadcast_match_snapshot(SNAPSHOT_SCRIPT.capture(director.state))
		_refresh()
		return true

	if not _net.send_match_command(COMMAND_MOVE_UNIT, {
		"unit_id": unit_id,
		"to": {"col": cell.x, "row": cell.y},
	}):
		return false
	_pending = true
	hud.set_enabled(false)
	hud.set_status("已提交 · 等待房主")
	return true


func _clear_selection() -> void:
	if _move_controller != null:
		_move_controller.clear()
	elif is_instance_valid(_board):
		_board.clear_move_targets()


func _unit_cells(state) -> Dictionary:
	var cells: Dictionary = {}
	for unit in state.get_units():
		if unit != null:
			cells[unit.battle_unit_id] = unit.pos
	return cells


# ---------------------------------------------------------------------------
# Host: client commands
# ---------------------------------------------------------------------------

## 房主：客机命令。任何非法/过期命令都用最新快照把客机拉回权威状态。
func _on_command_received(side: String, command: String, payload: Dictionary) -> void:
	if not _host or director == null or director.state == null:
		return
	var state = director.state
	if side != state.active_side or state.is_match_over():
		_resync_client()
		return

	if command == COMMAND_END_TURN:
		director.end_turn()
		return

	if command == COMMAND_MOVE_UNIT:
		var parsed: Dictionary = _parse_move_payload(payload)
		if parsed.is_empty():
			_resync_client()
			return
		var result: Dictionary = director.move_unit(str(parsed["unit_id"]), parsed["cell"])
		if not result.ok:
			_resync_client()
			return
		_clear_selection()
		_net.broadcast_match_snapshot(SNAPSHOT_SCRIPT.capture(state))
		_refresh()
		return

	_resync_client()


func _parse_move_payload(payload: Dictionary) -> Dictionary:
	var unit_id := str(payload.get("unit_id", ""))
	var to = payload.get("to", null)
	if unit_id == "" or typeof(to) != TYPE_DICTIONARY:
		return {}
	var col = to.get("col", null)
	var row = to.get("row", null)
	if not _is_number(col) or not _is_number(row):
		return {}
	return {
		"unit_id": unit_id,
		"cell": Vector2i(int(col), int(row)),
	}


func _resync_client() -> void:
	if _net != null and director != null and director.state != null:
		_net.broadcast_match_snapshot(SNAPSHOT_SCRIPT.capture(director.state))


## 房主：每次换方/结束都广播快照。
func _on_host_turn_started(_side: String, _round: int) -> void:
	_clear_selection()
	_net.broadcast_match_snapshot(SNAPSHOT_SCRIPT.capture(director.state))
	_refresh()


func _on_host_match_ended(_winner: String) -> void:
	_clear_selection()
	_net.broadcast_match_snapshot(SNAPSHOT_SCRIPT.capture(director.state))
	_refresh()


## 客机：应用房主快照。
func _on_snapshot_received(snapshot: Dictionary) -> void:
	if _host or director == null or director.state == null:
		return
	if not SNAPSHOT_SCRIPT.apply(snapshot, director.state):
		return
	_pending = false
	_clear_selection()
	_refresh()


func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT
