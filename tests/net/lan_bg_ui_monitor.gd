extends Node

## 常驻 /root 的真实大厅 UI 双实例监控：
## 双方同时进酒馆面板（27018 仅一方能绑定），房主建房释放监听端口后，
## 客机靠 LanFlow 自动重试绑定并显示房间，点击发现房间加入并开局。

const LanBackend := preload("res://autoload/net/lan_backend.gd")
const SnapshotFormat := preload("res://core/net/match_snapshot_format.gd")
const BG_LAN_CARD_INDEX := 4
const TIMEOUT := 30.0

var role := "host"
var _t := 0.0
var _step := 0
var _done := false
var _saw_listen_error := false
var _saw_retry_ok := false
var _main_wait := 0.0
var _match_seen := false


func _ready() -> void:
	NetSession.net_error.connect(_on_net_error)
	NetSession.match_started.connect(_on_match_started)


func _panel() -> Node:
	var lobby := get_tree().current_scene
	if lobby == null or not lobby.has_method("_on_card_pressed"):
		return null
	return lobby.get("_panel_layer").get("_panel")


func _process(delta: float) -> void:
	if _done:
		return
	if _match_seen:
		_tick_main(delta)
		return
	_t += delta
	if _t > TIMEOUT:
		_fail("timeout step=%d" % _step)
		return
	if _step == 0 and _t > 0.8:
		var lobby := get_tree().current_scene
		if lobby == null or not lobby.has_method("_on_card_pressed"):
			return
		_step = 1
		lobby._on_card_pressed(BG_LAN_CARD_INDEX)
		var panel = _panel()
		if panel == null or str(panel.get("_status").text) != "":
			_fail("panel open failed")
			return
		print("LAN_BG_UI_PANEL role=%s mode=%s" % [role, str(NetSession.lan_flow.browse_mode_tag)])
		return
	if _step == 1 and role == "host" and _t > 2.0:
		_step = 2
		var panel = _panel()
		panel._on_create_requested("BG_UI_ROOM")
		if int(NetSession.room_port) != LanBackend.BG_GAME_PORT \
			or str(NetSession.active_economy_id) != LanBackend.BG_ECONOMY_ID:
			_fail("host config mismatch")
			return
		print("LAN_BG_UI_HOST_READY port=%d tag=%s economy=%s" % [
			int(NetSession.room_port), str(NetSession.lan_mode_tag), str(NetSession.active_economy_id)
		])
		return
	if _step == 1 and role == "client":
		var rooms := NetSession.get_rooms()
		if rooms.is_empty():
			return
		_step = 2
		_saw_retry_ok = NetSession.lan_flow.discovery.is_listening()
		var room: Dictionary = rooms[0]
		if str(room.get("mode_tag", "")) != LanBackend.BG_MODE_TAG \
			or int(room.get("game_port", 0)) != LanBackend.BG_GAME_PORT:
			_fail("discovered room mismatch")
			return
		print("LAN_BG_UI_DISCOVERED role=client room=%s port=%d retry_ok=%s" % [
			str(room.get("room_name", "")), int(room.get("game_port", 0)),
			str(_saw_retry_ok).to_upper()
		])
		var panel = _panel()
		panel._on_join_requested(str(room.get("ip", "127.0.0.1")), int(room.get("game_port", 27017)))
		return


func _tick_main(delta: float) -> void:
	var main := get_tree().current_scene
	if main == null or main.name != "Main" or not bool(main.get("_online")):
		_main_wait += delta
		if _main_wait > 8.0:
			_fail("main.tscn did not load")
		return
	var flow = main.get("_online_turn_flow")
	if flow == null or flow.director == null or flow.director.state == null:
		return
	var economy: Dictionary = main.get("_economy")
	if str(economy.get("id", "")) != LanBackend.BG_ECONOMY_ID \
		or str(NetSession.active_economy_id) != LanBackend.BG_ECONOMY_ID \
		or str(NetSession.lan_mode_tag) != LanBackend.BG_MODE_TAG \
		or int(SnapshotFormat.FORMAT_VERSION) < 37:
		_fail("main economy/mode/format mismatch: main=%s active=%s tag=%s format=%d" % [
			str(economy.get("id", "")), str(NetSession.active_economy_id),
			str(NetSession.lan_mode_tag), int(SnapshotFormat.FORMAT_VERSION)
		])
		return
	var side := "player" if role == "host" else "enemy"
	var gold := int(flow.director.state.get_player(side).gold)
	var expected_gold := 3 if role == "host" else 0
	if gold != expected_gold:
		_fail("initial gold mismatch: %d expected %d" % [gold, expected_gold])
		return
	_done = true
	print("LAN_BG_UI_MAIN role=%s economy=%s gold=%d format=%d" % [
		role, str(economy.get("id", "")), gold, int(SnapshotFormat.FORMAT_VERSION)
	])
	print("LAN_BG_UI_OK role=%s listen_error=%s retry_ok=%s tag=%s economy=%s" % [
		role, str(_saw_listen_error).to_upper(), str(_saw_retry_ok).to_upper(),
		str(NetSession.lan_mode_tag), str(NetSession.active_economy_id)
	])
	get_tree().quit(0)


func _on_net_error(code: int, message: String) -> void:
	if message.begins_with("无法监听"):
		_saw_listen_error = true
		_fail("unexpected listen error: %s" % message)
		return
	if not _done and _step >= 1:
		_fail("net error code=%d: %s" % [code, message])


func _on_match_started(_info: Dictionary) -> void:
	if not _saw_retry_ok and role == "client":
		_fail("client did not recover discovery listen")
		return
	if str(NetSession.lan_mode_tag) != LanBackend.BG_MODE_TAG \
		or str(NetSession.active_economy_id) != LanBackend.BG_ECONOMY_ID:
		_fail("match mode/economy mismatch")
		return
	_match_seen = true


func _fail(message: String) -> void:
	if _done:
		return
	_done = true
	printerr("LAN_BG_UI_FAIL role=%s: %s" % [role, message])
	get_tree().quit(1)
