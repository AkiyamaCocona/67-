extends Node

## 局域网峰哥（format 36 引入：divine_shield_seq/divine_shield_events 破盾回盾
## divine_shield_echo 恰好 8 字段）双进程协议验收（真实命令链路）：
##   godot --headless --path . res://tests/net/lan_feng_ge_pair.tscn -- --role=host
##   godot --headless --path . res://tests/net/lan_feng_ge_pair.tscn -- --role=client --delay=0.8
## 期望（format 37 契约，无新命令 / 无新同步 signal / 无新隐藏信息）：
##   1) 房主预置：p_feng（峰哥自带圣盾与援盾被动）(2,6)、p_ally1/p_ally2（带圣盾）(3,6)/(4,6)，
##      敌方 e_atk1/e_atk2/e_atk3（atk16 rng2）(2,5)/(3,5)/(4,5)；快照 format=37、seq=0；
##   2) 房主真实 end_turn → 敌方回合 1；客机伪造 set_divine_shield_events /
##      set_divine_shield_seq / set_gold → 房主拒绝 + resync >= 3 次，状态不变；
##   3) 客机真实 attack_unit e_atk1→p_feng：破 p_feng 自己的盾，exclude_self 生效 → 无事件 seq=0；
##   4) 客机真实 attack_unit e_atk2→p_ally1：破友方盾 → p_feng 获盾、公开事件 1 条 8 字段；
##   5) 客机真实 attack_unit e_atk3→p_ally2：p_feng 已有盾 → 不新增事件 seq 仍 1；
##   6) 客机真实 end_turn → 玩家回合 2，房主/客机最终状态一致；客机只发命令 / 应用快照，
##      不本地判定 / 不预测 / 不回滚。打印 LAN_FENGGE_OK。

const DEFAULT_PORT := 27051
const TIMEOUT := 90.0
const FLOW_SCRIPT := preload("res://scripts/match/online_turn_flow.gd")
const BOARD_SCRIPT := preload("res://scripts/board.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const SnapshotScript := preload("res://core/net/match_snapshot.gd")
const SnapshotFormatScript := preload("res://core/net/match_snapshot_format.gd")
const FengGeFormatScript := preload("res://core/net/match_snapshot_format_feng_ge.gd")
const StarRulesScript := preload("res://core/rules/star_rules.gd")
const KeywordRulesScript := preload("res://core/rules/keyword_rules.gd")
const EchoRulesScript := preload("res://core/rules/divine_shield_echo_rules.gd")

const PIECE_FENG_GE := "feng_ge"
const PIECE_ATTACKER := "ink_blade"
const ABILITY_YUNDUN := "feng_ge_yundun"
const P_FENG_CELL := Vector2i(2, 6)
const P_ALLY1_CELL := Vector2i(3, 6)
const P_ALLY2_CELL := Vector2i(4, 6)
const E_ATK1_CELL := Vector2i(2, 5)
const E_ATK2_CELL := Vector2i(3, 5)
const E_ATK3_CELL := Vector2i(4, 5)
const INITIAL_GOLD := 100
const HERO_BASE_HP := 30
const EVENT_FIELDS := [
	"type", "caster_id", "caster_side", "broken_unit_id", "broken_side",
	"broken_cell", "caster_cell", "ability_id",
]
const EXPECTED_ECHO := {
	"type": "divine_shield_echo", "caster_id": "p_feng", "caster_side": "player",
	"broken_unit_id": "p_ally1", "broken_side": "player",
	"broken_cell": {"col": P_ALLY1_CELL.x, "row": P_ALLY1_CELL.y},
	"caster_cell": {"col": P_FENG_CELL.x, "row": P_FENG_CELL.y},
	"ability_id": ABILITY_YUNDUN,
}

var _role := "host"
var _elapsed := 0.0
var _since_start := 0.0
var _done := false
var _starting := false
var _flow = null
var _board = null

# 房主阶段
var _host_stage := 0
var _host_stage_wait := 0.0
var _host_final_checked := false
var _host_finish_wait := 0.0

# 客机阶段
var _client_snapshot_count := 0
var _client_last_snapshot: Dictionary = {}
var _client_saw_format := false
var _client_saw_setup := false
var _client_saw_enemy_start := false
var _client_forged := false
var _client_forge_base := 0
var _client_rejection_wait := 0.0
var _client_rejection_checked := false
var _client_saw_self_break := false
var _client_saw_echo := false
var _client_saw_no_dup := false
var _client_sent_end := false
var _client_final_checked := false
var _client_finish_wait := 0.0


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
		var result: Dictionary = NetSession.host_lan(port, "峰哥援盾测试房")
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "host failed")))
			return
		print("LAN_FENGGE_HOST_READY port=%d" % port)
	else:
		await get_tree().create_timer(delay).timeout
		var result: Dictionary = NetSession.join_lan("127.0.0.1", port)
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "client failed")))
			return
		print("LAN_FENGGE_CLIENT_JOINED")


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
# 房主：预置棋子 → end_turn → 接收客机真实攻击命令并广播快照
# ---------------------------------------------------------------------------

func _host_tick(state, delta: float) -> void:
	_host_stage_wait += delta
	if _host_stage == 0 and _since_start > 1.2:
		_host_stage = 1
		_host_stage_wait = 0.0
		_host_setup(state)
		return
	if _host_stage == 1 and _host_stage_wait > 1.0:
		_host_stage = 2
		_host_stage_wait = 0.0
		_host_end_turn(state)
		return
	if _host_stage == 2 and str(state.active_side) == "player" and int(state.round) >= 2:
		_host_stage = 3
		if not _host_final_check(state):
			return
		_host_final_checked = true
		_host_finish_wait = 0.0
		print("LAN_FENGGE_HOST_FINAL round=%d seq=%d events=%d" % [
			int(state.round), int(state.divine_shield_seq),
			(state.divine_shield_events as Array).size()
		])
		return
	if _host_final_checked:
		_host_finish_wait += delta
		if _host_finish_wait > 1.6 and _host_final_check(state):
			_ok(state, "host")


func _host_setup(state) -> void:
	if int(SnapshotFormatScript.FORMAT_VERSION) < 37:
		_fail("host expected snapshot format >= 37, got %d" % int(SnapshotFormatScript.FORMAT_VERSION))
		return
	if str(state.active_side) != "player" or int(state.round) != 1:
		_fail("host expected player round 1 at setup, got active=%s round=%d" % [
			str(state.active_side), int(state.round)
		])
		return
	var config = get_node_or_null("/root/ConfigDB")
	if config == null:
		_fail("ConfigDB missing for feng_ge setup")
		return
	var feng_data: Dictionary = config.get_piece(PIECE_FENG_GE)
	var atk_data: Dictionary = config.get_piece(PIECE_ATTACKER)
	if feng_data.is_empty() or atk_data.is_empty():
		_fail("ConfigDB missing feng_ge / ink_blade")
		return
	var ability: Dictionary = config.get_ability(ABILITY_YUNDUN)
	if not EchoRulesScript.is_echo_passive(ability):
		_fail("ConfigDB feng_ge_yundun is not a valid echo passive")
		return
	# entry_seq 顺序：峰哥在前，随后两名带盾友方，最后三名敌方攻击者。
	_add_unit(state, "p_feng", PIECE_FENG_GE, feng_data, "player", P_FENG_CELL, 0, 0)
	_add_unit(state, "p_ally1", PIECE_ATTACKER, atk_data, "player", P_ALLY1_CELL, 20, 0)
	_add_unit(state, "p_ally2", PIECE_ATTACKER, atk_data, "player", P_ALLY2_CELL, 20, 0)
	_add_unit(state, "e_atk1", PIECE_ATTACKER, atk_data, "enemy", E_ATK1_CELL, 20, 16)
	_add_unit(state, "e_atk2", PIECE_ATTACKER, atk_data, "enemy", E_ATK2_CELL, 20, 16)
	_add_unit(state, "e_atk3", PIECE_ATTACKER, atk_data, "enemy", E_ATK3_CELL, 20, 16)
	for ally_id in ["p_feng", "p_ally1", "p_ally2"]:
		var unit = state.find_unit(ally_id)
		if unit == null:
			_fail("host setup missing %s" % ally_id)
			return
		KeywordRulesScript.add_keyword(unit, "divine_shield", 1)
	if not _check_shield(state, "p_feng", true) \
		or not _check_shield(state, "p_ally1", true) \
		or not _check_shield(state, "p_ally2", true):
		return
	if int(state.divine_shield_seq) != 0 or not (state.divine_shield_events as Array).is_empty():
		_fail("host setup expected empty divine_shield events")
		return
	if not _host_check_snapshot(state, 0):
		return
	_broadcast()
	print("LAN_FENGGE_HOST_SETUP active=player seq=0 gold=%d format=%d" % [
		INITIAL_GOLD, int(SnapshotFormatScript.FORMAT_VERSION)
	])


func _host_end_turn(state) -> void:
	if str(state.active_side) != "player":
		_fail("host end turn expected player turn, got %s" % str(state.active_side))
		return
	_flow._on_end_turn_pressed()
	if str(state.active_side) != "enemy" or int(state.round) != 1:
		_fail("host end turn should switch to enemy round 1, got active=%s round=%d" % [
			str(state.active_side), int(state.round)
		])
		return
	if int(state.divine_shield_seq) != 0:
		_fail("host enemy turn start should have no echo events")
		return
	_broadcast()
	print("LAN_FENGGE_HOST_ENEMY_TURN seq=0")


func _host_final_check(state) -> bool:
	if str(state.active_side) != "player" or int(state.round) != 2:
		return false
	if int(state.divine_shield_seq) != 1 or (state.divine_shield_events as Array).size() != 1:
		return _fail_bool("host final expected seq=1 / 1 event, got %d / %d" % [
			int(state.divine_shield_seq), (state.divine_shield_events as Array).size()
		])
	if not _check_event(state, 0, EXPECTED_ECHO):
		return false
	if not _check_shield(state, "p_feng", true) \
		or not _check_shield(state, "p_ally1", false) \
		or not _check_shield(state, "p_ally2", false):
		return false
	return _host_check_snapshot(state, 1)


func _host_check_snapshot(state, expected_seq: int) -> bool:
	var snapshot: Dictionary = SnapshotScript.capture(state, "enemy")
	if int(snapshot.get("format", 0)) < 37:
		_fail("host snapshot format expected >= 37, got %d" % int(snapshot.get("format", 0)))
		return false
	if not SnapshotScript.is_valid(snapshot):
		_fail("host captured format 37 snapshot invalid")
		return false
	if snapshot.has("shop_pool_remaining"):
		_fail("host online snapshot must not leak shop pool remaining")
		return false
	for key in ["divine_shield_seq", "divine_shield_events"]:
		if not snapshot.has(key):
			_fail("host format 37 snapshot missing %s" % key)
			return false
	if int(snapshot.get("divine_shield_seq", -1)) != expected_seq \
		or (snapshot.get("divine_shield_events", []) as Array).size() != expected_seq:
		_fail("host snapshot divine_shield_seq/events mismatch: seq=%d events=%d expect %d" % [
			int(snapshot.get("divine_shield_seq", -1)),
			(snapshot.get("divine_shield_events", []) as Array).size(), expected_seq
		])
		return false
	for raw in snapshot.get("divine_shield_events", []):
		if typeof(raw) != TYPE_DICTIONARY or (raw as Dictionary).size() != 8:
			_fail("host snapshot divine_shield_echo should expose exactly 8 fields")
			return false
	var players: Dictionary = snapshot.get("players", {})
	if (players["player"] as Dictionary).has("shop_slots") \
		or (players["player"] as Dictionary).has("shop_locked"):
		_fail("host snapshot leaked opponent shop to viewer=enemy")
		return false
	if not (players["enemy"] as Dictionary).has("shop_slots"):
		_fail("host snapshot missing viewer own shop_slots")
		return false
	return true


func _has_shield(state, unit_id: String) -> bool:
	var unit = state.find_unit(unit_id)
	return unit != null and int(unit.keyword_value("divine_shield")) > 0


func _check_shield(state, unit_id: String, expected: bool) -> bool:
	var unit = state.find_unit(unit_id)
	if unit == null:
		return _fail_bool("missing unit %s" % unit_id)
	var has_shield := int(unit.keyword_value("divine_shield")) > 0
	if has_shield != expected:
		return _fail_bool("unit %s divine_shield=%s expect %s" % [
			unit_id, str(has_shield), str(expected)
		])
	return true


func _check_event(state, index: int, expected: Dictionary) -> bool:
	var events: Array = state.divine_shield_events
	if index < 0 or index >= events.size():
		return _fail_bool("divine_shield_events missing index %d (size %d)" % [index, events.size()])
	var event: Dictionary = events[index]
	if event.size() != 8:
		return _fail_bool("divine_shield_echo should have exactly 8 fields, got %d" % event.size())
	for field in EVENT_FIELDS:
		if not event.has(field):
			return _fail_bool("divine_shield_echo missing field %s" % field)
	for key in expected:
		if event.get(key, null) != expected[key]:
			return _fail_bool("divine_shield_echo %s=%s expect %s" % [
				key, str(event.get(key, null)), str(expected[key])
			])
	return true


func _add_unit(
	state, unit_id: String, piece_id: String, data: Dictionary, side: String,
	cell: Vector2i, hp: int, atk_override: int
) -> void:
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, piece_id, data, side, cell, 1)
	StarRulesScript.apply_to_unit(unit, data)
	if hp > 0:
		unit.hp = hp
	if atk_override > 0:
		unit.atk = atk_override
		unit.rng = 2
		unit.attack_pattern = "any"
	unit.entry_seq = state.next_entry_seq()
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.has_acted_this_turn = false
	state.get_player(side).add_unit(unit)
	if not state.board.place(unit_id, cell):
		_fail("host could not place %s at %s" % [unit_id, str(cell)])


func _broadcast() -> void:
	_flow._broadcast_snapshot()
	_flow._refresh()


# ---------------------------------------------------------------------------
# 客机：只读公开快照（format 37 + 8 字段事件），不本地执行规则
# ---------------------------------------------------------------------------

func _on_snapshot_received(snapshot: Dictionary) -> void:
	_client_snapshot_count += 1
	_client_last_snapshot = snapshot.duplicate(true)
	var problem := _validate_snapshot(snapshot)
	if problem != "":
		_fail(problem)
		return
	_client_saw_format = true


func _validate_snapshot(snapshot: Dictionary) -> String:
	var format := int(snapshot.get("format", 0))
	if format < 37:
		return "client expected format >= 37, got %d" % format
	if snapshot.has("shop_pool_remaining"):
		return "online snapshot must not leak shop pool remaining"
	for key in ["divine_shield_seq", "divine_shield_events"]:
		if not snapshot.has(key):
			return "format 37 snapshot missing %s" % key
	if int(snapshot.get("divine_shield_seq", -1)) \
		!= (snapshot.get("divine_shield_events", []) as Array).size():
		return "format 37 snapshot divine_shield_seq != divine_shield_events.size()"
	for raw in snapshot.get("divine_shield_events", []):
		if typeof(raw) != TYPE_DICTIONARY or (raw as Dictionary).size() != 8:
			return "format 37 snapshot divine_shield_echo should expose exactly 8 fields"
	var players: Dictionary = snapshot.get("players", {})
	if (players["player"] as Dictionary).has("shop_slots") \
		or (players["player"] as Dictionary).has("shop_locked"):
		return "snapshot leaked opponent shop to viewer=enemy"
	if not SnapshotScript.is_valid(snapshot):
		return "format 37 snapshot failed validation"
	return ""


func _client_tick(state, delta: float) -> void:
	if not _client_saw_format:
		return
	if not _client_saw_setup:
		_client_tick_setup(state)
		return
	if not _client_saw_enemy_start:
		_client_tick_enemy_start(state)
		return
	if not _client_rejection_checked:
		_client_tick_rejection(state, delta)
		return
	if not _client_saw_no_dup:
		_client_tick_attacks(state)
		return
	_client_tick_final(state, delta)


func _client_tick_setup(state) -> void:
	if int(state.round) == 1 and str(state.active_side) == "player" \
		and int(state.divine_shield_seq) == 0 \
		and state.find_unit("p_feng") != null and state.find_unit("p_ally1") != null \
		and state.find_unit("e_atk1") != null:
		if not _client_check_setup(state):
			return
		_client_saw_setup = true
		print("LAN_FENGGE_CLIENT_SAW_SETUP format=%d seq=0" % int(_client_last_snapshot.get("format", 0)))


func _client_tick_enemy_start(state) -> void:
	if str(state.active_side) == "enemy" and int(state.round) == 1 \
		and int(state.divine_shield_seq) == 0:
		_client_saw_enemy_start = true
		_client_send_forged(state)


func _client_tick_rejection(state, delta: float) -> void:
	_client_rejection_wait += delta
	if _client_snapshot_count >= _client_forge_base + 3:
		_client_rejection_checked = true
		if not _client_check_rejection(state):
			return
		print("LAN_FENGGE_CLIENT_SAW_REJECTION resync=%d seq=0" % [
			_client_snapshot_count - _client_forge_base
		])
		_client_send_attack("e_atk1", "p_feng", 1)
		return
	if _client_rejection_wait > 5.0:
		_fail("forged commands should trigger authoritative resync snapshots (got %d)" % [
			_client_snapshot_count - _client_forge_base
		])


func _client_tick_attacks(state) -> void:
	if not _client_saw_self_break:
		if not _has_shield(state, "p_feng") and int(state.divine_shield_seq) == 0 \
			and bool(state.find_unit("e_atk1").has_acted_this_turn):
			_client_saw_self_break = true
			print("LAN_FENGGE_CLIENT_SAW_SELF_BREAK seq=0")
			_client_send_attack("e_atk2", "p_ally1", 2)
		return
	if not _client_saw_echo:
		_client_tick_echo(state)
		return
	_client_tick_no_dup(state)


func _client_tick_echo(state) -> void:
	if int(state.divine_shield_seq) == 1 and _has_shield(state, "p_feng") \
		and bool(state.find_unit("e_atk2").has_acted_this_turn):
		if not _check_event(state, 0, EXPECTED_ECHO):
			return
		_client_saw_echo = true
		print("LAN_FENGGE_CLIENT_SAW_ECHO seq=1 caster=p_feng broken=p_ally1")
		_client_send_attack("e_atk3", "p_ally2", 3)


func _client_tick_no_dup(state) -> void:
	if int(state.divine_shield_seq) == 1 and _has_shield(state, "p_feng") \
		and not _has_shield(state, "p_ally2") \
		and bool(state.find_unit("e_atk3").has_acted_this_turn):
		_client_saw_no_dup = true
		print("LAN_FENGGE_CLIENT_SAW_NO_DUP seq=1")
		_client_send_end_turn()


func _client_tick_final(state, delta: float) -> void:
	if not _client_final_checked:
		if str(state.active_side) == "player" and int(state.round) >= 2 \
			and int(state.divine_shield_seq) == 1:
			if not _check_event(state, 0, EXPECTED_ECHO) \
				or not _check_shield(state, "p_feng", true) \
				or not _check_shield(state, "p_ally1", false) \
				or not _check_shield(state, "p_ally2", false):
				return
			_client_final_checked = true
			_client_finish_wait = 0.0
			print("LAN_FENGGE_CLIENT_FINAL round=%d seq=1 events=1" % int(state.round))
		return
	_client_finish_wait += delta
	if _client_finish_wait > 1.5:
		_ok(state, "client")


func _client_check_setup(state) -> bool:
	if int(state.get_player("player").gold) != INITIAL_GOLD:
		return _fail_bool("client setup player gold mismatch")
	if int(state.divine_shield_seq) != 0 or not (state.divine_shield_events as Array).is_empty():
		return _fail_bool("client setup divine_shield events should be empty")
	if not _check_shield(state, "p_feng", true) \
		or not _check_shield(state, "p_ally1", true) \
		or not _check_shield(state, "p_ally2", true):
		return false
	if int(_client_last_snapshot.get("format", 0)) < 37 \
		or int(_client_last_snapshot.get("divine_shield_seq", -1)) != 0:
		return _fail_bool("client setup snapshot fields mismatch")
	return _expect_hero(state, "player", HERO_BASE_HP) \
		and _expect_hero(state, "enemy", HERO_BASE_HP)


func _client_send_forged(state) -> void:
	_client_forged = true
	_client_forge_base = _client_snapshot_count
	if not NetSession.send_match_command("set_divine_shield_events", {
		"divine_shield_seq": 99, "divine_shield_events": [],
	}):
		_fail("client could not send forged set_divine_shield_events")
		return
	if not NetSession.send_match_command("set_divine_shield_seq", {"divine_shield_seq": 99}):
		_fail("client could not send forged set_divine_shield_seq")
		return
	if not NetSession.send_match_command("set_gold", {"side": "enemy", "gold": 9999}):
		_fail("client could not send forged set_gold")
		return
	# 客机只发命令：发送后本地镜像不得预先改变（不本地预测 / 不本地改事件或金币）。
	if int(state.divine_shield_seq) != 0 \
		or int(state.get_player("enemy").gold) != INITIAL_GOLD:
		_fail("client locally applied forged command before host snapshot")
		return
	print("LAN_FENGGE_CLIENT_FORGED_SENT active=%s" % str(state.active_side))


func _client_check_rejection(state) -> bool:
	if int(state.divine_shield_seq) != 0 or not (state.divine_shield_events as Array).is_empty():
		return _fail_bool("forged commands changed divine_shield state")
	if int(state.get_player("enemy").gold) != INITIAL_GOLD:
		return _fail_bool("forged commands changed gold")
	if str(state.active_side) != "enemy" or int(state.round) != 1:
		return _fail_bool("forged commands changed turn")
	return _check_shield(state, "p_feng", true)


func _client_send_attack(attacker: String, target: String, step: int) -> void:
	if not NetSession.send_match_command("attack_unit", {
		"attacker": attacker, "target": target,
	}):
		_fail("client could not send attack_unit step %d" % step)
		return
	print("LAN_FENGGE_CLIENT_ATTACK_%d %s->%s" % [step, attacker, target])


func _client_send_end_turn() -> void:
	_client_sent_end = true
	_flow._sync.on_end_turn_pressed()
	print("LAN_FENGGE_CLIENT_END_TURN")


func _expect_hero(state, side: String, hp: int) -> bool:
	var hero = state.get_hero(side)
	if hero == null or int(hero.hp) != hp or int(hero.max_hp) != hp:
		return _fail_bool("%s hero expected %d/%d" % [side, hp, hp])
	return true


func _fail_bool(message: String) -> bool:
	_fail(message)
	return false


# ---------------------------------------------------------------------------
# 生命周期 / 接线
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
	print("LAN_FENGGE_READY role=%s local_side=%s" % [_role, str(NetSession.local_side)])


func _ok(state, role: String) -> void:
	if _done:
		return
	_done = true
	print("LAN_FENGGE_OK role=%s active=%s round=%d seq=%d events=%d" % [
		role, str(state.active_side), int(state.round), int(state.divine_shield_seq),
		(state.divine_shield_events as Array).size()
	])
	NetSession.leave_session()
	get_tree().quit(0)


func _on_net_error(_code: int, message: String) -> void:
	if not _done:
		_fail("net error: " + message)


func _on_peer_left(reason: String) -> void:
	if _done:
		return
	if _role == "host" and _flow != null and _flow.director != null \
		and _flow.director.state != null and _host_final_checked:
		_ok(_flow.director.state, "host")
		return
	if _role == "client" and _client_final_checked:
		_ok(_flow.director.state, "client")
		return
	_fail(reason)


func _fail(message: String) -> void:
	if _done:
		return
	_done = true
	printerr("LAN_FENGGE_FAIL role=%s: %s" % [_role, message])
	NetSession.leave_session()
	get_tree().quit(1)


func _read_arg(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback
