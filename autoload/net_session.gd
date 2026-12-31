extends Node

## 联机会话单一入口：模式、peer 生命周期、握手入口、大厅状态、阵营映射。
## 视图只能调用这里，不能直接操作 multiplayer。

signal lobby_changed(state: Dictionary)
signal rooms_changed(rooms: Array)
signal match_started(info: Dictionary)
signal match_command_received(side: String, command: String, payload: Dictionary)
signal match_snapshot_received(snapshot: Dictionary)
signal rematch_message_received(body: Dictionary)
signal net_error(code: int, message: String)
signal peer_left(reason: String)
signal session_ended()
signal steam_availability_changed(available: bool, reason: String)
signal steam_lobbies_changed(entries: Array)
signal profile_changed(display_name: String)

const Protocol := preload("res://core/net/net_protocol.gd")
const LobbyState := preload("res://core/net/lobby_state.gd")
const LanBackend := preload("res://autoload/net/lan_backend.gd")
const LanFlow := preload("res://autoload/net/lan_flow.gd")
const SteamBackend := preload("res://autoload/net/steam_backend.gd")
const SteamFlow := preload("res://autoload/net/steam_flow.gd")
const SessionMessages := preload("res://autoload/net/session_messages.gd")
const NetUtils := preload("res://autoload/net/net_utils.gd")

const PROFILE_PATH := "user://profile.cfg"
const GAME_VERSION := "0.6"
const HANDSHAKE_TIMEOUT := 6.0

enum Mode { NONE, LAN, STEAM }
enum Role { NONE, HOST, CLIENT }

var mode := Mode.NONE
var role := Role.NONE
## 单机入口模式："standard" 正常对局 / "sandbox" 沙盒。只在 mode = NONE 时有意义。
var local_match_mode := "standard"
var local_side := ""
var remote_side := ""
var player_name := "棋手"
var remote_name := ""
var room_name := ""
var room_port := LanBackend.DEFAULT_PORT
## S19：房间经济与模式标签；仅新酒馆 LAN 房间设置 battlegrounds_economy / bg_economy。
var active_economy_id := ""
var lan_mode_tag := LanBackend.STANDARD_MODE_TAG
var _join_mode_tag := LanBackend.STANDARD_MODE_TAG
var match_id := ""
var match_seed := 0
var match_running := false
# 客机缓存最近一次快照；main.tscn 晚于快照到达时也能补上。
var last_match_snapshot: Dictionary = {}

var lobby_state = LobbyState.new()
var lan_flow = LanFlow.new()
var steam_backend = SteamBackend.new()
var steam_flow = SteamFlow.new()

var _pending_peer := 0
var _handshake_timeout := 0.0
var _resetting := false
var _messages = SessionMessages.new()


func _ready() -> void:
	_load_profile()
	add_child(steam_backend)
	lan_flow.setup(self)
	steam_flow.setup(self, steam_backend)
	_messages.setup(self)

	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func _process(delta: float) -> void:
	lan_flow.tick(delta)
	_pump_handshake_timeout(delta)


func _exit_tree() -> void:
	lan_flow.stop_all()
	steam_flow.stop_all()
	LanBackend.close(multiplayer)


# ---------------------------------------------------------------------------
# Profile
# ---------------------------------------------------------------------------

func set_player_name(value: String) -> void:
	var cleaned := NetUtils.sanitize_name(value)
	if cleaned == "":
		return
	var changed := cleaned != player_name
	player_name = cleaned
	_save_profile()
	if changed:
		profile_changed.emit(player_name)


## 只更新内存里的显示名；输入框每次变化都走这里，建房/加入立即生效。
## 空名或同名时保持原值。
func update_player_name(value: String) -> void:
	var cleaned := NetUtils.sanitize_name(value)
	if cleaned == "" or cleaned == player_name:
		return
	player_name = cleaned
	profile_changed.emit(player_name)


func get_profile_name() -> String:
	return player_name


func is_online() -> bool:
	return mode != Mode.NONE


## 大厅选择单机入口时设置；联机模式下 is_sandbox() 永远为 false。
func set_local_match_mode(value: String) -> void:
	local_match_mode = "sandbox" if value == "sandbox" else "standard"


func is_sandbox() -> bool:
	return mode == Mode.NONE and local_match_mode == "sandbox"


func is_host() -> bool:
	return role == Role.HOST


func mode_label() -> String:
	match mode:
		Mode.LAN:
			return "局域网"
		Mode.STEAM:
			return "Steam"
		_:
			return "联机"


func _load_profile() -> void:
	var config := ConfigFile.new()
	if config.load(PROFILE_PATH) == OK:
		player_name = NetUtils.sanitize_name(str(config.get_value("profile", "name", "")))
	if player_name == "":
		player_name = NetUtils.sanitize_name(OS.get_environment("USERNAME"))
	if player_name == "":
		player_name = "棋手"


func _save_profile() -> void:
	var config := ConfigFile.new()
	config.set_value("profile", "name", player_name)
	config.save(PROFILE_PATH)


# ---------------------------------------------------------------------------
# LAN / Steam public API (delegates)
# ---------------------------------------------------------------------------

func host_lan(
	port := LanBackend.DEFAULT_PORT, requested_room_name := "", economy_id := ""
) -> Dictionary:
	return lan_flow.host_lan(port, requested_room_name, economy_id)


func join_lan(
	ip: String, port := LanBackend.DEFAULT_PORT, mode_tag := LanBackend.STANDARD_MODE_TAG
) -> Dictionary:
	return lan_flow.join_lan(ip, port, mode_tag)


func start_lan_browse(mode_tag := LanBackend.STANDARD_MODE_TAG) -> void:
	lan_flow.start_browse(mode_tag)


func stop_lan_browse() -> void:
	lan_flow.stop_browse()


func get_rooms() -> Array:
	return lan_flow.get_rooms()


func steam_prepare() -> Dictionary:
	return steam_flow.prepare()


func steam_is_available() -> bool:
	return steam_flow.is_available()


func steam_reason() -> String:
	return steam_flow.reason()


func steam_persona() -> String:
	return steam_flow.persona()


func steam_lobbies() -> Array:
	return steam_flow.get_lobbies()


func host_steam() -> Dictionary:
	return steam_flow.host_steam()


func join_steam_lobby(lobby_id: int) -> Dictionary:
	return steam_flow.join_steam_lobby(lobby_id)


func request_steam_lobbies() -> void:
	steam_flow.request_lobbies()


func steam_invite() -> void:
	steam_flow.invite()


func set_ready(value: bool) -> void:
	steam_flow.set_ready(value)


func steam_start() -> Dictionary:
	return steam_flow.start()


# ---------------------------------------------------------------------------
# Session lifecycle
# ---------------------------------------------------------------------------

func leave_session() -> void:
	if role == Role.CLIENT and _peer_ready():
		_send_to_host(Protocol.Message.LEAVE, {})
	_teardown_session()


func _teardown_session() -> void:
	if _resetting:
		return
	_resetting = true
	if mode == Mode.STEAM:
		steam_flow.stop_all()
	lan_flow.stop_all()
	LanBackend.close(multiplayer)
	mode = Mode.NONE
	role = Role.NONE
	local_match_mode = "standard"
	local_side = ""
	remote_side = ""
	room_name = ""
	active_economy_id = ""
	lan_mode_tag = LanBackend.STANDARD_MODE_TAG
	_join_mode_tag = LanBackend.STANDARD_MODE_TAG
	match_id = ""
	match_seed = 0
	match_running = false
	last_match_snapshot.clear()
	remote_name = ""
	_pending_peer = 0
	_handshake_timeout = 0.0
	lobby_state.reset()
	_emit_lobby()
	_resetting = false
	session_ended.emit()


func _pump_handshake_timeout(delta: float) -> void:
	if _handshake_timeout <= 0.0:
		return
	_handshake_timeout -= delta
	if _handshake_timeout > 0.0:
		return
	_handshake_timeout = 0.0
	var peer_id := _pending_peer
	_pending_peer = 0
	if peer_id > 0:
		_disconnect_peer(peer_id)


# ---------------------------------------------------------------------------
# Transport signals
# ---------------------------------------------------------------------------

func _on_peer_connected(peer_id: int) -> void:
	if role != Role.HOST:
		return
	if match_running:
		_send_to_peer(peer_id, Protocol.Message.ERROR, {
			"code": Protocol.ErrorCode.ROOM_FULL,
			"message": "对局已经开始",
		})
		_disconnect_later(peer_id)
		return
	_pending_peer = peer_id
	_handshake_timeout = HANDSHAKE_TIMEOUT


func _on_peer_disconnected(peer_id: int) -> void:
	if role != Role.HOST:
		return
	if not lobby_state.has_player(peer_id):
		if _pending_peer == peer_id:
			_pending_peer = 0
			_handshake_timeout = 0.0
		return

	lobby_state.remove_player(peer_id)
	remote_name = ""
	var was_running := match_running
	match_running = false
	lan_flow.refresh_broadcast()
	_emit_lobby()
	peer_left.emit("对手已离开，对局中断" if was_running else "对手已离开")
	_teardown_session()


func _on_connected_to_server() -> void:
	if role != Role.CLIENT:
		return
	lan_flow.join_timeout = 0.0
	_send_to_host(Protocol.Message.HELLO, {
		"protocol": Protocol.VERSION,
		"content_hash": NetUtils.content_hash(self),
		"game_version": GAME_VERSION,
		"player_name": player_name,
		"player_uid": NetUtils.local_uid(multiplayer),
		"mode_tag": _join_mode_tag,
	})


func _on_connection_failed() -> void:
	if role != Role.CLIENT:
		return
	net_error.emit(Protocol.ErrorCode.CONNECTION_FAILED, "连接失败，请检查 IP/端口或防火墙")
	_teardown_session()


func _on_server_disconnected() -> void:
	if role != Role.CLIENT:
		return
	var was_running := match_running
	match_running = false
	peer_left.emit("房主已离开，对局中断" if was_running else "房主已离开")
	_teardown_session()


# ---------------------------------------------------------------------------
# RPC
# ---------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func _net_message(data: PackedByteArray) -> void:
	_messages.handle(multiplayer.get_remote_sender_id(), data)


# ---------------------------------------------------------------------------
# Match / state
# ---------------------------------------------------------------------------

func _start_match() -> void:
	if match_running or role != Role.HOST:
		return
	match_running = true
	lan_flow.stop_broadcast()
	var info := _match_info()
	_send_to_all(Protocol.Message.START, {
		"match_id": match_id,
		"seed": match_seed,
		"host_name": player_name,
		"mode_tag": lan_mode_tag,
		"economy_id": active_economy_id,
	})
	_emit_lobby()
	match_started.emit(info)


## 客机 → 房主：发送对局命令（end_turn / move_unit / upgrade_shop）。
func send_match_command(command: String, payload: Dictionary = {}) -> bool:
	if role != Role.CLIENT or not match_running or not _peer_ready():
		return false
	_send_to_host(Protocol.Message.MATCH_COMMAND, {
		"command": command,
		"payload": payload,
	})
	return true


## 房主 → 全体客机：广播权威快照（公开信息用）。
func broadcast_match_snapshot(snapshot: Dictionary) -> void:
	if role != Role.HOST or not match_running:
		return
	_send_to_all(Protocol.Message.MATCH_SNAPSHOT, {"snapshot": snapshot})


## 房主 → 指定阵营的客机：发送只含该方私有商店信息的快照。
## v1 为 1v1；side 必须是 remote_side，host 自己的状态直接本地读取。
func send_match_snapshot_to(side: String, snapshot: Dictionary) -> void:
	if role != Role.HOST or not match_running:
		return
	if side == "" or side == local_side or side != remote_side:
		return
	_send_to_all(Protocol.Message.MATCH_SNAPSHOT, {"snapshot": snapshot})


## 客机 → 房主：申请重赛。对局结束后仍保持 match_running。
func send_rematch_request() -> bool:
	if role != Role.CLIENT or not match_running or not _peer_ready():
		return false
	_send_to_host(Protocol.Message.REMATCH, {"action": "request"})
	return true


## 房主 → 客机：同步双方重赛意愿。
func send_rematch_status(host_want: bool, guest_want: bool) -> void:
	if role != Role.HOST or not match_running:
		return
	_send_to_all(Protocol.Message.REMATCH, {
		"action": "status",
		"host_want": host_want,
		"guest_want": guest_want,
	})


## 房主 → 客机：新局开始，只换种子；房间/对局号保持不变。
func send_rematch_start(seed_value: int) -> void:
	if role != Role.HOST or not match_running:
		return
	_send_to_all(Protocol.Message.REMATCH, {
		"action": "start",
		"seed": seed_value,
	})


## 本地/联机共用：重赛只更新种子，清掉上一局缓存快照。
func prepare_rematch(seed_value: int) -> void:
	match_seed = seed_value
	last_match_snapshot.clear()


func _match_info() -> Dictionary:
	return {
		"match_id": match_id,
		"seed": match_seed,
		"mode": mode,
		"role": role,
		"local_side": local_side,
		"local_name": player_name,
		"remote_name": remote_name,
		"mode_tag": lan_mode_tag,
		"economy_id": active_economy_id,
	}


func _emit_lobby() -> void:
	var state: Dictionary = lobby_state.to_dict()
	state["mode"] = mode
	state["role"] = role
	state["local_side"] = local_side
	state["match_running"] = match_running
	state["room_name"] = room_name
	state["player_name"] = player_name
	state["remote_name"] = remote_name
	state["steam_members"] = steam_flow.members.duplicate(true)
	lobby_changed.emit(state)


func _broadcast_lobby() -> void:
	_send_to_all(Protocol.Message.LOBBY_STATE, lobby_state.to_dict())
	_emit_lobby()


# ---------------------------------------------------------------------------
# Send / network helpers
# ---------------------------------------------------------------------------

func _send_to_peer(peer_id: int, type: int, body: Dictionary) -> void:
	if peer_id <= 0:
		return
	var packed := Protocol.pack_message(type, body)
	if packed.is_empty():
		return
	rpc_id(peer_id, "_net_message", packed)


func _send_to_host(type: int, body: Dictionary) -> void:
	_send_to_peer(1, type, body)


func _send_to_all(type: int, body: Dictionary) -> void:
	var packed := Protocol.pack_message(type, body)
	if packed.is_empty():
		return
	rpc("_net_message", packed)


func _peer_ready() -> bool:
	return multiplayer.multiplayer_peer != null \
		and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func _disconnect_peer(peer_id: int) -> void:
	var peer := multiplayer.multiplayer_peer
	if peer == null or not peer.has_method("disconnect_peer"):
		return
	peer.disconnect_peer(peer_id)


func _disconnect_later(peer_id: int) -> void:
	get_tree().create_timer(0.20).timeout.connect(func() -> void:
		_disconnect_peer(peer_id)
	)


func _reject_peer(peer_id: int, code: int, message: String) -> void:
	_send_to_peer(peer_id, Protocol.Message.ERROR, {"code": code, "message": message})
	_disconnect_later(peer_id)
