extends RefCounted

## 局域网流程：建房/加入、广播发现、房间列表刷新、加入超时。

const Protocol := preload("res://core/net/net_protocol.gd")
const LobbyState := preload("res://core/net/lobby_state.gd")
const LanBackend := preload("res://autoload/net/lan_backend.gd")
const LanDiscovery := preload("res://autoload/net/lan_discovery.gd")
const NetUtils := preload("res://autoload/net/net_utils.gd")

const JOIN_TIMEOUT := 8.0
## 同机多实例共享同一发现端口，监听冲突时自动重试间隔。
const LISTEN_RETRY_INTERVAL := 0.5

var session = null
var discovery = LanDiscovery.new()
var browse_active := false
var last_rooms_json := ""
var join_timeout := 0.0
var _listen_retry := 0.0
var _listen_error_reported := false
## 当前浏览/加入的模式标签（双保险：发现过滤 + 握手校验）。
var browse_mode_tag := LanBackend.STANDARD_MODE_TAG


func setup(owner) -> void:
	session = owner


func host_lan(
	port := LanBackend.DEFAULT_PORT, requested_room_name := "", economy_id := ""
) -> Dictionary:
	session.leave_session()
	var bg := economy_id.strip_edges() != ""
	session.lan_mode_tag = LanBackend.BG_MODE_TAG if bg else LanBackend.STANDARD_MODE_TAG
	session.active_economy_id = economy_id.strip_edges() if bg else ""
	discovery.configure(
		LanBackend.discovery_port_for(session.lan_mode_tag), session.lan_mode_tag
	)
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


func join_lan(
	ip: String, port := LanBackend.DEFAULT_PORT, mode_tag := LanBackend.STANDARD_MODE_TAG
) -> Dictionary:
	session.leave_session()
	session._join_mode_tag = mode_tag
	session.lan_mode_tag = mode_tag
	session.active_economy_id = ""
	discovery.configure(LanBackend.discovery_port_for(mode_tag), mode_tag)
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


func start_browse(mode_tag := LanBackend.STANDARD_MODE_TAG) -> void:
	if session.mode != session.Mode.NONE:
		return
	if browse_active and browse_mode_tag == mode_tag and discovery.is_listening():
		_pump_rooms()
		return
	browse_mode_tag = mode_tag
	discovery.configure(LanBackend.discovery_port_for(mode_tag), mode_tag)
	last_rooms_json = ""
	_listen_retry = 0.0
	_listen_error_reported = false
	_try_listen(true)
	_pump_rooms()


## 同机多实例 / Windows 防火墙等场景都可能让 UDP 发现绑定失败。
## 无论错误码，一律保留 browse_active 并每 0.5s 重试；一方建房释放监听端口后
## 自动恢复房间发现。手动 IP 加入始终可用；非 ERR_UNAVAILABLE 仅一次性非阻断诊断。
func _try_listen(initial := false) -> void:
	var error: Error = discovery.start_listen()
	if error == OK:
		browse_active = true
		_listen_retry = 0.0
		_listen_error_reported = false
		return
	browse_active = true
	_listen_retry = LISTEN_RETRY_INTERVAL
	if initial or error != ERR_UNAVAILABLE:
		session.rooms_changed.emit([])
	if error != ERR_UNAVAILABLE and not _listen_error_reported:
		_listen_error_reported = true
		session.net_error.emit(
			Protocol.ErrorCode.CONNECTION_FAILED,
			"发现监听暂不可用，正在重试；也可直接手动 IP 加入"
		)


func stop_browse() -> void:
	browse_active = false
	_listen_retry = 0.0
	_listen_error_reported = false
	last_rooms_json = ""
	discovery.stop_listen()
	session.rooms_changed.emit([])


func get_rooms() -> Array:
	return discovery.get_rooms()


func stop_all() -> void:
	discovery.stop()
	browse_active = false
	_listen_retry = 0.0
	_listen_error_reported = false
	browse_mode_tag = LanBackend.STANDARD_MODE_TAG
	last_rooms_json = ""
	join_timeout = 0.0


func stop_broadcast() -> void:
	discovery.stop_broadcast()


func tick(delta: float) -> void:
	discovery.tick(delta)
	if browse_active and _listen_retry > 0.0:
		_listen_retry -= delta
		if _listen_retry <= 0.0:
			_try_listen()
	_pump_rooms()
	# 连接失败后 session 已复位；旧 join_timeout 不得在稍后成功入房时误触发断线。
	if join_timeout > 0.0:
		if session.mode != session.Mode.LAN or session.role != session.Role.CLIENT:
			join_timeout = 0.0
		else:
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
		"mode_tag": session.lan_mode_tag,
		"economy_id": session.active_economy_id,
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
