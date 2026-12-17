extends Node

## 局域网画地为牢（猴哥 2★ 强化）双进程验证：
##   godot --headless --path . res://tests/net/lan_huadi_pair.tscn -- --role=host
##   godot --headless --path . res://tests/net/lan_huadi_pair.tscn -- --role=client --delay=1.0
## 期望：
##   房主 `use_enhancement {caster, enhancement:"monkey_enhance_huadi", target}` 给友方棋子套罩：
##   5 金 + 消耗行动、护罩状态/`shield_seq`/`shield_events` 公开；非法目标/金币不足/重复施放被拒且不扣金；
##   客机收到快照看到护罩（目标/剩余 5 回合/非英雄罩/绑格/拦截选中）、`shield_visual_requested` 收到 shield_cast；
##   敌方回合客机伪造越权 use_enhancement 与被罩目标 attack_unit 均被房主拒绝并回快照（不扣血/不消耗行动）；
##   敌方正常 end_turn 后护罩剩余 4、己方施放次数重置；房主移动被罩棋子走出罩格 → 护罩结束、
##   客机同步护罩消失 + shield_ended(moved) + `shield_visual_requested`；打印 LAN_HUADI_OK。

const DEFAULT_PORT := 27032
const TIMEOUT := 35.0
const FLOW_SCRIPT := preload("res://scripts/match/online_turn_flow.gd")
const BOARD_SCRIPT := preload("res://scripts/board.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")

const HUADI_ID := "monkey_enhance_huadi"
const MONKEY_ID := "player_monkey_king_huadi"
const ALLY_ID := "player_ally_huadi"
const ENEMY_ID := "enemy_blade_huadi"
const HERO_ID := "player_hero"
const MONKEY_CELL := Vector2i(2, 5)
const ALLY_CELL := Vector2i(4, 5)
const ENEMY_CELL := Vector2i(4, 4)
const MOVE_OUT_CELL := Vector2i(4, 6)
const INITIAL_GOLD := 100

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
var _host_moved := false
var _host_finish_wait := 0.0
var _host_move_wait := 0.0

var _client_saw_setup := false
var _client_saw_cast := false
var _client_forged_use := false
var _client_forged_use_wait := 0.0
var _client_forged_attack := false
var _client_forged_attack_wait := 0.0
var _client_ended := false
var _client_saw_tick := false
var _client_visual_events: Array = []


func _ready() -> void:
	_role = _read_arg("--role", "host")
	var port := int(_read_arg("--port", str(DEFAULT_PORT)))
	var delay := float(_read_arg("--delay", "1.0"))
	NetSession.match_started.connect(_on_match_started)
	NetSession.net_error.connect(_on_net_error)
	NetSession.peer_left.connect(_on_peer_left)

	if _role == "host":
		var result: Dictionary = NetSession.host_lan(port, "画地为牢测试房")
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "host failed")))
			return
		print("LAN_HUADI_HOST_READY port=%d" % port)
	else:
		await get_tree().create_timer(delay).timeout
		var result: Dictionary = NetSession.join_lan("127.0.0.1", port)
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "client failed")))
			return
		print("LAN_HUADI_CLIENT_JOINED")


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
		print("LAN_HUADI_HOST_SETUP gold=%d" % state.get_player("player").gold)
		return

	if _host_setup and not _host_cast and _since_start > 2.0:
		_host_cast = true
		if state.active_side != "player":
			_fail("host expected player turn, got %s" % state.active_side)
			return
		var player = state.get_player("player")
		var gold_before: int = player.gold
		# 非法目标（自己 / 敌方 / 空）均不扣金、不耗行动、不记事件。
		var self_res: Dictionary = _flow.director.use_enhancement(
			MONKEY_ID, HUADI_ID, MONKEY_ID
		)
		if str(self_res.get("error_code", "")) != ProtectionShieldRulesScript.ERR_INVALID_TARGET:
			_fail("self target should be ERR_INVALID_TARGET, got %s" % str(self_res.get("error_code", "")))
			return
		var enemy_res: Dictionary = _flow.director.use_enhancement(
			MONKEY_ID, HUADI_ID, ENEMY_ID
		)
		if str(enemy_res.get("error_code", "")) != ProtectionShieldRulesScript.ERR_INVALID_TARGET:
			_fail("enemy target should be ERR_INVALID_TARGET, got %s" % str(enemy_res.get("error_code", "")))
			return
		var empty_res: Dictionary = _flow.director.use_enhancement(MONKEY_ID, HUADI_ID, "")
		if str(empty_res.get("error_code", "")) != ProtectionShieldRulesScript.ERR_NO_TARGET:
			_fail("empty target should be ERR_NO_TARGET, got %s" % str(empty_res.get("error_code", "")))
			return
		# 金币不足：拒绝且不扣金/不耗行动。
		player.gold = 4
		var poor_res: Dictionary = _flow.director.use_enhancement(
			MONKEY_ID, HUADI_ID, ALLY_ID
		)
		player.gold = gold_before
		if str(poor_res.get("error_code", "")) != ProtectionShieldRulesScript.ERR_NOT_ENOUGH_GOLD:
			_fail("insufficient gold should be ERR_NOT_ENOUGH_GOLD, got %s"
				% str(poor_res.get("error_code", "")))
			return
		var monkey = state.find_unit(MONKEY_ID)
		if monkey == null or monkey.has_acted_this_turn \
			or ProtectionShieldRulesScript.all_active_shields(state).size() != 0 \
			or int(player.gold) != gold_before \
			or ProtectionShieldRulesScript.side_casts_this_turn(state, "player") != 0 \
			or int(state.shield_seq) != 0:
			_fail("failed casts must not change gold/action/shield state")
			return

		# 正常施放：5 金 + 行动。
		if not _flow.request_use_enhancement(MONKEY_ID, HUADI_ID, ALLY_ID):
			_fail("host request_use_enhancement failed")
			return
		var ally = state.find_unit(ALLY_ID)
		if ally == null or not ProtectionShieldRulesScript.is_shielded(ally):
			_fail("host ally should be shielded")
			return
		if int(player.gold) != gold_before - 5:
			_fail("huadi should cost 5 gold, gold=%d" % int(player.gold))
			return
		if not monkey.has_acted_this_turn:
			_fail("huadi should consume the turn action")
			return
		var info: Dictionary = ProtectionShieldRulesScript.active_shield(state, "player")
		if str(info.get("target_id", "")) != ALLY_ID:
			_fail("host active shield target mismatch: %s" % str(info.get("target_id", "")))
			return
		if int(info.get("remaining_turns", 0)) != 5 or bool(info.get("is_hero_shield", true)):
			_fail("host shield should be normal 5 turns")
			return
		if int(state.get_player("player").protection_shield_casts_this_turn) != 1:
			_fail("host casts counter should be 1")
			return
		if int(state.shield_seq) != 1 or state.shield_events.is_empty() \
			or str((state.shield_events[0] as Dictionary).get("type", "")) != "shield_cast":
			_fail("host shield_cast event missing")
			return
		# 己方已有罩时再次施放被拒（ERR_SHIELD_EXISTS），不扣金、不追加事件。
		var again_res: Dictionary = _flow.director.use_enhancement(
			MONKEY_ID, HUADI_ID, HERO_ID
		)
		if str(again_res.get("error_code", "")) != ProtectionShieldRulesScript.ERR_SHIELD_EXISTS:
			_fail("second shield should be ERR_SHIELD_EXISTS, got %s"
				% str(again_res.get("error_code", "")))
			return
		if int(player.gold) != gold_before - 5 or int(state.shield_seq) != 1:
			_fail("rejected second shield must not spend gold or add event")
			return
		print("LAN_HUADI_HOST_CAST target=%s remaining=%d gold=%d" % [
			str(info.get("target_id", "")), int(info.get("remaining_turns", 0)), int(player.gold),
		])
		return

	if _host_cast and not _host_ended and _since_start > 3.0:
		_host_ended = true
		_flow._sync.on_end_turn_pressed()
		if state.active_side != "enemy":
			_fail("host end turn should switch to enemy")
			return
		print("LAN_HUADI_HOST_END_TURN")
		return

	# 等待客机非法攻击/越权命令被拒 + 客机正常 end_turn（敌方回合结束 → 回到玩家回合）。
	if _host_ended and not _host_moved and state.active_side == "player" \
		and state.phase == "TURN_ACTIONS":
		_host_move_wait += delta
		if _host_move_wait > 0.5:
			_host_moved = true
			var ally = state.find_unit(ALLY_ID)
			var info: Dictionary = ProtectionShieldRulesScript.active_shield(state, "player")
			if ally == null or info.is_empty():
				_fail("host shield should survive enemy turn")
				return
			if int(info.get("remaining_turns", 0)) != 4:
				_fail("shield should tick to 4 after enemy turn, got %d"
					% int(info.get("remaining_turns", 0)))
				return
			if int(state.get_player("player").protection_shield_casts_this_turn) != 0:
				_fail("player shield cast counter should reset on own turn start")
				return
			if not _flow._move_wiring.commit_move(ALLY_ID, MOVE_OUT_CELL):
				_fail("host move ally out of shield cell failed")
				return
			if ally.pos != MOVE_OUT_CELL or ProtectionShieldRulesScript.is_shielded(ally):
				_fail("ally should leave cell and end shield")
				return
			if int(state.shield_seq) != 2 or state.shield_events.is_empty():
				_fail("move should record shield_ended event")
				return
			var ended: Dictionary = state.shield_events[0]
			if str(ended.get("type", "")) != "shield_ended" \
				or str(ended.get("reason", "")) != "moved" \
				or str(ended.get("target_id", "")) != ALLY_ID:
				_fail("unexpected shield_ended event: %s" % str(ended))
				return
			print("LAN_HUADI_HOST_MOVED pos=%s seq=%d" % [
				str(ally.pos), int(state.shield_seq),
			])
		return

	if _host_moved:
		_host_finish_wait += delta
		if _host_finish_wait > 2.0:
			_ok(state, "host")


func _client_tick(state, delta: float) -> void:
	var monkey = state.find_unit(MONKEY_ID)
	var ally = state.find_unit(ALLY_ID)
	if not _client_saw_setup and monkey != null and ally != null \
		and monkey.has_enhancement(HUADI_ID):
		_client_saw_setup = true
		print("LAN_HUADI_CLIENT_SAW_SETUP")

	if _client_saw_setup and not _client_saw_cast and ally != null \
		and ProtectionShieldRulesScript.is_shielded(ally):
		_client_saw_cast = true
		if int(state.shield_seq) != 1:
			_fail("client should see shield_seq 1, got %d" % int(state.shield_seq))
			return
		if state.shield_events.is_empty() \
			or str((state.shield_events[0] as Dictionary).get("type", "")) != "shield_cast":
			_fail("client should see shield_cast event")
			return
		var info: Dictionary = ProtectionShieldRulesScript.active_shield(state, "player")
		if str(info.get("target_id", "")) != ALLY_ID \
			or int(info.get("remaining_turns", 0)) != 5 \
			or bool(info.get("is_hero_shield", true)) \
			or info.get("cell", Vector2i.ZERO) != ALLY_CELL:
			_fail("client shield info mismatch: %s" % str(info))
			return
		if not ProtectionShieldRulesScript.blocks_targeting(ally):
			_fail("client should see shield blocks targeting")
			return
		if int(state.get_player("player").gold) != INITIAL_GOLD - 5:
			_fail("client should see 5 gold spent, got %d"
				% int(state.get_player("player").gold))
			return
		if int(state.get_player("player").protection_shield_casts_this_turn) != 1:
			_fail("client should see casts this turn = 1")
			return
		if int(monkey.attacks_made_this_turn) != 0 or int(monkey.hp) != 3:
			_fail("client monkey basic state mismatched")
			return
		if not _has_visual_event("shield_cast"):
			_fail("client did not receive shield_visual_requested for cast")
			return
		print("LAN_HUADI_CLIENT_SAW_CAST target=%s remaining=%d gold=%d" % [
			str(info.get("target_id", "")),
			int(info.get("remaining_turns", 0)),
			int(state.get_player("player").gold),
		])

	# 敌方回合：先伪造越权 use_enhancement（敌方回合用己方猴哥），再伪造攻击被罩友军。
	if _client_saw_cast and not _client_forged_use and state.active_side == "enemy":
		_client_forged_use = true
		if not NetSession.send_match_command("use_enhancement", {
			"caster": MONKEY_ID,
			"enhancement": HUADI_ID,
			"target": ALLY_ID,
		}):
			_fail("client could not send forged huadi command")
			return
		print("LAN_HUADI_CLIENT_FORGED_USE_SENT")
		return

	if _client_forged_use and not _client_forged_attack:
		_client_forged_use_wait += delta
		if _client_forged_use_wait > 0.8:
			var after_ally = state.find_unit(ALLY_ID)
			if after_ally == null or not ProtectionShieldRulesScript.is_shielded(after_ally):
				_fail("forged use_enhancement must not remove shield")
				return
			if int(state.get_player("player").gold) != INITIAL_GOLD - 5:
				_fail("forged use_enhancement must not spend gold")
				return
			if int(state.shield_seq) != 1:
				_fail("forged use_enhancement must not add an event")
				return
			if not NetSession.send_match_command("attack_unit", {
				"attacker": ENEMY_ID,
				"target": ALLY_ID,
			}):
				_fail("client could not send forged attack command")
				return
			_client_forged_attack = true
			_client_forged_attack_wait = 0.0
			print("LAN_HUADI_CLIENT_FORGED_ATTACK_SENT")
		return

	if _client_forged_attack and not _client_ended:
		_client_forged_attack_wait += delta
		if _client_forged_attack_wait > 0.8:
			_client_ended = true
			var hit_ally = state.find_unit(ALLY_ID)
			var attacker = state.find_unit(ENEMY_ID)
			if hit_ally == null or int(hit_ally.hp) != 20:
				_fail("forged attack on shielded ally must not damage it")
				return
			if attacker == null or attacker.has_acted_this_turn:
				_fail("rejected attack must not consume attacker action")
				return
			if not ProtectionShieldRulesScript.is_shielded(hit_ally):
				_fail("shield should persist after rejected attack")
				return
			if int(state.shield_seq) != 1:
				_fail("rejected attack must not add shield events")
				return
			print("LAN_HUADI_CLIENT_SAW_REJECTIONS")
			# 客机正常结束敌方回合：房主倒计护罩 5→4 并重置己方施放次数。
			_flow._sync.on_end_turn_pressed()
		return

	if _client_ended and not _client_saw_tick and state.active_side == "player" \
		and state.phase == "TURN_ACTIONS":
		_client_saw_tick = true
		var tick_ally = state.find_unit(ALLY_ID)
		var info: Dictionary = ProtectionShieldRulesScript.active_shield(state, "player")
		if tick_ally == null or info.is_empty():
			_fail("client shield should survive enemy end turn")
			return
		if int(info.get("remaining_turns", 0)) != 4:
			_fail("client shield should tick to 4, got %d"
				% int(info.get("remaining_turns", 0)))
			return
		if int(state.get_player("player").protection_shield_casts_this_turn) != 0:
			_fail("client should see cast counter reset on player turn start")
			return
		if int(state.shield_seq) != 1:
			_fail("ticking shield should not add shield event")
			return
		print("LAN_HUADI_CLIENT_SAW_TICK remaining=%d" % int(info.get("remaining_turns", 0)))

	if _client_saw_tick and not _done:
		var moved_ally = state.find_unit(ALLY_ID)
		if moved_ally != null and moved_ally.pos == MOVE_OUT_CELL \
			and not ProtectionShieldRulesScript.is_shielded(moved_ally):
			if int(state.shield_seq) != 2 or state.shield_events.is_empty():
				_fail("client should see shield_ended seq 2")
				return
			var ended: Dictionary = state.shield_events[0]
			if str(ended.get("type", "")) != "shield_ended" \
				or str(ended.get("reason", "")) != "moved" \
				or str(ended.get("target_id", "")) != ALLY_ID:
				_fail("client ended event mismatch: %s" % str(ended))
				return
			if ProtectionShieldRulesScript.active_shield(state, "player").size() != 0:
				_fail("client active shield should be cleared")
				return
			if ProtectionShieldRulesScript.blocks_targeting(moved_ally):
				_fail("client moved ally should no longer block targeting")
				return
			if not _has_visual_event("shield_ended"):
				_fail("client did not receive shield_visual_requested for ended")
				return
			print("LAN_HUADI_CLIENT_SAW_ENDED pos=%s seq=%d" % [
				str(moved_ally.pos), int(state.shield_seq),
			])
			_ok(state, "client")


func _has_visual_event(event_type: String) -> bool:
	for batch in _client_visual_events:
		if typeof(batch) != TYPE_ARRAY:
			continue
		for event in batch:
			if typeof(event) == TYPE_DICTIONARY \
				and str((event as Dictionary).get("type", "")) == event_type:
				return true
	return false


func _on_shield_visual(events: Array) -> void:
	_client_visual_events.append(events.duplicate(true))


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
	if _role != "host":
		_flow.shield_visual_requested.connect(_on_shield_visual)
	_since_start = 0.0
	print("LAN_HUADI_READY role=%s local_side=%s" % [_role, str(NetSession.local_side)])


func _add_units(state) -> void:
	var config = get_node_or_null("/root/ConfigDB")
	if config == null:
		_fail("ConfigDB missing for huadi setup")
		return
	var player = state.get_player("player")
	player.gold = INITIAL_GOLD

	var monkey = BattleUnitScript.new()
	monkey.setup_from_data(
		MONKEY_ID, "monkey_king", config.get_piece("monkey_king"),
		"player", MONKEY_CELL, 2
	)
	monkey.entry_seq = state.next_entry_seq()
	monkey.entered_board_this_turn = false
	monkey.summoned_this_turn = false
	monkey.set_enhancements([HUADI_ID])
	player.add_unit(monkey)
	state.board.place(MONKEY_ID, MONKEY_CELL)

	var ally = BattleUnitScript.new()
	ally.setup_from_data(
		ALLY_ID, "ink_blade", config.get_piece("ink_blade"),
		"player", ALLY_CELL, 1
	)
	ally.entry_seq = state.next_entry_seq()
	ally.entered_board_this_turn = false
	ally.summoned_this_turn = false
	ally.max_hp = 20
	ally.hp = 20
	player.add_unit(ally)
	state.board.place(ALLY_ID, ALLY_CELL)

	var enemy = BattleUnitScript.new()
	enemy.setup_from_data(
		ENEMY_ID, "ink_blade", config.get_piece("ink_blade"),
		"enemy", ENEMY_CELL, 1
	)
	enemy.entry_seq = state.next_entry_seq()
	enemy.entered_board_this_turn = false
	enemy.summoned_this_turn = false
	enemy.max_hp = 20
	enemy.hp = 20
	state.get_player("enemy").add_unit(enemy)
	state.board.place(ENEMY_ID, ENEMY_CELL)


func _ok(state, role: String) -> void:
	if _done:
		return
	_done = true
	var ally = state.find_unit(ALLY_ID)
	var info: Dictionary = ProtectionShieldRulesScript.active_shield(state, "player")
	print("LAN_HUADI_OK role=%s active=%s pos=%s shields=%d seq=%d casts=%d gold=%d visual_batches=%d" % [
		role,
		state.active_side,
		str(ally.pos) if ally != null else "missing",
		ProtectionShieldRulesScript.all_active_shields(state).size(),
		int(state.shield_seq),
		int(state.get_player("player").protection_shield_casts_this_turn),
		int(state.get_player("player").gold),
		_client_visual_events.size(),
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
		and _huadi_state_complete(_flow.director.state):
		_ok(_flow.director.state, _role)
		return
	_fail(reason)


func _huadi_state_complete(state) -> bool:
	var ally = state.find_unit(ALLY_ID)
	return ally != null and ally.pos == MOVE_OUT_CELL \
		and not ProtectionShieldRulesScript.is_shielded(ally) \
		and int(state.shield_seq) == 2 \
		and ProtectionShieldRulesScript.all_active_shields(state).is_empty()


func _fail(message: String) -> void:
	if _done:
		return
	_done = true
	printerr("LAN_HUADI_FAIL role=%s: %s" % [_role, message])
	NetSession.leave_session()
	get_tree().quit(1)


func _read_arg(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback
