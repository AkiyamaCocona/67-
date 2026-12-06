extends Node

## 局域网广播发现双进程验证：
##   host: 创建房间并广播
##   client: 监听 27016，从发现列表加入，验证满 2 人自动开局
## 期望双方打印 LAN_DISCOVERY_OK 并退出 0。

const TIMEOUT := 16.0

var _role := "host"
var _elapsed := 0.0
var _done := false
var _joined := false


func _ready() -> void:
	_role = _read_arg("--role", "host")
	var port := int(_read_arg("--port", "27015"))
	NetSession.match_started.connect(_on_match_started)
	NetSession.net_error.connect(_on_net_error)
	NetSession.peer_left.connect(_on_peer_left)

	if _role == "host":
		var result: Dictionary = NetSession.host_lan(port, "发现测试房")
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "host failed")))
			return
		print("DISCOVERY_HOST_READY")
	else:
		NetSession.rooms_changed.connect(_on_rooms_changed)
		await get_tree().create_timer(1.5).timeout
		NetSession.start_lan_browse()
		print("DISCOVERY_CLIENT_LISTENING")


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed > TIMEOUT and not _done:
		_fail("timeout")


func _on_rooms_changed(rooms: Array) -> void:
	if _role != "client" or _joined or rooms.is_empty():
		return
	var room: Dictionary = rooms[0]
	_joined = true
	print("DISCOVERY_FOUND room=%s ip=%s port=%s players=%s" % [
		str(room.get("room_name", "")),
		str(room.get("ip", "")),
		str(room.get("game_port", "")),
		str(room.get("players", "")),
	])
	var result: Dictionary = NetSession.join_lan(str(room.get("ip", "")), int(room.get("game_port", 27015)))
	if not bool(result.get("ok", false)):
		_fail(str(result.get("message", "join failed")))


func _on_match_started(info: Dictionary) -> void:
	if _done:
		return
	_done = true
	print("LAN_DISCOVERY_OK role=%s local_side=%s players=%d" % [
		_role,
		str(info.get("local_side", "")),
		NetSession.lobby_state.players.size(),
	])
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
	printerr("LAN_DISCOVERY_FAIL role=%s: %s" % [_role, message])
	NetSession.leave_session()
	get_tree().quit(1)


func _read_arg(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback
