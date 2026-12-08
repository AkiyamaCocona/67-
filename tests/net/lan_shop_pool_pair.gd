extends Node

## 局域网共享池刷新/锁定双进程验证：
##   host：开局 5 格 ink_blade、手动刷新 1 金、锁定、结束回合；
##   client：己方回合收到自己的 5 格（看不到房主 5 格），刷新 1 金、锁定、结束回合；
##   host 再回合：锁定格保留并自动解锁，池份数保持 21 - 5(host) - 5(client) = 11。
## 打印 LAN_SHOP_POOL_OK。

const DEFAULT_PORT := 27016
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
		var result: Dictionary = NetSession.host_lan(port, "共享池刷新同步测试房")
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "host failed")))
			return
		print("LAN_SHOP_POOL_HOST_READY port=%d" % port)
	else:
		await get_tree().create_timer(delay).timeout
		var result: Dictionary = NetSession.join_lan("127.0.0.1", port)
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "client failed")))
			return
		print("LAN_SHOP_POOL_CLIENT_JOINED")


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
		var enemy = state.get_player("enemy")
		if state.shop_pool == null or int(state.shop_pool.initial.get("ink_blade", 0)) != 21:
			_fail("host pool initial ink_blade != 21")
			return
		if int(state.shop_pool.initial.get("jade_spirit", 0)) != 18:
			_fail("host pool initial jade_spirit != 18")
			return
		if player.shop_slots.size() != 5 or _slot_piece(player, 0) != "ink_blade":
			_fail("host initial shop should be 5 ink_blade")
			return
		if int(state.shop_pool.remaining.get("ink_blade", -1)) != 16:
			_fail("host initial remaining != 16")
			return
		if not _all_empty(enemy.shop_slots):
			_fail("enemy shop should be empty before its turn")
			return
		if not _flow.request_refresh_shop():
			_fail("host refresh rejected")
			return
		if player.gold != 99:
			_fail("host refresh should cost 1 gold: %d" % player.gold)
			return
		if not _flow.request_set_shop_lock(true):
			_fail("host lock rejected")
			return
		if not player.shop_locked:
			_fail("host lock not applied")
			return
		print("LAN_SHOP_POOL_HOST_REFRESHED gold=%d" % player.gold)
		_flow._on_end_turn_pressed()
		_step = 1
		return

	if _step == 1:
		var enemy = state.get_player("enemy")
		if enemy.shop_slots.size() != 5:
			return
		if enemy.gold != 99:
			return
		if not enemy.shop_locked:
			return
		if state.active_side != "player":
			return
		var player = state.get_player("player")
		if player.shop_locked:
			_fail("host shop should auto-unlock at turn start")
			return
		if player.shop_slots.size() != 5 or _slot_piece(player, 0) != "ink_blade":
			_fail("host locked slots should be preserved")
			return
		if int(state.shop_pool.remaining.get("ink_blade", -1)) != 11:
			_fail("host locked shop should keep copies reserved: %d" % int(state.shop_pool.remaining.get("ink_blade", -1)))
			return
		_ok(state)


func _client_tick() -> void:
	var state = _flow.director.state
	if _step == 0:
		if state.active_side != "enemy":
			return
		var own = state.get_player("enemy")
		var opponent = state.get_player("player")
		if own.shop_slots.size() != 5:
			_fail("client should receive its own 5 shop slots")
			return
		if opponent.shop_slots.size() != 0:
			_fail("client must not see host shop slots")
			return
		if own.gold != 100:
			_fail("client turn-start gold should be 100: %d" % own.gold)
			return
		if not _flow.request_refresh_shop():
			_fail("client refresh rejected")
			return
		_step = 1
		return

	if _step == 1:
		var own = state.get_player("enemy")
		if own.gold != 99:
			return
		if own.shop_slots.size() != 5:
			_fail("client refresh should keep 5 slots")
			return
		if not _flow.request_set_shop_lock(true):
			_fail("client lock rejected")
			return
		print("LAN_SHOP_POOL_CLIENT_REFRESHED gold=%d" % own.gold)
		_step = 2
		return

	if _step == 2:
		var own = state.get_player("enemy")
		if not own.shop_locked:
			return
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


func _all_empty(slots: Array) -> bool:
	for slot in slots:
		if typeof(slot) == TYPE_DICTIONARY and not slot.is_empty():
			return false
	return true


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
	print("LAN_SHOP_POOL_READY role=%s local_side=%s" % [_role, str(NetSession.local_side)])


func _ok(state) -> void:
	if _done:
		return
	_done = true
	print("LAN_SHOP_POOL_OK role=%s active=%s remaining_ink=%d" % [
		_role,
		str(state.active_side),
		int(state.shop_pool.remaining.get("ink_blade", -1)) if state.shop_pool != null else -1,
	])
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
	printerr("LAN_SHOP_POOL_FAIL role=%s step=%d: %s" % [_role, _step, message])
	NetSession.leave_session()
	get_tree().quit(1)


func _read_arg(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback
