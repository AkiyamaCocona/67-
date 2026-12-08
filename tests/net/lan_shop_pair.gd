extends Node

## 局域网商店升级双进程验证：
##   godot --headless --path . res://tests/net/lan_shop_pair.tscn -- --role=host
##   godot --headless --path . res://tests/net/lan_shop_pair.tscn -- --role=client --delay=1.0
## 期望：房主升级 1→2 星并结束回合；客机在己方回合升级 1→2 星；
## 双方快照都有 shop_level / shop_upgrade_discount，且房主回合结束折扣已生效。
## 打印 LAN_SHOP_OK。

const DEFAULT_PORT := 27015
const TIMEOUT := 25.0
const FLOW_SCRIPT := preload("res://scripts/match/online_turn_flow.gd")

var _role := "host"
var _elapsed := 0.0
var _since_start := 0.0
var _done := false
var _flow = null

var _host_upgraded := false
var _host_ended := false
var _host_end_wait := 0.0
var _client_upgraded := false
var _finish_wait := 0.0


func _ready() -> void:
	_role = _read_arg("--role", "host")
	var port := int(_read_arg("--port", str(DEFAULT_PORT)))
	var delay := float(_read_arg("--delay", "1.0"))
	NetSession.match_started.connect(_on_match_started)
	NetSession.net_error.connect(_on_net_error)
	NetSession.peer_left.connect(_on_peer_left)

	if _role == "host":
		var result: Dictionary = NetSession.host_lan(port, "商店升级同步测试房")
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "host failed")))
			return
		print("LAN_SHOP_HOST_READY port=%d" % port)
	else:
		await get_tree().create_timer(delay).timeout
		var result: Dictionary = NetSession.join_lan("127.0.0.1", port)
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "client failed")))
			return
		print("LAN_SHOP_CLIENT_JOINED")


func _process(delta: float) -> void:
	if _done:
		return
	_elapsed += delta
	if _elapsed > TIMEOUT:
		_fail("timeout")
		return
	if _flow == null or _flow.director == null or _flow.director.state == null:
		return
	_since_start += delta

	var state = _flow.director.state
	if _role == "host":
		_host_tick(state, delta)
	else:
		_client_tick(state, delta)


func _host_tick(state, delta: float) -> void:
	if not _host_upgraded and _since_start > 1.2 \
		and state.active_side == "player" and state.round == 1:
		if not _flow.request_upgrade_shop():
			_fail("host upgrade request rejected")
			return
		_host_upgraded = true
		var player = state.get_player("player")
		if player.shop_level != 2 or player.gold != 94:
			_fail("host upgrade state wrong: level=%d gold=%d" % [player.shop_level, player.gold])
			return
		print("LAN_SHOP_HOST_UPGRADED level=%d gold=%d" % [player.shop_level, player.gold])
		return

	if _host_upgraded and not _host_ended:
		_host_end_wait += delta
		if _host_end_wait > 0.5:
			_host_ended = true
			_flow._on_end_turn_pressed()
			print("LAN_SHOP_HOST_END_TURN")
		return

	if _host_ended and state.get_player("enemy").shop_level == 2:
		_finish_wait += delta
		if _finish_wait > 1.0:
			_ok(state)


func _client_tick(state, delta: float) -> void:
	if not _client_upgraded \
		and state.active_side == "enemy" \
		and state.get_player("player").shop_level == 2:
		if not _flow.request_upgrade_shop():
			_fail("client upgrade request rejected")
			return
		_client_upgraded = true
		print("LAN_SHOP_CLIENT_SENT_UPGRADE")
		return

	if _client_upgraded and state.get_player("enemy").shop_level == 2:
		_finish_wait += delta
		if _finish_wait > 1.0:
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
	print("LAN_SHOP_READY role=%s local_side=%s" % [_role, str(NetSession.local_side)])


func _ok(state) -> void:
	if _done:
		return
	var player = state.get_player("player")
	var enemy = state.get_player("enemy")
	if player == null or enemy == null:
		_fail("missing player state")
		return
	if player.shop_level != 2 or enemy.shop_level != 2:
		_fail("shop levels not synced: player=%d enemy=%d" % [
			player.shop_level, enemy.shop_level,
		])
		return
	if player.shop_upgrade_discount != 1:
		_fail("host turn end discount not synced: %d" % player.shop_upgrade_discount)
		return
	if enemy.shop_upgrade_discount != 0:
		_fail("enemy discount should still be 0: %d" % enemy.shop_upgrade_discount)
		return
	if player.gold != 94 or enemy.gold != 94:
		_fail("upgrade gold not synced: player=%d enemy=%d" % [player.gold, enemy.gold])
		return
	_done = true
	print("LAN_SHOP_OK role=%s player_level=%d enemy_level=%d player_discount=%d enemy_discount=%d gold=%d/%d" % [
		_role,
		player.shop_level,
		enemy.shop_level,
		player.shop_upgrade_discount,
		enemy.shop_upgrade_discount,
		player.gold,
		enemy.gold,
	])
	NetSession.leave_session()
	get_tree().quit(0)


func _on_net_error(_code: int, message: String) -> void:
	if not _done:
		_fail(message)


func _on_peer_left(reason: String) -> void:
	if _done:
		return
	if _flow != null and _flow.director != null and _flow.director.state != null:
		var state = _flow.director.state
		if state.get_player("player").shop_level == 2 \
			and state.get_player("enemy").shop_level == 2:
			_ok(state)
			return
	_fail(reason)


func _fail(message: String) -> void:
	if _done:
		return
	_done = true
	printerr("LAN_SHOP_FAIL role=%s: %s" % [_role, message])
	NetSession.leave_session()
	get_tree().quit(1)


func _read_arg(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback
