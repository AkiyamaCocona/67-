extends "res://scenes/lobby/lobby_panel_base.gd"

## 局域网面板：组合浏览/房间视图，处理 NetSession 信号。

const LanBrowseView := preload("res://scenes/lobby/lan_browse_view.gd")
const LanRoomView := preload("res://scenes/lobby/lan_room_view.gd")

var _root: VBoxContainer
var _browse = null
var _room = null
var _content_ready := false


func _ready() -> void:
	setup("局 域 网 联 机", "同网段建房 · 满二人即刻开局", LobbyTheme.make_font())
	super()


func _build_content() -> void:
	_root = VBoxContainer.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_theme_constant_override("separation", 10)
	_content.add_child(_root)

	_browse = LanBrowseView.new()
	_browse.visible = true
	_root.add_child(_browse)

	_room = LanRoomView.new()
	_room.visible = false
	_root.add_child(_room)

	_browse.create_requested.connect(_on_create_requested)
	_browse.join_requested.connect(_on_join_requested)
	_browse.refresh_requested.connect(_on_refresh_requested)
	_browse.validation_failed.connect(_on_validation_failed)
	_room.leave_requested.connect(_on_leave_requested)
	_content_ready = true


func _after_ready() -> void:
	NetSession.rooms_changed.connect(_on_rooms_changed)
	NetSession.lobby_changed.connect(_on_lobby_changed)
	NetSession.net_error.connect(_on_net_error)
	NetSession.peer_left.connect(_on_peer_left)
	NetSession.match_started.connect(_on_match_started)
	NetSession.session_ended.connect(_on_session_ended)
	NetSession.start_lan_browse()
	_browse.set_rooms(NetSession.get_rooms())
	_refresh_lobby(NetSession.lobby_state.to_dict())


func _layout() -> void:
	super()
	if not _content_ready:
		return
	_browse.call("apply_ui", _ui)
	_room.call("apply_ui", _ui)


func _on_create_requested(room_name: String) -> void:
	var result: Dictionary = NetSession.host_lan(27015, room_name)
	if not bool(result.get("ok", false)):
		set_status(str(result.get("message", "创建房间失败")), true)
		return
	set_status("房间已创建，等待对手加入…", false)
	_refresh_lobby(NetSession.lobby_state.to_dict())


func _on_join_requested(ip: String, port: int) -> void:
	if ip == "":
		set_status("请输入房主 IP", true)
		return
	set_status("正在连接 %s:%d …" % [ip, port], false)
	_browse.set_enabled(false)
	var result: Dictionary = NetSession.join_lan(ip, port)
	if not bool(result.get("ok", false)):
		_browse.set_enabled(true)
		set_status(str(result.get("message", "加入失败")), true)
		return
	_refresh_lobby(NetSession.lobby_state.to_dict())


func _on_refresh_requested() -> void:
	_browse.set_rooms(NetSession.get_rooms())


func _on_validation_failed(message: String) -> void:
	set_status(message, true)


func _on_rooms_changed(rooms: Array) -> void:
	if _content_ready:
		_browse.set_rooms(rooms)


func _on_lobby_changed(state: Dictionary) -> void:
	_refresh_lobby(state)


func _refresh_lobby(state: Dictionary) -> void:
	if not _content_ready:
		return
	var in_session := NetSession.mode != NetSession.Mode.NONE
	_browse.visible = not in_session
	_room.visible = in_session
	if not in_session:
		_browse.set_enabled(true)
		return
	_room.refresh(state, NetSession.role == NetSession.Role.HOST, NetSession.match_running)


func _on_leave_requested() -> void:
	NetSession.leave_session()
	set_status("已离开房间", false)
	_refresh_lobby(NetSession.lobby_state.to_dict())


func _on_match_started(_info: Dictionary) -> void:
	set_status("对手已入座，正在开局…", false)
	_refresh_lobby(NetSession.lobby_state.to_dict())


func _on_net_error(_code: int, message: String) -> void:
	set_status(message, true)
	_browse.set_enabled(true)


func _on_peer_left(reason: String) -> void:
	set_status(reason, true)


func _on_session_ended() -> void:
	_browse.set_enabled(true)
	_refresh_lobby(NetSession.lobby_state.to_dict())


func _before_close() -> void:
	NetSession.stop_lan_browse()
	if NetSession.mode != NetSession.Mode.NONE:
		NetSession.leave_session()


func quick_host(room_name := "") -> void:
	if not _content_ready:
		return
	if NetSession.mode != NetSession.Mode.NONE:
		set_status("已有联机会话，请先离开房间", true)
		return
	var name := room_name
	if name == "":
		name = "%s 的快速房" % NetSession.get_profile_name()
	_browse._room_name_edit.text = name
	_on_create_requested(name)


func quick_join_local(port := 27015) -> void:
	if not _content_ready:
		return
	if NetSession.mode != NetSession.Mode.NONE:
		set_status("已有联机会话，请先离开房间", true)
		return
	_browse._ip_edit.text = "127.0.0.1"
	_browse._port_edit.text = str(port)
	_on_join_requested("127.0.0.1", port)
