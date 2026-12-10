extends Node

## 局域网宝箱奖励双进程验证：
##   host：给客机（enemy）备战席放 1 枚 2★ 玉灵，然后结束回合。
##   client：把 2★ 部署到棋盘 → 获得宝箱 → 右键打开 → 1 选 1 → 宝箱格变成 1★ 玉灵。
## 打印 LAN_CHEST_OK。

const DEFAULT_PORT := 27019
const TIMEOUT := 40.0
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
		var result: Dictionary = NetSession.host_lan(port, "宝箱奖励联机测试")
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "host failed")))
			return
		print("LAN_CHEST_HOST_READY port=%d" % port)
	else:
		await get_tree().create_timer(delay).timeout
		var result: Dictionary = NetSession.join_lan("127.0.0.1", port)
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "client failed")))
			return
		print("LAN_CHEST_CLIENT_JOINED")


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
		var enemy = state.get_player("enemy")
		enemy.gold = 100
		enemy.shop_level = 1
		enemy.ensure_bench()
		for i in enemy.bench.size():
			enemy.set_bench_piece(i, "")
		enemy.set_bench_piece(0, "jade_spirit", 2)
		_flow._broadcast_snapshot()
		print("LAN_CHEST_HOST_SEEDED")
		_flow._on_end_turn_pressed()
		_step = 1
		return

	if _step == 1:
		if state.active_side != "enemy" or state.is_pending_merge():
			return
		var enemy = state.get_player("enemy")
		if not enemy.bench_is_chest(0):
			return
		if enemy.bench_chest_rarity(0) != 2:
			_fail("host chest rarity is %d instead of 2" % enemy.bench_chest_rarity(0))
			return
		_step = 2
		return

	if _step == 2:
		var opening = state.get_player("enemy")
		if state.is_pending_chest():
			if opening.bench_chest_choices(0).is_empty():
				return
			_step = 3
			return
		# 客机可能很快选完；已经变成奖励也直接进入最终校验。
		if not opening.bench_is_chest(0) and opening.bench_piece(0) == "jade_spirit":
			_step = 3
		return

	if _step == 3:
		if state.is_pending_chest():
			return
		var reward = state.get_player("enemy")
		if reward.bench_is_chest(0):
			return
		if reward.bench_piece(0) != "jade_spirit" or reward.bench_star(0) != 1:
			_fail("host reward is not a 1-star jade_spirit")
			return
		_ok(state)


func _client_tick() -> void:
	var state = _flow.director.state
	if _step == 0:
		if state.active_side != "enemy" or state.is_pending_merge():
			return
		var own = state.get_player("enemy")
		if own == null or own.bench_piece(0) != "jade_spirit" or own.bench_star(0) != 2:
			return
		if not _flow.request_deploy_piece(0, Vector2i(0, 1)):
			_fail("client deploy command rejected locally")
			return
		print("LAN_CHEST_CLIENT_DEPLOYED")
		_step = 1
		return

	if _step == 1:
		if _flow.is_pending():
			return
		var own = state.get_player("enemy")
		if own == null or not own.bench_is_chest(0):
			return
		if own.bench_chest_rarity(0) != 2:
			_fail("client chest rarity is %d instead of 2" % own.bench_chest_rarity(0))
			return
		if not _flow.request_open_chest(0):
			_fail("client open_chest command rejected locally")
			return
		print("LAN_CHEST_CLIENT_OPEN")
		_step = 2
		return

	if _step == 2:
		if _flow.is_pending() or not state.is_pending_chest():
			return
		var own = state.get_player("enemy")
		var choices = own.bench_chest_choices(0)
		if choices.is_empty():
			_fail("client sees no chest choices")
			return
		if str(choices[0]) != "jade_spirit":
			_fail("unexpected chest choice %s" % str(choices[0]))
			return
		if not _flow.request_choose_chest_reward(0, 0):
			_fail("client choose_chest_reward command rejected locally")
			return
		print("LAN_CHEST_CLIENT_CHOOSE")
		_step = 3
		return

	if _step == 3:
		if _flow.is_pending() or state.is_pending_chest():
			return
		var own = state.get_player("enemy")
		if own.bench_is_chest(0):
			_fail("client chest was not replaced by reward")
			return
		if own.bench_piece(0) != "jade_spirit" or own.bench_star(0) != 1:
			_fail("client reward is not a 1-star jade_spirit")
			return
		_ok(state)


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
	print("LAN_CHEST_READY role=%s local_side=%s" % [_role, str(NetSession.local_side)])


func _ok(state) -> void:
	if _done:
		return
	_done = true
	print("LAN_CHEST_OK role=%s active=%s" % [_role, str(state.active_side)])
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
	printerr("LAN_CHEST_FAIL role=%s step=%d: %s" % [_role, _step, message])
	NetSession.leave_session()
	get_tree().quit(1)


func _read_arg(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback
