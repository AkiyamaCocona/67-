extends TestCase

## S19 酒馆经济局域网入口（decisions/0054）：协议 v4 / 端口 27017·27018 /
## mode_tag 发现过滤与握手校验 / WELCOME·START 随房间广播经济 id 的单测。

const Protocol := preload("res://core/net/net_protocol.gd")
const LanBackend := preload("res://autoload/net/lan_backend.gd")
const LanDiscovery := preload("res://autoload/net/lan_discovery.gd")
const LanFlow := preload("res://autoload/net/lan_flow.gd")
const LobbyState := preload("res://core/net/lobby_state.gd")
const SessionMessages := preload("res://autoload/net/session_messages.gd")
const SnapshotFormat := preload("res://core/net/match_snapshot_format.gd")


class FakeLanFlow extends RefCounted:
	var refresh_calls := 0
	var join_timeout := 0.0

	func refresh_broadcast() -> void:
		refresh_calls += 1


class FakeSession extends Node:
	signal match_started(info: Dictionary)
	const Mode = { NONE = 0, LAN = 1, STEAM = 2 }
	const Role = { NONE = 0, HOST = 1, CLIENT = 2 }
	const GAME_VERSION := "0.6"

	var mode := Mode.LAN
	var role := Role.HOST
	var local_side := "player"
	var remote_side := "enemy"
	var match_running := false
	var lan_mode_tag := LanBackend.STANDARD_MODE_TAG
	var active_economy_id := ""
	var player_name := "房主"
	var remote_name := ""
	var room_name := "测试房"
	var match_id := "lan_test"
	var match_seed := 12345
	var lobby_state = LobbyState.new()
	var lan_flow = FakeLanFlow.new()
	var sent: Array = []
	var rejected: Array = []
	var started := 0
	var _pending_peer := 0
	var _handshake_timeout := 0.0

	func content_hash(_node) -> String:
		return "unit_test_hash"

	func _emit_lobby() -> void:
		pass

	func _send_to_peer(_peer_id: int, type: int, body: Dictionary) -> void:
		sent.append({"type": type, "body": body.duplicate(true)})

	func _broadcast_lobby() -> void:
		pass

	func _reject_peer(peer_id: int, code: int, message: String) -> void:
		rejected.append({"peer": peer_id, "code": code, "message": message})

	func _disconnect_later(_peer_id: int) -> void:
		pass

	func _start_match() -> void:
		started += 1

	func _match_info() -> Dictionary:
		return {
			"match_id": match_id,
			"mode_tag": lan_mode_tag,
			"economy_id": active_economy_id,
		}


class FakeDiscovery extends RefCounted:
	var next_error: Error = ERR_UNAVAILABLE
	var listen_calls := 0
	var discovery_port := 27016
	var expected_mode_tag := LanBackend.STANDARD_MODE_TAG
	var _listening := false
	var rooms: Array = []

	func configure(port: int, mode_tag: String) -> void:
		discovery_port = port
		expected_mode_tag = mode_tag

	func start_listen() -> Error:
		listen_calls += 1
		if next_error != OK:
			_listening = false
			return next_error
		_listening = true
		return OK

	func stop_listen() -> void:
		_listening = false

	func stop() -> void:
		_listening = false

	func tick(_delta: float) -> void:
		pass

	func get_rooms() -> Array:
		return rooms

	func is_listening() -> bool:
		return _listening


class FakeBrowseSession extends Node:
	signal net_error(code: int, message: String)
	signal rooms_changed(rooms: Array)
	const Mode = { NONE = 0, LAN = 1, STEAM = 2 }
	var mode := Mode.NONE
	var errors: Array = []

	func _init() -> void:
		net_error.connect(func(_code: int, message: String) -> void: errors.append(message))


## 夹具不在活动场景树内：用同一份 session_messages.gd 源码，仅把内容哈希来源指向
## FakeSession.content_hash，避免 NetUtils 查找 /root/ConfigDB 时的绝对路径 ERROR 噪声。
func _make_hello_messages(session) -> Object:
	var source := FileAccess.get_file_as_string("res://autoload/net/session_messages.gd")
	source = source.replace("NetUtils.content_hash(session)", "session.content_hash(session)")
	var script := GDScript.new()
	script.set_source_code(source)
	script.reload()
	var messages = script.new()
	messages.setup(session)
	return messages


func test_protocol_version_is_four() -> void:
	assert_eq(int(Protocol.VERSION), 4, "protocol VERSION is 4")
	var packed := Protocol.pack_message(Protocol.Message.HELLO, {"protocol": 4})
	var result := Protocol.unpack_message(packed)
	assert_eq(int(result.get("version", 0)), 4, "packed header version is 4")
	packed.encode_u16(4, 3)
	var old := Protocol.unpack_message(packed)
	assert_false(bool(old.get("ok", true)), "version 3 packet rejected")
	assert_eq(int(old.get("code", 0)), Protocol.ErrorCode.VERSION_MISMATCH, "v3 mismatch code")


func test_backend_ports_and_tags() -> void:
	assert_eq(int(LanBackend.DEFAULT_PORT), 27015, "classic game port")
	assert_eq(int(LanBackend.DISCOVERY_PORT), 27016, "classic discovery port")
	assert_eq(int(LanBackend.BG_GAME_PORT), 27017, "bg game port")
	assert_eq(int(LanBackend.BG_DISCOVERY_PORT), 27018, "bg discovery port")
	assert_eq(LanBackend.STANDARD_MODE_TAG, "standard_lan", "classic tag")
	assert_eq(LanBackend.BG_MODE_TAG, "bg_economy", "bg tag")
	assert_eq(LanBackend.BG_ECONOMY_ID, "battlegrounds_economy", "bg economy id")
	assert_eq(int(LanBackend.discovery_port_for(LanBackend.BG_MODE_TAG)), 27018,
		"bg discovery port by tag")
	assert_eq(int(LanBackend.discovery_port_for(LanBackend.STANDARD_MODE_TAG)), 27016,
		"classic discovery port by tag")
	assert_eq(int(LanBackend.discovery_port_for("")), 27016, "unknown tag falls back to classic")


func test_discovery_configure_and_mode_tag_filter() -> void:
	var discovery = LanDiscovery.new()
	discovery.configure(27018, LanBackend.BG_MODE_TAG)
	assert_eq(int(discovery.discovery_port), 27018, "configured discovery port")
	assert_eq(discovery.expected_mode_tag, LanBackend.BG_MODE_TAG, "configured mode tag")
	discovery._rooms = {
		"bg": {"room_name": "酒馆房", "mode_tag": "bg_economy", "game_port": 27017},
		"classic": {"room_name": "经典房", "mode_tag": "standard_lan", "game_port": 27015},
		"legacy": {"room_name": "旧广播", "game_port": 27015},
	}
	var bg_rooms: Array = discovery.get_rooms()
	assert_eq(bg_rooms.size(), 1, "bg browse sees only bg room")
	assert_eq(str(bg_rooms[0].get("room_name", "")), "酒馆房", "bg room kept")
	discovery.configure(27016, LanBackend.STANDARD_MODE_TAG)
	var classic_rooms: Array = discovery.get_rooms()
	assert_eq(classic_rooms.size(), 2, "classic browse sees classic + legacy (missing tag)")
	var names: Array = []
	for room in classic_rooms:
		names.append(str(room.get("room_name", "")))
	assert_true(names.has("经典房"), "classic room kept")
	assert_true(names.has("旧广播"), "legacy broadcast treated as classic")


func test_hello_wrong_mode_tag_rejected() -> void:
	var session = FakeSession.new()
	session.lan_mode_tag = LanBackend.BG_MODE_TAG
	session.active_economy_id = LanBackend.BG_ECONOMY_ID
	session.lobby_state.setup_host(1, session.player_name)
	var messages = _make_hello_messages(session)
	messages._on_hello(42, {
		"protocol": Protocol.VERSION,
		"content_hash": "unit_test_hash",
		"mode_tag": LanBackend.STANDARD_MODE_TAG,
		"player_name": "经典客机",
	})
	assert_eq(session.rejected.size(), 1, "wrong mode tag rejected")
	assert_eq(int(session.rejected[0].get("code", 0)), Protocol.ErrorCode.CONTENT_MISMATCH,
		"CONTENT_MISMATCH code")
	assert_eq(str(session.rejected[0].get("message", "")), "联机模式不一致", "reject message")
	assert_eq(session.lobby_state.players.size(), 1, "room still only has host")
	assert_eq(session.sent.size(), 0, "no WELCOME sent")


func test_hello_valid_mode_tag_welcome_carries_economy() -> void:
	var session = FakeSession.new()
	session.lan_mode_tag = LanBackend.BG_MODE_TAG
	session.active_economy_id = LanBackend.BG_ECONOMY_ID
	session.lobby_state.setup_host(1, session.player_name)
	var messages = _make_hello_messages(session)
	messages._on_hello(42, {
		"protocol": Protocol.VERSION,
		"content_hash": "unit_test_hash",
		"mode_tag": LanBackend.BG_MODE_TAG,
		"player_name": "酒馆客机",
	})
	assert_eq(session.rejected.size(), 0, "matching tag accepted")
	assert_eq(session.sent.size(), 1, "WELCOME sent")
	var welcome: Dictionary = session.sent[0].get("body", {})
	assert_eq(int(session.sent[0].get("type", 0)), Protocol.Message.WELCOME, "message type")
	assert_eq(str(welcome.get("mode_tag", "")), LanBackend.BG_MODE_TAG, "WELCOME mode_tag")
	assert_eq(str(welcome.get("economy_id", "")), LanBackend.BG_ECONOMY_ID, "WELCOME economy_id")
	assert_eq(session.lobby_state.players.size(), 2, "guest joined lobby")


func test_welcome_and_start_write_client_economy() -> void:
	var session = FakeSession.new()
	session.role = FakeSession.Role.CLIENT
	session.lan_mode_tag = LanBackend.STANDARD_MODE_TAG
	session.active_economy_id = ""
	var messages = SessionMessages.new()
	messages.setup(session)
	messages._on_welcome({
		"side": "enemy",
		"match_id": "lan_bg",
		"seed": 777,
		"host_name": "房主",
		"room_name": "酒馆房",
		"mode_tag": LanBackend.BG_MODE_TAG,
		"economy_id": LanBackend.BG_ECONOMY_ID,
	})
	assert_eq(session.lan_mode_tag, LanBackend.BG_MODE_TAG, "WELCOME updates mode_tag")
	assert_eq(session.active_economy_id, LanBackend.BG_ECONOMY_ID, "WELCOME updates economy")
	messages._on_start({
		"match_id": "lan_bg",
		"seed": 777,
		"mode_tag": LanBackend.BG_MODE_TAG,
		"economy_id": LanBackend.BG_ECONOMY_ID,
	})
	assert_eq(session.lan_mode_tag, LanBackend.BG_MODE_TAG, "START preserves mode_tag")
	assert_eq(session.active_economy_id, LanBackend.BG_ECONOMY_ID, "START preserves economy")
	assert_true(bool(session.match_running), "match started")


func test_match_info_carries_mode_and_economy() -> void:
	var loop := Engine.get_main_loop()
	if loop == null or not (loop is SceneTree):
		return
	var net = (loop as SceneTree).root.get_node_or_null("NetSession")
	if net == null:
		return
	var old_tag: String = str(net.lan_mode_tag)
	var old_economy: String = str(net.active_economy_id)
	net.lan_mode_tag = LanBackend.BG_MODE_TAG
	net.active_economy_id = LanBackend.BG_ECONOMY_ID
	var info: Dictionary = net._match_info()
	net.lan_mode_tag = old_tag
	net.active_economy_id = old_economy
	assert_eq(str(info.get("mode_tag", "")), LanBackend.BG_MODE_TAG, "_match_info mode_tag")
	assert_eq(str(info.get("economy_id", "")), LanBackend.BG_ECONOMY_ID, "_match_info economy_id")


func test_format_version_unchanged_at_36() -> void:
	assert_eq(int(SnapshotFormat.FORMAT_VERSION), 36, "snapshot format stays 36")


func test_browse_retries_when_discovery_port_busy() -> void:
	var session = FakeBrowseSession.new()
	var flow = LanFlow.new()
	var stub = FakeDiscovery.new()
	flow.discovery = stub
	flow.setup(session)
	flow.start_browse(LanBackend.BG_MODE_TAG)
	assert_true(flow.browse_active, "browse stays active while retrying")
	assert_eq(int(stub.discovery_port), 27018, "bg discovery port configured")
	assert_eq(int(stub.listen_calls), 1, "initial listen attempt")
	assert_eq(session.errors.size(), 0, "no red listen error on port contention")
	flow.tick(LanFlow.LISTEN_RETRY_INTERVAL)
	assert_eq(int(stub.listen_calls), 2, "retry after interval")
	assert_false(stub.is_listening(), "still busy")
	stub.next_error = OK
	flow.tick(LanFlow.LISTEN_RETRY_INTERVAL)
	assert_eq(int(stub.listen_calls), 3, "retry succeeds after port released")
	assert_true(stub.is_listening(), "listening recovered")
	assert_eq(flow._listen_retry, 0.0, "retry timer cleared")
	flow.stop_browse()


func test_browse_non_contention_error_retries_with_one_time_diagnostic() -> void:
	var session = FakeBrowseSession.new()
	var flow = LanFlow.new()
	var stub = FakeDiscovery.new()
	stub.next_error = ERR_UNAUTHORIZED
	flow.discovery = stub
	flow.setup(session)
	flow.start_browse(LanBackend.STANDARD_MODE_TAG)
	assert_true(flow.browse_active, "browse stays active on non-contention error")
	assert_eq(session.errors.size(), 1, "one-time diagnostic emitted")
	var message := str(session.errors[0])
	assert_true(message.contains("正在重试"), "diagnostic mentions retry")
	assert_true(message.contains("手动 IP 加入"), "diagnostic mentions manual IP")
	assert_false(message.contains("端口可能被占用"), "no misleading port-occupied text")
	flow.tick(LanFlow.LISTEN_RETRY_INTERVAL)
	assert_eq(int(stub.listen_calls), 2, "retry on non-contention error")
	assert_eq(session.errors.size(), 1, "diagnostic is one-time")
	stub.next_error = OK
	flow.tick(LanFlow.LISTEN_RETRY_INTERVAL)
	assert_true(stub.is_listening(), "recovers after error clears")
	assert_eq(flow._listen_retry, 0.0, "retry timer cleared on success")
	flow.stop_browse()


func test_stop_browse_cancels_pending_retry() -> void:
	var session = FakeBrowseSession.new()
	var flow = LanFlow.new()
	var stub = FakeDiscovery.new()
	flow.discovery = stub
	flow.setup(session)
	flow.start_browse(LanBackend.BG_MODE_TAG)
	stub.next_error = OK
	flow.stop_browse()
	flow.tick(LanFlow.LISTEN_RETRY_INTERVAL * 4.0)
	assert_eq(int(stub.listen_calls), 1, "no listen after stop_browse")
	assert_false(stub.is_listening(), "not listening")


func test_start_browse_is_idempotent_and_can_restart() -> void:
	var session = FakeBrowseSession.new()
	var flow = LanFlow.new()
	var stub = FakeDiscovery.new()
	stub.next_error = OK
	flow.discovery = stub
	flow.setup(session)
	flow.start_browse(LanBackend.BG_MODE_TAG)
	flow.start_browse(LanBackend.BG_MODE_TAG)
	assert_eq(int(stub.listen_calls), 1, "repeated start_browse does not rebind")
	assert_true(stub.is_listening(), "listening")
	flow.stop_browse()
	stub.next_error = ERR_UNAVAILABLE
	flow.start_browse(LanBackend.BG_MODE_TAG)
	assert_eq(int(stub.listen_calls), 2, "restart after stop_browse attempts listen")
	assert_true(flow.browse_active, "restart keeps browse active")
	assert_eq(flow._listen_retry, LanFlow.LISTEN_RETRY_INTERVAL, "retry armed on restart")
	stub.next_error = ERR_UNAUTHORIZED
	flow.start_browse(LanBackend.BG_MODE_TAG)
	assert_eq(int(stub.listen_calls), 3, "start_browse retries immediately")
	assert_eq(session.errors.size(), 1, "restart resets one-time diagnostic flag")
	flow.stop_browse()


func test_start_browse_guard_when_in_session() -> void:
	var session = FakeBrowseSession.new()
	session.mode = FakeBrowseSession.Mode.LAN
	var flow = LanFlow.new()
	var stub = FakeDiscovery.new()
	stub.next_error = OK
	flow.discovery = stub
	flow.setup(session)
	flow.start_browse(LanBackend.BG_MODE_TAG)
	assert_eq(int(stub.listen_calls), 0, "no listen while in session")
	assert_false(flow.browse_active, "browse inactive while in session")

