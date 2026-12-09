extends Node

## 局域网出售双进程验证：
##   host：预置双方各 1 枚棋盘棋子 + 1 枚备战席棋子；
##   host：先卖自己的棋盘/备战席棋子，确认 +1 金、返池、英雄拒绝；
##   client：在自己的回合用 sell_unit / sell_bench 命令卖自己的棋子；
##   host：确认客机棋子/备战席消失、金币 +2、份数已返还。
## 打印 LAN_SELL_OK。

const DEFAULT_PORT := 27019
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
		var result: Dictionary = NetSession.host_lan(port, "出售同步测试房")
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "host failed")))
			return
		print("LAN_SELL_HOST_READY port=%d" % port)
	else:
		await get_tree().create_timer(delay).timeout
		var result: Dictionary = NetSession.join_lan("127.0.0.1", port)
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "client failed")))
			return
		print("LAN_SELL_CLIENT_JOINED")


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
		# 测试固定池账，关闭回合开始自动刷新，清空双方商店格。
		_flow.director.shop_pool["auto_refresh_on_turn_start"] = false
		var player = state.get_player("player")
		var enemy = state.get_player("enemy")
		player.gold = 30
		enemy.gold = 30
		player.shop_slots = [{}, {}, {}, {}, {}]
		enemy.shop_slots = [{}, {}, {}, {}, {}]
		player.shop_locked = false
		enemy.shop_locked = false
		player.shop_owned["ink_blade"] = 2
		enemy.shop_owned["ink_blade"] = 2
		state.shop_pool.remaining["ink_blade"] = 17
		player.ensure_bench()
		enemy.ensure_bench()
		player.set_bench_piece(0, "ink_blade", 1)
		enemy.set_bench_piece(0, "ink_blade", 1)
		_seed_unit(state, "player", Vector2i(1, 7), "player_ink_blade_seed")
		_seed_unit(state, "enemy", Vector2i(1, 0), "enemy_ink_blade_seed")
		_flow._broadcast_snapshot()
		print("LAN_SELL_HOST_SEEDED")

		if not _flow.request_sell_unit("player_ink_blade_seed"):
			_fail("host sell_unit rejected")
			return
		if int(player.gold) != 31:
			_fail("host board sale should add 1 gold: %d" % int(player.gold))
			return
		if state.board.unit_at(Vector2i(1, 7)) != "":
			_fail("host sold board unit is still on the board")
			return
		if int(state.shop_pool.remaining.get("ink_blade", 0)) != 18:
			_fail("host board sale did not return one copy: %d" %
				int(state.shop_pool.remaining.get("ink_blade", 0)))
			return

		if not _flow.request_sell_bench(0):
			_fail("host sell_bench rejected")
			return
		if int(player.gold) != 32:
			_fail("host bench sale should add 1 gold: %d" % int(player.gold))
			return
		if player.bench_piece(0) != "":
			_fail("host sold bench piece is still in the bench")
			return
		if int(state.shop_pool.remaining.get("ink_blade", 0)) != 19:
			_fail("host bench sale did not return one copy: %d" %
				int(state.shop_pool.remaining.get("ink_blade", 0)))
			return

		var hero = state.get_hero("player")
		if hero == null:
			_fail("host hero missing")
			return
		if _flow.request_sell_unit(hero.battle_unit_id):
			_fail("host hero sale should be rejected")
			return
		if state.get_hero("player") == null:
			_fail("host hero disappeared after rejected sale")
			return
		print("LAN_SELL_HOST_SOLD gold=%d remaining=%d" % [
			int(player.gold), int(state.shop_pool.remaining.get("ink_blade", 0))
		])
		_flow._on_end_turn_pressed()
		_step = 1
		return

	if _step == 1:
		if state.active_side != "player":
			return
		var enemy = state.get_player("enemy")
		if state.board.unit_at(Vector2i(1, 0)) != "":
			_fail("client sold board unit never disappeared")
			return
		if enemy.bench_piece(0) != "":
			_fail("client sold bench piece never disappeared")
			return
		if int(enemy.gold) != 102:
			_fail("client should own 102 gold after two sales: %d" % int(enemy.gold))
			return
		if int(state.shop_pool.remaining.get("ink_blade", 0)) != 21:
			_fail("client sales did not return both copies: %d" %
				int(state.shop_pool.remaining.get("ink_blade", 0)))
			return
		_ok(state)


func _client_tick() -> void:
	var state = _flow.director.state
	if _step == 0:
		if state.active_side != "enemy":
			return
		var own = state.get_player("enemy")
		if state.board.unit_at(Vector2i(1, 0)) == "":
			return
		if own.bench_piece(0) != "ink_blade":
			return
		if int(own.gold) != 100:
			return
		if not _flow.request_sell_unit("enemy_ink_blade_seed"):
			_fail("client sell_unit command rejected locally")
			return
		_step = 1
		return

	if _step == 1:
		if _flow.is_pending():
			return
		var own = state.get_player("enemy")
		if state.board.unit_at(Vector2i(1, 0)) != "":
			return
		if int(own.gold) != 101:
			_fail("client snapshot gold should be 101: %d" % int(own.gold))
			return
		if not _flow.request_sell_bench(0):
			_fail("client sell_bench command rejected locally")
			return
		_step = 2
		return

	if _step == 2:
		if _flow.is_pending():
			return
		var own = state.get_player("enemy")
		if own.bench_piece(0) != "":
			return
		if int(own.gold) != 102:
			_fail("client snapshot gold should be 102: %d" % int(own.gold))
			return
		print("LAN_SELL_CLIENT_SOLD gold=%d" % int(own.gold))
		_flow._on_end_turn_pressed()
		_step = 3
		return

	if _step == 3:
		if state.active_side != "player":
			return
		_ok(state)


func _seed_unit(state, side: String, cell: Vector2i, unit_id: String) -> void:
	var pieces: Dictionary = _flow.director.pieces
	var unit = BATTLE_UNIT_SCRIPT.new()
	unit.setup_from_data(unit_id, "ink_blade", pieces["ink_blade"], side, cell)
	state.get_player(side).add_unit(unit)
	if not state.board.place(unit_id, cell):
		_fail("could not seed %s at %s" % [side, str(cell)])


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
	print("LAN_SELL_READY role=%s local_side=%s" % [_role, str(NetSession.local_side)])


func _ok(state) -> void:
	if _done:
		return
	_done = true
	print("LAN_SELL_OK role=%s active=%s" % [_role, str(state.active_side)])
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
	printerr("LAN_SELL_FAIL role=%s step=%d: %s" % [_role, _step, message])
	NetSession.leave_session()
	get_tree().quit(1)


func _read_arg(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback
