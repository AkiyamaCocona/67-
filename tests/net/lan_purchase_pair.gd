extends Node

## 局域网 购买 / 备战席 / 部署 双进程验证：
##   host：买 1 枚到棋盘、1 枚到备战席，然后结束回合；
##   client：在自己的回合用 buy_piece 命令买 1 枚到棋盘、1 枚到备战席；
##   host：确认客机单位的棋子、坐标和备战席都按命令落地。
## 打印 LAN_PURCHASE_OK。

const DEFAULT_PORT := 27017
const TIMEOUT := 30.0
const FLOW_SCRIPT := preload("res://scripts/match/online_turn_flow.gd")

var _role := "host"
var _elapsed := 0.0
var _since_start := 0.0
var _step := 0
var _done := false
var _flow = null


func _ready() -> void:
	_role = _read_arg("--role", "host")
	var port := int(_read_arg("--port", str(DEFAULT_PORT)))
	var delay := float(_read_arg("--delay", "1.0"))
	NetSession.match_started.connect(_on_match_started)
	NetSession.net_error.connect(_on_net_error)
	NetSession.peer_left.connect(_on_peer_left)

	if _role == "host":
		var result: Dictionary = NetSession.host_lan(port, "购买部署同步测试房")
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "host failed")))
			return
		print("LAN_PURCHASE_HOST_READY port=%d" % port)
	else:
		await get_tree().create_timer(delay).timeout
		var result: Dictionary = NetSession.join_lan("127.0.0.1", port)
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "client failed")))
			return
		print("LAN_PURCHASE_CLIENT_JOINED")


func _process(delta: float) -> void:
	if _done:
		return
	_elapsed += delta
	if _elapsed > TIMEOUT:
		_fail("timeout at step %d" % _step)
		return
	if _flow == null or _flow.director == null or _flow.director.state == null:
		return
	_since_start += delta
	if _role == "host":
		_host_tick()
	else:
		_client_tick()


func _host_tick() -> void:
	var state = _flow.director.state
	if _step == 0:
		if _since_start < 1.0:
			return
		var player = state.get_player("player")
		if _slot_piece(player, 0) != "ink_blade":
			_fail("host shop slot 0 should be ink_blade")
			return
		if not _flow.request_buy_piece(0, {"kind": "board", "cell": Vector2i(1, 7)}):
			_fail("host buy-to-board rejected")
			return
		if int(player.gold) != 97:
			_fail("host board purchase should cost 3 gold: %d" % int(player.gold))
			return
		if state.board.unit_at(Vector2i(1, 7)) == "":
			_fail("host unit did not land on (1,7)")
			return
		if not _flow.request_buy_piece(1, {"kind": "bench", "index": 0}):
			_fail("host buy-to-bench rejected")
			return
		if player.bench_piece(0) != "ink_blade":
			_fail("host bench slot 0 did not receive ink_blade")
			return
		print("LAN_PURCHASE_HOST_BOUGHT gold=%d" % int(player.gold))
		_flow._on_end_turn_pressed()
		_step = 1
		return

	if _step == 1:
		if state.active_side != "player":
			return
		var enemy = state.get_player("enemy")
		if enemy.bench_piece(0) != "ink_blade":
			return
		if state.board.unit_at(Vector2i(1, 0)) == "":
			_fail("client board unit never reached (1,0)")
			return
		_ok(state)


func _client_tick() -> void:
	var state = _flow.director.state
	if _step == 0:
		if state.active_side != "enemy":
			return
		var own = state.get_player("enemy")
		if own.shop_slots.size() != 5:
			return
		if _slot_piece(own, 0) != "ink_blade":
			return
		if not _flow.request_buy_piece(0, {"kind": "board", "cell": Vector2i(1, 0)}):
			_fail("client buy-to-board command rejected locally")
			return
		_step = 1
		return

	if _step == 1:
		if _flow.is_pending():
			return
		var own = state.get_player("enemy")
		if state.board.unit_at(Vector2i(1, 0)) == "":
			return
		if int(own.gold) != 97:
			_fail("client snapshot gold should be 97: %d" % int(own.gold))
			return
		if not _flow.request_buy_piece(1, {"kind": "bench", "index": 0}):
			_fail("client buy-to-bench command rejected locally")
			return
		_step = 2
		return

	if _step == 2:
		if _flow.is_pending():
			return
		var own = state.get_player("enemy")
		if own.bench_piece(0) != "ink_blade":
			return
		print("LAN_PURCHASE_CLIENT_BOUGHT gold=%d" % int(own.gold))
		_flow._on_end_turn_pressed()
		_step = 3
		return

	if _step == 3:
		_ok(state)


func _slot_piece(player, index: int) -> String:
	if player == null or index < 0 or index >= player.shop_slots.size():
		return ""
	var slot = player.shop_slots[index]
	if typeof(slot) != TYPE_DICTIONARY:
		return ""
	return str(slot.get("piece_id", ""))


func _on_match_started(_info: Dictionary) -> void:
	if _flow != null:
		return
	_since_start = 0.0
	_flow = FLOW_SCRIPT.new()
	_flow.name = "OnlineTurnFlow"
	add_child(_flow)
	if not _flow.setup(null):
		_fail("online turn flow setup failed")
		return
	print("LAN_PURCHASE_READY role=%s local_side=%s" % [_role, str(NetSession.local_side)])


func _ok(state) -> void:
	if _done:
		return
	_done = true
	print("LAN_PURCHASE_OK role=%s active=%s" % [_role, str(state.active_side)])
	await get_tree().create_timer(0.5).timeout
	NetSession.leave_session()
	get_tree().quit(0)


func _on_net_error(_code: int, message: String) -> void:
	if not _done:
		_fail(message)


func _on_peer_left(reason: String) -> void:
	if _done:
		return
	_fail(reason)


func _fail(message: String) -> void:
	if _done:
		return
	_done = true
	printerr("LAN_PURCHASE_FAIL role=%s step=%d: %s" % [_role, _step, message])
	NetSession.leave_session()
	get_tree().quit(1)


func _read_arg(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback
