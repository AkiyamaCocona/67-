extends Node

## 局域网救命毫毛（猴哥 3★ 强化）双进程协议验收：
##   godot --headless --path . res://tests/net/lan_haomao_pair.tscn -- --role=host
##   godot --headless --path . res://tests/net/lan_haomao_pair.tscn -- --role=client --delay=1.0
## 期望：无新命令（获取仍复用 use_cloud，本脚本直接构造等价状态），房主权威：
##   1) 3★ 猴哥有效救命毫毛致命拦截 → haomao_events[] 救回事件、满血落备战席空格、
##      客机镜像状态一致（bench 保留 unit_id/origin/spent）；
##   2) 七十二变复制来的无效副本（origin 非自身）致命时正常死亡、不产事件；
##   3) 客机伪造 set_haomao / use_enhancement(haomao) 被拒并回权威快照，状态不变；
##   4) 备战席无空格时不产救回事件、走完整死亡 + 定海神针亡语，客机同步；
##   5) 同批两次救回各产一条事件（去重键不吞）、haomao_seq 1→2 递增，重复快照不重播。

const DEFAULT_PORT := 27036
const TIMEOUT := 60.0
const FLOW_SCRIPT := preload("res://scripts/match/online_turn_flow.gd")
const BOARD_SCRIPT := preload("res://scripts/board.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const HaomaoRulesScript := preload("res://core/rules/haomao_rules.gd")

const HAOMAO_ID := "monkey_enhance_haomao"
const TREASURE_ID := "dinghai_shenzhen"

const MONKEY_A := "player_monkey_haomao_a"   # 3★ 有效，cell (2,1) → bench 4
const MONKEY_B := "player_monkey_haomao_b"   # 2★ 有效，cell (4,1) → bench 5
const MONKEY_C := "player_monkey_haomao_c"   # 1★ 有效，cell (6,1) → bench 0（6/2/7/3 开局上锁）
const MONKEY_INVALID := "player_monkey_haomao_invalid"  # origin 指向 A → 无效果
const MONKEY_FULL := "player_monkey_haomao_full"        # 有效但备战席满 → 真死 + 亡语

const CELL_A := Vector2i(2, 1)
const CELL_B := Vector2i(4, 1)
const CELL_C := Vector2i(6, 1)
const CELL_INVALID := Vector2i(2, 2)
const CELL_FULL := Vector2i(4, 2)
const CELL_REDEPLOY := Vector2i(2, 6)

const HP_A := 31
const HP_B := 22
const HP_C := 13
const HP_INVALID := 17
const HP_FULL := 9
const INITIAL_GOLD := 100

var _role := "host"
var _elapsed := 0.0
var _since_start := 0.0
var _done := false
var _starting := false
var _flow = null
var _board = null

# 房主阶段
var _host_setup := false
var _host_ab := false
var _host_c := false
var _host_dup := false
var _host_redeploy := false
var _host_ended := false
var _host_invalid_shown := false
var _host_invalid_dead := false
var _host_no_space := false
var _host_finish_wait := 0.0

# 客机阶段
var _client_saw_setup := false
var _client_saw_ab := false
var _client_saw_c := false
var _client_saw_redeploy := false
var _client_forged := false
var _client_forged_wait := 0.0
var _client_saw_rejection := false
var _client_saw_invalid := false
var _client_saw_invalid_dead := false
var _client_saw_no_space := false
var _base_gold := -1
var _base_seq := -1
var _base_events_size := -1
var _base_bench_signature := ""
var _base_a_spent := false

# 客机记录每次快照的救回摘要（验证 seq 1 两条事件、seq 2 一条、重复快照不重播）
var _snapshots_seen: Array = []


func _ready() -> void:
	_role = _read_arg("--role", "host")
	var port := int(_read_arg("--port", str(DEFAULT_PORT)))
	var delay := float(_read_arg("--delay", "1.0"))
	NetSession.match_started.connect(_on_match_started)
	NetSession.net_error.connect(_on_net_error)
	NetSession.peer_left.connect(_on_peer_left)
	if _role != "host":
		NetSession.match_snapshot_received.connect(_on_snapshot_received)

	if _role == "host":
		var result: Dictionary = NetSession.host_lan(port, "救命毫毛测试房")
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "host failed")))
			return
		print("LAN_HAOMAO_HOST_READY port=%d" % port)
	else:
		await get_tree().create_timer(delay).timeout
		var result: Dictionary = NetSession.join_lan("127.0.0.1", port)
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "client failed")))
			return
		print("LAN_HAOMAO_CLIENT_JOINED")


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


# ---------------------------------------------------------------------------
# 房主：构造并触发（致命拦截 / 救回 / 真死全在核心执行）
# ---------------------------------------------------------------------------

func _host_tick(state, delta: float) -> void:
	if not _host_setup and _since_start > 1.2:
		_host_setup = true
		_add_units(state)
		_broadcast()
		print("LAN_HAOMAO_HOST_SETUP gold=%d" % int(state.get_player("player").gold))
		return

	if _host_setup and not _host_ab and _since_start > 2.0:
		_host_ab = true
		_expect_valid(state.find_unit(MONKEY_A), MONKEY_A)
		_expect_valid(state.find_unit(MONKEY_B), MONKEY_B)
		# 同批两次致命拦截：两条事件，seq 仅 +1（去重键含 seq/unit_id/from_cell/bench_index）。
		state.find_unit(MONKEY_A).take_damage(999)
		state.find_unit(MONKEY_B).take_damage(999)
		# resolve_deaths 返回的是「死亡移除」列表；救下 = 没有死亡，故应为空。
		var deaths: Array = _resolve(state)
		if not deaths.is_empty():
			_fail("rescued units must not be counted as deaths: %s" % str(deaths))
			return
		_assert_rescue_seq(state, 1, 2, [MONKEY_A, MONKEY_B], [4, 5], [HP_A, HP_B])
		_assert_bench_rescued(state, 4, MONKEY_A, HP_A)
		_assert_bench_rescued(state, 5, MONKEY_B, HP_B)
		_broadcast()
		print("LAN_HAOMAO_HOST_AB_RESCUED seq=1 events=2")
		return

	if _host_ab and not _host_c and _since_start > 2.8:
		_host_c = true
		state.find_unit(MONKEY_C).take_damage(999)
		var deaths: Array = _resolve(state)
		if not deaths.is_empty():
			_fail("rescued C must not be counted as death: %s" % str(deaths))
			return
		# 备战席 6/2/7/3 开局上锁，first_empty_bench_for_merge 跳过，C 落在解锁空格 0。
		_assert_rescue_seq(state, 2, 1, [MONKEY_C], [0], [HP_C])
		_assert_bench_rescued(state, 0, MONKEY_C, HP_C)
		_broadcast()
		print("LAN_HAOMAO_HOST_C_RESCUED seq=2 events=1")
		return

	if _host_c and not _host_dup and _since_start > 3.4:
		_host_dup = true
		# 完全相同的快照重发：seq 不变、事件不变（客机不应重播）。
		_broadcast()
		return

	if _host_dup and not _host_redeploy and _since_start > 4.0:
		_host_redeploy = true
		# 再上阵：备战席保留的身份/绑定/spent 恢复到 units[]，公开 haomao_state=spent。
		var result: Dictionary = _flow.director.deploy_from_bench(4, CELL_REDEPLOY)
		if not bool(result.get("ok", false)):
			_fail("host redeploy failed: %s" % str(result.get("error_code", "")))
			return
		var redeployed = state.find_unit(MONKEY_A)
		if redeployed == null or HaomaoRulesScript.state_of(redeployed) != "spent":
			_fail("redeployed monkey should be haomao_state=spent")
			return
		if str((redeployed.enhancement_origins as Dictionary).get(HAOMAO_ID, "")) != MONKEY_A:
			_fail("redeployed monkey should keep origin binding")
			return
		_broadcast()
		print("LAN_HAOMAO_HOST_REDEPLOY state=spent")
		return

	if _host_redeploy and not _host_ended and _since_start > 4.6:
		_host_ended = true
		_flow._sync.on_end_turn_pressed()
		if state.active_side != "enemy":
			_fail("host end turn should switch to enemy")
			return
		print("LAN_HAOMAO_HOST_END_TURN")
		return

	# 等客机伪造命令被拒并结束敌方回合；回到玩家回合后再验无效副本与无空格真死。
	if _host_ended and not _host_invalid_shown and _since_start > 6.0 \
		and state.active_side == "player" and state.phase == "TURN_ACTIONS":
		_host_invalid_shown = true
		var invalid = state.find_unit(MONKEY_INVALID)
		if invalid == null or HaomaoRulesScript.state_of(invalid) != "invalid":
			_fail("host invalid copy should report haomao_state=invalid")
			return
		_broadcast()
		print("LAN_HAOMAO_HOST_INVALID_SHOWN")
		return

	if _host_invalid_shown and not _host_invalid_dead and _since_start > 6.7 \
		and state.active_side == "player":
		_host_invalid_dead = true
		var before_seq: int = int(state.haomao_seq)
		state.find_unit(MONKEY_INVALID).take_damage(999)
		var deaths: Array = _resolve(state)
		if state.find_unit(MONKEY_INVALID) != null or not deaths.has(MONKEY_INVALID):
			_fail("invalid copy should die normally (no rescue)")
			return
		if int(state.haomao_seq) != before_seq:
			_fail("invalid copy must not produce rescue event")
			return
		_broadcast()
		print("LAN_HAOMAO_HOST_INVALID_DIED seq=%d" % int(state.haomao_seq))
		return

	if _host_invalid_dead and not _host_no_space and _since_start > 7.5 \
		and state.active_side == "player":
		_host_no_space = true
		var player = state.get_player("player")
		# 填满备战席剩余空格（4/5/6 已被救回占用，B 从 5 仍在、C 在 6；A 已再上阵腾出 4）。
		for i in [4, 7, 0, 1, 2, 3]:
			player.set_bench_piece(i, "ink_blade", 1)
		var before_seq: int = int(state.haomao_seq)
		state.find_unit(MONKEY_FULL).take_damage(999)
		var deaths: Array = _resolve(state)
		if state.find_unit(MONKEY_FULL) != null or not deaths.has(MONKEY_FULL):
			_fail("no-space monkey should die normally (no rescue)")
			return
		if int(state.haomao_seq) != before_seq:
			_fail("no-space death must not produce rescue event")
			return
		if not state.board.has_ground_treasure(CELL_FULL):
			_fail("no-space death should leave dinghai deathrattle ground treasure")
			return
		_broadcast()
		print("LAN_HAOMAO_HOST_NO_SPACE_DIED seq=%d ground=1" % int(state.haomao_seq))
		return

	if _host_no_space:
		_host_finish_wait += delta
		if _host_finish_wait > 2.0:
			_ok(state, "host")


# ---------------------------------------------------------------------------
# 房主辅助
# ---------------------------------------------------------------------------

func _add_units(state) -> void:
	var config = get_node_or_null("/root/ConfigDB")
	if config == null:
		_fail("ConfigDB missing for haomao setup")
		return
	var player = state.get_player("player")
	player.gold = INITIAL_GOLD
	_add_monkey(state, config, MONKEY_A, CELL_A, 3, HP_A, MONKEY_A, "")
	_add_monkey(state, config, MONKEY_B, CELL_B, 2, HP_B, MONKEY_B, "")
	_add_monkey(state, config, MONKEY_C, CELL_C, 1, HP_C, MONKEY_C, "")
	# 复制体：origin 指向 A（非自身），从获得起「无效果」。
	_add_monkey(state, config, MONKEY_INVALID, CELL_INVALID, 3, HP_INVALID, MONKEY_A, "")
	# 有效但带定海神针：无空格真死时验证亡语地面宝器。
	_add_monkey(state, config, MONKEY_FULL, CELL_FULL, 2, HP_FULL, MONKEY_FULL, TREASURE_ID)


func _add_monkey(state, config, unit_id: String, cell: Vector2i, star: int, \
	hp: int, origin_id: String, treasure_id: String) -> void:
	var monkey = BattleUnitScript.new()
	monkey.setup_from_data(
		unit_id, "monkey_king", config.get_piece("monkey_king"), "player", cell, star
	)
	monkey.entry_seq = state.next_entry_seq()
	monkey.entered_board_this_turn = false
	monkey.summoned_this_turn = false
	monkey.max_hp = hp
	monkey.hp = hp
	monkey.set_enhancements([HAOMAO_ID])
	monkey.enhancement_origins = {HAOMAO_ID: origin_id}
	monkey.haomao_spent = false
	if treasure_id != "":
		monkey.equip_treasure(treasure_id)
	state.get_player("player").add_unit(monkey)
	state.board.place(unit_id, cell)


func _resolve(state) -> Array:
	if _flow.director == null:
		return []
	return MatchFlowScript.resolve_deaths(
		state,
		_flow.director.abilities,
		_flow.director.treasures,
		_flow.director.effect_rng
	)


func _broadcast() -> void:
	_flow._broadcast_snapshot()
	_flow._refresh()


func _expect_valid(unit, unit_id: String) -> void:
	if unit == null or HaomaoRulesScript.state_of(unit) != "valid":
		_fail("unit %s should be haomao valid, got %s" % [
			unit_id, "missing" if unit == null else HaomaoRulesScript.state_of(unit)
		])


func _assert_rescue_seq(state, seq: int, events_size: int, unit_ids: Array, \
	bench_indexes: Array, full_hps: Array) -> void:
	if int(state.haomao_seq) != seq:
		_fail("expected haomao_seq %d, got %d" % [seq, int(state.haomao_seq)])
		return
	if state.haomao_events.size() != events_size:
		_fail("expected %d haomao events, got %d" % [
			events_size, state.haomao_events.size()
		])
		return
	for i in events_size:
		var event: Dictionary = state.haomao_events[i]
		if str(event.get("type", "")) != "haomao_rescue":
			_fail("event %d should be haomao_rescue" % i)
			return
		if str(event.get("unit_id", "")) != str(unit_ids[i]):
			_fail("event %d unit_id mismatch: %s" % [i, str(event.get("unit_id", ""))])
			return
		if int(event.get("bench_index", -1)) != int(bench_indexes[i]):
			_fail("event %d bench_index mismatch: expect=%d got=%d" % [
				i, int(bench_indexes[i]), int(event.get("bench_index", -1))
			])
			return
		if int(event.get("full_hp", -1)) != int(full_hps[i]):
			_fail("event %d full_hp mismatch: %d" % [i, int(event.get("full_hp", -1))])
			return


func _assert_bench_rescued(state, bench_index: int, unit_id: String, hp: int) -> void:
	var player = state.get_player("player")
	var entry: Dictionary = player.bench_entry(bench_index)
	if str(entry.get("unit_id", "")) != unit_id \
		or not bool(entry.get("haomao_spent", false)):
		_fail("bench[%d] should keep unit_id/spent: %s" % [bench_index, str(entry)])
		return
	var origins: Dictionary = entry.get("enhancement_origins", {})
	if str(origins.get(HAOMAO_ID, "")) != unit_id:
		_fail("bench[%d] should keep origin binding" % bench_index)
		return


# ---------------------------------------------------------------------------
# 客机：只读公开快照，不执行规则、不预测
# ---------------------------------------------------------------------------

func _on_snapshot_received(snapshot: Dictionary) -> void:
	var events = snapshot.get("haomao_events", [])
	var ids: Array = []
	if typeof(events) == TYPE_ARRAY:
		for raw in events:
			if typeof(raw) == TYPE_DICTIONARY:
				ids.append(str((raw as Dictionary).get("unit_id", "")))
	_snapshots_seen.append({
		"seq": int(snapshot.get("haomao_seq", 0)),
		"ids": ids,
	})


func _client_tick(state, delta: float) -> void:
	if not _client_saw_setup and state.find_unit(MONKEY_A) != null \
		and HaomaoRulesScript.state_of(state.find_unit(MONKEY_A)) == "valid":
		_client_saw_setup = true
		var origins: Dictionary = state.find_unit(MONKEY_A).enhancement_origins
		if str(origins.get(HAOMAO_ID, "")) != MONKEY_A:
			_fail("client should see valid origin binding")
			return
		print("LAN_HAOMAO_CLIENT_SAW_SETUP")

	if _client_saw_setup and not _client_saw_ab and int(state.haomao_seq) == 1 \
		and state.haomao_events.size() == 2:
		_client_saw_ab = true
		_client_assert_batch(state, [MONKEY_A, MONKEY_B], [4, 5])
		print("LAN_HAOMAO_CLIENT_SAW_AB_RESCUE seq=1 events=2")

	if _client_saw_ab and not _client_saw_c and int(state.haomao_seq) == 2 \
		and state.haomao_events.size() == 1:
		_client_saw_c = true
		_client_assert_single(state, MONKEY_C, 0)
		# 之前 seq=1 的快照确实带两条事件（连续事件未被去重键吞掉）。
		var saw_two := false
		for seen in _snapshots_seen:
			if int(seen.get("seq", 0)) == 1 \
				and (seen.get("ids", []) as Array).size() == 2:
				saw_two = true
		if not saw_two:
			_fail("client never saw seq=1 snapshot with two rescue events")
			return
		print("LAN_HAOMAO_CLIENT_SAW_C_RESCUE seq=2 events=1")

	if _client_saw_c and not _client_saw_redeploy and state.find_unit(MONKEY_A) != null \
		and HaomaoRulesScript.state_of(state.find_unit(MONKEY_A)) == "spent":
		_client_saw_redeploy = true
		var unit = state.find_unit(MONKEY_A)
		if int(unit.hp) != int(unit.max_hp) \
			or str((unit.enhancement_origins as Dictionary).get(HAOMAO_ID, "")) != MONKEY_A:
			_fail("client redeployed monkey should be full hp and keep origin")
			return
		print("LAN_HAOMAO_CLIENT_SAW_REDEPLOY state=spent")

	if _client_saw_redeploy and not _client_forged and state.active_side == "enemy":
		_client_forged = true
		_base_gold = int(state.get_player("player").gold)
		_base_seq = int(state.haomao_seq)
		_base_events_size = state.haomao_events.size()
		_base_a_spent = bool(state.find_unit(MONKEY_A).haomao_spent)
		_base_bench_signature = _bench_signature(state)
		if not NetSession.send_match_command("set_haomao", {
			"unit_id": MONKEY_A, "haomao_spent": false, "hp": 999, "gold": 9999
		}):
			_fail("client could not send forged set_haomao command")
			return
		if not NetSession.send_match_command("use_enhancement", {
			"caster": MONKEY_A, "enhancement": HAOMAO_ID
		}):
			_fail("client could not send forged haomao enhancement command")
			return
		print("LAN_HAOMAO_CLIENT_FORGED_SENT")
		return

	if _client_forged and not _client_saw_rejection:
		_client_forged_wait += delta
		if _client_forged_wait > 0.8:
			_client_saw_rejection = true
			if int(state.get_player("player").gold) != _base_gold \
				or int(state.haomao_seq) != _base_seq \
				or state.haomao_events.size() != _base_events_size \
				or bool(state.find_unit(MONKEY_A).haomao_spent) != _base_a_spent \
				or _bench_signature(state) != _base_bench_signature:
				_fail("forged haomao command must not change authoritative state")
				return
			print("LAN_HAOMAO_CLIENT_SAW_REJECTION seq=%d" % int(state.haomao_seq))
			_flow._sync.on_end_turn_pressed()
		return

	if _client_saw_rejection and not _client_saw_invalid and state.active_side == "player":
		var invalid = state.find_unit(MONKEY_INVALID)
		if invalid != null and HaomaoRulesScript.state_of(invalid) == "invalid":
			_client_saw_invalid = true
			print("LAN_HAOMAO_CLIENT_SAW_INVALID")

	if _client_saw_invalid and not _client_saw_invalid_dead \
		and state.find_unit(MONKEY_INVALID) == null and int(state.haomao_seq) == 2:
		_client_saw_invalid_dead = true
		if state.haomao_events.size() != 1 \
			or str((state.haomao_events[0] as Dictionary).get("unit_id", "")) != MONKEY_C:
			_fail("invalid-copy death must not add a rescue event")
			return
		print("LAN_HAOMAO_CLIENT_SAW_INVALID_DEATH")

	if _client_saw_invalid_dead and not _client_saw_no_space \
		and state.find_unit(MONKEY_FULL) == null and int(state.haomao_seq) == 2:
		_client_saw_no_space = true
		if state.haomao_events.size() != 1 \
			or not state.board.has_ground_treasure(CELL_FULL):
			_fail("no-space death must not add event and should leave ground treasure")
			return
		print("LAN_HAOMAO_CLIENT_SAW_NO_SPACE_DEATH")
		_ok(state, "client")


func _client_assert_batch(state, unit_ids: Array, bench_indexes: Array) -> void:
	for i in unit_ids.size():
		var event: Dictionary = state.haomao_events[i]
		if str(event.get("unit_id", "")) != str(unit_ids[i]):
			_fail("client event %d unit_id mismatch" % i)
			return
		if int(event.get("bench_index", -1)) != int(bench_indexes[i]):
			_fail("client event %d bench_index mismatch" % i)
			return
		var entry: Dictionary = state.get_player("player").bench_entry(int(bench_indexes[i]))
		if str(entry.get("unit_id", "")) != str(unit_ids[i]) \
			or not bool(entry.get("haomao_spent", false)):
			_fail("client bench[%d] missing rescued identity/spent" % int(bench_indexes[i]))
			return
		if state.find_unit(str(unit_ids[i])) != null:
			_fail("rescued unit %s should leave the board" % str(unit_ids[i]))
			return


func _client_assert_single(state, unit_id: String, bench_index: int) -> void:
	if state.haomao_events.size() != 1:
		_fail("client should have exactly one current event at seq 2")
		return
	var event: Dictionary = state.haomao_events[0]
	if str(event.get("unit_id", "")) != unit_id \
		or int(event.get("bench_index", -1)) != bench_index:
		_fail("client seq=2 event mismatch")
		return
	var entry: Dictionary = state.get_player("player").bench_entry(bench_index)
	if str(entry.get("unit_id", "")) != unit_id \
		or not bool(entry.get("haomao_spent", false)):
		_fail("client bench[%d] missing rescued identity/spent" % bench_index)
		return


func _bench_signature(state) -> String:
	var out: Array = []
	var bench: Array = state.get_player("player").bench
	for i in bench.size():
		var entry = bench[i]
		if typeof(entry) == TYPE_DICTIONARY and not (entry as Dictionary).is_empty():
			out.append("%d:%s:%s" % [
				i, str((entry as Dictionary).get("unit_id", "")),
				str((entry as Dictionary).get("piece_id", ""))
			])
	return str(out)


# ---------------------------------------------------------------------------
# 生命周期
# ---------------------------------------------------------------------------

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
	print("LAN_HAOMAO_READY role=%s local_side=%s" % [_role, str(NetSession.local_side)])


func _ok(state, role: String) -> void:
	if _done:
		return
	_done = true
	print("LAN_HAOMAO_OK role=%s active=%s seq=%d events=%d ground=%d" % [
		role,
		state.active_side,
		int(state.haomao_seq),
		state.haomao_events.size(),
		1 if state.board.has_ground_treasure(CELL_FULL) else 0,
	])
	NetSession.leave_session()
	get_tree().quit(0)


func _haomao_state_complete(state) -> bool:
	return int(state.haomao_seq) == 2 \
		and state.find_unit(MONKEY_INVALID) == null \
		and state.find_unit(MONKEY_FULL) == null \
		and state.board.has_ground_treasure(CELL_FULL)


func _on_net_error(_code: int, message: String) -> void:
	if not _done:
		_fail("net error: " + message)


func _on_peer_left(reason: String) -> void:
	if _done:
		return
	if _flow != null and _flow.director != null and _flow.director.state != null \
		and _haomao_state_complete(_flow.director.state):
		_ok(_flow.director.state, _role)
		return
	_fail(reason)


func _fail(message: String) -> void:
	if _done:
		return
	_done = true
	printerr("LAN_HAOMAO_FAIL role=%s: %s" % [_role, message])
	NetSession.leave_session()
	get_tree().quit(1)


func _read_arg(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback
