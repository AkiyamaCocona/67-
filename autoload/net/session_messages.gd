extends RefCounted

## 协议消息处理：握手、大厅同步、准备、开始、错误、离开。
## RPC 入口仍在 NetSession；这里只做业务分支，便于拆分和测试。

const Protocol := preload("res://core/net/net_protocol.gd")
const NetUtils := preload("res://autoload/net/net_utils.gd")
const LanBackend := preload("res://autoload/net/lan_backend.gd")
const MatchSnapshot := preload("res://core/net/match_snapshot.gd")

var session = null


func setup(owner) -> void:
	session = owner


func handle(sender: int, data: PackedByteArray) -> void:
	var result := Protocol.unpack_message(data)
	if not bool(result.get("ok", false)):
		_handle_bad_packet(sender, result)
		return

	match int(result.get("type", 0)):
		Protocol.Message.HELLO:
			_on_hello(sender, result.get("body", {}))
		Protocol.Message.WELCOME:
			_on_welcome(result.get("body", {}))
		Protocol.Message.LOBBY_STATE:
			_on_lobby_state(result.get("body", {}))
		Protocol.Message.READY:
			_on_ready(sender, result.get("body", {}))
		Protocol.Message.START:
			_on_start(result.get("body", {}))
		Protocol.Message.ERROR:
			_on_remote_error(result.get("body", {}))
		Protocol.Message.LEAVE:
			_on_leave(sender)
		Protocol.Message.MATCH_COMMAND:
			_on_match_command(sender, result.get("body", {}))
		Protocol.Message.MATCH_SNAPSHOT:
			_on_match_snapshot(result.get("body", {}))
		Protocol.Message.REMATCH:
			_on_rematch(sender, result.get("body", {}))
		Protocol.Message.PING:
			session._send_to_peer(sender, Protocol.Message.PONG, {})
		Protocol.Message.PONG:
			pass
		_:
			session._send_to_peer(sender, Protocol.Message.ERROR, {
				"code": Protocol.ErrorCode.INVALID_MESSAGE,
				"message": "未知消息类型",
			})


func _handle_bad_packet(sender: int, result: Dictionary) -> void:
	var message := str(result.get("message", "协议错误"))
	if session.role == session.Role.HOST and sender > 0:
		session._send_to_peer(sender, Protocol.Message.ERROR, {
			"code": int(result.get("code", Protocol.ErrorCode.PROTOCOL_ERROR)),
			"message": message,
		})
		session._disconnect_later(sender)
	else:
		session.net_error.emit(int(result.get("code", Protocol.ErrorCode.PROTOCOL_ERROR)), message)


func _on_hello(sender: int, body: Dictionary) -> void:
	if session.role != session.Role.HOST or sender <= 0:
		return
	if session.match_running:
		session._reject_peer(sender, Protocol.ErrorCode.ROOM_FULL, "对局已经开始")
		return
	if int(body.get("protocol", 0)) != Protocol.VERSION:
		session._reject_peer(sender, Protocol.ErrorCode.VERSION_MISMATCH, "协议版本不一致")
		return
	# 双保险 ②：握手校验 mode_tag，防止手动 IP 直连串房；缺字段兼容经典标记。
	var guest_mode_tag := str(body.get("mode_tag", LanBackend.STANDARD_MODE_TAG))
	if guest_mode_tag != session.lan_mode_tag:
		session._reject_peer(sender, Protocol.ErrorCode.CONTENT_MISMATCH, "联机模式不一致")
		return
	if str(body.get("content_hash", "")) != NetUtils.content_hash(session):
		session._reject_peer(sender, Protocol.ErrorCode.CONTENT_MISMATCH, "玩法数据不一致")
		return

	var guest_name := NetUtils.sanitize_name(str(body.get("player_name", "棋手")))
	if guest_name == "":
		guest_name = "客机"
	var added: Dictionary = session.lobby_state.add_player(sender, guest_name, false)
	if not bool(added.get("ok", false)):
		session._reject_peer(sender, int(added.get("code", Protocol.ErrorCode.ROOM_FULL)), "房间已满")
		return

	session._pending_peer = 0
	session._handshake_timeout = 0.0
	session.remote_name = guest_name
	session._send_to_peer(sender, Protocol.Message.WELCOME, {
		"side": "enemy",
		"match_id": session.match_id,
		"seed": session.match_seed,
		"host_name": session.player_name,
		"room_name": session.room_name,
		"protocol": Protocol.VERSION,
		"content_hash": NetUtils.content_hash(session),
		"mode_tag": session.lan_mode_tag,
		"economy_id": session.active_economy_id,
	})
	session._broadcast_lobby()
	session.lan_flow.refresh_broadcast()

	if session.mode == session.Mode.LAN and session.lobby_state.is_full():
		session._start_match()


func _on_welcome(body: Dictionary) -> void:
	if session.role != session.Role.CLIENT:
		return
	session.local_side = str(body.get("side", "enemy"))
	if session.local_side != "player" and session.local_side != "enemy":
		session.local_side = "enemy"
	session.remote_side = "player" if session.local_side == "enemy" else "enemy"
	session.match_id = str(body.get("match_id", ""))
	session.match_seed = int(body.get("seed", 0))
	session.room_name = str(body.get("room_name", session.room_name))
	session.remote_name = NetUtils.sanitize_name(str(body.get("host_name", "房主")))
	session.lan_mode_tag = str(body.get("mode_tag", LanBackend.STANDARD_MODE_TAG))
	session.active_economy_id = str(body.get("economy_id", ""))
	session.lan_flow.join_timeout = 0.0

	session.lobby_state.setup_host(1, session.remote_name)
	if session.multiplayer != null:
		session.lobby_state.add_player(
			session.multiplayer.get_unique_id(), session.player_name, false
		)
	session._emit_lobby()


func _on_lobby_state(body: Dictionary) -> void:
	if session.role != session.Role.CLIENT:
		return
	session.lobby_state.apply_dict(body)
	var host: Dictionary = session.lobby_state.get_host()
	if not host.is_empty():
		session.remote_name = str(host.get("name", session.remote_name))
	session._emit_lobby()


func _on_ready(sender: int, body: Dictionary) -> void:
	if session.role != session.Role.HOST or not session.lobby_state.has_player(sender):
		return
	session.lobby_state.set_ready(sender, bool(body.get("ready", false)))
	session._broadcast_lobby()


func _on_start(body: Dictionary) -> void:
	if session.role != session.Role.CLIENT:
		return
	session.match_id = str(body.get("match_id", session.match_id))
	session.match_seed = int(body.get("seed", session.match_seed))
	session.lan_mode_tag = str(body.get("mode_tag", session.lan_mode_tag))
	session.active_economy_id = str(body.get("economy_id", session.active_economy_id))
	session.match_running = true
	session.match_started.emit(session._match_info())


## 只有房主处理；v1 固定房主=player、客机=enemy（0009）。
func _on_match_command(sender: int, body: Dictionary) -> void:
	if session.role != session.Role.HOST or not session.match_running:
		return
	if sender <= 0 or not session.lobby_state.has_player(sender):
		return

	var guest: Dictionary = {}
	for member in session.lobby_state.players:
		if int(member.get("id", 0)) == sender:
			guest = member
			break
	if guest.is_empty() or bool(guest.get("is_host", false)):
		return

	var payload = body.get("payload", {})
	if typeof(payload) != TYPE_DICTIONARY:
		payload = {}
	session.match_command_received.emit("enemy", str(body.get("command", "")), payload)


func _on_match_snapshot(body: Dictionary) -> void:
	if session.role != session.Role.CLIENT or not session.match_running:
		return
	var snapshot: Dictionary = body.get("snapshot", {})
	if not MatchSnapshot.is_valid(snapshot):
		push_warning("[NetSession] rejected invalid match snapshot")
		return
	session.last_match_snapshot = snapshot.duplicate(true)
	session.match_snapshot_received.emit(session.last_match_snapshot)


## 重赛只在对局已结束后由业务层处理；这里只做方向/类型校验。
func _on_rematch(sender: int, body: Dictionary) -> void:
	if not session.match_running:
		return
	var action := str(body.get("action", ""))
	if session.role == session.Role.HOST:
		if sender <= 0 or not session.lobby_state.has_player(sender):
			return
		if action != "request":
			return
		session.rematch_message_received.emit({"action": "request"})
		return

	if session.role != session.Role.CLIENT:
		return
	if action == "status":
		var host_want = body.get("host_want", null)
		var guest_want = body.get("guest_want", null)
		if typeof(host_want) != TYPE_BOOL or typeof(guest_want) != TYPE_BOOL:
			return
		session.rematch_message_received.emit({
			"action": "status",
			"host_want": bool(host_want),
			"guest_want": bool(guest_want),
		})
	elif action == "start":
		var seed_value = body.get("seed", null)
		if typeof(seed_value) != TYPE_INT and typeof(seed_value) != TYPE_FLOAT:
			return
		session.rematch_message_received.emit({
			"action": "start",
			"seed": int(seed_value),
		})


func _on_remote_error(body: Dictionary) -> void:
	if session.role != session.Role.CLIENT:
		return
	session.net_error.emit(
		int(body.get("code", Protocol.ErrorCode.UNKNOWN)),
		str(body.get("message", "联机错误"))
	)
	session._teardown_session()


func _on_leave(sender: int) -> void:
	if session.role != session.Role.HOST or not session.lobby_state.has_player(sender):
		return
	var was_running: bool = session.match_running
	session.lobby_state.remove_player(sender)
	session.remote_name = ""
	session.match_running = false
	session._emit_lobby()
	session.lan_flow.refresh_broadcast()
	session.peer_left.emit("对手已离开，对局中断" if was_running else "对手已离开")
	session._teardown_session()
