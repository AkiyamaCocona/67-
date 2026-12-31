extends "res://scenes/lobby/lobby_panel_base.gd"

## 局域网面板：组合浏览/房间视图，处理 NetSession 信号。
## 经典 LAN 与酒馆联机（S19）复用同一面板，按 mode_tag 参数化端口 / 经济 / 标题。

const LanBrowseView := preload("res://scenes/lobby/lan_browse_view.gd")
const LanRoomView := preload("res://scenes/lobby/lan_room_view.gd")

const MODE_STANDARD := "standard_lan"
const MODE_BG_ECONOMY := "bg_economy"
const STANDARD_GAME_PORT := 27015
const BG_GAME_PORT := 27017
const BG_ECONOMY_ID := "battlegrounds_economy"
## 与 NetSession.Mode / NetSession.Role 枚举对齐（避免在单测无 autoload 时引用全局单例）。
const NET_MODE_NONE := 0
const NET_ROLE_HOST := 1

const MODE_CONFIGS := {
	MODE_STANDARD: {
		"title": "局 域 网 联 机",
		"subtitle": "同网段建房 · 满二人即刻开局",
		"mode_name": "经典局域网",
		"game_port": STANDARD_GAME_PORT,
		"port_hint": "默认端口 27015",
		"mode_tag": MODE_STANDARD,
		"economy_id": "",
	},
	MODE_BG_ECONOMY: {
		"title": "酒 馆 联 机",
		"subtitle": "3 金起，每回合 +1 至 15",
		"mode_name": "酒馆联机",
		"game_port": BG_GAME_PORT,
		"port_hint": "酒馆端口 27017",
		"mode_tag": MODE_BG_ECONOMY,
		"economy_id": BG_ECONOMY_ID,
	},
}

## lobby_panel_layer.open() 只接受 Script，故用待消费的静态配置传参；_ready 立即消费并复位。
static var _pending_mode_tag := MODE_STANDARD

var _config: Dictionary = {}
var _root: VBoxContainer
var _browse = null
var _room = null
var _content_ready := false
var _closing := false
var _restarting_browse := false
var _restart_error_raised := false
var _requesting_session := false
var _net = null


static func configure_mode(mode_tag: String) -> void:
	_pending_mode_tag = mode_tag if MODE_CONFIGS.has(mode_tag) else MODE_STANDARD


static func config_for_mode(mode_tag: String) -> Dictionary:
	return MODE_CONFIGS.get(mode_tag, MODE_CONFIGS[MODE_STANDARD]).duplicate(true)


func _ready() -> void:
	if _net == null:
		_net = get_node_or_null("/root/NetSession")
	_config = config_for_mode(_pending_mode_tag)
	_pending_mode_tag = MODE_STANDARD
	setup(str(_config["title"]), str(_config["subtitle"]), LobbyTheme.make_font())
	super()


func _build_content() -> void:
	_root = VBoxContainer.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_theme_constant_override("separation", 10)
	_content.add_child(_root)

	_browse = LanBrowseView.new()
	_browse.configure_for_mode(int(_config["game_port"]), str(_config["port_hint"]), str(_config["mode_name"]))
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
	_net.rooms_changed.connect(_on_rooms_changed)
	_net.lobby_changed.connect(_on_lobby_changed)
	_net.net_error.connect(_on_net_error)
	_net.peer_left.connect(_on_peer_left)
	_net.match_started.connect(_on_match_started)
	_net.session_ended.connect(_on_session_ended)
	_net.start_lan_browse(str(_config["mode_tag"]))
	_browse.set_rooms(_net.get_rooms())
	_refresh_lobby(_net.lobby_state.to_dict())


func _layout() -> void:
	super()
	if not _content_ready:
		return
	_browse.call("apply_ui", _ui)
	_room.call("apply_ui", _ui)


## F1/F2 快捷栏始终回经典 LAN；即使酒馆面板已打开，也在原面板内切回经典模式。
func reconfigure_mode(mode_tag: String) -> void:
	_config = config_for_mode(mode_tag)
	setup(str(_config["title"]), str(_config["subtitle"]), LobbyTheme.make_font())
	if not _content_ready:
		return
	_browse.call("reconfigure", int(_config["game_port"]), str(_config["port_hint"]), str(_config["mode_name"]))
	_net.stop_lan_browse()
	_net.start_lan_browse(str(_config["mode_tag"]))
	_browse.set_rooms(_net.get_rooms())
	set_status("", false)


func _on_create_requested(room_name: String) -> void:
	# 建房 / 加入调用内部会 leave_session() 并发 session_ended，期间不得重启浏览打断握手。
	_requesting_session = true
	var result: Dictionary = _net.host_lan(
		int(_config["game_port"]), room_name, str(_config["economy_id"])
	)
	_requesting_session = false
	if not bool(result.get("ok", false)):
		set_status(str(result.get("message", "创建房间失败")), true)
		_restore_browse()
		return
	set_status("房间已创建，等待对手加入…", false)
	_refresh_lobby(_net.lobby_state.to_dict())


func _on_join_requested(ip: String, port: int) -> void:
	if ip == "":
		set_status("请输入房主 IP", true)
		return
	set_status("正在连接 %s:%d …" % [ip, port], false)
	_browse.set_enabled(false)
	_requesting_session = true
	var result: Dictionary = _net.join_lan(ip, port, str(_config["mode_tag"]))
	_requesting_session = false
	if not bool(result.get("ok", false)):
		_browse.set_enabled(true)
		set_status(str(result.get("message", "加入失败")), true)
		_restore_browse()
		return
	_refresh_lobby(_net.lobby_state.to_dict())


func _on_refresh_requested() -> void:
	_restore_browse(true)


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
	var in_session: bool = int(_net.mode) != NET_MODE_NONE
	_browse.visible = not in_session
	_room.visible = in_session
	if not in_session:
		_browse.set_enabled(true)
		return
	_room.refresh(state, int(_net.role) == NET_ROLE_HOST, bool(_net.match_running))


func _on_leave_requested() -> void:
	_net.leave_session()
	set_status("已离开房间", false)
	_refresh_lobby(_net.lobby_state.to_dict())
	_restore_browse()


func _on_match_started(_info: Dictionary) -> void:
	set_status("对手已入座，正在开局…", false)
	_refresh_lobby(_net.lobby_state.to_dict())


func _on_net_error(_code: int, message: String) -> void:
	set_status(message, true)
	_browse.set_enabled(true)
	if _restarting_browse:
		_restart_error_raised = true
		return
	_restore_browse()


func _on_peer_left(reason: String) -> void:
	set_status(reason, true)


func _on_session_ended() -> void:
	_browse.set_enabled(true)
	_refresh_lobby(_net.lobby_state.to_dict())
	_restore_browse()


## 会话结束 / 失败 / 刷新后恢复发现监听并刷新房间列表；建房 / 加入成功路径不得调用。
func _restore_browse(clear_status := false) -> void:
	if _closing or _restarting_browse or _requesting_session or not visible:
		return
	if _net == null or int(_net.mode) != NET_MODE_NONE:
		return
	_restarting_browse = true
	_restart_error_raised = false
	_net.stop_lan_browse()
	_net.start_lan_browse(str(_config["mode_tag"]))
	_restarting_browse = false
	_browse.set_enabled(true)
	_browse.set_rooms(_net.get_rooms())
	if clear_status and not _restart_error_raised:
		set_status("", false)


func _before_close() -> void:
	_closing = true
	_net.stop_lan_browse()
	if _net.mode != NET_MODE_NONE:
		_net.leave_session()


func quick_host(room_name := "") -> void:
	if not _content_ready:
		return
	if _net.mode != NET_MODE_NONE:
		set_status("已有联机会话，请先离开房间", true)
		return
	var name := room_name
	if name == "":
		name = "%s 的快速房" % _net.get_profile_name()
	_browse._room_name_edit.text = name
	_on_create_requested(name)


func quick_join_local(port := STANDARD_GAME_PORT) -> void:
	if not _content_ready:
		return
	if _net.mode != NET_MODE_NONE:
		set_status("已有联机会话，请先离开房间", true)
		return
	_browse._ip_edit.text = "127.0.0.1"
	_browse._port_edit.text = str(port)
	_on_join_requested("127.0.0.1", port)
