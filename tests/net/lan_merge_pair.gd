extends Node

## 局域网三合一 / 待放置落点 双进程验证：
##   host：给客机预置 2 枚 1★ ink_blade、满备战席、商店 1 枚 ink_blade；
##   client：买第三枚 → 房主合成 2★ 并进入 pending；
##   client：发 place_merged_piece → 房主放到指定格 → 客机快照看到 2★。
## 打印 LAN_MERGE_OK。

const DEFAULT_PORT := 27018
const TIMEOUT := 35.0
const FLOW_SCRIPT := preload("res://scripts/match/online_turn_flow.gd")
const BATTLE_UNIT_SCRIPT := preload("res://core/model/battle_unit.gd")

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
		var result: Dictionary = NetSession.host_lan(port, "三合一同步测试房")
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "host failed")))
			return
		print("LAN_MERGE_HOST_READY port=%d" % port)
	else:
		await get_tree().create_timer(delay).timeout
		var result: Dictionary = NetSession.join_lan("127.0.0.1", port)
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "client failed")))
			return
		print("LAN_MERGE_CLIENT_JOINED")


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
		# 测试预设了商店格（1 枚 ink_blade）；关闭回合开始自动刷新，避免换手时
		# refresh_turn_start 重抽商店格导致客机买不到预设棋子（确定性夹具，同 lan_sell_pair）。
		_flow.director.shop_pool["auto_refresh_on_turn_start"] = false
		var enemy = state.get_player("enemy")
		enemy.gold = 100
		enemy.shop_locked = false
		enemy.ensure_bench()
		for i in enemy.bench.size():
			enemy.set_bench_piece(i, "jade_spirit", 1)
		var pieces: Dictionary = _flow.director.pieces
		for i in 2:
			var cell := Vector2i(i, 0)
			var unit_id := "enemy_ink_blade_seed_%d" % i
			var unit = BATTLE_UNIT_SCRIPT.new()
			unit.setup_from_data(unit_id, "ink_blade", pieces["ink_blade"], "enemy", cell)
			enemy.add_unit(unit)
			if not state.board.place(unit_id, cell):
				_fail("could not seed enemy ink_blade at %s" % str(cell))
				return
		enemy.shop_owned["ink_blade"] = 2
		enemy.shop_slots = [
			{"piece_id": "ink_blade", "star": 1},
			{}, {}, {}, {},
		]
		_flow._broadcast_snapshot()
		print("LAN_MERGE_HOST_SEEDED")
		_flow._on_end_turn_pressed()
		_step = 1
		return

	if _step == 1:
		if state.active_side != "player":
			return
		var unit = state.find_unit(state.board.unit_at(Vector2i(3, 0)))
		if unit == null:
			return
		if int(unit.star) != 2:
			_fail("host sees star %d instead of 2" % int(unit.star))
			return
		if state.is_pending_merge():
			_fail("host still has pending merge")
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
		if state.board.unit_at(Vector2i(0, 0)) == "" or state.board.unit_at(Vector2i(1, 0)) == "":
			return
		if not _flow.request_buy_piece(0, {"kind": "board", "cell": Vector2i(2, 0)}):
			_fail("client merge buy command rejected locally")
			return
		_step = 1
		return

	if _step == 1:
		if _flow.is_pending() or not state.is_pending_merge():
			return
		if str(state.pending_merge.get("piece_id", "")) != "ink_blade":
			_fail("pending piece is not ink_blade")
			return
		if int(state.pending_merge.get("star", 0)) != 2:
			_fail("pending star is not 2")
			return
		if not _flow.request_place_merged_piece(Vector2i(3, 0)):
			_fail("client place_merged_piece command rejected locally")
			return
		print("LAN_MERGE_CLIENT_PENDING")
		_step = 2
		return

	if _step == 2:
		if _flow.is_pending() or state.is_pending_merge():
			return
		var unit = state.find_unit(state.board.unit_at(Vector2i(3, 0)))
		if unit == null:
			return
		if int(unit.star) != 2 or int(unit.max_hp) != 140 or int(unit.atk) != 24:
			_fail("client snapshot unit is not 2★ with 2x stats")
			return
		if not unit.entered_board_this_turn:
			_fail("placed merged unit should be summoning sick")
			return
		print("LAN_MERGE_CLIENT_PLACED")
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
	print("LAN_MERGE_READY role=%s local_side=%s" % [_role, str(NetSession.local_side)])


func _ok(state) -> void:
	if _done:
		return
	_done = true
	print("LAN_MERGE_OK role=%s active=%s" % [_role, str(state.active_side)])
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
	printerr("LAN_MERGE_FAIL role=%s step=%d: %s" % [_role, _step, message])
	NetSession.leave_session()
	get_tree().quit(1)


func _read_arg(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback
