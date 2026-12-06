extends Node

## 局域网回合双进程验证：
##   godot --headless --path . res://tests/net/lan_turn_pair.tscn -- --role=host
##   godot --headless --path . res://tests/net/lan_turn_pair.tscn -- --role=client --delay=1.0
## 期望：房主先手结束 → 客机结束 → 双方 round=2、active=player，打印 LAN_TURN_OK。

const DEFAULT_PORT := 27015
const TIMEOUT := 15.0
const FLOW_SCRIPT := preload("res://scripts/match/online_turn_flow.gd")

var _role := "host"
var _elapsed := 0.0
var _done := false
var _flow = null
var _host_ended := false
var _client_ended := false
var _since_start := 0.0
var _finish_wait := 0.0


func _ready() -> void:
	_role = _read_arg("--role", "host")
	var port := int(_read_arg("--port", str(DEFAULT_PORT)))
	var delay := float(_read_arg("--delay", "1.0"))
	NetSession.match_started.connect(_on_match_started)
	NetSession.net_error.connect(_on_net_error)
	NetSession.peer_left.connect(_on_peer_left)

	if _role == "host":
		var result: Dictionary = NetSession.host_lan(port, "回合同步测试房")
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "host failed")))
			return
		print("LAN_TURN_HOST_READY port=%d" % port)
	else:
		await get_tree().create_timer(delay).timeout
		var result: Dictionary = NetSession.join_lan("127.0.0.1", port)
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "client failed")))
			return
		print("LAN_TURN_CLIENT_JOINED")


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
		# 等客机进入 main/创建流程后再结束先手回合，避免快照早于客机就绪。
		if not _host_ended and _since_start > 1.2 and state.active_side == "player" and state.round == 1:
			_host_ended = true
			print("LAN_TURN_HOST_END_TURN round=%d side=%s" % [state.round, state.active_side])
			_flow._on_end_turn_pressed()
		elif state.round == 2 and state.active_side == "player":
			# 房主多留 1 秒，确保客机先收到最终快照再退出。
			_finish_wait += delta
			if _finish_wait > 1.0:
				_ok(state)
	else:
		if not _client_ended and state.active_side == "enemy":
			_client_ended = true
			print("LAN_TURN_CLIENT_END_TURN round=%d side=%s" % [state.round, state.active_side])
			_flow._on_end_turn_pressed()
		elif state.round == 2 and state.active_side == "player":
			_ok(state)


func _on_match_started(_info: Dictionary) -> void:
	if _flow != null:
		return
	_since_start = 0.0
	_flow = FLOW_SCRIPT.new()
	_flow.name = "OnlineTurnFlow"
	add_child(_flow)
	if not _flow.setup(null):
		_fail("online turn flow setup failed")
		return
	print("LAN_TURN_READY role=%s local_side=%s" % [_role, str(NetSession.local_side)])


func _ok(state) -> void:
	if _done:
		return
	_done = true
	print("LAN_TURN_OK role=%s round=%d active=%s" % [_role, state.round, state.active_side])
	NetSession.leave_session()
	get_tree().quit(0)


func _on_net_error(_code: int, message: String) -> void:
	if not _done:
		_fail(message)


func _on_peer_left(reason: String) -> void:
	if _done:
		return
	# 对方先退出时，只要本机已看到 round 2 / player，就算通过。
	if _flow != null and _flow.director != null and _flow.director.state != null:
		var state = _flow.director.state
		if state.round == 2 and state.active_side == "player":
			_ok(state)
			return
	_fail(reason)


func _fail(message: String) -> void:
	if _done:
		return
	_done = true
	printerr("LAN_TURN_FAIL role=%s: %s" % [_role, message])
	NetSession.leave_session()
	get_tree().quit(1)


func _read_arg(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback
