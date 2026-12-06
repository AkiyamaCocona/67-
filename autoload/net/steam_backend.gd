extends Node

## Steam 后端：Steam 初始化、好友大厅、SteamMultiplayerPeer。
## 标准 Godot 下不可用；所有 Steam 调用都走动态访问，避免解析失败。

signal availability_changed(available: bool, reason: String)
signal lobby_list_ready(entries: Array)
signal host_lobby_created(lobby_id: int)
signal client_lobby_joined(lobby_id: int, owner_id: int)
signal members_changed(members: Array)
signal steam_error(message: String)
signal left_lobby()

const Protocol := preload("res://core/net/net_protocol.gd")

const LOBBY_TYPE_FRIENDS_ONLY := 1
const LOBBY_RESPONSE_SUCCESS := 1
const LOBBY_COMPARISON_EQUAL := 0
const GAME_VERSION := "0.6"

var _available := false
var _reason := "需要 GodotSteam 构建"
var _steam: Object = null
var _initialized := false
var _lobby_id := 0
var _is_host := false
var _creating_lobby := false
var _persona_name := ""
var _steam_id := 0
var _members: Array = []
var _members_json := ""
var _member_poll := 0.0


func _ready() -> void:
	_detect()
	set_process(_available)


func _process(delta: float) -> void:
	if _steam == null:
		return
	_steam.call("run_callbacks")

	if _lobby_id != 0:
		_member_poll += delta
		if _member_poll >= 1.0:
			_member_poll = 0.0
			_emit_members()


func is_available() -> bool:
	return _available


func get_reason() -> String:
	return _reason


func is_initialized() -> bool:
	return _initialized


func get_persona_name() -> String:
	return _persona_name


func get_steam_id() -> int:
	return _steam_id


func get_lobby_id() -> int:
	return _lobby_id


func is_host() -> bool:
	return _is_host


func get_members() -> Array:
	return _members.duplicate(true)


func initialize() -> bool:
	if not _available:
		return false
	if _initialized:
		return true

	_steam = Engine.get_singleton("Steam")
	if _steam == null:
		_set_unavailable("Steam 单例不存在")
		return false

	_connect_signals()
	var result: Variant = _steam.call("steamInitEx")
	if typeof(result) != TYPE_DICTIONARY or int((result as Dictionary).get("status", -1)) != 0:
		_set_unavailable("Steam 初始化失败，请确认 Steam 客户端已运行")
		return false

	_persona_name = str(_steam.call("getPersonaName"))
	_steam_id = int(_steam.call("getSteamID"))
	_initialized = true
	_available = true
	_reason = ""
	availability_changed.emit(true, "")
	return true


func create_lobby() -> bool:
	if not initialize():
		return false
	if _lobby_id != 0:
		leave_lobby()

	_creating_lobby = true
	_steam.call("createLobby", LOBBY_TYPE_FRIENDS_ONLY, 2)
	return true


func join_lobby(lobby_id: int) -> bool:
	if not initialize():
		return false
	if lobby_id <= 0:
		steam_error.emit("大厅 ID 无效")
		return false
	if _lobby_id != 0:
		leave_lobby()

	_creating_lobby = false
	_steam.call("joinLobby", lobby_id)
	return true


func request_lobbies() -> void:
	if not initialize():
		return
	if _steam.has_method("addRequestLobbyListStringFilter"):
		_steam.call("addRequestLobbyListStringFilter", "protocol", str(Protocol.VERSION), LOBBY_COMPARISON_EQUAL)
	_steam.call("requestLobbyList")


func open_invite_overlay() -> void:
	if _steam == null or _lobby_id == 0:
		return
	if _steam.has_method("activateGameOverlayInviteDialog"):
		_steam.call("activateGameOverlayInviteDialog", _lobby_id)


func leave_lobby() -> void:
	if _steam != null and _lobby_id != 0:
		_steam.call("leaveLobby", _lobby_id)
	var had_lobby := _lobby_id != 0
	_lobby_id = 0
	_is_host = false
	_creating_lobby = false
	_members.clear()
	_members_json = ""
	if had_lobby:
		left_lobby.emit()


func _detect() -> void:
	_available = Engine.has_singleton("Steam") and ClassDB.class_exists("SteamMultiplayerPeer")
	if _available:
		_reason = ""
	else:
		_reason = "需要 GodotSteam 构建（标准 Godot 仅支持单机/局域网）"


func _set_unavailable(reason: String) -> void:
	_available = false
	_reason = reason
	set_process(false)
	availability_changed.emit(false, reason)


func _connect_signals() -> void:
	_connect_if_present("lobby_created", _on_lobby_created)
	_connect_if_present("lobby_joined", _on_lobby_joined)
	_connect_if_present("lobby_match_list", _on_lobby_match_list)
	_connect_if_present("lobby_chat_update", _on_lobby_chat_update)
	_connect_if_present("join_requested", _on_join_requested)


func _connect_if_present(signal_name: String, callable: Callable) -> void:
	if _steam != null and _steam.has_signal(signal_name) and not _steam.is_connected(signal_name, callable):
		_steam.connect(signal_name, callable)


func _on_lobby_created(connect_code: int, created_lobby_id: int) -> void:
	_creating_lobby = false
	if connect_code != LOBBY_RESPONSE_SUCCESS:
		steam_error.emit("创建 Steam 好友房失败")
		return

	_lobby_id = created_lobby_id
	_is_host = true
	_set_lobby_metadata()
	_set_member_name()

	if not _create_host_peer():
		leave_lobby()
		return

	_emit_members()
	host_lobby_created.emit(_lobby_id)


func _on_lobby_joined(joined_lobby_id: int, _permissions: int, _locked: bool, response: int) -> void:
	if _is_host or _creating_lobby:
		return
	if response != LOBBY_RESPONSE_SUCCESS:
		steam_error.emit("加入 Steam 好友房失败")
		return

	_lobby_id = joined_lobby_id
	_is_host = false
	_set_member_name()

	var owner_id := int(_steam.call("getLobbyOwner", _lobby_id))
	if not _create_client_peer(owner_id):
		leave_lobby()
		return

	_emit_members()
	client_lobby_joined.emit(_lobby_id, owner_id)


func _on_lobby_match_list(lobbies: Array) -> void:
	var entries: Array = []
	for raw_id in lobbies:
		var lobby_id := int(raw_id)
		if lobby_id <= 0:
			continue
		if str(_steam.call("getLobbyData", lobby_id, "protocol")) != str(Protocol.VERSION):
			continue
		if str(_steam.call("getLobbyData", lobby_id, "content_hash")) != _content_hash():
			continue
		var member_count := int(_steam.call("getNumLobbyMembers", lobby_id))
		if member_count >= 2:
			continue
		entries.append({
			"id": lobby_id,
			"name": str(_steam.call("getLobbyData", lobby_id, "name")),
			"host_name": str(_steam.call("getLobbyData", lobby_id, "host_name")),
			"players": member_count,
			"max_players": 2,
		})
	lobby_list_ready.emit(entries)


func _on_lobby_chat_update(_lobby_id: int, _changed_id: int, _making_change_id: int, _chat_state: int) -> void:
	_emit_members()


func _on_join_requested(join_lobby_id: int, _friend_id: int) -> void:
	if join_lobby_id > 0 and _lobby_id == 0:
		join_lobby(join_lobby_id)


func _set_lobby_metadata() -> void:
	var host_name := _persona_name if _persona_name != "" else "房主"
	_steam.call("setLobbyData", _lobby_id, "protocol", str(Protocol.VERSION))
	_steam.call("setLobbyData", _lobby_id, "content_hash", _content_hash())
	_steam.call("setLobbyData", _lobby_id, "game_version", GAME_VERSION)
	_steam.call("setLobbyData", _lobby_id, "host_name", host_name)
	_steam.call("setLobbyData", _lobby_id, "name", "%s 的好友房" % host_name)
	_steam.call("setLobbyData", _lobby_id, "state", "waiting")


func _set_member_name() -> void:
	var display_name := _persona_name if _persona_name != "" else "棋手"
	_steam.call("setLobbyMemberData", _lobby_id, "name", display_name)


func _create_host_peer() -> bool:
	var peer: Object = ClassDB.instantiate("SteamMultiplayerPeer")
	if peer == null:
		steam_error.emit("无法创建 SteamMultiplayerPeer")
		return false
	peer.set("server_relay", true)
	var error := int(peer.call("create_host", 0))
	if error != OK:
		steam_error.emit("Steam 房主连接创建失败：%s" % error)
		return false
	multiplayer.multiplayer_peer = peer
	return true


func _create_client_peer(owner_id: int) -> bool:
	var peer: Object = ClassDB.instantiate("SteamMultiplayerPeer")
	if peer == null:
		steam_error.emit("无法创建 SteamMultiplayerPeer")
		return false
	peer.set("server_relay", true)
	var error := int(peer.call("create_client", owner_id, 0))
	if error != OK:
		steam_error.emit("Steam 客机连接创建失败：%s" % error)
		return false
	multiplayer.multiplayer_peer = peer
	return true


func _emit_members() -> void:
	if _steam == null or _lobby_id == 0:
		return

	var count := int(_steam.call("getNumLobbyMembers", _lobby_id))
	var owner_id := int(_steam.call("getLobbyOwner", _lobby_id))
	var members: Array = []
	for index in count:
		var member_id := int(_steam.call("getLobbyMemberByIndex", _lobby_id, index))
		var member_name := str(_steam.call("getLobbyMemberData", _lobby_id, member_id, "name"))
		if member_name == "":
			member_name = str(_steam.call("getFriendPersonaName", member_id))
		members.append({
			"id": member_id,
			"name": member_name if member_name != "" else "棋手",
			"is_host": member_id == owner_id,
		})

	var encoded := JSON.stringify(members)
	if encoded == _members_json:
		return
	_members_json = encoded
	_members = members
	members_changed.emit(_members.duplicate(true))


func _content_hash() -> String:
	var config_db := get_node_or_null("/root/ConfigDB")
	if config_db == null:
		return ""
	return str(config_db.content_hash)
