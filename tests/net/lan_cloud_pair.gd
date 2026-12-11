extends Node

## 局域网筋斗云双进程验证：
##   godot --headless --path . res://tests/net/lan_cloud_pair.tscn -- --role=host
##   godot --headless --path . res://tests/net/lan_cloud_pair.tscn -- --role=client --delay=1.0
## 期望：房主放一只猴哥在敌方区域 → use_cloud 到己方两行 → 移动成功、
##       不消耗行动、获得 1 个强化、cloud_seq=1；客机收到快照并播放腾云表现；
##       换到客机回合后，客机伪造一条越权 use_cloud → 房主拒绝并回快照，状态不变。
## 打印 LAN_CLOUD_OK。

const DEFAULT_PORT := 27028
const TIMEOUT := 30.0
const FLOW_SCRIPT := preload("res://scripts/match/online_turn_flow.gd")
const BOARD_SCRIPT := preload("res://scripts/board.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")

const MONKEY_ID := "player_monkey_king_cloud"
const START_CELL := Vector2i(3, 0)
const LANDING := Vector2i(5, 6)

var _role := "host"
var _elapsed := 0.0
var _since_start := 0.0
var _done := false
var _starting := false
var _flow = null
var _board = null

var _host_setup := false
var _host_cast := false
var _host_ended := false
var _host_finish_wait := 0.0
var _client_saw_setup := false
var _client_saw_cast := false
var _client_cloud_visuals := 0
var _client_forged := false
var _client_forged_wait := 0.0


func _ready() -> void:
	_role = _read_arg("--role", "host")
	var port := int(_read_arg("--port", str(DEFAULT_PORT)))
	var delay := float(_read_arg("--delay", "1.0"))
	NetSession.match_started.connect(_on_match_started)
	NetSession.net_error.connect(_on_net_error)
	NetSession.peer_left.connect(_on_peer_left)

	if _role == "host":
		var result: Dictionary = NetSession.host_lan(port, "筋斗云测试房")
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "host failed")))
			return
		print("LAN_CLOUD_HOST_READY port=%d" % port)
	else:
		await get_tree().create_timer(delay).timeout
		var result: Dictionary = NetSession.join_lan("127.0.0.1", port)
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "client failed")))
			return
		print("LAN_CLOUD_CLIENT_JOINED")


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
		_host_tick(state, delta)
	else:
		_client_tick(state, delta)


func _host_tick(state, delta: float) -> void:
	if not _host_setup and _since_start > 1.2:
		_host_setup = true
		_add_monkey(state, START_CELL)
		_flow._broadcast_snapshot()
		_flow._refresh()
		print("LAN_CLOUD_HOST_SETUP pos=%s gold=%d" % [
			str(state.find_unit(MONKEY_ID).pos),
			state.get_player("player").gold,
		])
		return

	if _host_setup and not _host_cast and _since_start > 2.0:
		_host_cast = true
		if state.active_side != "player":
			_fail("host expected player turn, got %s" % state.active_side)
			return
		var gold_before: int = state.get_player("player").gold
		var monkey = state.find_unit(MONKEY_ID)
		if not _flow.request_use_cloud(MONKEY_ID, LANDING):
			_fail("host request_use_cloud failed")
			return
		if monkey == null or monkey.pos != LANDING:
			_fail("cloud should move the monkey to %s" % str(LANDING))
			return
		if monkey.has_acted_this_turn:
			_fail("cloud should not consume the turn action")
			return
		if monkey.enhancements.size() != 1:
			_fail("cloud should grant one enhancement")
			return
		if int(state.cloud_seq) != 1:
			_fail("cloud seq should be 1, got %d" % int(state.cloud_seq))
			return
		if int(state.get_player("player").gold) != gold_before:
			_fail("cloud should cost 0 gold")
			return
		print("LAN_CLOUD_HOST_CAST pos=%s enhancement=%s gold=%d" % [
			str(monkey.pos), str(monkey.enhancements[0]), state.get_player("player").gold,
		])
		return

	if _host_cast and not _host_ended and _since_start > 3.0:
		_host_ended = true
		_flow._on_end_turn_pressed()
		print("LAN_CLOUD_HOST_END_TURN")
		return

	if _host_ended and state.active_side == "enemy":
		_host_finish_wait += delta
		if _host_finish_wait > 2.5:
			_ok(state, "host")


func _client_tick(state, delta: float) -> void:
	var monkey = state.find_unit(MONKEY_ID)
	if not _client_saw_setup and monkey != null and monkey.pos == START_CELL:
		_client_saw_setup = true
		print("LAN_CLOUD_CLIENT_SAW_SETUP")

	if _client_saw_setup and not _client_saw_cast and monkey != null \
		and monkey.pos == LANDING:
		_client_saw_cast = true
		if not monkey.cloud_used_this_turn:
			_fail("client should see cloud_used")
			return
		if monkey.has_acted_this_turn:
			_fail("client should not see the turn action consumed")
			return
		if monkey.enhancements.size() != 1:
			_fail("client should see one enhancement, got %d" % monkey.enhancements.size())
			return
		if int(state.cloud_seq) != 1:
			_fail("client should see one cloud event, got %d" % int(state.cloud_seq))
			return
		if _client_cloud_visuals != 1:
			_fail("client should play exactly one cloud visual, got %d" % _client_cloud_visuals)
			return
		print("LAN_CLOUD_CLIENT_SAW_CAST pos=%s enhancement=%s visuals=%d" % [
			str(monkey.pos), str(monkey.enhancements[0]), _client_cloud_visuals,
		])

	# 客机回合伪造越权筋斗云命令；房主应拒绝并回快照。
	if _client_saw_cast and not _client_forged and state.active_side == "enemy":
		_client_forged = true
		if not NetSession.send_match_command("use_cloud", {
			"caster": MONKEY_ID,
			"col": 2,
			"row": 7,
		}):
			_fail("client could not send the forged cloud command")
			return
		print("LAN_CLOUD_CLIENT_FORGED_SENT")
		return

	if _client_forged:
		_client_forged_wait += delta
		if _client_forged_wait > 0.8:
			var after = state.find_unit(MONKEY_ID)
			if after == null or after.pos != LANDING:
				_fail("forged cloud must not move the monkey")
				return
			if int(state.cloud_seq) != 1:
				_fail("forged cloud must not add an event")
				return
			if _client_cloud_visuals != 1:
				_fail("rejected command must not replay the cloud visual")
				return
			_ok(state, "client")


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
	if _role == "client":
		_flow.cloud_visual_requested.connect(_on_cloud_visual)
	if not _flow.setup(_board):
		_fail("online turn flow setup failed")
		return
	_since_start = 0.0
	print("LAN_CLOUD_READY role=%s local_side=%s" % [_role, str(NetSession.local_side)])


func _on_cloud_visual(events: Array) -> void:
	_client_cloud_visuals += events.size()
	print("LAN_CLOUD_CLIENT_VISUAL count=%d" % _client_cloud_visuals)


func _add_monkey(state, cell: Vector2i) -> void:
	var config = get_node_or_null("/root/ConfigDB")
	if config == null:
		_fail("ConfigDB missing for monkey setup")
		return
	var unit = BattleUnitScript.new()
	unit.setup_from_data(
		MONKEY_ID, "monkey_king", config.get_piece("monkey_king"),
		"player", cell, 1
	)
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	state.get_player("player").add_unit(unit)
	state.board.place(MONKEY_ID, cell)


func _ok(state, role: String) -> void:
	if _done:
		return
	_done = true
	var monkey = state.find_unit(MONKEY_ID)
	print("LAN_CLOUD_OK role=%s active=%s pos=%s visuals=%d seq=%d" % [
		role,
		state.active_side,
		str(monkey.pos) if monkey != null else "missing",
		_client_cloud_visuals,
		int(state.cloud_seq),
	])
	NetSession.leave_session()
	get_tree().quit(0)


func _on_net_error(_code: int, message: String) -> void:
	if not _done:
		_fail("net error: " + message)


func _on_peer_left(reason: String) -> void:
	if _done:
		return
	if _flow != null and _flow.director != null and _flow.director.state != null \
		and _cloud_state_complete(_flow.director.state):
		_ok(_flow.director.state, _role)
		return
	_fail(reason)


func _cloud_state_complete(state) -> bool:
	var monkey = state.find_unit(MONKEY_ID)
	return monkey != null and monkey.pos == LANDING \
		and int(state.cloud_seq) == 1


func _fail(message: String) -> void:
	if _done:
		return
	_done = true
	printerr("LAN_CLOUD_FAIL role=%s: %s" % [_role, message])
	NetSession.leave_session()
	get_tree().quit(1)


func _read_arg(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback
