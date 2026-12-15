extends Node

## 局域网火眼金睛双进程验证：
##   godot --headless --path . res://tests/net/lan_huoyan_pair.tscn -- --role=host
##   godot --headless --path . res://tests/net/lan_huoyan_pair.tscn -- --role=client --delay=1.0
## 期望：房主给猴哥装上火眼金睛 → 标记隐身敌人（显形、扣 1 金、不消耗行动）→
##       下一次普攻 +2（10 → 5 HP）并消耗标记；客机收到快照看到显形/标记/伤害；
##       客机回合伪造 use_enhancement 被拒绝。打印 LAN_HUOYAN_OK。

const DEFAULT_PORT := 27030
const TIMEOUT := 30.0
const FLOW_SCRIPT := preload("res://scripts/match/online_turn_flow.gd")
const BOARD_SCRIPT := preload("res://scripts/board.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const EnhancementRulesScript := preload("res://core/rules/enhancement_rules.gd")

const MONKEY_ID := "player_monkey_king_huoyan"
const ENEMY_ID := "enemy_blade_huoyan"
const MONKEY_CELL := Vector2i(3, 5)
const ENEMY_CELL := Vector2i(3, 4)
const HUOYAN_ID := "monkey_enhance_huoyan"

var _role := "host"
var _elapsed := 0.0
var _since_start := 0.0
var _done := false
var _starting := false
var _flow = null
var _board = null

var _host_setup := false
var _host_marked := false
var _host_attacked := false
var _host_ended := false
var _host_finish_wait := 0.0
var _client_saw_setup := false
var _client_saw_mark := false
var _client_saw_attack := false
var _client_forged := false
var _client_forged_wait := 0.0
var _client_gold_at_forge := -1
var _client_hp_at_forge := -1


func _ready() -> void:
	_role = _read_arg("--role", "host")
	var port := int(_read_arg("--port", str(DEFAULT_PORT)))
	var delay := float(_read_arg("--delay", "1.0"))
	NetSession.match_started.connect(_on_match_started)
	NetSession.net_error.connect(_on_net_error)
	NetSession.peer_left.connect(_on_peer_left)

	if _role == "host":
		var result: Dictionary = NetSession.host_lan(port, "火眼金睛测试房")
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "host failed")))
			return
		print("LAN_HUOYAN_HOST_READY port=%d" % port)
	else:
		await get_tree().create_timer(delay).timeout
		var result: Dictionary = NetSession.join_lan("127.0.0.1", port)
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "client failed")))
			return
		print("LAN_HUOYAN_CLIENT_JOINED")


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
		_flow._broadcast_snapshot()
		_flow._refresh()
		print("LAN_HUOYAN_HOST_SETUP gold=%d" % state.get_player("player").gold)
		return

	if _host_setup and not _host_marked and _since_start > 2.0:
		_host_marked = true
		if state.active_side != "player":
			_fail("host expected player turn, got %s" % state.active_side)
			return
		var gold_before: int = state.get_player("player").gold
		var enemy = state.find_unit(ENEMY_ID)
		if not _flow.request_use_enhancement(MONKEY_ID, HUOYAN_ID, ENEMY_ID):
			_fail("host request_use_enhancement failed")
			return
		if enemy == null or enemy.is_stealthed():
			_fail("mark should reveal the stealthed enemy")
			return
		var monkey = state.find_unit(MONKEY_ID)
		if monkey == null or monkey.mark_target_id() != ENEMY_ID:
			_fail("host monkey should mark the enemy")
			return
		if monkey.has_acted_this_turn:
			_fail("火眼金睛 should not consume the turn action")
			return
		if int(state.get_player("player").gold) != gold_before - 1:
			_fail("火眼金睛 should cost 1 gold")
			return
		if int(state.huoyan_seq) != 1:
			_fail("huoyan seq should be 1, got %d" % int(state.huoyan_seq))
			return
		print("LAN_HUOYAN_HOST_MARK target=%s gold=%d" % [
			monkey.mark_target_id(), state.get_player("player").gold,
		])
		return

	if _host_marked and not _host_attacked and _since_start > 3.0:
		_host_attacked = true
		var enemy = state.find_unit(ENEMY_ID)
		var hp_before: int = enemy.hp
		if not _flow.request_attack_unit(MONKEY_ID, ENEMY_ID):
			_fail("host request_attack_unit failed")
			return
		if enemy.hp != hp_before - 5:
			_fail("marked attack should deal 3 + 2, hp %d -> %d" % [hp_before, enemy.hp])
			return
		if state.find_unit(MONKEY_ID).mark_target_id() != "":
			_fail("attack should consume the mark")
			return
		print("LAN_HUOYAN_HOST_ATTACK hp=%d" % enemy.hp)
		return

	if _host_attacked and not _host_ended and _since_start > 4.0:
		_host_ended = true
		_flow._sync.on_end_turn_pressed()
		print("LAN_HUOYAN_HOST_END_TURN")
		return

	if _host_ended and state.active_side == "enemy":
		_host_finish_wait += delta
		if _host_finish_wait > 2.5:
			_ok(state, "host")


func _client_tick(state, delta: float) -> void:
	var monkey = state.find_unit(MONKEY_ID)
	var enemy = state.find_unit(ENEMY_ID)
	if not _client_saw_setup and monkey != null and enemy != null \
		and monkey.has_enhancement(HUOYAN_ID):
		_client_saw_setup = true
		print("LAN_HUOYAN_CLIENT_SAW_SETUP")

	if _client_saw_setup and not _client_saw_mark and enemy != null \
		and not enemy.is_stealthed() and monkey != null \
		and monkey.mark_target_id() == ENEMY_ID:
		_client_saw_mark = true
		if int(state.huoyan_seq) != 1:
			_fail("client should see one huoyan event")
			return
		print("LAN_HUOYAN_CLIENT_SAW_MARK")

	if _client_saw_mark and not _client_saw_attack and enemy != null \
		and enemy.hp == 5 and monkey != null and monkey.mark_target_id() == "":
		_client_saw_attack = true
		print("LAN_HUOYAN_CLIENT_SAW_ATTACK hp=%d" % enemy.hp)

	# 客机回合伪造越权火眼金睛命令；房主应拒绝并回快照。
	if _client_saw_attack and not _client_forged and state.active_side == "enemy":
		_client_forged = true
		_client_gold_at_forge = int(state.get_player("player").gold)
		_client_hp_at_forge = int(enemy.hp)
		if not NetSession.send_match_command("use_enhancement", {
			"caster": MONKEY_ID,
			"enhancement": HUOYAN_ID,
			"target": ENEMY_ID,
		}):
			_fail("client could not send the forged huoyan command")
			return
		print("LAN_HUOYAN_CLIENT_FORGED_SENT")
		return

	if _client_forged:
		_client_forged_wait += delta
		if _client_forged_wait > 0.8:
			var after_enemy = state.find_unit(ENEMY_ID)
			var after_monkey = state.find_unit(MONKEY_ID)
			if after_enemy == null or after_enemy.hp != _client_hp_at_forge:
				_fail("forged huoyan must not damage the enemy")
				return
			if after_monkey == null or after_monkey.mark_target_id() != "":
				_fail("forged huoyan must not add a mark")
				return
			if int(state.get_player("player").gold) != _client_gold_at_forge:
				_fail("forged huoyan must not spend gold")
				return
			if int(state.huoyan_seq) != 1:
				_fail("forged huoyan must not add an event")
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
	print("LAN_HUOYAN_READY role=%s local_side=%s" % [_role, str(NetSession.local_side)])


func _add_units(state) -> void:
	var config = get_node_or_null("/root/ConfigDB")
	if config == null:
		_fail("ConfigDB missing for huoyan setup")
		return
	var monkey = BattleUnitScript.new()
	monkey.setup_from_data(
		MONKEY_ID, "monkey_king", config.get_piece("monkey_king"),
		"player", MONKEY_CELL, 1
	)
	monkey.entered_board_this_turn = false
	monkey.summoned_this_turn = false
	monkey.set_enhancements([HUOYAN_ID])
	EnhancementRulesScript.apply_traits(monkey, monkey.enhancements, config.abilities)
	state.get_player("player").add_unit(monkey)
	state.board.place(MONKEY_ID, MONKEY_CELL)

	var enemy = BattleUnitScript.new()
	enemy.setup_from_data(
		ENEMY_ID, "ink_blade", config.get_piece("ink_blade"),
		"enemy", ENEMY_CELL, 1
	)
	enemy.max_hp = 10
	enemy.hp = 10
	enemy.begin_stealth(3)
	state.get_player("enemy").add_unit(enemy)
	state.board.place(ENEMY_ID, ENEMY_CELL)


func _ok(state, role: String) -> void:
	if _done:
		return
	_done = true
	var enemy = state.find_unit(ENEMY_ID)
	var monkey = state.find_unit(MONKEY_ID)
	print("LAN_HUOYAN_OK role=%s active=%s enemy_hp=%d mark=%s gold=%d seq=%d" % [
		role,
		state.active_side,
		int(enemy.hp) if enemy != null else -1,
		str(monkey.mark_target_id()) if monkey != null else "missing",
		int(state.get_player("player").gold),
		int(state.huoyan_seq),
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
		and _huoyan_state_complete(_flow.director.state):
		_ok(_flow.director.state, _role)
		return
	_fail(reason)


func _huoyan_state_complete(state) -> bool:
	var enemy = state.find_unit(ENEMY_ID)
	var monkey = state.find_unit(MONKEY_ID)
	return enemy != null and enemy.hp == 5 and monkey != null \
		and monkey.mark_target_id() == "" and int(state.huoyan_seq) == 1


func _fail(message: String) -> void:
	if _done:
		return
	_done = true
	printerr("LAN_HUOYAN_FAIL role=%s: %s" % [_role, message])
	NetSession.leave_session()
	get_tree().quit(1)


func _read_arg(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback
