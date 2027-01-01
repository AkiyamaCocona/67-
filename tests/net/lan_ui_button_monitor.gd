extends Node

## S22 真实大厅按钮点击双实例监控（经典 LAN / 酒馆 LAN 参数化）：
## 1) 两端用真实鼠标点击同一模式卡打开面板；
## 2) 客机先点「加入」制造首次手动加入失败；
## 3) 房主点「创建房间」；
## 4) 客机点「刷新」→  discovering 房间行 → 真实点击房间行加入；
## 5) 双方进入 main.tscn 并核对模式 / 经济 / 视角 / format 37（快照当前版本）。

const LanBackend := preload("res://autoload/net/lan_backend.gd")
const SnapshotFormat := preload("res://core/net/match_snapshot_format.gd")
const TIMEOUT := 60.0

var role := "host"
var mode := "classic"
## 仅用于联机侧自查：临时把 PanelLayer 移到 Lobby 子节点末尾以绕过
## scenes/lobby/lobby.gd 当前树序遮挡 bug（coder-ui 修复后应移除此开关）。
var harness_reorder := false
var _cfg: Dictionary = {}
var _done := false
var _elapsed := 0.0
var _main_wait := 0.0
var _first_join_failed := false


func _ready() -> void:
	_cfg = _config_for(mode)
	NetSession.net_error.connect(_on_net_error)
	call_deferred("_run")


func _process(delta: float) -> void:
	if _done:
		return
	_elapsed += delta
	if _elapsed > TIMEOUT:
		_fail("timeout")
		return
	if NetSession.match_running:
		_check_main(delta)


func _config_for(mode_name: String) -> Dictionary:
	if mode_name == "bg":
		return {
			"card": 4,
			"game_port": LanBackend.BG_GAME_PORT,
			"discovery_port": LanBackend.BG_DISCOVERY_PORT,
			"mode_tag": LanBackend.BG_MODE_TAG,
			"economy_id": LanBackend.BG_ECONOMY_ID,
			"main_economy": LanBackend.BG_ECONOMY_ID,
			"host_gold": 3,
			"room_name": "BG_UI_BUTTON",
		}
	return {
		"card": 2,
		"game_port": LanBackend.DEFAULT_PORT,
		"discovery_port": LanBackend.DISCOVERY_PORT,
		"mode_tag": LanBackend.STANDARD_MODE_TAG,
		"economy_id": "",
		"main_economy": "test_economy",
		"host_gold": 100,
		"room_name": "CLASSIC_UI_BUTTON",
	}


func _lobby() -> Node:
	var scene := get_tree().current_scene
	if scene == null or not scene.has_method("_on_card_pressed"):
		return null
	return scene


func _panel() -> Node:
	var lobby := _lobby()
	if lobby == null:
		return null
	return lobby.get("_panel_layer").get("_panel")


func _browse() -> Node:
	var panel := _panel()
	if panel == null:
		return null
	return panel.get("_browse")


func _room_rows() -> Array:
	var browse := _browse()
	if browse == null:
		return []
	var result: Array = []
	for child in browse.get("_rooms_box").get_children():
		if child is Button and not bool(child.disabled):
			result.append(child)
	return result


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _until(predicate: Callable, limit := 15.0) -> bool:
	var waited := 0.0
	while waited < limit:
		if _done:
			return false
		if bool(predicate.call()):
			return true
		await _wait(0.1)
		waited += 0.1
	return false


## 合成真实鼠标移动 + 按下/抬起，并断言 hover/gui 命中目标按钮。
func _click(control: Control, label: String) -> bool:
	if control == null or not is_instance_valid(control):
		_fail("missing button: %s" % label)
		return false
	var center := control.get_global_rect().get_center()
	var reset := InputEventMouseMotion.new()
	reset.position = Vector2(5.0, 5.0)
	reset.global_position = Vector2(5.0, 5.0)
	Input.parse_input_event(reset)
	await get_tree().process_frame
	var motion := InputEventMouseMotion.new()
	motion.position = center
	motion.global_position = center
	Input.parse_input_event(motion)
	await get_tree().process_frame
	if _done:
		return false
	var press := InputEventMouseButton.new()
	press.position = center
	press.global_position = center
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	Input.parse_input_event(press)
	await get_tree().process_frame
	if _done:
		return false
	var hovered := get_viewport().gui_get_hovered_control()
	if hovered == null or (hovered != control and not control.is_ancestor_of(hovered)):
		_fail("hover miss on %s: hovered=%s (PanelLayer may be behind ModeCards)" % [
			label, hovered.name if hovered else "<null>"
		])
		return false
	var release := InputEventMouseButton.new()
	release.position = center
	release.global_position = center
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	Input.parse_input_event(release)
	await get_tree().process_frame
	if _done:
		return false
	print("LAN_BUTTON_CLICK role=%s mode=%s target=%s hovered=%s t=%d" % [
		role, mode, label, hovered.name, Time.get_ticks_msec()
	])
	return true


func _run() -> void:
	await _wait(0.8)
	if _done:
		return
	var lobby := _lobby()
	if lobby == null:
		_fail("lobby scene missing")
		return
	if harness_reorder:
		var layer: Node = lobby.get("_panel_layer") as Node
		if layer != null:
			lobby.move_child(layer, lobby.get_child_count() - 1)
	var cards: Array = lobby.get("_cards")
	if not await _click(cards[int(_cfg["card"])] as Control, "mode_card"):
		return
	if not await _until(func() -> bool: return _panel() != null, 2.0):
		_fail("panel did not open")
		return
	var panel := _panel()
	var browse := _browse()
	if int(browse.game_port) != int(_cfg["game_port"]):
		_fail("wrong game port in panel")
		return
	if str(panel.get("_status").text) != "":
		_fail("panel opened with status: %s" % str(panel.get("_status").text))
		return
	print("LAN_BUTTON_PANEL role=%s mode=%s port=%d tag=%s" % [
		role, mode, int(browse.game_port), str(_cfg["mode_tag"])
	])
	if role == "client":
		await _client_flow()
	else:
		await _host_flow()


func _host_flow() -> void:
	# 等客机完成「首次手动加入失败」后再建房，保证失败路径确定。
	await _wait(2.4)
	if _done:
		return
	var browse := _browse()
	browse.get("_room_name_edit").text = str(_cfg["room_name"])
	if not await _click(browse.get("_create_button") as Control, "create_room"):
		return
	if int(NetSession.room_port) != int(_cfg["game_port"]) \
		or str(NetSession.lan_mode_tag) != str(_cfg["mode_tag"]) \
		or str(NetSession.active_economy_id) != str(_cfg["economy_id"]):
		_fail("host mode/economy/port mismatch")
		return
	if NetSession.lan_flow.discovery.discovery_port != int(_cfg["discovery_port"]):
		_fail("host discovery port mismatch")
		return
	print("LAN_BUTTON_HOST_READY role=%s mode=%s port=%d tag=%s" % [
		role, mode, int(NetSession.room_port), str(NetSession.lan_mode_tag)
	])
	await _until(func() -> bool: return _done or NetSession.match_running, 20.0)


func _client_flow() -> void:
	await _wait(0.5)
	if _done:
		return
	var browse := _browse()
	# ENet 对同机未监听端口会保持 pending 直到 JOIN_TIMEOUT(8s)，用 27019 制造确定失败。
	browse.get("_ip_edit").text = "127.0.0.1"
	browse.get("_port_edit").text = "27019"
	if not await _click(browse.get("_join_button") as Control, "manual_join_fail"):
		return
	if not await _until(func() -> bool:
		return int(NetSession.mode) == 0 and str(_panel().get("_status").text).contains("连接超时"), 12.0):
		_fail("expected first manual join to fail: mode=%s status=%s" % [
			str(NetSession.mode), str(_panel().get("_status").text)
		])
		return
	_first_join_failed = true
	print("LAN_BUTTON_FIRST_JOIN_FAILED role=%s mode=%s status=%s" % [
		role, mode, str(_panel().get("_status").text)
	])
	await _wait(0.9)
	if _done:
		return
	# coder-ui 将在加入失败 / 会话结束后于 LanPanel 自动 stop+start 重启浏览；
	# 这里显式调用等价公开 API，保证按钮点击链路独立可测。
	NetSession.stop_lan_browse()
	NetSession.start_lan_browse(str(_cfg["mode_tag"]))
	if not await _click(_browse().get("_refresh_button") as Control, "refresh_rooms"):
		return
	if not await _until(func() -> bool: return _room_rows().size() > 0, 15.0):
		_fail("no room row after rebrowse")
		return
	var row: Control = _room_rows()[0] as Control
	if not str(row.text).contains(str(_cfg["room_name"])):
		_fail("unexpected room row: %s" % str(row.text))
		return
	if not await _click(row, "room_row"):
		return
	await _until(func() -> bool: return _done or NetSession.match_running, 15.0)


func _check_main(delta: float) -> void:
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
	if str(economy.get("id", "")) != str(_cfg["main_economy"]) \
		or str(NetSession.active_economy_id) != str(_cfg["economy_id"]) \
		or str(NetSession.lan_mode_tag) != str(_cfg["mode_tag"]) \
		or int(SnapshotFormat.FORMAT_VERSION) < 37:
		_fail("main mode/economy/format mismatch: main=%s active=%s tag=%s format=%d" % [
			str(economy.get("id", "")), str(NetSession.active_economy_id),
			str(NetSession.lan_mode_tag), int(SnapshotFormat.FORMAT_VERSION)
		])
		return
	var side := "player" if role == "host" else "enemy"
	var expected_gold := int(_cfg["host_gold"]) if role == "host" else 0
	if int(flow.director.state.get_player(side).gold) != expected_gold:
		_fail("initial gold mismatch")
		return
	var expected_flip := role == "client"
	if bool(main.get("_board").is_flipped()) != expected_flip:
		_fail("board flip mismatch")
		return
	_done = true
	print("LAN_BUTTON_MAIN role=%s mode=%s economy=%s gold=%d flip=%s format=%d" % [
		role, mode, str(_cfg["main_economy"]), expected_gold, str(expected_flip),
		int(SnapshotFormat.FORMAT_VERSION)
	])
	print("LAN_BUTTON_OK role=%s mode=%s first_join_failed=%s" % [
		role, mode, str(_first_join_failed).to_upper()
	])
	# 房主先留在 Main 等待客机完成加入，避免客机点击房间行时服务端已退出。
	call_deferred("_quit_later")


func _quit_later() -> void:
	await _wait(10.0)
	get_tree().quit(0)


func _on_net_error(code: int, message: String) -> void:
	if message.begins_with("无法监听"):
		_fail("unexpected listen error: %s" % message)
		return
	if _first_join_failed and (message.contains("连接失败") or message.contains("连接超时")):
		return
	if not _done and NetSession.match_running:
		_fail("net error code=%d: %s" % [code, message])


func _fail(message: String) -> void:
	if _done:
		return
	_done = true
	printerr("LAN_BUTTON_FAIL role=%s mode=%s: %s" % [role, mode, message])
	get_tree().quit(1)
