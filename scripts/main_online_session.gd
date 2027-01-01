extends RefCounted

## 联机入口：建立 OnlineTurnFlow、在线状态条、侧名与断线返回大厅。
## 由 main.gd 持有；会话节点与对局状态都借用它。

const ONLINE_STATUS_SCRIPT := preload("res://scenes/match/online_match_status.gd")
const ONLINE_TURN_FLOW_SCRIPT := preload("res://scripts/match/online_turn_flow.gd")
const LOADING_OVERLAY_SCRIPT := preload("res://scripts/ui/match_loading_overlay.gd")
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
	var tree = _m.get_tree()
	if tree == null:
		return
	# 先取消任何加载中的加载层，避免它随后把 current_scene 写回旧 Main 与新大厅竞争。
	LOADING_OVERLAY_SCRIPT.cancel_active(tree, "leave_to_lobby")
	if _m._net != null:
		_m._net.leave_session()
	tree.change_scene_to_file(LOBBY_SCENE)


## 场景仍有效且未被加载层丢弃（丢弃时 process_mode 置 DISABLED，本帧信号回调不再触发离开流程）。
func _session_alive() -> bool:
	return is_instance_valid(_m) and _m.is_inside_tree() and _m.can_process()


func on_peer_left(reason: String) -> void:
	# 存活短路必须在最前：2 秒定时器窗口内玩家可能已 F10 返回大厅并释放 main，
	# 且 net 为长生命周期节点，其信号在 main 释放后仍可能触发本槽；
	# 先读 _m._online_leaving / _m._peer_left_pending 会打到已释放实例报 SCRIPT ERROR。
	if not _session_alive() or _m._online_leaving or _m._peer_left_pending:
		return
	_m._peer_left_pending = true
	if is_instance_valid(_m._online_status):
		_m._online_status.show_banner("%s · 2 秒后返回大厅" % reason)
	_m._settings.set_lobby_button_disabled(true)
	await _m.get_tree().create_timer(2.0).timeout
	# await 恢复后场景可能已切换：这里必须再次检查（定时器不随 main 释放）。
	if not _session_alive():
		return
	_m._return_to_lobby()


func on_session_ended() -> void:
	# 同理：先做 freed/在树/可处理检查，再读 main 上的离开标记。
	if not _session_alive() or _m._online_leaving or _m._peer_left_pending:
		return
	_m._return_to_lobby()
