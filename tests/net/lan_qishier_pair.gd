extends Node

## 局域网七十二变双进程验证：
##   godot --headless --path . res://tests/net/lan_qishier_pair.tscn -- --role=host
##   godot --headless --path . res://tests/net/lan_qishier_pair.tscn -- --role=client --delay=1.0
## 期望：房主猴哥对敌方墨刀客施放七十二变 → 扣 3 金、消耗行动、变身为墨刀客（HP=目标当前 HP）；
##       客机收到快照看到复制形态 / 原形信息 / 入场序号不变；客机回合伪造 use_enhancement 被拒绝。

const DEFAULT_PORT := 27031
const TIMEOUT := 30.0
const FLOW_SCRIPT := preload("res://scripts/match/online_turn_flow.gd")
const BOARD_SCRIPT := preload("res://scripts/board.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")

const MONKEY_ID := "player_monkey_king_qishier"
const ENEMY_ID := "enemy_blade_qishier"
const MONKEY_CELL := Vector2i(3, 5)
const ENEMY_CELL := Vector2i(3, 4)
const QISHIER_ID := "monkey_enhance_qishier"

var _role := "host"
var _elapsed := 0.0
var _since_start := 0.0
var _done := false
var _starting := false
var _flow = null
var _board = null

var _host_setup := false
var _host_cast := false
var _host_ended := false
var _host_finish_wait := 0.0
var _client_saw_setup := false
var _client_saw_cast := false
var _client_forged := false
var _client_forged_wait := 0.0
var _client_gold_at_forge := -1
var _client_remaining_at_forge := -1
var _client_seq_at_forge := -1
var _entry_seq := -1


func _ready() -> void:
	_role = _read_arg("--role", "host")
	var port := int(_read_arg("--port", str(DEFAULT_PORT)))
	var delay := float(_read_arg("--delay", "1.0"))
	NetSession.match_started.connect(_on_match_started)
	NetSession.net_error.connect(_on_net_error)
	NetSession.peer_left.connect(_on_peer_left)

	if _role == "host":
		var result: Dictionary = NetSession.host_lan(port, "七十二变测试房")
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "host failed")))
			return
		print("LAN_QISHIER_HOST_READY port=%d" % port)
	else:
		await get_tree().create_timer(delay).timeout
		var result: Dictionary = NetSession.join_lan("127.0.0.1", port)
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "client failed")))
			return
		print("LAN_QISHIER_CLIENT_JOINED")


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
	if not _host_setup and _since_start > 1.2:
		_host_setup = true
		_add_units(state)
		_entry_seq = int(state.find_unit(MONKEY_ID).entry_seq)
		_flow._broadcast_snapshot()
		_flow._refresh()
		print("LAN_QISHIER_HOST_SETUP gold=%d" % state.get_player("player").gold)
		return

	if _host_setup and not _host_cast and _since_start > 2.0:
		_host_cast = true
		if state.active_side != "player":
			_fail("host expected player turn, got %s" % state.active_side)
			return
		var gold_before: int = state.get_player("player").gold
		if not _flow.request_use_enhancement(MONKEY_ID, QISHIER_ID, ENEMY_ID):
			_fail("host request_use_enhancement failed")
			return
		var monkey = state.find_unit(MONKEY_ID)
		if monkey == null or not monkey.is_transformed():
			_fail("host monkey should be transformed")
			return
		if str(monkey.def_id) != "ink_blade" or int(monkey.hp) != 8:
			_fail("host copy should be ink_blade at 8 hp, got %s/%d" % [str(monkey.def_id), int(monkey.hp)])
			return
		if int(monkey.entry_seq) != _entry_seq:
			_fail("transform must keep entry_seq")
			return
		if not monkey.has_acted_this_turn:
			_fail("七十二变 should consume the turn action")
			return
		if int(state.get_player("player").gold) != gold_before - 3:
			_fail("七十二变 should cost 3 gold")
			return
		if int(state.transform_seq) != 1:
			_fail("transform seq should be 1, got %d" % int(state.transform_seq))
			return
		print("LAN_QISHIER_HOST_CAST def=%s hp=%d gold=%d" % [
			str(monkey.def_id), int(monkey.hp), int(state.get_player("player").gold),
		])
		return

	if _host_cast and not _host_ended and _since_start > 3.0:
		_host_ended = true
		_flow._sync.on_end_turn_pressed()
		print("LAN_QISHIER_HOST_END_TURN")
		return

	if _host_ended and state.active_side == "enemy":
		_host_finish_wait += delta
		if _host_finish_wait > 2.5:
			_ok(state, "host")


func _client_tick(state, delta: float) -> void:
	var monkey = state.find_unit(MONKEY_ID)
	if not _client_saw_setup and monkey != null \
		and monkey.has_enhancement(QISHIER_ID):
		_client_saw_setup = true
		print("LAN_QISHIER_CLIENT_SAW_SETUP")

	if _client_saw_setup and not _client_saw_cast and monkey != null \
		and monkey.is_transformed():
		_client_saw_cast = true
		if str(monkey.def_id) != "ink_blade" or int(monkey.hp) != 8:
			_fail("client should see copied ink_blade at 8 hp")
			return
		if str(monkey.original_def_id()) != "monkey_king":
			_fail("client should keep original monkey identity")
			return
		if int(monkey.transform_remaining_turns()) != 3:
			_fail("client should see remaining 3 turns")
			return
		if int(state.get_player("player").gold) != 97:
			_fail("client should see 3 gold spent, got %d" % int(state.get_player("player").gold))
			return
		if int(state.transform_seq) != 1:
			_fail("client should see transform event seq 1")
			return
		print("LAN_QISHIER_CLIENT_SAW_CAST def=%s hp=%d" % [
			str(monkey.def_id), int(monkey.hp),
		])

	# 客机回合伪造越权七十二变命令；房主应拒绝并回快照。
	if _client_saw_cast and not _client_forged and state.active_side == "enemy":
		_client_forged = true
		var enemy_unit = state.find_unit(ENEMY_ID)
		_client_gold_at_forge = int(state.get_player("player").gold)
		_client_remaining_at_forge = int(monkey.transform_remaining_turns())
		_client_seq_at_forge = int(state.transform_seq)
		if not NetSession.send_match_command("use_enhancement", {
			"caster": MONKEY_ID,
			"enhancement": QISHIER_ID,
			"target": ENEMY_ID,
		}):
			_fail("client could not send the forged qishier command")
			return
		print("LAN_QISHIER_CLIENT_FORGED_SENT")
		return

	if _client_forged:
		_client_forged_wait += delta
		if _client_forged_wait > 0.8:
			var after = state.find_unit(MONKEY_ID)
			if after == null:
				_fail("monkey disappeared after rejected command")
				return
			if int(state.get_player("player").gold) != _client_gold_at_forge:
				_fail("forged qishier must not spend gold")
				return
			if int(after.transform_remaining_turns()) > _client_remaining_at_forge:
				_fail("forged qishier must not refresh transform")
				return
			if int(state.transform_seq) != _client_seq_at_forge:
				_fail("forged qishier must not add an event")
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
	print("LAN_QISHIER_READY role=%s local_side=%s" % [_role, str(NetSession.local_side)])


func _add_units(state) -> void:
	var config = get_node_or_null("/root/ConfigDB")
	if config == null:
		_fail("ConfigDB missing for qishier setup")
		return
	var monkey = BattleUnitScript.new()
	monkey.setup_from_data(
		MONKEY_ID, "monkey_king", config.get_piece("monkey_king"),
		"player", MONKEY_CELL, 1
	)
	monkey.entry_seq = state.next_entry_seq()
	monkey.entered_board_this_turn = false
	monkey.summoned_this_turn = false
	monkey.set_enhancements([QISHIER_ID])
	state.get_player("player").add_unit(monkey)
	state.board.place(MONKEY_ID, MONKEY_CELL)

	var enemy = BattleUnitScript.new()
	enemy.setup_from_data(
		ENEMY_ID, "ink_blade", config.get_piece("ink_blade"),
		"enemy", ENEMY_CELL, 1
	)
	enemy.entry_seq = state.next_entry_seq()
	enemy.max_hp = 10
	enemy.hp = 8
	state.get_player("enemy").add_unit(enemy)
	state.board.place(ENEMY_ID, ENEMY_CELL)
	state.get_player("player").gold = 100


func _ok(state, role: String) -> void:
	if _done:
		return
	_done = true
	var monkey = state.find_unit(MONKEY_ID)
	print("LAN_QISHIER_OK role=%s active=%s def=%s hp=%d gold=%d seq=%d" % [
		role,
		state.active_side,
		str(monkey.def_id) if monkey != null else "missing",
		int(monkey.hp) if monkey != null else -1,
		int(state.get_player("player").gold),
		int(state.transform_seq),
	])
	NetSession.leave_session()
	get_tree().quit(0)


func _on_net_error(_code: int, message: String) -> void:
	if not _done:
		_fail("net error: " + message)


func _on_peer_left(reason: String) -> void:
	if _done:
		return
	if _flow != null and _flow.director != null and _flow.director.state != null \
		and _qishier_state_complete(_flow.director.state):
		_ok(_flow.director.state, _role)
		return
	_fail(reason)


func _qishier_state_complete(state) -> bool:
	var monkey = state.find_unit(MONKEY_ID)
	return monkey != null and monkey.is_transformed() and monkey.has_acted_this_turn \
		and int(state.get_player("player").gold) == 97 and str(state.active_side) == "enemy"


func _fail(message: String) -> void:
	if _done:
		return
	_done = true
	printerr("LAN_QISHIER_FAIL role=%s: %s" % [_role, message])
	NetSession.leave_session()
	get_tree().quit(1)


func _read_arg(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback
