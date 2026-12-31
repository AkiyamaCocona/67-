extends TestCase

## 大厅 LAN 面板 UI 生命周期回归：S7 关闭淡出竞态、S3 发现浏览恢复、S8 会话中遮罩误触。
## test_runner 在 _init 阶段运行（无 SceneTree.root），故使用离树节点 + 注入假 NetSession。

const PanelLayerScript := preload("res://scenes/lobby/lobby_panel_layer.gd")
const LanPanelScript := preload("res://scenes/lobby/lan_panel.gd")
const LanBrowseScript := preload("res://scenes/lobby/lan_browse_view.gd")
const PanelBaseScript := preload("res://scenes/lobby/lobby_panel_base.gd")


class FakeLobbyState extends RefCounted:
	func to_dict() -> Dictionary:
		return {}


class FakeNet extends Node:
	signal rooms_changed(rooms: Array)
	signal lobby_changed(state: Dictionary)
	signal net_error(code: int, message: String)
	signal peer_left(reason: String)
	signal match_started(info: Dictionary)
	signal session_ended

	var mode := 0
	var role := 0
	var match_running := false
	var active_economy_id := ""
	var rooms: Array = []
	var browse_starts := 0
	var browse_stops := 0
	var browse_tags: Array[String] = []
	var leaves := 0
	var host_result := {"ok": true}
	var join_result := {"ok": true}
	var emit_ended_on_request := true
	var lobby_state := FakeLobbyState.new()

	func start_lan_browse(mode_tag := "") -> void:
		browse_starts += 1
		browse_tags.append(mode_tag)

	func stop_lan_browse() -> void:
		browse_stops += 1
		rooms.clear()

	func get_rooms() -> Array:
		return rooms

	func host_lan(_port: int, _name: String, _economy_id := "") -> Dictionary:
		if emit_ended_on_request:
			session_ended.emit()
		return host_result

	func join_lan(_ip: String, _port: int, _mode_tag := "") -> Dictionary:
		if emit_ended_on_request:
			session_ended.emit()
		return join_result

	func leave_session() -> void:
		leaves += 1
		var was_in_session := mode != 0
		mode = 0
		role = 0
		if was_in_session:
			session_ended.emit()

	func get_profile_name() -> String:
		return "测试者"

	func reset_counters() -> void:
		browse_starts = 0
		browse_stops = 0
		browse_tags.clear()
		leaves = 0


class FakePanel extends PanelBaseScript:
	var closes := 0

	func _before_close() -> void:
		closes += 1


## 模拟 start_lan_browse 同步抛出 net_error（例如监听失败），验证不会递归重启。
class ErroringNet extends FakeNet:
	func start_lan_browse(mode_tag := "") -> void:
		super(mode_tag)
		net_error.emit(2, "发现监听暂不可用")


## 离树 add_child 不会自动触发子节点 _ready，测试子类显式初始化浏览 / 房间视图。
class TestLanPanel extends LanPanelScript:
	func _build_content() -> void:
		super()
		_browse._net = _net
		_browse._ready()
		_room._ready()


func _make_layer(fake: FakeNet):
	var layer = PanelLayerScript.new()
	layer._net = fake
	layer._ready()
	return layer


func _make_lan_panel(fake: FakeNet, mode_tag: String):
	LanPanelScript.configure_mode(mode_tag)
	var panel = TestLanPanel.new()
	panel._net = fake
	panel._ready()
	fake.reset_counters()
	return panel


func _left_click() -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	return event


func test_close_fade_then_immediate_open_replaces_old_panel() -> void:
	var fake := FakeNet.new()
	var layer = _make_layer(fake)
	var closed_count := [0]
	layer.panel_closed.connect(func() -> void: closed_count[0] += 1)

	layer.open(FakePanel)
	var first: Control = layer.get_panel()
	assert_true(layer.is_open(), "first panel opened")
	assert_true(layer.visible, "layer visible while open")

	layer.close()
	assert_false(layer.is_open(), "panel reference cleared on close start")
	assert_true(layer._closing, "closing state active during fade")
	assert_true(layer.visible, "layer remains visible during fade")
	assert_eq(closed_count[0], 0, "panel_closed waits for fade completion")

	# S7：淡出窗口内立刻点模式卡，旧面板被撤销并替换为新面板。
	layer.open(FakePanel)
	var second: Control = layer.get_panel()
	assert_true(layer.is_open(), "new panel opens during fade")
	assert_ne(second, first, "fresh panel instance created")
	assert_false(layer._closing, "closing state cleared")
	assert_true(layer.visible, "layer stays visible")
	assert_almost_eq(layer._dim.color.a, 0.0, 0.001, "dim alpha resets for new open")
	assert_eq(layer._panel_host.get_child_count(), 1, "only the new panel remains in host")
	assert_eq(closed_count[0], 0, "superseded close does not emit panel_closed")
	assert_true(is_instance_valid(layer._tween) and layer._tween.is_valid(),
		"open tween replaces killed close tween")

	# 即便旧 tween 回调迟到，也不得影响新面板 / 误发 panel_closed。
	layer._on_close_finished(first)
	assert_true(layer.is_open(), "stale close callback keeps new panel")
	assert_eq(closed_count[0], 0, "stale close callback emits no panel_closed")

	layer.close()
	if is_instance_valid(layer._tween) and layer._tween.is_valid():
		layer._tween.kill()
	layer._on_close_finished(second)
	assert_false(layer.is_open(), "close completes")
	assert_false(layer.visible, "layer hidden after fade")
	assert_almost_eq(layer._dim.color.a, 0.0, 0.001, "dim alpha cleared after fade")
	assert_eq(closed_count[0], 1, "panel_closed emitted exactly once")
	fake.free()
	layer.free()


func test_dim_click_guarded_when_in_session_and_closes_when_idle() -> void:
	var fake := FakeNet.new()
	var layer = _make_layer(fake)
	layer.open(FakePanel)
	var panel: Control = layer.get_panel()

	# S8：房间中（mode != 0）点遮罩不关闭面板，避免 _before_close 无声解散 / 离开房间。
	fake.mode = 1
	layer._on_dim_input(_left_click())
	assert_true(layer.is_open(), "dim click does not close panel while in session")
	assert_eq(panel.closes, 0, "request_close not called while in session")
	assert_eq(fake.leaves, 0, "no leave_session triggered")

	fake.mode = 0
	layer._on_dim_input(_left_click())
	assert_false(layer.is_open(), "dim click closes panel when idle")
	assert_eq(panel.closes, 1, "request_close called once when idle")

	fake.free()
	layer.free()


func test_browse_restarts_after_ended_error_refresh_and_leave() -> void:
	var fake := FakeNet.new()
	var panel = _make_lan_panel(fake, LanPanelScript.MODE_BG_ECONOMY)

	# 会话结束：重启酒馆发现监听并刷新房间列表。
	fake.rooms = [{"room_name": "A", "ip": "127.0.0.1", "game_port": 27017}]
	fake.session_ended.emit()
	assert_eq(fake.browse_stops, 1, "session_ended stops stale browse")
	assert_eq(fake.browse_starts, 1, "session_ended restarts browse")
	assert_eq(fake.browse_tags, ["bg_economy"], "restart keeps mode tag")
	assert_false(panel._browse._create_button.disabled, "browse controls re-enabled")

	# net_error：保留错误文案的同时恢复发现监听。
	fake.reset_counters()
	panel._on_net_error(2, "网络错误")
	assert_eq(fake.browse_starts, 1, "net_error restarts browse")
	assert_eq(fake.browse_tags, ["bg_economy"], "net_error keeps mode tag")
	assert_eq(str(panel._status.text), "网络错误", "error status still visible")

	# 手动刷新：重启浏览并清空错误态。
	fake.reset_counters()
	panel._on_refresh_requested()
	assert_eq(fake.browse_stops, 1, "refresh stops stale browse")
	assert_eq(fake.browse_starts, 1, "refresh restarts browse")
	assert_eq(str(panel._status.text), "", "refresh clears error status")

	# 离房：leave_session 触发 session_ended 后浏览恢复，不停在空搜索态。
	fake.reset_counters()
	fake.mode = 1
	panel._on_leave_requested()
	assert_eq(fake.leaves, 1, "leave_session called once")
	assert_ge(float(fake.browse_starts), 1.0, "leave restores browse")
	assert_eq(str(panel._status.text), "已离开房间", "leave info status retained")
	assert_false(panel._browse._create_button.disabled, "browse re-enabled after leave")

	panel.request_close()
	fake.free()
	panel.free()


func test_browse_restarts_on_create_and_join_failures_but_not_on_success() -> void:
	var fake := FakeNet.new()
	var panel = _make_lan_panel(fake, LanPanelScript.MODE_STANDARD)

	# 建房失败（内部 leave_session 触发 session_ended）后恢复经典发现监听。
	fake.host_result = {"ok": false, "message": "创建失败"}
	panel._on_create_requested("房间")
	assert_eq(fake.browse_starts, 1, "create failure restarts browse")
	assert_eq(fake.browse_tags, ["standard_lan"], "create failure keeps classic tag")
	assert_eq(str(panel._status.text), "创建失败", "create error retained")

	# 加入失败后恢复浏览并解禁按钮。
	fake.reset_counters()
	fake.join_result = {"ok": false, "message": "加入失败"}
	panel._on_join_requested("127.0.0.1", 27015)
	assert_eq(fake.browse_starts, 1, "join failure restarts browse")
	assert_eq(fake.browse_tags, ["standard_lan"], "join failure keeps classic tag")
	assert_false(panel._browse._join_button.disabled, "join button re-enabled")

	# 成功路径中 host_lan / join_lan 内部的 session_ended 不得重启浏览打断建房/加入。
	fake.reset_counters()
	fake.host_result = {"ok": true}
	panel._on_create_requested("房间")
	assert_eq(fake.browse_starts, 0, "no browse restart during host handshake")
	fake.reset_counters()
	fake.join_result = {"ok": true}
	panel._on_join_requested("127.0.0.1", 27015)
	assert_eq(fake.browse_starts, 0, "no browse restart during join handshake")

	panel.request_close()
	fake.free()
	panel.free()


func test_before_close_stops_browse_and_does_not_restart_on_session_ended() -> void:
	var fake := FakeNet.new()
	var panel = _make_lan_panel(fake, LanPanelScript.MODE_BG_ECONOMY)

	fake.mode = 1
	panel.request_close()
	assert_eq(fake.browse_stops, 1, "_before_close stops browse")
	assert_eq(fake.leaves, 1, "_before_close leaves room")
	assert_eq(fake.browse_starts, 0, "session_ended during close does not restart browse")
	fake.free()
	panel.free()


func test_manual_join_failure_via_browse_button_auto_restores_browse() -> void:
	var fake := FakeNet.new()
	var panel = _make_lan_panel(fake, LanPanelScript.MODE_BG_ECONOMY)
	fake.join_result = {"ok": false, "message": "无法连接局域网房间：1"}

	# 走真实「加入」按钮信号链，不调用 monitor 侧等价公开 API 模拟。
	panel._browse._ip_edit.text = "127.0.0.1"
	panel._browse._port_edit.text = "27019"
	panel._browse._on_join_pressed()

	assert_eq(fake.browse_starts, 1, "manual join failure auto restarts browse")
	assert_eq(fake.browse_tags, ["bg_economy"], "auto rebrowse keeps bg mode tag")
	assert_true(str(panel._status.text).contains("无法连接"), "join failure status retained")
	assert_false(panel._browse._join_button.disabled, "join button re-enabled")

	panel.request_close()
	fake.free()
	panel.free()


func test_join_timeout_net_error_then_session_ended_auto_restores_browse() -> void:
	var fake := FakeNet.new()
	var panel = _make_lan_panel(fake, LanPanelScript.MODE_STANDARD)

	# lan_flow.tick 先发 net_error("连接超时")，此时 mode 仍是 CLIENT。
	fake.mode = 2
	panel._on_net_error(2, "连接超时")
	assert_eq(fake.browse_starts, 0, "net_error while still connecting does not restart browse")

	# 随后 _teardown_session() 将 mode 归零并 emit session_ended。
	fake.mode = 0
	fake.session_ended.emit()
	assert_eq(fake.browse_starts, 1, "session_ended after timeout auto restarts browse")
	assert_eq(fake.browse_tags, ["standard_lan"], "auto rebrowse keeps classic mode tag")
	assert_true(str(panel._status.text).contains("连接超时"), "timeout status retained")

	panel.request_close()
	fake.free()
	panel.free()


func test_reentrant_net_error_during_restart_does_not_loop_and_keeps_error() -> void:
	var fake := ErroringNet.new()
	var panel = _make_lan_panel(fake, LanPanelScript.MODE_STANDARD)
	panel._on_refresh_requested()
	assert_eq(fake.browse_starts, 1, "reentrant net_error does not restart browse recursively")
	assert_eq(str(panel._status.text), "发现监听暂不可用", "error status from restart is kept")
	panel.request_close()
	fake.free()
	panel.free()


func test_browse_hints_state_mode_and_port() -> void:
	var fake := FakeNet.new()
	var browse = LanBrowseScript.new()
	browse._net = fake
	browse.configure_for_mode(27015, "默认端口 27015", "经典局域网")
	browse._ready()

	assert_true(browse._empty_rooms.text.contains("经典局域网"), "classic empty hint names mode")
	assert_true(browse._empty_rooms.text.contains("27015"), "classic empty hint names port")
	assert_true(browse._empty_rooms.text.contains("127.0.0.1:27015"), "classic empty hint names manual endpoint")
	assert_true(browse._manual_hint.text.contains("127.0.0.1:27015"), "classic manual hint names endpoint")
	assert_true(browse._manual_hint.text.contains("两端必须选同一入口"), "manual hint warns same entry")
	assert_true(browse._manual_hint.text.contains("经典局域网"), "manual hint names classic mode")

	browse.reconfigure(27017, "酒馆端口 27017", "酒馆联机")
	assert_true(browse._empty_rooms.text.contains("酒馆联机"), "bg empty hint names mode")
	assert_true(browse._empty_rooms.text.contains("27017"), "bg empty hint names port")
	assert_true(browse._empty_rooms.text.contains("127.0.0.1:27017"), "bg empty hint names manual endpoint")
	assert_true(browse._manual_hint.text.contains("127.0.0.1:27017"), "bg manual hint names endpoint")
	assert_true(browse._manual_hint.text.contains("酒馆联机"), "bg manual hint names bg mode")
	assert_eq(browse._port_edit.text, "27017", "manual port field follows mode")
	assert_true(browse._port_note.text.contains("酒馆联机"), "port note follows mode")

	browse.set_rooms([{"room_name": "A"}])
	assert_eq(browse._empty_rooms.text, "", "empty hint hidden when rooms present")
	browse.set_rooms([])
	assert_true(browse._empty_rooms.text.contains("127.0.0.1:27017"), "empty hint restored with port")
	fake.free()
	browse.free()
