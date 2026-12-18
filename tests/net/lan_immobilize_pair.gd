extends Node

## 局域网定身术（猴哥 2★ 强化）双进程验证：
##   godot --headless --path . res://tests/net/lan_immobilize_pair.tscn -- --role=host
##   godot --headless --path . res://tests/net/lan_immobilize_pair.tscn -- --role=client --delay=1.0
## 期望：
##   房主 `use_enhancement {caster, enhancement:"monkey_enhance_dingshen", target}` 定身敌方棋子：
##   3 金 + 消耗行动、每己方回合 1 次、非法目标/金币不足被拒且不扣金；
##   `units[].immobilized_turns` / `immobilize_seq` / `immobilize_events[]` / 连续记录公开；
##   客机收到快照看到目标被定身、`immobilize_visual_requested` 收到 immobilize_cast；
##   敌方回合客机伪造越权 use_enhancement 被拒（不扣金/不改状态）；
##   敌方回合结束后定身到期（immobilize_expired / immobilized_turns 0 / 视觉事件）；
##   下一个己方回合连续定同一目标被拒、定另一目标成功；
##   房主 restart 广播新快照后定身状态清零；打印 LAN_IMMOBILIZE_OK。

const DEFAULT_PORT := 27035
const TIMEOUT := 45.0
const FLOW_SCRIPT := preload("res://scripts/match/online_turn_flow.gd")
const BOARD_SCRIPT := preload("res://scripts/board.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const ImmobilizeRulesScript := preload("res://core/rules/immobilize_rules.gd")

const DINGSHEN_ID := "monkey_enhance_dingshen"
const MONKEY_ID := "player_monkey_king_ds"
const TARGET_A := "enemy_blade_a_ds"
const TARGET_B := "enemy_blade_b_ds"
const HERO_ID := "player_hero"
const MONKEY_CELL := Vector2i(2, 5)
const TARGET_A_CELL := Vector2i(2, 1)
const TARGET_B_CELL := Vector2i(4, 1)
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
var _host_end := false
var _host_expiry := false
var _host_consecutive := false
var _host_restart := false
var _host_finish_wait := 0.0
var _host_next_wait := 0.0

var _client_saw_setup := false
var _client_saw_cast := false
var _client_forged_use := false
var _client_forged_wait := 0.0
var _client_ended := false
var _client_saw_expiry := false
var _client_saw_second_cast := false
var _client_saw_restart := false
var _client_visual_events: Array = []


func _ready() -> void:
	_role = _read_arg("--role", "host")
	var port := int(_read_arg("--port", str(DEFAULT_PORT)))
	var delay := float(_read_arg("--delay", "1.0"))
	NetSession.match_started.connect(_on_match_started)
	NetSession.net_error.connect(_on_net_error)
	NetSession.peer_left.connect(_on_peer_left)

	if _role == "host":
		var result: Dictionary = NetSession.host_lan(port, "定身术测试房")
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "host failed")))
			return
		print("LAN_IMMOBILIZE_HOST_READY port=%d" % port)
	else:
		await get_tree().create_timer(delay).timeout
		var result: Dictionary = NetSession.join_lan("127.0.0.1", port)
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "client failed")))
			return
		print("LAN_IMMOBILIZE_CLIENT_JOINED")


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
		print("LAN_IMMOBILIZE_HOST_SETUP gold=%d" % state.get_player("player").gold)
		return

	if _host_setup and not _host_cast and _since_start > 2.0:
		_host_cast = true
		if state.active_side != "player":
			_fail("host expected player turn, got %s" % state.active_side)
			return
		var player = state.get_player("player")
		var gold_before: int = player.gold

		# 非法目标（自己 / 己方英雄 / 空）不扣金、不耗行动、不记事件。
		var self_res: Dictionary = _flow.director.use_enhancement(MONKEY_ID, DINGSHEN_ID, MONKEY_ID)
		if bool(self_res.get("ok", false)):
			_fail("self target must be rejected")
			return
		var ally_res: Dictionary = _flow.director.use_enhancement(MONKEY_ID, DINGSHEN_ID, HERO_ID)
		if bool(ally_res.get("ok", false)):
			_fail("friendly hero target must be rejected")
			return
		var empty_res: Dictionary = _flow.director.use_enhancement(MONKEY_ID, DINGSHEN_ID, "")
		if bool(empty_res.get("ok", false)):
			_fail("empty target must be rejected")
			return
		# 金币不足：拒绝且不扣金/不耗行动。
		player.gold = 2
		var poor_res: Dictionary = _flow.director.use_enhancement(MONKEY_ID, DINGSHEN_ID, TARGET_A)
		player.gold = gold_before
		if bool(poor_res.get("ok", false)):
			_fail("insufficient gold must be rejected")
			return
		var monkey0 = state.find_unit(MONKEY_ID)
		if monkey0 == null or monkey0.has_acted_this_turn \
			or int(state.immobilize_seq) != 0 or int(player.gold) != gold_before \
			or str(player.last_immobilized_unit_id) != "":
			_fail("failed casts must not change gold/action/immobilize state")
			return

		# 正常施放：3 金 + 行动。
		if not _flow.request_use_enhancement(MONKEY_ID, DINGSHEN_ID, TARGET_A):
			_fail("host request_use_enhancement failed")
			return
		var target_a = state.find_unit(TARGET_A)
		if target_a == null or not ImmobilizeRulesScript.is_immobilized(target_a):
			_fail("host target A should be immobilized")
			return
		if int(player.gold) != gold_before - 3:
			_fail("immobilize should cost 3 gold, gold=%d" % int(player.gold))
			return
		var monkey = state.find_unit(MONKEY_ID)
		if monkey == null or not monkey.has_acted_this_turn:
			_fail("immobilize should consume the turn action")
			return
		if ImmobilizeRulesScript.immobilized_turns(target_a) != 1:
			_fail("immobilized target should have 1 remaining turn")
			return
		if int(state.immobilize_seq) != 1 or state.immobilize_events.is_empty() \
			or str((state.immobilize_events[0] as Dictionary).get("type", "")) != "immobilize_cast":
			_fail("host immobilize_cast event missing")
			return
		if str(player.last_immobilized_unit_id) != TARGET_A \
			or int(player.last_immobilized_turn_index) < 1:
			_fail("host consecutive record missing: %s / %d" % [
				str(player.last_immobilized_unit_id), int(player.last_immobilized_turn_index),
			])
			return
		# 每方每回合 1 次：同回合再定另一个目标也被拒，不扣金/不追加事件。
		var again: Dictionary = _flow.director.use_enhancement(MONKEY_ID, DINGSHEN_ID, TARGET_B)
		if bool(again.get("ok", false)) or int(state.immobilize_seq) != 1 \
			or int(player.gold) != gold_before - 3:
			_fail("second cast same turn must be rejected without side effects")
			return
		print("LAN_IMMOBILIZE_HOST_CAST target=%s gold=%d seq=%d" % [
			TARGET_A, int(player.gold), int(state.immobilize_seq),
		])
		return

	if _host_cast and not _host_end and _since_start > 3.0:
		_host_end = true
		_flow._sync.on_end_turn_pressed()
		if state.active_side != "enemy":
			_fail("host end turn should switch to enemy")
			return
		print("LAN_IMMOBILIZE_HOST_END_TURN")
		return

	# 等客机结束敌方回合回到己方回合；敌方回合结束时定身到期 + 连续记录保留。
	if _host_end and not _host_expiry and state.active_side == "player" \
		and state.phase == "TURN_ACTIONS":
		_host_next_wait += delta
		if _host_next_wait > 0.5:
			_host_expiry = true
			var target_a = state.find_unit(TARGET_A)
			if target_a == null or ImmobilizeRulesScript.is_immobilized(target_a):
				_fail("immobilize should expire at target side turn end")
				return
			if ImmobilizeRulesScript.immobilized_turns(target_a) != 0:
				_fail("expired target should have 0 remaining turns")
				return
			if int(state.immobilize_seq) != 2 or state.immobilize_events.is_empty() \
				or str((state.immobilize_events[0] as Dictionary).get("type", "")) \
					!= "immobilize_expired":
				_fail("host immobilize_expired event missing: seq=%d" % int(state.immobilize_seq))
				return
			var player = state.get_player("player")
			if str(player.last_immobilized_unit_id) != TARGET_A:
				_fail("expiry must not clear consecutive record")
				return
			var monkey = state.find_unit(MONKEY_ID)
			if monkey == null or monkey.has_acted_this_turn:
				_fail("new own turn should reset caster action")
				return
			print("LAN_IMMOBILIZE_HOST_EXPIRED seq=%d record=%s" % [
				int(state.immobilize_seq), str(player.last_immobilized_unit_id),
			])
		return

	# 连续限制：下一己方回合再定同一目标被拒；定另一目标成功（说明限制按 unit_id）。
	if _host_expiry and not _host_consecutive and state.active_side == "player":
		var player = state.get_player("player")
		var gold_before: int = player.gold
		var consecutive: Dictionary = _flow.director.use_enhancement(MONKEY_ID, DINGSHEN_ID, TARGET_A)
		if bool(consecutive.get("ok", false)) or int(state.immobilize_seq) != 2 \
			or int(player.gold) != gold_before:
			_fail("consecutive immobilize must be rejected without side effects: %s"
				% str(consecutive.get("error_code", "")))
			return
		var monkey1 = state.find_unit(MONKEY_ID)
		if monkey1 == null or monkey1.has_acted_this_turn:
			_fail("rejected consecutive cast must not consume action")
			return
		if not _flow.request_use_enhancement(MONKEY_ID, DINGSHEN_ID, TARGET_B):
			_fail("host cast on a different target should succeed")
			return
		var target_b = state.find_unit(TARGET_B)
		if target_b == null or not ImmobilizeRulesScript.is_immobilized(target_b):
			_fail("host target B should be immobilized")
			return
		if int(state.immobilize_seq) != 3 or int(player.gold) != gold_before - 3:
			_fail("second cast should spend gold and add one event")
			return
		if str(player.last_immobilized_unit_id) != TARGET_B:
			_fail("consecutive record should update to new target")
			return
		_host_consecutive = true
		print("LAN_IMMOBILIZE_HOST_CONSECUTIVE_REJECTED_AND_NEW_CAST seq=%d" % int(state.immobilize_seq))
		return

	# 重赛/新局：房主重建状态并广播新快照，定身状态/事件清零。
	if _host_consecutive and not _host_restart:
		_host_restart = true
		if not _flow.director.restart(int(state.shop_pool_seed) + 1):
			_fail("host restart failed")
			return
		_flow._pending = false
		_flow._broadcast_snapshot()
		_flow._refresh()
		if int(_flow.director.state.immobilize_seq) != 0 \
			or not _flow.director.state.immobilize_events.is_empty() \
			or str(_flow.director.state.get_player("player").last_immobilized_unit_id) != "":
			_fail("host fresh state must clear immobilize state")
			return
		print("LAN_IMMOBILIZE_HOST_RESTART seq=0")
		return

	if _host_restart:
		_host_finish_wait += delta
		if _host_finish_wait > 2.0:
			_ok(state, "host")


func _client_tick(state, delta: float) -> void:
	var monkey = state.find_unit(MONKEY_ID)
	var target_a = state.find_unit(TARGET_A)
	if not _client_saw_setup and monkey != null and target_a != null \
		and monkey.has_enhancement(DINGSHEN_ID):
		_client_saw_setup = true
		print("LAN_IMMOBILIZE_CLIENT_SAW_SETUP")

	if _client_saw_setup and not _client_saw_cast and target_a != null \
		and ImmobilizeRulesScript.is_immobilized(target_a):
		_client_saw_cast = true
		if int(state.immobilize_seq) != 1:
			_fail("client should see immobilize_seq 1, got %d" % int(state.immobilize_seq))
			return
		if state.immobilize_events.is_empty() \
			or str((state.immobilize_events[0] as Dictionary).get("type", "")) != "immobilize_cast":
			_fail("client should see immobilize_cast event")
			return
		if ImmobilizeRulesScript.immobilized_turns(target_a) != 1:
			_fail("client target A should have 1 immobilized turn")
			return
		if int(state.get_player("player").gold) != INITIAL_GOLD - 3:
			_fail("client should see 3 gold spent, got %d"
				% int(state.get_player("player").gold))
			return
		if str(state.get_player("player").last_immobilized_unit_id) != TARGET_A:
			_fail("client should see consecutive record")
			return
		if not _has_visual_event("immobilize_cast"):
			_fail("client did not receive immobilize_visual_requested for cast")
			return
		print("LAN_IMMOBILIZE_CLIENT_SAW_CAST target=%s gold=%d" % [
			TARGET_A, int(state.get_player("player").gold),
		])

	# 敌方回合：客机伪造越权 use_enhancement（用己方猴哥）被房主拒绝。
	if _client_saw_cast and not _client_forged_use and state.active_side == "enemy":
		_client_forged_use = true
		if not NetSession.send_match_command("use_enhancement", {
			"caster": MONKEY_ID,
			"enhancement": DINGSHEN_ID,
			"target": TARGET_B,
		}):
			_fail("client could not send forged immobilize command")
			return
		print("LAN_IMMOBILIZE_CLIENT_FORGED_USE_SENT")
		return

	if _client_forged_use and not _client_ended:
		_client_forged_wait += delta
		if _client_forged_wait > 0.8:
			var after_a = state.find_unit(TARGET_A)
			if after_a == null or not ImmobilizeRulesScript.is_immobilized(after_a):
				_fail("forged use_enhancement must not clear immobilize")
				return
			if int(state.immobilize_seq) != 1:
				_fail("forged use_enhancement must not add event")
				return
			if int(state.get_player("player").gold) != INITIAL_GOLD - 3:
				_fail("forged use_enhancement must not spend gold")
				return
			_client_ended = true
			print("LAN_IMMOBILIZE_CLIENT_SAW_REJECTION")
			_flow._sync.on_end_turn_pressed()
		return

	# 回到玩家回合：定身到期（公开事件 + 黄框解除）。
	if _client_ended and not _client_saw_expiry and state.active_side == "player" \
		and state.phase == "TURN_ACTIONS":
		_client_saw_expiry = true
		var expired_a = state.find_unit(TARGET_A)
		if expired_a != null and ImmobilizeRulesScript.is_immobilized(expired_a):
			_fail("client target A should no longer be immobilized")
			return
		if int(state.immobilize_seq) != 2 or state.immobilize_events.is_empty() \
			or str((state.immobilize_events[0] as Dictionary).get("type", "")) \
				!= "immobilize_expired":
			_fail("client should see immobilize_expired event")
			return
		if not _has_visual_event("immobilize_expired"):
			_fail("client did not receive immobilize_visual_requested for expiry")
			return
		print("LAN_IMMOBILIZE_CLIENT_SAW_EXPIRED seq=%d" % int(state.immobilize_seq))

	# 新房主快照：另一目标被定身 / seq 3 / 新视觉事件。
	if _client_saw_expiry and not _client_saw_second_cast and int(state.immobilize_seq) >= 3:
		_client_saw_second_cast = true
		var target_b = state.find_unit(TARGET_B)
		if target_b == null or not ImmobilizeRulesScript.is_immobilized(target_b):
			_fail("client target B should be immobilized")
			return
		if not _has_visual_event("immobilize_cast"):
			_fail("client did not receive visual event for second cast")
			return
		print("LAN_IMMOBILIZE_CLIENT_SAW_SECOND_CAST seq=%d" % int(state.immobilize_seq))

	# 重赛新快照覆盖：seq/events/连续记录清零。
	if _client_saw_second_cast and not _client_saw_restart \
		and int(state.immobilize_seq) == 0 and state.immobilize_events.is_empty():
		_client_saw_restart = true
		if str(state.get_player("player").last_immobilized_unit_id) != "":
			_fail("client consecutive record should clear on new snapshot")
			return
		print("LAN_IMMOBILIZE_CLIENT_SAW_RESTART seq=0")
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


func _on_immobilize_visual(events: Array) -> void:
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
		_flow.immobilize_visual_requested.connect(_on_immobilize_visual)
	_since_start = 0.0
	print("LAN_IMMOBILIZE_READY role=%s local_side=%s" % [_role, str(NetSession.local_side)])


func _add_units(state) -> void:
	var config = get_node_or_null("/root/ConfigDB")
	if config == null:
		_fail("ConfigDB missing for immobilize setup")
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
	monkey.set_enhancements([DINGSHEN_ID])
	player.add_unit(monkey)
	state.board.place(MONKEY_ID, MONKEY_CELL)

	var target_a := BattleUnitScript.new()
	target_a.setup_from_data(
		TARGET_A, "ink_blade", config.get_piece("ink_blade"),
		"enemy", TARGET_A_CELL, 1
	)
	target_a.entry_seq = state.next_entry_seq()
	target_a.entered_board_this_turn = false
	target_a.summoned_this_turn = false
	target_a.max_hp = 10
	target_a.hp = 10
	state.get_player("enemy").add_unit(target_a)
	state.board.place(TARGET_A, TARGET_A_CELL)

	var target_b := BattleUnitScript.new()
	target_b.setup_from_data(
		TARGET_B, "ink_blade", config.get_piece("ink_blade"),
		"enemy", TARGET_B_CELL, 1
	)
	target_b.entry_seq = state.next_entry_seq()
	target_b.entered_board_this_turn = false
	target_b.summoned_this_turn = false
	target_b.max_hp = 10
	target_b.hp = 10
	state.get_player("enemy").add_unit(target_b)
	state.board.place(TARGET_B, TARGET_B_CELL)


func _ok(state, role: String) -> void:
	if _done:
		return
	_done = true
	print("LAN_IMMOBILIZE_OK role=%s active=%s seq=%d gold=%d visual_batches=%d" % [
		role,
		state.active_side,
		int(state.immobilize_seq),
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
		and int(_flow.director.state.immobilize_seq) == 0:
		_ok(_flow.director.state, _role)
		return
	_fail(reason)


func _fail(message: String) -> void:
	if _done:
		return
	_done = true
	printerr("LAN_IMMOBILIZE_FAIL role=%s: %s" % [_role, message])
	NetSession.leave_session()
	get_tree().quit(1)


func _read_arg(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback
