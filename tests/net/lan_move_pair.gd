extends Node

## 局域网棋子移动双进程验证：
##   godot --headless --path . res://tests/net/lan_move_pair.tscn -- --role=host
##   godot --headless --path . res://tests/net/lan_move_pair.tscn -- --role=client --delay=1.0
## 期望：房主移动玩家英雄 → 客机收到快照；客机移动敌方英雄 → 房主/客机都收到新位置。
## 打印 LAN_MOVE_OK。

const DEFAULT_PORT := 27015
const TIMEOUT := 25.0
const FLOW_SCRIPT := preload("res://scripts/match/online_turn_flow.gd")
const BOARD_SCRIPT := preload("res://scripts/board.gd")
const EconomyRulesScript := preload("res://core/rules/economy_rules.gd")

var _role := "host"
var _elapsed := 0.0
var _since_start := 0.0
var _done := false
var _starting := false
var _flow = null
var _board = null

var _host_moved := false
var _host_ended := false
var _host_end_wait := 0.0
var _client_saw_host_move := false
var _client_moved := false
var _client_forged_gold := false
var _finish_wait := 0.0


func _ready() -> void:
	_role = _read_arg("--role", "host")
	var port := int(_read_arg("--port", str(DEFAULT_PORT)))
	var delay := float(_read_arg("--delay", "1.0"))
	NetSession.match_started.connect(_on_match_started)
	NetSession.net_error.connect(_on_net_error)
	NetSession.peer_left.connect(_on_peer_left)

	if _role == "host":
		var result: Dictionary = NetSession.host_lan(port, "移动同步测试房")
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "host failed")))
			return
		print("LAN_MOVE_HOST_READY port=%d" % port)
	else:
		await get_tree().create_timer(delay).timeout
		var result: Dictionary = NetSession.join_lan("127.0.0.1", port)
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "client failed")))
			return
		print("LAN_MOVE_CLIENT_JOINED")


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
		_client_tick(state)


func _host_tick(state, delta: float) -> void:
	if not _host_moved and _since_start > 1.2 and state.active_side == "player" and state.round == 1:
		_host_moved = true
		_board._on_hero_pressed("player")
		if _flow._move_controller.selected_unit_id != "player_hero":
			_fail("host could not select player hero")
			return
		_board._on_tile_clicked(6 * 8 + 3)
		if state.get_hero("player").pos != Vector2i(3, 6):
			_fail("host hero did not move locally")
			return
		print("LAN_MOVE_HOST_MOVED player=%s" % str(state.get_hero("player").pos))
		return

	if _host_moved and not _host_ended:
		_host_end_wait += delta
		if _host_end_wait > 0.5:
			_host_ended = true
			_flow._on_end_turn_pressed()
			print("LAN_MOVE_HOST_END_TURN")
		return

	if _host_ended and state.active_side == "enemy":
		if state.get_hero("enemy").pos == Vector2i(4, 1):
			_finish_wait += delta
			if _finish_wait > 1.0:
				_ok(state, "host")


func _client_tick(state) -> void:
	var player_hero = state.get_hero("player")
	if not _client_saw_host_move and player_hero.pos == Vector2i(3, 6):
		_client_saw_host_move = true
		if _board.hero_cell("player") != Vector2i(3, 6):
			_fail("client board did not sync host hero position")
			return
		print("LAN_MOVE_CLIENT_SAW_HOST player=%s" % str(player_hero.pos))

	if _client_saw_host_move and not _client_moved and state.active_side == "enemy":
		# 客机尝试伪造金币：房主只接受 end_turn / move_unit / upgrade_shop，未知命令必须被忽略并回权威快照。
		if not _client_forged_gold:
			_client_forged_gold = true
			NetSession.send_match_command("set_gold", {"gold": 9999, "side": "enemy"})
			print("LAN_MOVE_CLIENT_FORGED_GOLD")
		_board._on_hero_pressed("enemy")
		if _flow._move_controller.selected_unit_id != "enemy_hero":
			_fail("client could not select enemy hero")
			return
		_client_moved = true
		_board._on_tile_clicked(1 * 8 + 4)
		if state.get_hero("enemy").pos == Vector2i(4, 1):
			_fail("client moved locally before authoritative snapshot")
			return
		print("LAN_MOVE_CLIENT_SENT")
		return

	if _client_moved \
		and state.get_hero("enemy").pos == Vector2i(4, 1) \
		and state.get_hero("player").pos == Vector2i(3, 6):
		if _board.hero_cell("enemy") != Vector2i(4, 1):
			_fail("client board did not sync enemy hero position")
			return
		_ok(state, "client")


func _on_match_started(_info: Dictionary) -> void:
	if _flow != null or _starting:
		return
	_starting = true
	call_deferred("_start_flow")


func _start_flow() -> void:
	await get_tree().process_frame
	_board = BOARD_SCRIPT.new()
	_board.size = Vector2(800, 800)
	add_child(_board)

	_flow = FLOW_SCRIPT.new()
	_flow.name = "OnlineTurnFlow"
	add_child(_flow)
	if not _flow.setup(_board):
		_fail("online turn flow setup failed")
		return
	_since_start = 0.0
	print("LAN_MOVE_READY role=%s local_side=%s" % [_role, str(NetSession.local_side)])


func _ok(state, role: String) -> void:
	if _done:
		return
	var local = state.get_player(str(NetSession.local_side))
	if local == null or local.gold <= 0 or local.own_turn_index < 1:
		_fail("snapshot did not sync local gold / own_turn_index")
		return
	# 金币必须等于房主规则算出的当回合发放值；客机伪造的 9999 金不能进权威状态。
	var config = get_node_or_null("/root/ConfigDB")
	if config == null:
		_fail("ConfigDB missing for gold authority check")
		return
	var match_data: Dictionary = config.get_match("standard_match")
	var economy: Dictionary = config.get_economy(
		str(match_data.get("economy_id", "test_economy"))
	)
	for side in ["player", "enemy"]:
		var player = state.get_player(side)
		if player == null:
			_fail("missing player state for side %s" % side)
			return
		var expected: int = EconomyRulesScript.grant_for_turn(economy, player.own_turn_index)
		if int(player.gold) != expected:
			_fail("gold not host-authoritative: side=%s gold=%d expected=%d" % [
				side, player.gold, expected,
			])
			return
	_done = true
	print("LAN_MOVE_OK role=%s round=%d active=%s player=%s enemy=%s player_gold=%d enemy_gold=%d" % [
		role,
		state.round,
		state.active_side,
		str(state.get_hero("player").pos),
		str(state.get_hero("enemy").pos),
		state.get_player("player").gold,
		state.get_player("enemy").gold,
	])
	NetSession.leave_session()
	get_tree().quit(0)


func _on_net_error(_code: int, message: String) -> void:
	if not _done:
		_fail(message)


func _on_peer_left(reason: String) -> void:
	if _done:
		return
	# 对方先退出时，只要本机已看到双方移动结果，就算通过。
	if _flow != null and _flow.director != null and _flow.director.state != null:
		var state = _flow.director.state
		if state.get_hero("player").pos == Vector2i(3, 6) \
			and state.get_hero("enemy").pos == Vector2i(4, 1):
			_ok(state, _role)
			return
	_fail(reason)


func _fail(message: String) -> void:
	if _done:
		return
	_done = true
	printerr("LAN_MOVE_FAIL role=%s: %s" % [_role, message])
	NetSession.leave_session()
	get_tree().quit(1)


func _read_arg(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback
