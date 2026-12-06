extends Control

## 联机回合接线：房主执行 MatchFlow，客机只发 end_turn 命令并应用快照。
## v1 只同步回合与英雄 HP；移动/攻击/商店尚未接入。

const DIRECTOR_SCRIPT := preload("res://scripts/match/match_director.gd")
const HUD_SCRIPT := preload("res://scripts/match/turn_hud.gd")
const SNAPSHOT_SCRIPT := preload("res://core/net/match_snapshot.gd")

const RESERVED_WIDTH := 166.0
const COMMAND_END_TURN := "end_turn"

var director = null
var hud = null
var _board: Control = null
var _net = null
var _host := false
var _local_side := ""
var _was_local_turn := false
var _pending := false


func setup(board: Control) -> bool:
	_board = board
	_net = get_node_or_null("/root/NetSession")
	if _net == null:
		return false
	_host = bool(_net.is_host())
	_local_side = str(_net.local_side)

	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	director = DIRECTOR_SCRIPT.new()
	director.name = "MatchDirector"
	add_child(director)
	if not director.setup():
		director.queue_free()
		director = null
		return false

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
		_board.set_actionable_heroes(director.actionable_unit_ids())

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

	if _host:
		director.end_turn()
		return

	if _net.send_match_command(COMMAND_END_TURN):
		_pending = true
		hud.set_enabled(false)
		hud.set_status("已提交 · 等待房主")


## 房主：客机命令。任何非法/过期命令都用最新快照把客机拉回权威状态。
func _on_command_received(side: String, command: String, _payload: Dictionary) -> void:
	if not _host or director == null or director.state == null:
		return
	if command != COMMAND_END_TURN:
		_net.broadcast_match_snapshot(SNAPSHOT_SCRIPT.capture(director.state))
		return
	if side != director.state.active_side or director.state.is_match_over():
		_net.broadcast_match_snapshot(SNAPSHOT_SCRIPT.capture(director.state))
		return
	director.end_turn()


## 房主：每次换方/结束都广播快照。
func _on_host_turn_started(_side: String, _round: int) -> void:
	_net.broadcast_match_snapshot(SNAPSHOT_SCRIPT.capture(director.state))
	_refresh()


func _on_host_match_ended(_winner: String) -> void:
	_net.broadcast_match_snapshot(SNAPSHOT_SCRIPT.capture(director.state))
	_refresh()


## 客机：应用房主快照。
func _on_snapshot_received(snapshot: Dictionary) -> void:
	if _host or director == null or director.state == null:
		return
	if not SNAPSHOT_SCRIPT.apply(snapshot, director.state):
		return
	_pending = false
	_refresh()
