extends Node

## N0 局域网技术验证：ENet 双进程 RPC 往返。
## 用法：
##   godot --headless --path . res://tests/net/lan_spike.tscn -- --role=host
##   godot --headless --path . res://tests/net/lan_spike.tscn -- --role=client
## 成功：两端打印 SPIKE_OK 并退出 0；失败：SPIKE_FAIL 并退出 1。

const PORT := 27015
const TIMEOUT_SEC := 8.0

var role := "host"
var elapsed := 0.0


func _ready() -> void:
	role = _read_arg("--role", "host")
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

	var peer := ENetMultiplayerPeer.new()
	var err: Error
	if role == "host":
		err = peer.create_server(PORT, 1)
	else:
		err = peer.create_client("127.0.0.1", PORT)

	if err != OK:
		_fail("create peer failed: %s" % err)
		return

	multiplayer.multiplayer_peer = peer
	print("SPIKE_ROLE=%s" % role)


func _process(delta: float) -> void:
	elapsed += delta
	if elapsed > TIMEOUT_SEC:
		_fail("timeout")


func _read_arg(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback


func _on_peer_connected(id: int) -> void:
	print("PEER_CONNECTED %d" % id)
	rpc_id(id, "ping", "hello")


func _on_connected_to_server() -> void:
	print("CONNECTED_TO_SERVER")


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
			print("SPIKE_OK role=host")
			get_tree().quit(0)
		)


@rpc("any_peer", "call_remote", "reliable")
func ack(message: String) -> void:
	print("RECV_ACK %s" % message)
	print("SPIKE_OK role=%s" % role)
	get_tree().quit(0)


func _fail(message: String) -> void:
	printerr("SPIKE_FAIL role=%s: %s" % [role, message])
	get_tree().quit(1)
