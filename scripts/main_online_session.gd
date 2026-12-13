extends RefCounted

## 联机入口：建立 OnlineTurnFlow、在线状态条、侧名与断线返回大厅。
## 由 main.gd 持有；会话节点与对局状态都借用它。

const ONLINE_STATUS_SCRIPT := preload("res://scenes/match/online_match_status.gd")
const ONLINE_TURN_FLOW_SCRIPT := preload("res://scripts/match/online_turn_flow.gd")
const LOBBY_SCENE := "res://scenes/lobby/Lobby.tscn"

var _m = null


## main 是 main.gd 实例。
func setup(main) -> void:
	_m = main


func is_online_match() -> bool:
	return _m._online


## 棋盘右侧窄缝：对手名在上、自己名在下。只影响显示，联机名字来自快照/会话。
func apply_side_names(enemy_name: String, local_name: String) -> void:
	if is_instance_valid(_m._side_names):
		_m._side_names.set_names(enemy_name, local_name)


func setup_online() -> void:
	_m._online = true
	var net = _m._net
	var is_host := bool(net.is_host())
	# 在线客机 180° 旋转显示，让己方在下方；单机/热座保持不翻转。
	_m._board.set_board_flip(str(net.local_side) == "enemy")
	_m._board.set_locked(false)
	_m._settings.set_lobby_button_text("离 开 对 局   F 1 0")

	_m._online_status = ONLINE_STATUS_SCRIPT.new()
	_m._online_status.name = "OnlineStatus"
	_m.add_child(_m._online_status)
	_m._online_status.set_info({
		"local_name": str(net.player_name),
		"remote_name": str(net.remote_name) if str(net.remote_name) != "" else "对手",
		"is_host": is_host,
		"local_side": str(net.local_side),
		"mode_text": str(net.mode_label()),
		"match_id": str(net.match_id),
	})
	apply_side_names(
		str(net.remote_name) if str(net.remote_name) != "" else "对手",
		str(net.player_name) if str(net.player_name) != "" else "棋手"
	)

	_m._online_turn_flow = ONLINE_TURN_FLOW_SCRIPT.new()
	_m._online_turn_flow.name = "OnlineTurnFlow"
	_m.add_child(_m._online_turn_flow)
	if not _m._online_turn_flow.setup(_m._board):
		push_warning("[main] online turn flow setup failed")

	net.peer_left.connect(on_peer_left)
	net.session_ended.connect(on_session_ended)
	_m._signal_wiring.wire_state_updates()


func leave_to_lobby() -> void:
	if _m._online_leaving:
		return
	_m._online_leaving = true
	if _m._net != null:
		_m._net.leave_session()
	_m.get_tree().change_scene_to_file(LOBBY_SCENE)


func on_peer_left(reason: String) -> void:
	if _m._online_leaving or _m._peer_left_pending:
		return
	_m._peer_left_pending = true
	if is_instance_valid(_m._online_status):
		_m._online_status.show_banner("%s · 2 秒后返回大厅" % reason)
	_m._settings.set_lobby_button_disabled(true)
	await _m.get_tree().create_timer(2.0).timeout
	if not _m.is_inside_tree():
		return
	_m._return_to_lobby()


func on_session_ended() -> void:
	if _m._online_leaving or _m._peer_left_pending:
		return
	_m._return_to_lobby()
