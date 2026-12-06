extends RefCounted

## 局域网流程：建房/加入、广播发现、房间列表刷新、加入超时。

const Protocol := preload("res://core/net/net_protocol.gd")
const LobbyState := preload("res://core/net/lobby_state.gd")
const LanBackend := preload("res://autoload/net/lan_backend.gd")
const LanDiscovery := preload("res://autoload/net/lan_discovery.gd")
const NetUtils := preload("res://autoload/net/net_utils.gd")

const JOIN_TIMEOUT := 8.0

var session = null
var discovery = LanDiscovery.new()
var browse_active := false
var last_rooms_json := ""
var join_timeout := 0.0


func setup(owner) -> void:
	session = owner


func host_lan(port := LanBackend.DEFAULT_PORT, requested_room_name := "") -> Dictionary:
	session.leave_session()
	session.mode = session.Mode.LAN
	session.role = session.Role.HOST
	session.local_side = "player"
	session.remote_side = "enemy"
	session.room_port = port
	session.room_name = requested_room_name.strip_edges().substr(0, 24)
	if session.room_name == "":
		session.room_name = "%s 的棋局" % session.player_name
	session.match_id = NetUtils.new_match_id("lan")
	session.match_seed = NetUtils.new_seed()
	session.lobby_state.setup_host(1, session.player_name)
	session._emit_lobby()

	var error := LanBackend.create_host(session.multiplayer, port)
	if error != OK:
		session._teardown_session()
		return {"ok": false, "message": "创建局域网房间失败（端口 %d 可能被占用）" % port}

	refresh_broadcast()
	return {"ok": true}


func join_lan(ip: String, port := LanBackend.DEFAULT_PORT) -> Dictionary:
	session.leave_session()
	session.mode = session.Mode.LAN
	session.role = session.Role.CLIENT
	session.local_side = "enemy"
	session.remote_side = "player"
	session.room_port = port
	join_timeout = JOIN_TIMEOUT
	session._emit_lobby()

	var error := LanBackend.create_client(session.multiplayer, ip.strip_edges(), port)
	if error != OK:
		session._teardown_session()
		return {"ok": false, "message": "无法连接局域网房间：%s" % error}

	return {"ok": true}


func start_browse() -> void:
	if session.mode != session.Mode.NONE:
		return
	var error: Error = discovery.start_listen()
	if error != OK:
		session.net_error.emit(Protocol.ErrorCode.CONNECTION_FAILED, "无法监听局域网房间（端口可能被占用）")
		return
	browse_active = true
	last_rooms_json = ""
	_pump_rooms()


func stop_browse() -> void:
	browse_active = false
	last_rooms_json = ""
	discovery.stop_listen()
	session.rooms_changed.emit([])


func get_rooms() -> Array:
	return discovery.get_rooms()


func stop_all() -> void:
	discovery.stop()
	browse_active = false
	last_rooms_json = ""
	join_timeout = 0.0


func stop_broadcast() -> void:
	discovery.stop_broadcast()


func tick(delta: float) -> void:
	discovery.tick(delta)
	_pump_rooms()
	if join_timeout > 0.0:
		join_timeout -= delta
		if join_timeout <= 0.0:
			join_timeout = 0.0
			session.net_error.emit(Protocol.ErrorCode.CONNECTION_FAILED, "连接超时")
			session._teardown_session()


func refresh_broadcast() -> void:
	if session.role != session.Role.HOST or session.mode != session.Mode.LAN \
			or session.match_running or session.lobby_state.is_full():
		discovery.stop_broadcast()
		return
	var info := {
		"protocol": Protocol.VERSION,
		"content_hash": NetUtils.content_hash(session),
		"game_version": session.GAME_VERSION,
		"room_name": session.room_name,
		"host_name": session.player_name,
		"game_port": session.room_port,
		"players": session.lobby_state.players.size(),
		"max_players": LobbyState.MAX_PLAYERS,
		"platform": "lan",
	}
	if discovery.is_broadcasting():
		discovery.update_room_info(info)
	else:
		discovery.start_broadcast(info)


func _pump_rooms() -> void:
	if not browse_active:
		return
	var rooms: Array = discovery.get_rooms()
	var encoded := JSON.stringify(rooms)
	if encoded == last_rooms_json:
		return
	last_rooms_json = encoded
	session.rooms_changed.emit(rooms)
