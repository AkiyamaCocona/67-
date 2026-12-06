extends RefCounted

## Steam 流程：初始化、好友房、大厅列表、准备/开始、成员状态。

const Protocol := preload("res://core/net/net_protocol.gd")
const NetUtils := preload("res://autoload/net/net_utils.gd")

var session = null
var backend = null
var lobbies: Array = []
var members: Array = []


func setup(owner, steam_backend) -> void:
	session = owner
	backend = steam_backend
	backend.availability_changed.connect(_on_availability_changed)
	backend.lobby_list_ready.connect(_on_lobby_list)
	backend.host_lobby_created.connect(_on_host_created)
	backend.client_lobby_joined.connect(_on_client_joined)
	backend.members_changed.connect(_on_members_changed)
	backend.steam_error.connect(_on_steam_error)
	backend.left_lobby.connect(_on_left_lobby)


func prepare() -> Dictionary:
	var ok: bool = backend.initialize()
	return {
		"ok": ok,
		"available": backend.is_available(),
		"reason": backend.get_reason(),
		"persona": backend.get_persona_name(),
		"steam_id": backend.get_steam_id(),
	}


func is_available() -> bool:
	return backend.is_available()


func reason() -> String:
	return backend.get_reason()


func persona() -> String:
	return backend.get_persona_name()


func get_lobbies() -> Array:
	return lobbies.duplicate(true)


func host_steam() -> Dictionary:
	session.leave_session()
	if not backend.initialize():
		return {"ok": false, "message": backend.get_reason()}

	session.mode = session.Mode.STEAM
	session.role = session.Role.HOST
	session.local_side = "player"
	session.remote_side = "enemy"
	session.match_id = NetUtils.new_match_id("steam")
	session.match_seed = NetUtils.new_seed()
	session.lobby_state.setup_host(1, session.player_name)
	session._emit_lobby()

	if not backend.create_lobby():
		session._teardown_session()
		return {"ok": false, "message": "创建 Steam 好友房失败"}
	return {"ok": true}


func join_steam_lobby(lobby_id: int) -> Dictionary:
	session.leave_session()
	if not backend.initialize():
		return {"ok": false, "message": backend.get_reason()}

	session.mode = session.Mode.STEAM
	session.role = session.Role.CLIENT
	session.local_side = "enemy"
	session.remote_side = "player"
	session._emit_lobby()

	if not backend.join_lobby(lobby_id):
		session._teardown_session()
		return {"ok": false, "message": "加入 Steam 好友房失败"}
	return {"ok": true}


func request_lobbies() -> void:
	backend.request_lobbies()


func invite() -> void:
	backend.open_invite_overlay()


func set_ready(value: bool) -> void:
	if session.mode != session.Mode.STEAM or not session.lobby_state.is_full():
		return
	if session.role == session.Role.HOST:
		session.lobby_state.set_ready(1, value)
		session._broadcast_lobby()
	elif session.role == session.Role.CLIENT:
		var local_id: int = session.multiplayer.get_unique_id()
		session.lobby_state.set_ready(local_id, value)
		session._send_to_host(Protocol.Message.READY, {"ready": value})
		session._emit_lobby()


func start() -> Dictionary:
	if session.mode != session.Mode.STEAM or session.role != session.Role.HOST:
		return {"ok": false, "message": "只有房主可以开始对局"}
	if not session.lobby_state.is_full():
		return {"ok": false, "message": "等待第二位玩家加入"}
	if not session.lobby_state.all_ready():
		return {"ok": false, "message": "双方都准备后才能开始"}
	session._start_match()
	return {"ok": true}


func stop_all() -> void:
	backend.leave_lobby()
	members.clear()


func _on_availability_changed(available: bool, message: String) -> void:
	session.steam_availability_changed.emit(available, message)


func _on_lobby_list(entries: Array) -> void:
	lobbies = entries
	session.steam_lobbies_changed.emit(lobbies.duplicate(true))


func _on_host_created(_lobby_id: int) -> void:
	if session.mode == session.Mode.STEAM and session.role == session.Role.HOST:
		session._emit_lobby()


func _on_client_joined(_lobby_id: int, _owner_id: int) -> void:
	if session.mode == session.Mode.STEAM and session.role == session.Role.CLIENT:
		session._emit_lobby()


func _on_members_changed(steam_members: Array) -> void:
	members = steam_members
	if session.lobby_state.players.size() < 2:
		for member in members:
			if bool(member.get("is_host", false)) and session.role == session.Role.CLIENT:
				session.remote_name = str(member.get("name", session.remote_name))
			elif not bool(member.get("is_host", false)) and session.role == session.Role.HOST:
				session.remote_name = str(member.get("name", session.remote_name))
	session._emit_lobby()


func _on_steam_error(message: String) -> void:
	session.net_error.emit(Protocol.ErrorCode.UNKNOWN, message)


func _on_left_lobby() -> void:
	members.clear()
