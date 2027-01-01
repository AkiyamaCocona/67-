extends Node

## 常驻 /root 的 S19 酒馆经济联机监控：走真实大厅第 5 张卡 → LanPanel → main.tscn，
## 验证经济随房间广播/同步、肾王加成独立叠加、越权拒绝与 mode_tag 双保险隔离。

const Protocol := preload("res://core/net/net_protocol.gd")
const LanBackend := preload("res://autoload/net/lan_backend.gd")
const LanDiscovery := preload("res://autoload/net/lan_discovery.gd")
const SnapshotScript := preload("res://core/net/match_snapshot.gd")
const SnapshotFormatScript := preload("res://core/net/match_snapshot_format.gd")
const EconomyRulesScript := preload("res://core/rules/economy_rules.gd")
const StarRulesScript := preload("res://core/rules/star_rules.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")

## 只在房主处理原始 HELLO 探针时临时挂载，记录真实 SessionMessages._on_hello 的拒绝结果。
class RejectRecorder extends RefCounted:
	const Role = { NONE = 0, HOST = 1, CLIENT = 2 }
	const Mode = { NONE = 0, LAN = 1, STEAM = 2 }
	var role := Role.HOST
	var mode := Mode.LAN
	var match_running := false
	var lan_mode_tag := "bg_economy"
	var recorded: Dictionary = {}

	func _reject_peer(peer_id: int, code: int, message: String) -> void:
		recorded = {"peer": peer_id, "code": code, "message": message}


const BG_LAN_CARD_INDEX := 4
const ROOM_NAME := "酒馆经济测试房"
const TIMEOUT := 90.0
const PIECE_ID := "shen_wang"
const KIDNEY_ID := "p_bg_kidney"
const KIDNEY_CELL := Vector2i(1, 4)

var role := "host"
var port := 27017
var delay := 0.8

var _elapsed := 0.0
var _stage := 0
var _stage_wait := 0.0
var _done := false
var _match_seen := false
var _main_ready := false
var _snapshot_count := 0
var _action_cooldown := 0.0

# 房主
var _host_lan_ready := false
var _raw_packet_connected := false
var _shenwang_added := false
var _host_turn := 1
var _host_final := false
var _ok_economy := ""
var _ok_tag := ""

# 客机：隔离检查
var _classic_discovery = null
var _isolation_printed := false
var _iso_bg_only := false
var _iso_classic_only := false
var _wrong_tag_host_seen := false
var _wrong_tag_seen := false
var _wrong_port_seen := false
var _probe = null
var _probe_kind := ""
var _probe_wait := 0.0
var _probe_done := false

# 客机：回合 / 越权
var _client_turn := 1
var _finish_wait := 0.0
var _forged_sent := false
var _forge_base := 0
var _forge_wait := 0.0
var _forge_checked := false


func _ready() -> void:
	NetSession.match_started.connect(_on_match_started)
	NetSession.net_error.connect(_on_net_error)
	NetSession.peer_left.connect(_on_peer_left)
	NetSession.match_snapshot_received.connect(_on_snapshot_received)


func _process(delta: float) -> void:
	if _done:
		return
	_elapsed += delta
	_stage_wait += delta
	_action_cooldown = maxf(0.0, _action_cooldown - delta)
	if _classic_discovery != null:
		_classic_discovery.tick(delta)
	if _elapsed > TIMEOUT:
		_fail("timeout stage=%d role=%s" % [_stage, role])
		return

	if _stage == 0:
		var lobby := get_tree().current_scene
		if lobby != null and lobby.name == "Lobby" and _stage_wait > 0.6:
			_stage = 1
			_stage_wait = 0.0
			_open_bg_panel()
		return
	if _stage == 1:
		if role == "host":
			if _stage_wait > 0.4:
				_stage = 2
				_stage_wait = 0.0
				_create_host()
		elif _stage_wait > delay:
			_stage = 2
			_stage_wait = 0.0
			_start_client_isolation()
		return
	if _stage == 2:
		if role == "host":
			_host_stage()
		else:
			_client_isolation_stage()
		return
	if _stage == 3:
		_tick_main(delta)
		return


func _open_bg_panel() -> void:
	var lobby := get_tree().current_scene
	if lobby == null or not lobby.has_method("_on_card_pressed"):
		_fail("lobby scene missing")
		return
	lobby._on_card_pressed(BG_LAN_CARD_INDEX)
	var layer = lobby.get("_panel_layer")
	if layer == null or layer.get("_panel") == null:
		_fail("bg lan panel did not open")
		return
	print("LAN_BG_ECONOMY_PANEL role=%s tag=bg_economy" % role)


func _create_host() -> void:
	var lobby := get_tree().current_scene
	var panel = lobby.get("_panel_layer").get("_panel")
	panel._on_create_requested(ROOM_NAME)
	if str(NetSession.lan_mode_tag) != LanBackend.BG_MODE_TAG \
		or str(NetSession.active_economy_id) != LanBackend.BG_ECONOMY_ID \
		or int(NetSession.room_port) != LanBackend.BG_GAME_PORT \
		or int(NetSession.lan_flow.discovery.discovery_port) != LanBackend.BG_DISCOVERY_PORT:
		_fail("host room mode/economy/port mismatch")
		return
	if int(Protocol.VERSION) != 4 or int(SnapshotFormatScript.FORMAT_VERSION) < 37:
		_fail("protocol/snapshot version mismatch: protocol=%d format=%d" % [
			int(Protocol.VERSION), int(SnapshotFormatScript.FORMAT_VERSION)
		])
		return
	NetSession.multiplayer.peer_packet.connect(_on_raw_packet)
	_raw_packet_connected = true
	_host_lan_ready = true
	print("LAN_BG_ECONOMY_HOST_READY port=%d mode_tag=%s economy=%s protocol=4 format=%d" % [
		int(NetSession.room_port), str(NetSession.lan_mode_tag), str(NetSession.active_economy_id),
		int(SnapshotFormatScript.FORMAT_VERSION)
	])


func _on_raw_packet(sender: int, packet: PackedByteArray) -> void:
	# 只处理原始 ZQ67 协议包（错 tag 探针），不重复处理正常 SceneMultiplayer RPC。
	if packet.size() < 4 or packet.slice(0, 4).get_string_from_utf8() != Protocol.MAGIC:
		return
	var unpacked := Protocol.unpack_message(packet)
	if not bool(unpacked.get("ok", false)) or int(unpacked.get("type", 0)) != Protocol.Message.HELLO:
		return
	var recorder := RejectRecorder.new()
	recorder.lan_mode_tag = str(NetSession.lan_mode_tag)
	var messages = NetSession._messages
	var original = messages.session
	messages.session = recorder
	messages._on_hello(sender, unpacked.get("body", {}))
	messages.session = original
	var rejection: Dictionary = recorder.recorded
	if int(rejection.get("code", 0)) == Protocol.ErrorCode.CONTENT_MISMATCH \
		and str(rejection.get("message", "")) == "联机模式不一致":
		NetSession._reject_peer(sender, int(rejection["code"]), str(rejection["message"]))
		_wrong_tag_host_seen = true
		print("LAN_BG_ECONOMY_HOST_WRONG_TAG_REJECTED code=%d" % int(rejection["code"]))


func _host_stage() -> void:
	if not _host_lan_ready:
		return
	if _match_seen and _stage_wait > 0.2:
		_stage = 3
		_stage_wait = 0.0
		_action_cooldown = 0.0


func _start_client_isolation() -> void:
	var lobby := get_tree().current_scene
	var panel = lobby.get("_panel_layer").get("_panel")
	_classic_discovery = LanDiscovery.new()
	_classic_discovery.configure(LanBackend.DISCOVERY_PORT, LanBackend.STANDARD_MODE_TAG)
	var error: int = int(_classic_discovery.start_broadcast({
		"protocol": Protocol.VERSION,
		"room_name": "经典隔离房",
		"host_name": "经典房主",
		"game_port": LanBackend.DEFAULT_PORT,
		"players": 1,
		"max_players": 2,
		"platform": "lan",
		"mode_tag": LanBackend.STANDARD_MODE_TAG,
		"economy_id": "",
	}))
	if error != OK:
		_fail("classic discovery broadcaster failed: %d" % error)
		return
	_classic_discovery._broadcast_timer = 0.0
	NetSession.stop_lan_browse()
	NetSession.start_lan_browse(LanBackend.BG_MODE_TAG)
	_stage_wait = 0.0
	print("LAN_BG_ECONOMY_CLIENT_ISOLATION_START")


func _client_isolation_stage() -> void:
	if not _iso_bg_only and _stage_wait > 1.4:
		var rooms: Array = NetSession.get_rooms()
		var bg := _filter_rooms(rooms, LanBackend.BG_MODE_TAG)
		var classic := _filter_rooms(rooms, LanBackend.STANDARD_MODE_TAG)
		if bg.size() != 1 or classic.size() != 0:
			_fail("bg browse should see only bg room: bg=%d classic=%d" % [
				bg.size(), classic.size()
			])
			return
		_iso_bg_only = true
		NetSession.stop_lan_browse()
		NetSession.start_lan_browse(LanBackend.STANDARD_MODE_TAG)
		_stage_wait = 0.0
		return
	if _iso_bg_only and not _iso_classic_only and _stage_wait > 1.2:
		var rooms: Array = NetSession.get_rooms()
		var bg := _filter_rooms(rooms, LanBackend.BG_MODE_TAG)
		var classic := _filter_rooms(rooms, LanBackend.STANDARD_MODE_TAG)
		if classic.size() != 1 or bg.size() != 0:
			_fail("classic browse should see only classic room: bg=%d classic=%d" % [
				bg.size(), classic.size()
			])
			return
		_iso_classic_only = true
		NetSession.stop_lan_browse()
		NetSession.start_lan_browse(LanBackend.BG_MODE_TAG)
		_start_probe("wrong_tag")
		return
	if _probe != null:
		_tick_probe()
		return
	if _wrong_tag_seen and _wrong_port_seen and not _isolation_printed:
		_isolation_printed = true
		_classic_discovery.stop()
		var lobby := get_tree().current_scene
		var panel = lobby.get("_panel_layer").get("_panel")
		panel._on_join_requested("127.0.0.1", LanBackend.BG_GAME_PORT)
		_stage = 3
		_stage_wait = 0.0
		print("LAN_BG_ECONOMY_ISOLATION bg_only=true classic_only=true wrong_tag_rejected=true wrong_port_rejected=true")


func _filter_rooms(rooms: Array, tag: String) -> Array:
	var out: Array = []
	for room in rooms:
		if str((room as Dictionary).get("mode_tag", LanBackend.STANDARD_MODE_TAG)) == tag:
			out.append(room)
	return out


func _start_probe(kind: String) -> void:
	_probe_kind = kind
	_probe_done = false
	_probe_wait = 0.0
	var target_port := LanBackend.BG_GAME_PORT if kind == "wrong_tag" else LanBackend.DEFAULT_PORT
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_client("127.0.0.1", target_port)
	if error != OK:
		_fail("probe create_client failed (%s): %d" % [kind, error])
		return
	if kind == "wrong_port":
		# 经典端口无房间：2 秒内不能建立连接即视为连错端口被拒。
		_probe = {"peer": peer, "raw": true}
		return
	var api := SceneMultiplayer.new()
	api.multiplayer_peer = peer
	api.set_root_path(get_tree().root.get_path())
	api.peer_disconnected.connect(func(_peer_id: int) -> void:
		_probe_done = true
	)
	api.connected_to_server.connect(func() -> void:
		api.send_bytes(Protocol.pack_message(Protocol.Message.HELLO, {
			"protocol": Protocol.VERSION,
			"content_hash": str(get_node_or_null("/root/ConfigDB").content_hash),
			"game_version": NetSession.GAME_VERSION,
			"player_name": "串房探针",
			"mode_tag": LanBackend.STANDARD_MODE_TAG,
		}), 1)
	)
	_probe = {"api": api, "peer": peer}


func _tick_probe() -> void:
	_probe_wait += get_process_delta_time()
	if bool(_probe.get("raw", false)):
		var raw_peer: ENetMultiplayerPeer = _probe.get("peer")
		raw_peer.poll()
		if _probe_wait > 2.0:
			var connected := raw_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED
			raw_peer.close()
			_probe = null
			if connected:
				_fail("wrong-port classic 27015 unexpectedly accepted connection")
				return
			_wrong_port_seen = true
		return
	var api: SceneMultiplayer = _probe.get("api")
	api.poll()
	if _probe_kind == "wrong_tag" and _probe_done:
		_wrong_tag_seen = true
		_close_probe()
		_start_probe("wrong_port")
		return
	if _probe_kind == "wrong_port" and _probe_done:
		_wrong_port_seen = true
		_close_probe()
		return
	if _probe_wait > 3.0:
		_fail("probe timeout kind=%s" % _probe_kind)


func _close_probe() -> void:
	if _probe == null:
		return
	var api: SceneMultiplayer = _probe.get("api")
	api.multiplayer_peer = null
	var peer: ENetMultiplayerPeer = _probe.get("peer")
	if peer != null:
		peer.close()
	_probe = null


func _on_match_started(_info: Dictionary) -> void:
	_match_seen = true


func _on_snapshot_received(_snapshot: Dictionary) -> void:
	_snapshot_count += 1


func _on_net_error(code: int, message: String) -> void:
	if message.begins_with("无法监听"):
		return
	if not _done and _stage >= 2:
		_fail("net error code=%d: %s" % [code, message])


func _on_peer_left(reason: String) -> void:
	if _done or _host_final or _client_turn > 13:
		return
	if role == "host":
		var main = _current_main()
		if main != null:
			var player = main.get("_online_turn_flow").director.state.get_player("player")
			if int(player.gold) == 17 and int(player.gold_cap_bonus) == 2:
				_ok(main, "host")
				return
	_fail(reason)


func _current_main():
	var current := get_tree().current_scene
	if current == null or current.name != "Main" or not bool(current.get("_online")):
		return null
	return current


func _tick_main(delta: float) -> void:
	var main = _current_main()
	if main == null:
		if _stage_wait > 5.0:
			_fail("main.tscn did not load")
		return
	if not _main_ready:
		if not _verify_main_ready(main):
			return
		_main_ready = true
		_action_cooldown = 0.3
		_stage_wait = 0.0
		print("LAN_BG_ECONOMY_MAIN role=%s format=%d economy=%s t1_gold=3 cap=3" % [
			role, int(SnapshotFormatScript.FORMAT_VERSION),
			str(main.get("_economy").get("id", ""))
		])
	if role == "host":
		_host_tick(main, delta)
	else:
		_client_tick(main, delta)


func _verify_main_ready(main) -> bool:
	var flow = main.get("_online_turn_flow")
	if flow == null or flow.director == null or flow.director.state == null:
		return false
	var state = flow.director.state
	var economy: Dictionary = main.get("_economy")
	if str(economy.get("id", "")) != LanBackend.BG_ECONOMY_ID \
		or str(NetSession.active_economy_id) != LanBackend.BG_ECONOMY_ID \
		or str(NetSession.lan_mode_tag) != LanBackend.BG_MODE_TAG:
		_fail("main economy/mode_tag mismatch: %s / %s" % [
			str(economy.get("id", "")), str(NetSession.active_economy_id)
		])
		return false
	var player = state.get_player("player")
	var enemy = state.get_player("enemy")
	# 房主先手：开局只给 player 发首个自己回合 3 金；enemy 在自己 T1 开始才得 3 金。
	if int(player.gold) != 3 or int(enemy.gold) != 0:
		_fail("T1 gold mismatch: player=%d enemy=%d" % [int(player.gold), int(enemy.gold)])
		return false
	if int(EconomyRulesScript.gold_cap_for_player(economy, player)) != 3:
		_fail("T1 economy cap is not 3")
		return false
	var local_side := "player" if role == "host" else "enemy"
	var expected_purse := 3
	if int(EconomyRulesScript.gold_cap_for_player(economy, state.get_player(local_side))) \
		!= expected_purse:
		_fail("T1 local economy cap mismatch for %s" % local_side)
		return false
	if not _check_purse(main, expected_purse):
		return false
	if int(SnapshotFormatScript.FORMAT_VERSION) < 37 or int(Protocol.VERSION) != 4:
		_fail("version mismatch in main: protocol=%d format=%d" % [
			int(Protocol.VERSION), int(SnapshotFormatScript.FORMAT_VERSION)
		])
		return false
	# 缓存房间经济与标签：断线 v1 复位 NetSession 后 OK 行仍反映对局内实测值。
	_ok_economy = str(economy.get("id", ""))
	_ok_tag = str(NetSession.lan_mode_tag)
	return true


func _check_purse(main, expected_cap: int) -> bool:
	var purse = main.get("_gold_purse")
	if purse == null:
		_fail("gold purse missing")
		return false
	if int(purse.get("_cap")) != expected_cap:
		_fail("gold purse cap expected %d, got %d" % [expected_cap, int(purse.get("_cap"))])
		return false
	return true


func _base_cap(turn: int) -> int:
	return mini(3 + (turn - 1), 15)


func _can_act(main) -> bool:
	if _action_cooldown > 0.0:
		return false
	var flow = main.get("_online_turn_flow")
	if bool(flow.get("_pending")):
		return false
	var board = main.get("_board")
	if board != null and bool(board.is_locked()):
		return false
	return true


func _host_tick(main, _delta: float) -> void:
	if _host_final or _host_turn > 14:
		return
	var state = main.get("_online_turn_flow").director.state
	if str(state.active_side) != "player" or int(state.get_player("player").own_turn_index) != _host_turn:
		return
	if not _can_act(main):
		return
	var player = state.get_player("player")
	# 肾王在 T12 上阵：此后每个己方回合结束 +1，下个自己回合体现。
	var bonus := maxi(0, _host_turn - 12)
	var expected := _base_cap(_host_turn) + bonus
	if int(player.gold) != expected or int(player.gold_cap_bonus) != bonus \
		or not _check_purse(main, expected):
		_fail("host T%d mismatch: gold=%d cap_bonus=%d expect=%d" % [
			_host_turn, int(player.gold), int(player.gold_cap_bonus), expected
		])
		return
	if _host_turn == 12 and not _shenwang_added:
		if not _add_shenwang(main, state):
			return
		_shenwang_added = true
		main._sync_all()
		main.get("_online_turn_flow")._broadcast_snapshot()
		print("LAN_BG_ECONOMY_HOST_SHENWANG_READY t=12 base=14 bonus=0 atk=6")
	if _host_turn == 13:
		print("LAN_BG_ECONOMY_HOST_STACK t=13 base=15 bonus=1 gold=16")
	if _host_turn == 14:
		_host_final = true
		_stage_wait = 0.0
		print("LAN_BG_ECONOMY_HOST_FINAL t=14 base=15 bonus=2 gold=17")
		_ok(main, "host")
		return
	main.get("_online_turn_flow")._sync.on_end_turn_pressed()
	_host_turn += 1
	_action_cooldown = 0.2


func _add_shenwang(main, state) -> bool:
	var config = get_node_or_null("/root/ConfigDB")
	var data: Dictionary = config.get_piece(PIECE_ID) if config != null else {}
	if data.is_empty():
		_fail("ConfigDB missing shen_wang")
		return false
	var unit = BattleUnitScript.new()
	unit.setup_from_data(KIDNEY_ID, PIECE_ID, data, "player", KIDNEY_CELL, 1, {"atk": 5})
	StarRulesScript.apply_to_unit(unit, data)
	unit.entry_seq = state.next_entry_seq()
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.has_acted_this_turn = false
	state.get_player("player").add_unit(unit)
	if not state.board.place(KIDNEY_ID, KIDNEY_CELL):
		_fail("host could not place shen_wang")
		return false
	return true


func _client_tick(main, _delta: float) -> void:
	if _client_turn > 13:
		_finish_wait += get_process_delta_time()
		if _finish_wait > 1.0:
			_ok(main, "client")
		return
	var state = main.get("_online_turn_flow").director.state
	if str(state.active_side) != "enemy" or int(state.get_player("enemy").own_turn_index) != _client_turn:
		return
	if not _can_act(main):
		return
	var player = state.get_player("player")
	var enemy = state.get_player("enemy")
	var expected_enemy := _base_cap(_client_turn)
	var expected_bonus := maxi(0, _client_turn - 11)
	var expected_player := _base_cap(_client_turn) + (expected_bonus - 1 if _client_turn >= 13 else 0)
	if int(enemy.gold) != expected_enemy or int(player.gold) != expected_player \
		or int(player.gold_cap_bonus) != expected_bonus \
		or not _check_purse(main, expected_enemy):
		_fail("client T%d mirror mismatch: enemy=%d player=%d bonus=%d expect=%d/%d/%d" % [
			_client_turn, int(enemy.gold), int(player.gold), int(player.gold_cap_bonus),
			expected_enemy, expected_player, expected_bonus
		])
		return
	if not _forged_sent and _client_turn == 2:
		_send_forged()
		return
	if _forged_sent and not _forge_checked:
		_forge_wait += get_process_delta_time()
		if _snapshot_count < _forge_base + 2:
			if _forge_wait > 5.0:
				_fail("forged commands did not trigger resync snapshots")
			return
		if int(player.gold) != expected_player or int(player.gold_cap_bonus) != expected_bonus \
			or int(enemy.gold) != expected_enemy:
			_fail("forged commands changed mirrored economy")
			return
		_forge_checked = true
		print("LAN_BG_ECONOMY_CLIENT_REJECTION resync=%d gold=%d bonus=%d" % [
			_snapshot_count - _forge_base, int(player.gold), int(player.gold_cap_bonus)
		])
	if _client_turn == 12:
		print("LAN_BG_ECONOMY_CLIENT_SHENWANG t=12 player=14 bonus=1")
	if _client_turn == 13:
		print("LAN_BG_ECONOMY_CLIENT_STACK t=13 player=16 bonus=2 enemy=15")
	main.get("_online_turn_flow")._sync.on_end_turn_pressed()
	_client_turn += 1
	_action_cooldown = 0.2


func _send_forged() -> void:
	_forged_sent = true
	_forge_base = _snapshot_count
	if not NetSession.send_match_command("set_gold", {
		"side": "player", "gold": 9999,
	}):
		_fail("client could not send forged set_gold")
		return
	if not NetSession.send_match_command("set_gold_cap_bonus", {
		"side": "player", "gold_cap_bonus": 99,
	}):
		_fail("client could not send forged set_gold_cap_bonus")
		return
	print("LAN_BG_ECONOMY_CLIENT_FORGED_SENT")


func _ok(main, who: String) -> void:
	if _done:
		return
	_done = true
	var state = main.get("_online_turn_flow").director.state
	var player = state.get_player("player")
	var enemy = state.get_player("enemy")
	print("LAN_BG_ECONOMY_OK role=%s active=%s round=%d player_gold=%d enemy_gold=%d bonus=%d format=%d economy=%s tag=%s" % [
		who, str(state.active_side), int(state.round), int(player.gold), int(enemy.gold),
		int(player.gold_cap_bonus), int(SnapshotFormatScript.FORMAT_VERSION),
		_ok_economy, _ok_tag
	])
	NetSession.leave_session()
	get_tree().quit(0)


func _fail(message: String) -> void:
	if _done:
		return
	_done = true
	printerr("LAN_BG_ECONOMY_FAIL role=%s: %s" % [role, message])
	NetSession.leave_session()
	get_tree().quit(1)
