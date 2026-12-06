extends Node

## N0 Steam 技术验证：Steam 初始化 + 好友大厅 + SteamMultiplayerPeer + RPC。
## 必须用 GodotSteam 编辑器/模板运行，例如：
##   F:\Desktop\win64-g472-s165-gs4221-editor\godotsteam.472.editor.win64.console.exe
## 用法：
##   ... --headless --path . res://tests/net/steam_spike.tscn -- --role=host --auto-exit=5
##   ... --headless --path . res://tests/net/steam_spike.tscn -- --role=client --lobby=<id>
## 需要 steam_appid.txt（开发用 480）和正在运行的 Steam。
##
## 说明：本脚本用 Engine.get_singleton("Steam") / ClassDB.instantiate()
## 动态访问 GodotSteam，避免标准 Godot 编辑器解析时报 "Steam not declared"。

const TIMEOUT_SEC := 30.0
const LOBBY_TYPE_FRIENDS_ONLY := 1  # GodotSteam.LOBBY_TYPE_FRIENDS_ONLY
const LOBBY_RESPONSE_SUCCESS := 1

var role := "host"
var steam: Object
var lobby_id := 0
var elapsed := 0.0
var auto_exit_after := -1.0
var hosted := false


func _ready() -> void:
	role = _read_arg("--role", "host")
	auto_exit_after = float(_read_arg("--auto-exit", "-1"))

	if not Engine.has_singleton("Steam"):
		_fail("Steam singleton not found; run with GodotSteam editor/template")
		return
	if not ClassDB.class_exists("SteamMultiplayerPeer"):
		_fail("SteamMultiplayerPeer class not found; run with GodotSteam editor/template")
		return

	steam = Engine.get_singleton("Steam")
	var init: Dictionary = steam.call("steamInitEx")
	print("STEAM_INIT %s" % init)
	if int(init.get("status", -1)) != 0:
		_fail("steamInitEx failed")
		return

	print("STEAM_ID %s" % steam.call("getSteamID"))
	print("STEAM_NAME %s" % steam.call("getPersonaName"))

	steam.connect("lobby_created", _on_lobby_created)
	steam.connect("lobby_joined", _on_lobby_joined)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

	if role == "host":
		steam.call("createLobby", LOBBY_TYPE_FRIENDS_ONLY, 2)
		print("STEAM_CREATING_LOBBY")
	else:
		var join_id := int(_read_arg("--lobby", "0"))
		if join_id == 0:
			_fail("client requires --lobby=<id>")
			return
		steam.call("joinLobby", join_id)
		print("STEAM_JOINING_LOBBY %d" % join_id)


func _process(delta: float) -> void:
	elapsed += delta
	if steam != null:
		steam.call("run_callbacks")

	if auto_exit_after >= 0.0 and hosted and elapsed >= auto_exit_after:
		print("STEAM_HOST_OK")
		_shutdown_and_quit(0)
		return

	if elapsed > TIMEOUT_SEC:
		_fail("timeout")


func _on_lobby_created(connect: int, created_lobby_id: int) -> void:
	if connect != LOBBY_RESPONSE_SUCCESS:
		_fail("lobby_created response=%s" % connect)
		return

	lobby_id = created_lobby_id
	print("STEAM_LOBBY_ID=%d" % lobby_id)
	steam.call("setLobbyData", lobby_id, "protocol", "1")
	steam.call("setLobbyData", lobby_id, "content_hash", "spike")
	steam.call("setLobbyData", lobby_id, "host", str(steam.call("getSteamID")))

	var peer = ClassDB.instantiate("SteamMultiplayerPeer")
	if peer == null:
		_fail("failed to instantiate SteamMultiplayerPeer")
		return
	peer.set("server_relay", true)
	var err: int = int(peer.call("create_host", 0))
	if err != OK:
		_fail("SteamMultiplayerPeer.create_host failed: %s" % err)
		return

	multiplayer.multiplayer_peer = peer
	hosted = true
	print("STEAM_HOST_READY lobby=%d" % lobby_id)


func _on_lobby_joined(joined_lobby_id: int, _permissions: int, _locked: bool, response: int) -> void:
	# 房主创建大厅后也会收到 lobby_joined；不要把自己当客机。
	if role == "host" or hosted:
		print("STEAM_LOBBY_JOINED_SELF lobby=%d (ignored)" % joined_lobby_id)
		return

	if response != LOBBY_RESPONSE_SUCCESS:
		_fail("lobby_joined response=%s" % response)
		return

	lobby_id = joined_lobby_id
	var owner_id: int = int(steam.call("getLobbyOwner", lobby_id))
	print("STEAM_JOINED lobby=%d owner=%s" % [lobby_id, owner_id])

	var peer = ClassDB.instantiate("SteamMultiplayerPeer")
	if peer == null:
		_fail("failed to instantiate SteamMultiplayerPeer")
		return
	peer.set("server_relay", true)
	var err: int = int(peer.call("create_client", owner_id, 0))
	if err != OK:
		_fail("SteamMultiplayerPeer.create_client failed: %s" % err)
		return

	multiplayer.multiplayer_peer = peer
	print("STEAM_CLIENT_READY")


func _on_peer_connected(id: int) -> void:
	print("PEER_CONNECTED %d" % id)
	rpc_id(id, "ping", "steam")


func _on_connected_to_server() -> void:
	print("STEAM_CONNECTED_TO_SERVER")


func _on_connection_failed() -> void:
	_fail("connection_failed")


func _on_server_disconnected() -> void:
	_fail("server_disconnected")


@rpc("any_peer", "call_remote", "reliable")
func ping(message: String) -> void:
	print("RECV_PING %s" % message)
	rpc_id(multiplayer.get_remote_sender_id(), "pong", "world")


@rpc("any_peer", "call_remote", "reliable")
func pong(message: String) -> void:
	print("RECV_PONG %s" % message)
	if role == "host":
		rpc_id(multiplayer.get_remote_sender_id(), "ack", "ok")
		get_tree().create_timer(0.5).timeout.connect(func() -> void:
			print("STEAM_SPIKE_OK role=host")
			_shutdown_and_quit(0)
		)


@rpc("any_peer", "call_remote", "reliable")
func ack(message: String) -> void:
	print("RECV_ACK %s" % message)
	print("STEAM_SPIKE_OK role=%s" % role)
	_shutdown_and_quit(0)


func _read_arg(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback


func _shutdown_and_quit(code: int) -> void:
	# 不在回调里直接 steamShutdown：GodotSteam 4.22 在回调未清空时 shutdown 会崩。
	# spike 进程退出即可；正式实现再延迟/在主循环安全点 shutdown。
	get_tree().quit(code)


func _fail(message: String) -> void:
	printerr("STEAM_SPIKE_FAIL role=%s: %s" % [role, message])
	_shutdown_and_quit(1)
