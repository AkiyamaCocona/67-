extends "res://scenes/lobby/lobby_panel_base.gd"

## Steam 面板：组合浏览/房间视图，处理 Steam 与 NetSession 信号。

const SteamBrowseView := preload("res://scenes/lobby/steam_browse_view.gd")
const SteamRoomView := preload("res://scenes/lobby/steam_room_view.gd")

var _root: VBoxContainer
var _browse = null
var _room = null
var _content_ready := false


func _ready() -> void:
	setup("S t e a m  联 机", "好友房 · 双方准备 · 房主开始", LobbyTheme.make_font())
	super()


func _build_content() -> void:
	_root = VBoxContainer.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_theme_constant_override("separation", 10)
	_content.add_child(_root)

	_browse = SteamBrowseView.new()
	_browse.visible = true
	_root.add_child(_browse)

	_room = SteamRoomView.new()
	_room.visible = false
	_root.add_child(_room)

	_browse.create_requested.connect(_on_create_requested)
	_browse.refresh_requested.connect(_on_refresh_requested)
	_browse.join_requested.connect(_on_join_requested)
	_browse.validation_failed.connect(_on_validation_failed)
	_room.ready_requested.connect(_on_ready_requested)
	_room.start_requested.connect(_on_start_requested)
	_room.invite_requested.connect(_on_invite_requested)
	_room.leave_requested.connect(_on_leave_requested)
	_content_ready = true


func _after_ready() -> void:
	NetSession.steam_availability_changed.connect(_on_availability_changed)
	NetSession.steam_lobbies_changed.connect(_on_lobbies_changed)
	NetSession.lobby_changed.connect(_on_lobby_changed)
	NetSession.net_error.connect(_on_net_error)
	NetSession.peer_left.connect(_on_peer_left)
	NetSession.match_started.connect(_on_match_started)
	NetSession.session_ended.connect(_on_session_ended)

	var result: Dictionary = NetSession.steam_prepare()
	_browse.apply_availability(
		bool(result.get("available", false)),
		str(result.get("reason", "")),
		str(result.get("persona", ""))
	)
	if bool(result.get("available", false)):
		NetSession.request_steam_lobbies()
	_refresh_lobby(NetSession.lobby_state.to_dict())


func _layout() -> void:
	super()
	if not _content_ready:
		return
	_browse.call("apply_ui", _ui)
	_room.call("apply_ui", _ui)


func _on_create_requested() -> void:
	var result: Dictionary = NetSession.host_steam()
	if not bool(result.get("ok", false)):
		set_status(str(result.get("message", "创建好友房失败")), true)
		return
	set_status("好友房已创建，可邀请好友。", false)
	_refresh_lobby(NetSession.lobby_state.to_dict())


func _on_refresh_requested() -> void:
	if not NetSession.steam_is_available():
		return
	set_status("正在搜索好友房…", false)
	NetSession.request_steam_lobbies()


func _on_join_requested(lobby_id: int) -> void:
	set_status("正在加入好友房…", false)
	var result: Dictionary = NetSession.join_steam_lobby(lobby_id)
	if not bool(result.get("ok", false)):
		set_status(str(result.get("message", "加入失败")), true)
		return
	_refresh_lobby(NetSession.lobby_state.to_dict())


func _on_validation_failed(message: String) -> void:
	set_status(message, true)


func _on_lobbies_changed(entries: Array) -> void:
	if _content_ready:
		_browse.set_lobbies(entries)


func _on_availability_changed(available: bool, reason: String) -> void:
	if _content_ready:
		_browse.apply_availability(available, reason, NetSession.steam_persona())


func _on_ready_requested() -> void:
	NetSession.set_ready(not _local_ready())
	_refresh_lobby(NetSession.lobby_state.to_dict())


func _on_start_requested() -> void:
	var result: Dictionary = NetSession.steam_start()
	if not bool(result.get("ok", false)):
		set_status(str(result.get("message", "无法开始对局")), true)


func _on_invite_requested() -> void:
	NetSession.steam_invite()


func _on_leave_requested() -> void:
	NetSession.leave_session()
	set_status("已离开好友房", false)
	_refresh_lobby(NetSession.lobby_state.to_dict())


func _on_lobby_changed(state: Dictionary) -> void:
	_refresh_lobby(state)


func _refresh_lobby(state: Dictionary) -> void:
	if not _content_ready:
		return
	var in_session := NetSession.mode == NetSession.Mode.STEAM
	_browse.visible = not in_session
	_room.visible = in_session
	if not in_session:
		return
	_room.refresh(
		state,
		NetSession.role == NetSession.Role.HOST,
		_local_ready(),
		NetSession.match_running
	)


func _local_ready() -> bool:
	var players: Array = NetSession.lobby_state.players
	for player in players:
		var is_host := bool(player.get("is_host", false))
		if (NetSession.role == NetSession.Role.HOST and is_host) \
				or (NetSession.role == NetSession.Role.CLIENT and not is_host):
			return bool(player.get("ready", false))
	return false


func _on_match_started(_info: Dictionary) -> void:
	set_status("双方已准备，正在开局…", false)
	_refresh_lobby(NetSession.lobby_state.to_dict())


func _on_net_error(_code: int, message: String) -> void:
	set_status(message, true)


func _on_peer_left(reason: String) -> void:
	set_status(reason, true)


func _on_session_ended() -> void:
	_refresh_lobby(NetSession.lobby_state.to_dict())


func _before_close() -> void:
	if NetSession.mode == NetSession.Mode.STEAM:
		NetSession.leave_session()
