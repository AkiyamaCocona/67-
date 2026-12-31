extends Node

## 常驻 /root 的 UI 流程监控：打开 LAN 面板 → 建房/加入 → 自动开局 → 场景切换。
## 建房/加入前会像真实玩家一样在底部昵称框输入名字，并验证双方看到的昵称。

const HOST_NAME := "房主甲"
const CLIENT_NAME := "客机乙"

var role := "host"
var port := 27015
var delay := 1.5

var _elapsed := 0.0
var _stage := 0
var _match_seen := false
var _done := false


func _ready() -> void:
	NetSession.match_started.connect(_on_match_started)
	NetSession.net_error.connect(_on_net_error)
	NetSession.peer_left.connect(_on_peer_left)


func _process(delta: float) -> void:
	_elapsed += delta
	if _done:
		return
	if _elapsed > 18.0:
		_fail("timeout stage=%d" % _stage)
		return

	match _stage:
		0:
			if _elapsed >= 0.8:
				_stage = 1
		1:
			if role == "host":
				_open_host()
			else:
				if _elapsed >= delay:
					_open_client()
		2:
			if _match_seen:
				_stage = 3
				_elapsed = 0.0
		3:
			var current := get_tree().current_scene
			if current != null and current.name == "Main":
				_verify_main(current)
			# S18 加载页首次预载约 3.4s，放宽到 8s 避免环境抖动误判。
			elif _elapsed > 8.0:
				_fail("match scene did not load; current=%s" % (current.name if current else "<null>"))


func _verify_main(current: Node) -> void:
	if not current.has_method("is_online_match") or not current.is_online_match():
		_fail("main scene is not in online match mode")
		return
	var side := str(NetSession.local_side)
	var expected_side := "player" if role == "host" else "enemy"
	if side != expected_side:
		_fail("wrong local_side: %s (expected %s)" % [side, expected_side])
		return
	var board = current.get("_board")
	if board == null or not board.has_method("is_flipped"):
		_fail("main scene board missing")
		return
	var expected_flip := side == "enemy"
	if bool(board.is_flipped()) != expected_flip:
		_fail("board flip=%s, expected %s for side %s" % [str(board.is_flipped()), str(expected_flip), side])
		return
	var expected_local := HOST_NAME if role == "host" else CLIENT_NAME
	var expected_remote := CLIENT_NAME if role == "host" else HOST_NAME
	if str(NetSession.player_name) != expected_local:
		_fail("local nickname=%s (expected %s)" % [str(NetSession.player_name), expected_local])
		return
	if str(NetSession.remote_name) != expected_remote:
		_fail("remote nickname=%s (expected %s)" % [str(NetSession.remote_name), expected_remote])
		return
	_success(side)


func _type_profile_name(value: String) -> void:
	var lobby := get_tree().current_scene
	var footer = lobby.get("_footer") if lobby != null else null
	var edit = footer.get("_nickname_edit") if footer != null else null
	if edit == null:
		_fail("nickname edit missing")
		return
	# 测试不写 user://profile.cfg：断开失焦保存，只验证输入中的实时同步。
	var save_callable := Callable(footer, "_save_nickname")
	if edit.focus_exited.is_connected(save_callable):
		edit.focus_exited.disconnect(save_callable)
	edit.grab_focus()
	edit.text = ""
	await get_tree().process_frame
	for ch in value:
		var key := InputEventKey.new()
		key.pressed = true
		key.unicode = ch.unicode_at(0)
		Input.parse_input_event(key)
		await get_tree().process_frame
	if str(edit.text) != value:
		_fail("nickname input=%s (expected %s)" % [str(edit.text), value])


func _open_host() -> void:
	_stage = 2
	var lobby := get_tree().current_scene
	if lobby == null or not lobby.has_method("_quick_lan_host"):
		_fail("lobby scene missing")
		return
	await _type_profile_name(HOST_NAME)
	if _done:
		return
	lobby._quick_lan_host()
	await get_tree().create_timer(0.35).timeout
	print("UI_PAIR_HOST_CREATED")


func _open_client() -> void:
	_stage = 2
	var lobby := get_tree().current_scene
	if lobby == null or not lobby.has_method("_quick_lan_join"):
		_fail("lobby scene missing")
		return
	await _type_profile_name(CLIENT_NAME)
	if _done:
		return
	lobby._quick_lan_join()
	await get_tree().create_timer(0.35).timeout
	print("UI_PAIR_CLIENT_JOINED")


func _on_match_started(_info: Dictionary) -> void:
	_match_seen = true


func _on_net_error(_code: int, message: String) -> void:
	# 同机双实例时发现端口 27016 可能被占用；手动 IP 加入不受影响。
	if message.begins_with("无法监听"):
		return
	if not _done and _stage >= 2:
		_fail(message)


func _on_peer_left(reason: String) -> void:
	if _done or _match_seen:
		return
	_fail(reason)


func _success(side: String) -> void:
	_done = true
	print("UI_PAIR_OK role=%s scene=%s side=%s flip=%s match=%s" % [
		role,
		get_tree().current_scene.name,
		side,
		str(get_tree().current_scene.get("_board").is_flipped()),
		str(NetSession.match_id),
	])
	await get_tree().create_timer(0.8).timeout
	NetSession.leave_session()
	get_tree().quit(0)


func _fail(message: String) -> void:
	if _done:
		return
	_done = true
	printerr("UI_PAIR_FAIL role=%s: %s" % [role, message])
	NetSession.leave_session()
	get_tree().quit(1)
