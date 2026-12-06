extends Node

## 局域网大厅双进程验证：
##   godot --headless --path . res://tests/net/lan_lobby_pair.tscn -- --role=host
##   godot --headless --path . res://tests/net/lan_lobby_pair.tscn -- --role=client --delay=1.2
## 期望双方都收到 match_started，打印 LAN_PAIR_OK 并退出 0。

const DEFAULT_PORT := 27015
const TIMEOUT := 14.0

var _role := "host"
var _elapsed := 0.0
var _done := false


func _ready() -> void:
	_role = _read_arg("--role", "host")
	var port := int(_read_arg("--port", str(DEFAULT_PORT)))
	var delay := float(_read_arg("--delay", "1.2"))
	NetSession.match_started.connect(_on_match_started)
	NetSession.net_error.connect(_on_net_error)
	NetSession.peer_left.connect(_on_peer_left)

	if _role == "host":
		var result: Dictionary = NetSession.host_lan(port, "自动开局测试房")
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "host failed")))
			return
		print("LAN_PAIR_HOST_READY port=%d" % port)
	else:
		await get_tree().create_timer(delay).timeout
		var result: Dictionary = NetSession.join_lan("127.0.0.1", port)
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "client failed")))
			return
		print("LAN_PAIR_CLIENT_JOINED")


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed > TIMEOUT and not _done:
		_fail("timeout")


func _on_match_started(info: Dictionary) -> void:
	if _done:
		return
	_done = true
	var players: int = NetSession.lobby_state.players.size()
	print("LAN_PAIR_OK role=%s local_side=%s players=%d seed=%d" % [
		_role,
		str(info.get("local_side", "")),
		players,
		int(info.get("seed", 0)),
	])
	if _role == "host":
		if str(info.get("local_side", "")) != "player":
			_fail("host side should be player")
			return
	else:
		if str(info.get("local_side", "")) != "enemy":
			_fail("client side should be enemy")
			return
	await get_tree().create_timer(0.4).timeout
	NetSession.leave_session()
	get_tree().quit(0)


func _on_net_error(_code: int, message: String) -> void:
	if not _done:
		_fail(message)


func _on_peer_left(reason: String) -> void:
	if not _done:
		_fail(reason)


func _fail(message: String) -> void:
	if _done:
		return
	_done = true
	printerr("LAN_PAIR_FAIL role=%s: %s" % [_role, message])
	NetSession.leave_session()
	get_tree().quit(1)


func _read_arg(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback
