extends Node

## LAN 重赛双进程验证：
##   godot --headless --path . res://tests/net/lan_rematch_pair.tscn -- --role=host
##   godot --headless --path . res://tests/net/lan_rematch_pair.tscn -- --role=client --delay=1.0
## 流程：房主击杀敌方英雄 → 双方点再来一局 → 房主新种子重开 → 客机应用新快照。

const DEFAULT_PORT := 27019
const TIMEOUT := 30.0
const FLOW_SCRIPT := preload("res://scripts/match/online_turn_flow.gd")
const BOARD_SCRIPT := preload("res://scripts/board.gd")

var _role := "host"
var _elapsed := 0.0
var _since_start := 0.0
var _done := false
var _starting := false
var _flow = null
var _board = null
var _old_seed := 0

var _host_setup := false
var _host_attacked := false
var _host_requested := false
var _client_requested := false
var _client_saw_old_over := false
var _host_ok := false
var _client_ok := false


func _ready() -> void:
	_role = _read_arg("--role", "host")
	var port := int(_read_arg("--port", str(DEFAULT_PORT)))
	var delay := float(_read_arg("--delay", "1.0"))
	NetSession.match_started.connect(_on_match_started)
	NetSession.net_error.connect(_on_net_error)
	NetSession.peer_left.connect(_on_peer_left)

	if _role == "host":
		var result: Dictionary = NetSession.host_lan(port, "重赛测试房")
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "host failed")))
			return
		print("LAN_REMATCH_HOST_READY port=%d" % port)
	else:
		await get_tree().create_timer(delay).timeout
		var result: Dictionary = NetSession.join_lan("127.0.0.1", port)
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "client failed")))
			return
		print("LAN_REMATCH_CLIENT_JOINED")


func _process(delta: float) -> void:
	if _done:
		return
	_elapsed += delta
	if _elapsed > TIMEOUT:
		_fail("timeout")
		return
	if _flow == null or _flow.director == null or _flow.director.state == null:
		return
	_since_start += delta
	var state = _flow.director.state
	if _role == "host":
		_host_tick(state)
	else:
		_client_tick(state)


func _host_tick(state) -> void:
	if not _host_setup and _since_start > 1.2:
		_host_setup = true
		_move_hero(state, "player", Vector2i(3, 3))
		_move_hero(state, "enemy", Vector2i(4, 4))
		state.get_hero("enemy").hp = 1
		_old_seed = int(NetSession.match_seed)
		_flow._broadcast_snapshot()
		_flow._refresh()
		print("LAN_REMATCH_HOST_SETUP seed=%d" % _old_seed)
		return

	if _host_setup and not _host_attacked and _since_start > 1.8:
		_host_attacked = true
		if not _flow.request_attack_unit("player_hero", "enemy_hero"):
			_fail("host lethal attack failed")
			return
		if str(state.winner) != "player" or not state.is_match_over():
			_fail("host lethal attack did not end the match")
			return
		print("LAN_REMATCH_HOST_MATCH_OVER")
		return

	if _host_attacked and not _host_requested and _since_start > 2.4:
		_host_requested = true
		if not _flow.request_rematch():
			_fail("host rematch request failed")
			return
		print("LAN_REMATCH_HOST_REQUESTED")
		return

	if _host_attacked and not _host_ok and state.winner == "" and state.round == 1:
		_verify_new_match(state, "host")
		return


func _client_tick(state) -> void:
	if not _client_saw_old_over and state.is_match_over():
		_client_saw_old_over = true
		if str(state.winner) != "player":
			_fail("client did not see the host's win")
			return
		print("LAN_REMATCH_CLIENT_SAW_OVER")

	if _client_saw_old_over and not _client_requested:
		_client_requested = true
		_old_seed = int(NetSession.match_seed)
		if not _flow.request_rematch():
			_fail("client rematch request failed")
			return
		print("LAN_REMATCH_CLIENT_REQUESTED")
		return

	if _client_requested and not _client_ok and state.winner == "" and state.round == 1:
		_verify_new_match(state, "client")
		return


func _verify_new_match(state, role: String) -> void:
	if state.active_side != "player":
		_fail("%s expected player first, got %s" % [role, state.active_side])
		return
	if int(NetSession.match_seed) == _old_seed:
		_fail("%s expected a new seed" % role)
		return
	if state.get_hero("enemy").hp != 30:
		_fail("%s expected restored enemy hero hp, got %d" % [role, state.get_hero("enemy").hp])
		return
	if state.get_units().size() != 2:
		_fail("%s expected only two heroes after rematch, got %d" % [role, state.get_units().size()])
		return
	if state.get_hero("player").pos != Vector2i(3, 7) \
		or state.get_hero("enemy").pos != Vector2i(4, 0):
		_fail("%s expected hero start cells after rematch" % role)
		return

	if role == "host":
		_host_ok = true
		print("LAN_REMATCH_HOST_NEW_MATCH seed=%d round=%d" % [NetSession.match_seed, state.round])
	else:
		_client_ok = true
		print("LAN_REMATCH_CLIENT_NEW_MATCH seed=%d round=%d" % [NetSession.match_seed, state.round])

	if _role == "host":
		await get_tree().create_timer(1.2).timeout
		_ok("host")
	else:
		await get_tree().create_timer(0.6).timeout
		_ok("client")


func _on_match_started(_info: Dictionary) -> void:
	if _flow != null or _starting:
		return
	_starting = true
	call_deferred("_start_flow")


func _start_flow() -> void:
	await get_tree().process_frame
	_board = BOARD_SCRIPT.new()
	_board.size = Vector2(800, 800)
	add_child(_board)

	_flow = FLOW_SCRIPT.new()
	_flow.name = "OnlineTurnFlow"
	add_child(_flow)
	if not _flow.setup(_board):
		_fail("online flow setup failed")
		return
	print("LAN_REMATCH_FLOW_READY role=%s" % _role)


func _move_hero(state, side: String, cell: Vector2i) -> void:
	var hero = state.get_hero(side)
	state.board.remove_at(hero.pos)
	hero.pos = cell
	state.board.place(hero.battle_unit_id, cell)


func _on_net_error(_code: int, message: String) -> void:
	_fail("net error: " + message)


func _on_peer_left(reason: String) -> void:
	if _host_ok or _client_ok:
		return
	if not _done:
		_fail("peer left: " + reason)


func _read_arg(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback


func _ok(role: String) -> void:
	if _done:
		return
	_done = true
	print("LAN_REMATCH_OK role=%s" % role)
	NetSession.leave_session()
	get_tree().quit(0)


func _fail(message: String) -> void:
	if _done:
		return
	_done = true
	printerr("LAN_REMATCH_FAIL role=%s: %s" % [_role, message])
	NetSession.leave_session()
	get_tree().quit(1)
