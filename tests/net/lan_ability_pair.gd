extends Node

## 局域网英雄技能双进程验证：
##   godot --headless --path . res://tests/net/lan_ability_pair.tscn -- --role=host
##   godot --headless --path . res://tests/net/lan_ability_pair.tscn -- --role=client --delay=1.0
## 期望：房主把双方英雄摆到相邻格、放一个敌方普通棋子 →
##       房主释放「墨锋」→ 扣 2 金、目标最大生命 50%（向上取整）伤害、英雄消耗行动；
##       客机收到快照并播放技能表现（不能被误判成普攻）；
##       换到客机回合后，客机伪造一条越权 use_ability → 房主拒绝并回快照，状态不变。
## 打印 LAN_ABILITY_OK。

const DEFAULT_PORT := 27018
const TIMEOUT := 30.0
const FLOW_SCRIPT := preload("res://scripts/match/online_turn_flow.gd")
const BOARD_SCRIPT := preload("res://scripts/board.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")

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
var _client_skill_visuals := 0
var _client_attack_visuals := 0
var _client_forged := false
var _client_forged_wait := 0.0


func _ready() -> void:
	_role = _read_arg("--role", "host")
	var port := int(_read_arg("--port", str(DEFAULT_PORT)))
	var delay := float(_read_arg("--delay", "1.0"))
	NetSession.match_started.connect(_on_match_started)
	NetSession.net_error.connect(_on_net_error)
	NetSession.peer_left.connect(_on_peer_left)

	if _role == "host":
		var result: Dictionary = NetSession.host_lan(port, "英雄技能测试房")
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "host failed")))
			return
		print("LAN_ABILITY_HOST_READY port=%d" % port)
	else:
		await get_tree().create_timer(delay).timeout
		var result: Dictionary = NetSession.join_lan("127.0.0.1", port)
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "client failed")))
			return
		print("LAN_ABILITY_CLIENT_JOINED")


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
		_move_hero(state, "player", Vector2i(3, 3))
		_move_hero(state, "enemy", Vector2i(4, 4))
		_add_piece(state, "enemy", "e_blade", "ink_blade", Vector2i(3, 4))
		_flow._broadcast_snapshot()
		_flow._refresh()
		print("LAN_ABILITY_HOST_SETUP hero=%s target_hp=%d gold=%d" % [
			str(state.get_hero("player").pos),
			state.find_unit("e_blade").hp,
			state.get_player("player").gold,
		])
		return

	if _host_setup and not _host_cast and _since_start > 2.0:
		_host_cast = true
		if state.active_side != "player":
			_fail("host expected player turn, got %s" % state.active_side)
			return
		var gold_before: int = state.get_player("player").gold
		if not _flow.request_use_ability(
			"player_hero", "hero_ink_general_skill", "e_blade"
		):
			_fail("host request_use_ability failed")
			return
		var target = state.find_unit("e_blade")
		if target == null or int(target.hp) != 35:
			_fail("墨锋 should deal ceil(70 * 0.5) = 35")
			return
		if int(state.get_player("player").gold) != gold_before - 2:
			_fail("墨锋 should cost 2 gold")
			return
		if not state.get_hero("player").has_acted_this_turn:
			_fail("墨锋 should consume the hero action")
			return
		print("LAN_ABILITY_HOST_CAST target_hp=%d gold=%d" % [
			target.hp, state.get_player("player").gold,
		])
		return

	if _host_cast and not _host_ended and _since_start > 3.0:
		_host_ended = true
		_flow._on_end_turn_pressed()
		print("LAN_ABILITY_HOST_END_TURN")
		return

	if _host_ended and state.active_side == "enemy":
		_host_finish_wait += delta
		# 给客机留出伪造命令 + 回快照的时间。
		if _host_finish_wait > 2.5:
			_ok(state, "host")


func _client_tick(state, delta: float) -> void:
	var player_hero = state.get_hero("player")
	var target = state.find_unit("e_blade")
	if not _client_saw_setup and player_hero.pos == Vector2i(3, 3) and target != null:
		_client_saw_setup = true
		if int(target.hp) != 70:
			_fail("client saw damage before the authoritative cast")
			return
		print("LAN_ABILITY_CLIENT_SAW_SETUP")

	if _client_saw_setup and not _client_saw_cast and target != null and int(target.hp) == 35:
		_client_saw_cast = true
		if int(state.get_player("player").gold) != 98:
			_fail("client should see the host's gold after the cast, got %d" % state.get_player("player").gold)
			return
		if not player_hero.has_acted_this_turn:
			_fail("client should see the hero action consumed")
			return
		if int(state.ability_seq) != 1:
			_fail("client should see one ability event, got %d" % state.ability_seq)
			return
		if _client_skill_visuals != 1:
			_fail("client should play exactly one skill visual, got %d" % _client_skill_visuals)
			return
		print("LAN_ABILITY_CLIENT_SAW_CAST hp=%d gold=%d visuals=%d" % [
			target.hp, state.get_player("player").gold, _client_skill_visuals,
		])

	# 房主结束回合后，客机伪造一条越权技能命令；房主应拒绝并回快照。
	if _client_saw_cast and not _client_forged and state.active_side == "enemy":
		_client_forged = true
		if not NetSession.send_match_command("use_ability", {
			"caster": "player_hero",
			"ability": "hero_ink_general_skill",
			"target": "e_blade",
		}):
			_fail("client could not send the forged command")
			return
		print("LAN_ABILITY_CLIENT_FORGED_SENT")
		return

	if _client_forged:
		_client_forged_wait += delta
		if _client_forged_wait > 0.8:
			var after = state.find_unit("e_blade")
			if after == null or int(after.hp) != 35:
				_fail("forged ability must not change the target")
				return
			if int(state.get_player("player").gold) != 98:
				_fail("forged ability must not change gold")
				return
			if _client_skill_visuals != 1:
				_fail("rejected command must not replay the skill")
				return
			if _client_attack_visuals != 0:
				_fail("skill must not be inferred as a normal attack")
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
	if _role == "client":
		_flow.skill_visual_requested.connect(_on_skill_visual)
		_flow.attack_visual_requested.connect(_on_attack_visual)
	if not _flow.setup(_board):
		_fail("online turn flow setup failed")
		return
	_since_start = 0.0
	print("LAN_ABILITY_READY role=%s local_side=%s" % [_role, str(NetSession.local_side)])


func _on_skill_visual(events: Array) -> void:
	_client_skill_visuals += events.size()
	print("LAN_ABILITY_CLIENT_VISUAL count=%d" % _client_skill_visuals)


func _on_attack_visual(
	_attacker_id: String, _target_id: String, _damage: int, _ranged: bool, _bonus: int,
	_attack_fx: String, _true_damage: bool, _target_cell: Vector2i = Vector2i(-1, -1)
) -> void:
	_client_attack_visuals += 1


func _move_hero(state, side: String, cell: Vector2i) -> void:
	var hero = state.get_hero(side)
	state.board.remove_at(hero.pos)
	hero.pos = cell
	state.board.place(hero.battle_unit_id, cell)


func _add_piece(state, side: String, unit_id: String, piece_id: String, cell: Vector2i) -> void:
	var config = get_node_or_null("/root/ConfigDB")
	if config == null:
		_fail("ConfigDB missing for piece setup")
		return
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, piece_id, config.get_piece(piece_id), side, cell)
	state.get_player(side).add_unit(unit)
	state.board.place(unit_id, cell)


func _ok(state, role: String) -> void:
	if _done:
		return
	_done = true
	print("LAN_ABILITY_OK role=%s active=%s target_hp=%d gold=%d visuals=%d" % [
		role,
		state.active_side,
		state.find_unit("e_blade").hp if state.find_unit("e_blade") != null else -1,
		state.get_player("player").gold,
		_client_skill_visuals,
	])
	NetSession.leave_session()
	get_tree().quit(0)


func _on_net_error(_code: int, message: String) -> void:
	if not _done:
		_fail(message)


func _on_peer_left(reason: String) -> void:
	if _done:
		return
	if _flow != null and _flow.director != null and _flow.director.state != null \
		and _ability_state_complete(_flow.director.state):
		_ok(_flow.director.state, _role)
		return
	_fail(reason)


func _ability_state_complete(state) -> bool:
	var target = state.find_unit("e_blade")
	return target != null and int(target.hp) == 35 \
		and int(state.get_player("player").gold) == 98


func _fail(message: String) -> void:
	if _done:
		return
	_done = true
	printerr("LAN_ABILITY_FAIL role=%s: %s" % [_role, message])
	NetSession.leave_session()
	get_tree().quit(1)


func _read_arg(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback
