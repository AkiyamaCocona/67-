extends Node

## 局域网哲宇·炎之男（format 37：three_point_seq/events 17 字段、freeze_seq/events 9 字段、
## units[].next_shot_buff / frozen_turns）双进程协议验收（真实命令链路）：
##   godot --headless --path . res://tests/net/lan_zheyu_pair.tscn -- --role=host
##   godot --headless --path . res://tests/net/lan_zheyu_pair.tscn -- --role=client --delay=0.8
## 期望（format 37 契约，无新命令 / 无新同步 signal / 无新隐藏信息，房主 three_point_rng 权威）：
##   1) 房主预置 p_zhe1（1★ 满血）、p_zhe2（3★ 残血 2/32 + 火眼金睛免费技能）、
##      e_dummy/e_kill；seed=1 → 首掷 43.96（1★ 40% 打铁）、次掷 43.51（3★ 90% 命中）；
##   2) p_zhe1 → e_dummy：打铁公开事件 hit=false/damage=0/目标 HP 未变、seq=1；
##   3) p_zhe2 释放「炎之三分」：3 金、不消耗行动、条件含等号（2 <= 32×25%）、
##      three_point_cast 事件 seq=2、next_shot_buff=true；
##   4) p_zhe2 → e_kill（hp4）：命中 ×3.0 造成 12 伤害、目标进入 pending_death，
##      three_point_shot hit=true/frozen_turns=2 + freeze_applied reason=three_point_kill，
##      p_zhe2 frozen_turns=2；
##   5) 冻结期间连免费技能 monkey_enhance_huoyan 与普攻都被拒、无新事件、金币不变；
##   6) 客机伪造 set_gold / set_three_point_events / set_freeze_events 被拒 resync >= 3；
##   7) 冻结按拥有者自己回合结束 -1（自冻 2 → 玩家回合 1 结束 1 → 玩家回合 2 结束 0，
##      freeze_expired 后客机镜像同步）；
##   8) 客机只读公开事件新切片回放、不本地掷骰 / 不预测 / 不回滚。打印 LAN_ZHEYU_OK。

const DEFAULT_PORT := 27053
const TIMEOUT := 90.0
const FLOW_SCRIPT := preload("res://scripts/match/online_turn_flow.gd")
const BOARD_SCRIPT := preload("res://scripts/board.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const SnapshotScript := preload("res://core/net/match_snapshot.gd")
const SnapshotFormatScript := preload("res://core/net/match_snapshot_format.gd")
const ZheyuFormatScript := preload("res://core/net/match_snapshot_format_zheyu.gd")
const StarRulesScript := preload("res://core/rules/star_rules.gd")
const ThreePointRulesScript := preload("res://core/rules/three_point_rules.gd")
const FreezeRulesScript := preload("res://core/rules/freeze_rules.gd")

const PIECE_ZHE_YU := "zhe_yu"
const PIECE_DUMMY := "ink_blade"
const ABILITY_ACTIVE := "zheyu_yanzhisanfen"
const ENHANCEMENT_HUOYAN := "monkey_enhance_huoyan"
const P_ZHE1_CELL := Vector2i(2, 6)
const P_ZHE2_CELL := Vector2i(4, 6)
const E_DUMMY_CELL := Vector2i(2, 3)
const E_KILL_CELL := Vector2i(4, 3)
const INITIAL_GOLD := 100
const HERO_BASE_HP := 30
const THREE_POINT_EVENT_FIELDS := [
	"type", "caster_id", "target_id", "cell", "target_cell",
	"hit", "chance", "roll", "multiplier", "buffed", "chase",
	"damage", "hp_lost", "target_hp", "dodged", "immune", "frozen_turns",
]
const FREEZE_EVENT_FIELDS := [
	"type", "caster_id", "unit_id", "side", "owner_side",
	"reason", "remaining_turns", "cell", "effect_id",
]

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
var _client_saw_miss := false
var _client_saw_cast := false
var _client_saw_kill := false
var _client_saw_freeze := false
var _client_saw_frozen_reject := false
var _client_forged := false
var _client_forge_base := 0
var _client_rejection_wait := 0.0
var _client_rejection_checked := false
var _client_saw_expire := false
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
		var result: Dictionary = NetSession.host_lan(port, "哲宇三分测试房")
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "host failed")))
			return
		print("LAN_ZHEYU_HOST_READY port=%d" % port)
	else:
		await get_tree().create_timer(delay).timeout
		var result: Dictionary = NetSession.join_lan("127.0.0.1", port)
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "client failed")))
			return
		print("LAN_ZHEYU_CLIENT_JOINED")


func _process(delta: float) -> void:
	if _done:
		return
	_elapsed += delta
	if _elapsed > TIMEOUT:
		_fail("timeout host_stage=%d client_miss=%s cast=%s kill=%s freeze=%s" % [
			_host_stage, str(_client_saw_miss), str(_client_saw_cast),
			str(_client_saw_kill), str(_client_saw_freeze)
		])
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
# 房主：预置棋子 → 打铁 / 3★ 主动 / 命中自冻 / 冻结拒绝 → 越权拒绝 → 到期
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
		_host_step_miss(state)
		return
	if _host_stage == 2 and _host_stage_wait > 0.7:
		_host_stage = 3
		_host_stage_wait = 0.0
		_host_step_cast(state)
		return
	if _host_stage == 3 and _host_stage_wait > 0.7:
		_host_stage = 4
		_host_stage_wait = 0.0
		_host_step_kill_freeze(state)
		return
	if _host_stage == 4 and _host_stage_wait > 0.7:
		_host_stage = 5
		_host_stage_wait = 0.0
		_host_step_frozen_reject(state)
		return
	if _host_stage == 5 and _host_stage_wait > 0.7:
		_host_stage = 6
		_host_stage_wait = 0.0
		_host_end_turn_to_enemy(state)
		return
	# 客机在敌方回合发伪造命令（房主拒绝 resync）+ 真实 end_turn → 玩家回合 2。
	if _host_stage == 6 and str(state.active_side) == "player" and int(state.round) >= 2:
		_host_stage = 7
		_host_stage_wait = 0.0
		if not _host_final_check(state):
			return
		print("LAN_ZHEYU_HOST_FINAL round=2 frozen=1 tp_seq=3 freeze_seq=1")
		return
	if _host_stage == 7 and _host_stage_wait > 1.0:
		_host_stage = 9
		_host_stage_wait = 0.0
		_host_end_turn_to_expire(state)
		return
	if _host_stage == 9:
		if not _host_check_expire(state):
			return
		if not _host_final_checked:
			_host_final_checked = true
			_host_finish_wait = 0.0
			print("LAN_ZHEYU_HOST_EXPIRE freeze_seq=2 frozen=0")
		return
	if _host_final_checked:
		_host_finish_wait += delta
		if _host_finish_wait > 1.5 and _host_check_expire(state):
			_ok(state, "host")


func _host_setup(state) -> void:
	if int(SnapshotFormatScript.FORMAT_VERSION) != 37:
		_fail("host expected format 37, got %d" % int(SnapshotFormatScript.FORMAT_VERSION))
		return
	if SnapshotFormatScript.ACCEPTED_FORMATS != [36, 37]:
		_fail("host expected ACCEPTED_FORMATS [36,37]")
		return
	if str(state.active_side) != "player" or int(state.round) != 1:
		_fail("host expected player round 1 at setup")
		return
	var config = get_node_or_null("/root/ConfigDB")
	if config == null:
		_fail("ConfigDB missing")
		return
	var zhe_data: Dictionary = config.get_piece(PIECE_ZHE_YU)
	var dummy_data: Dictionary = config.get_piece(PIECE_DUMMY)
	if zhe_data.is_empty() or dummy_data.is_empty():
		_fail("ConfigDB missing zhe_yu / ink_blade")
		return
	# 固定房主 RNG 种子：首掷 43.96 >= 40（1★ 打铁），次掷 43.51 < 90（3★ 命中）。
	state.shop_pool_seed = 1
	ThreePointRulesScript.reset_rng(state)
	_add_unit(state, "p_zhe1", PIECE_ZHE_YU, zhe_data, "player", P_ZHE1_CELL, 1, 8, 0, 4, 3)
	_add_unit(state, "p_zhe2", PIECE_ZHE_YU, zhe_data, "player", P_ZHE2_CELL, 3, 2, 32, 4, 3)
	var p_zhe2 = state.find_unit("p_zhe2")
	p_zhe2.set_enhancements([ENHANCEMENT_HUOYAN])
	_add_unit(state, "e_dummy", PIECE_DUMMY, dummy_data, "enemy", E_DUMMY_CELL, 1, 20, 20, 1, 1)
	_add_unit(state, "e_kill", PIECE_DUMMY, dummy_data, "enemy", E_KILL_CELL, 1, 4, 4, 1, 1)
	if not _host_check_snapshot(state, 0, 0):
		return
	_broadcast()
	print("LAN_ZHEYU_HOST_SETUP format=37 tp_seq=0 freeze_seq=0 gold=%d p2_hp=2 e_kill_hp=4" % INITIAL_GOLD)


func _host_step_miss(state) -> void:
	if not _flow._requests.request_attack_unit("p_zhe1", "e_dummy", E_DUMMY_CELL):
		_fail("host 1★ attack_unit rejected")
		return
	if int(ZheyuFormatScript.three_point_seq_of(state)) != 1:
		_fail("host miss expected three_point_seq=1")
		return
	var event: Dictionary = ZheyuFormatScript.three_point_events_of(state)[0]
	if str(event.get("type", "")) != "three_point_shot" \
		or bool(event.get("hit", true)) \
		or int(event.get("damage", -1)) != 0 \
		or absf(float(event.get("chance", 0.0)) - 40.0) > 0.01 \
		or float(event.get("roll", 0.0)) < 40.0:
		_fail("host miss event shape mismatch: %s" % str(event))
		return
	var dummy = state.find_unit("e_dummy")
	if dummy == null or int(dummy.hp) != 20 or not bool(state.find_unit("p_zhe1").has_acted_this_turn):
		_fail("host miss should not damage target but should consume attack")
		return
	if not _host_check_snapshot(state, 1, 0):
		return
	_broadcast()
	print("LAN_ZHEYU_HOST_MISS tp_seq=1 chance=40 roll=%.2f damage=0" % float(event.get("roll", 0.0)))


func _host_step_cast(state) -> void:
	var gold_before := int(state.get_player("player").gold)
	if not _flow._requests.request_use_ability("p_zhe2", ABILITY_ACTIVE, ""):
		_fail("host 3★ active cast rejected (self hp 2 <= 32*25%)")
		return
	var p_zhe2 = state.find_unit("p_zhe2")
	if int(state.get_player("player").gold) != gold_before - 3 \
		or bool(p_zhe2.has_acted_this_turn) \
		or not ThreePointRulesScript.next_shot_buff(p_zhe2):
		_fail("host 3★ cast should cost 3 gold, be free, and set next_shot_buff")
		return
	if int(ZheyuFormatScript.three_point_seq_of(state)) != 2 \
		or int(ZheyuFormatScript.freeze_seq_of(state)) != 0:
		_fail("host 3★ cast expected tp_seq=2 / freeze_seq=0")
		return
	var event: Dictionary = ZheyuFormatScript.three_point_events_of(state)[1]
	if str(event.get("type", "")) != "three_point_cast" \
		or str(event.get("caster_id", "")) != "p_zhe2" \
		or not bool(event.get("buffed", false)):
		_fail("host 3★ cast event mismatch: %s" % str(event))
		return
	if not _host_check_snapshot(state, 2, 0):
		return
	_broadcast()
	print("LAN_ZHEYU_HOST_CAST tp_seq=2 gold=%d acted=false buff=true" % int(state.get_player("player").gold))


func _host_step_kill_freeze(state) -> void:
	if not _flow._requests.request_attack_unit("p_zhe2", "e_kill", E_KILL_CELL):
		_fail("host 3★ buffed attack rejected")
		return
	if state.find_unit("e_kill") != null:
		_fail("host 3★ buffed attack should kill e_kill")
		return
	if int(ZheyuFormatScript.three_point_seq_of(state)) != 3 \
		or int(ZheyuFormatScript.freeze_seq_of(state)) != 1:
		_fail("host kill expected tp_seq=3 / freeze_seq=1")
		return
	var shot: Dictionary = ZheyuFormatScript.three_point_events_of(state)[2]
	if str(shot.get("type", "")) != "three_point_shot" \
		or not bool(shot.get("hit", false)) \
		or absf(float(shot.get("chance", 0.0)) - 90.0) > 0.01 \
		or absf(float(shot.get("multiplier", 0.0)) - 3.0) > 0.01 \
		or int(shot.get("damage", 0)) < 4 \
		or int(shot.get("frozen_turns", 0)) != 2:
		_fail("host kill shot event mismatch: %s" % str(shot))
		return
	var freeze: Dictionary = ZheyuFormatScript.freeze_events_of(state)[0]
	if str(freeze.get("type", "")) != "freeze_applied" \
		or str(freeze.get("reason", "")) != "three_point_kill" \
		or str(freeze.get("unit_id", "")) != "p_zhe2" \
		or int(freeze.get("remaining_turns", 0)) != 2:
		_fail("host self freeze event mismatch: %s" % str(freeze))
		return
	var p_zhe2 = state.find_unit("p_zhe2")
	if FreezeRulesScript.frozen_turns(p_zhe2) != 2 or ThreePointRulesScript.next_shot_buff(p_zhe2):
		_fail("host p_zhe2 should be frozen 2 turns with buff consumed")
		return
	if not _host_check_snapshot(state, 3, 1):
		return
	_broadcast()
	print("LAN_ZHEYU_HOST_KILL_FREEZE tp_seq=3 freeze_seq=1 frozen=2 damage=%d" % int(shot.get("damage", 0)))


func _host_step_frozen_reject(state) -> void:
	var gold_before := int(state.get_player("player").gold)
	# 冻结中：免费技能（火眼金睛）与普攻都被拒绝，且零副作用。
	if _flow._requests.request_use_enhancement("p_zhe2", ENHANCEMENT_HUOYAN, "e_dummy"):
		_fail("frozen unit should not be able to cast free skill")
		return
	if _flow._requests.request_attack_unit("p_zhe2", "e_dummy", E_DUMMY_CELL):
		_fail("frozen unit should not be able to attack")
		return
	if int(ZheyuFormatScript.three_point_seq_of(state)) != 3 \
		or int(ZheyuFormatScript.freeze_seq_of(state)) != 1 \
		or int(state.get_player("player").gold) != gold_before:
		_fail("frozen rejection should be zero side effect")
		return
	_broadcast()
	print("LAN_ZHEYU_HOST_FROZEN_REJECT tp_seq=3 freeze_seq=1 gold=%d" % gold_before)


func _host_end_turn_to_enemy(state) -> void:
	if str(state.active_side) != "player":
		_fail("host end turn expected player")
		return
	_flow._on_end_turn_pressed()
	if str(state.active_side) != "enemy" or int(state.round) != 1:
		_fail("host end turn should switch to enemy round 1")
		return
	_broadcast()
	print("LAN_ZHEYU_HOST_ENEMY_TURN round=1 frozen=1")


func _host_final_check(state) -> bool:
	if str(state.active_side) != "player" or int(state.round) != 2:
		return false
	if int(ZheyuFormatScript.three_point_seq_of(state)) != 3 \
		or int(ZheyuFormatScript.freeze_seq_of(state)) != 1:
		return _fail_bool("host final expected tp_seq=3 / freeze_seq=1")
	if not _check_three_point_event(state, 0, false, 0.0, 40.0) \
		or not _check_three_point_event(state, 1, false, 0.0, 0.0) \
		or not _check_three_point_event(state, 2, true, 2, 90.0):
		return false
	var p_zhe2 = state.find_unit("p_zhe2")
	if p_zhe2 == null or FreezeRulesScript.frozen_turns(p_zhe2) != 1:
		return _fail_bool("host final p_zhe2 frozen_turns != 1: got %d effects=%s freeze_seq=%d" % [
			-1 if p_zhe2 == null else FreezeRulesScript.frozen_turns(p_zhe2),
			str([] if p_zhe2 == null else p_zhe2.timed_effects),
			int(ZheyuFormatScript.freeze_seq_of(state))
		])
	return _host_check_snapshot(state, 3, 1)


func _host_end_turn_to_expire(state) -> void:
	if str(state.active_side) != "player" or int(state.round) != 2:
		_fail("host expire end turn expected player round 2")
		return
	_flow._on_end_turn_pressed()
	if str(state.active_side) != "enemy" or int(state.round) != 2:
		_fail("host expire end turn should switch to enemy round 2")
		return
	_broadcast()
	print("LAN_ZHEYU_HOST_EXPIRE_TURN active=enemy round=2")


func _host_check_expire(state) -> bool:
	if str(state.active_side) != "enemy" or int(state.round) != 2:
		return false
	if int(ZheyuFormatScript.freeze_seq_of(state)) != 2:
		return _fail_bool("host expire expected freeze_seq=2")
	var event: Dictionary = ZheyuFormatScript.freeze_events_of(state)[1]
	if str(event.get("type", "")) != "freeze_expired" \
		or str(event.get("unit_id", "")) != "p_zhe2" \
		or int(event.get("remaining_turns", -1)) != 0:
		return _fail_bool("host expire event mismatch: %s" % str(event))
	var p_zhe2 = state.find_unit("p_zhe2")
	if p_zhe2 == null or FreezeRulesScript.frozen_turns(p_zhe2) != 0:
		return _fail_bool("host p_zhe2 expected frozen_turns=0 after owner turn end")
	return _host_check_snapshot(state, 3, 2)


func _host_check_snapshot(state, expected_tp: int, expected_freeze: int) -> bool:
	var snapshot: Dictionary = SnapshotScript.capture(state, "enemy")
	if int(snapshot.get("format", 0)) != 37:
		_fail("host snapshot expected format 37, got %d" % int(snapshot.get("format", 0)))
		return false
	if not SnapshotScript.is_valid(snapshot):
		_fail("host captured format 37 snapshot invalid")
		return false
	if snapshot.has("shop_pool_remaining"):
		_fail("host online snapshot must not leak shop pool remaining")
		return false
	for key in ["three_point_seq", "three_point_events", "freeze_seq", "freeze_events"]:
		if not snapshot.has(key):
			_fail("host format 37 snapshot missing %s" % key)
			return false
	if int(snapshot.get("three_point_seq", -1)) != expected_tp \
		or (snapshot.get("three_point_events", []) as Array).size() != expected_tp:
		_fail("host three_point_seq/events mismatch")
		return false
	if int(snapshot.get("freeze_seq", -1)) != expected_freeze \
		or (snapshot.get("freeze_events", []) as Array).size() != expected_freeze:
		_fail("host freeze_seq/events mismatch")
		return false
	for raw in snapshot.get("three_point_events", []):
		if typeof(raw) != TYPE_DICTIONARY or (raw as Dictionary).size() != 17:
			_fail("host three point event should expose exactly 17 fields")
			return false
	for raw in snapshot.get("freeze_events", []):
		if typeof(raw) != TYPE_DICTIONARY or (raw as Dictionary).size() != 9:
			_fail("host freeze event should expose exactly 9 fields")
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


func _check_three_point_event(state, index: int, hit: bool,
		frozen_turns: int, chance: float) -> bool:
	var events: Array = ZheyuFormatScript.three_point_events_of(state)
	if index < 0 or index >= events.size():
		return _fail_bool("three_point_events missing index %d" % index)
	var event: Dictionary = events[index]
	if event.size() != 17:
		return _fail_bool("three_point event should have exactly 17 fields")
	for field in THREE_POINT_EVENT_FIELDS:
		if not event.has(field):
			return _fail_bool("three_point event missing field %s" % field)
	if bool(event.get("hit", false)) != hit \
		or int(event.get("frozen_turns", -1)) != frozen_turns \
		or absf(float(event.get("chance", -1.0)) - chance) > 0.01:
		return _fail_bool("three_point event %d mismatch: %s" % [index, str(event)])
	return true


func _add_unit(
	state, unit_id: String, piece_id: String, data: Dictionary, side: String,
	cell: Vector2i, star: int, hp: int, max_hp: int, atk_override: int, rng_override: int
) -> void:
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, piece_id, data, side, cell, star)
	StarRulesScript.apply_to_unit(unit, data)
	unit.max_hp = max_hp
	unit.hp = hp
	if atk_override > 0:
		unit.atk = atk_override
	if rng_override > 0:
		unit.rng = rng_override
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
# 客机：只读公开快照（format 37），伪造命令被拒，按公开事件切片回放
# ---------------------------------------------------------------------------

func _on_snapshot_received(snapshot: Dictionary) -> void:
	_client_snapshot_count += 1
	_client_last_snapshot = snapshot.duplicate(true)
	var problem := _validate_snapshot(snapshot)
	if problem != "":
		_fail(problem)
		return
	_client_saw_format = true
	# 客机表现链：只读公开事件新切片回放（不本地掷骰 / 不预测 / 不回滚）。
	var presentation = _flow._snapshot_apply._zheyu_presentation if _flow != null \
		and _flow._snapshot_apply != null else null
	if presentation != null:
		presentation.check(_flow.director.state)


func _validate_snapshot(snapshot: Dictionary) -> String:
	var format := int(snapshot.get("format", 0))
	if format != 37:
		return "client expected format 37, got %d" % format
	if snapshot.has("shop_pool_remaining"):
		return "online snapshot must not leak shop pool remaining"
	for key in ["three_point_seq", "three_point_events", "freeze_seq", "freeze_events"]:
		if not snapshot.has(key):
			return "format 37 snapshot missing %s" % key
	if int(snapshot.get("three_point_seq", -1)) \
		!= (snapshot.get("three_point_events", []) as Array).size():
		return "three_point_seq != three_point_events.size()"
	if int(snapshot.get("freeze_seq", -1)) \
		!= (snapshot.get("freeze_events", []) as Array).size():
		return "freeze_seq != freeze_events.size()"
	for raw in snapshot.get("three_point_events", []):
		if typeof(raw) != TYPE_DICTIONARY or (raw as Dictionary).size() != 17:
			return "three_point event should expose exactly 17 fields"
	for raw in snapshot.get("freeze_events", []):
		if typeof(raw) != TYPE_DICTIONARY or (raw as Dictionary).size() != 9:
			return "freeze event should expose exactly 9 fields"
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
	if not _client_saw_miss:
		_client_tick_miss(state)
		return
	if not _client_saw_cast:
		_client_tick_cast(state)
		return
	if not _client_saw_kill:
		_client_tick_kill(state)
		return
	if not _client_saw_freeze:
		_client_tick_freeze(state)
		return
	if not _client_saw_frozen_reject:
		_client_tick_frozen_reject(state, delta)
		return
	if not _client_rejection_checked:
		_client_tick_rejection(state, delta)
		return
	if not _client_saw_expire:
		_client_tick_expire(state)
		return
	_client_tick_final(state, delta)


func _client_tick_setup(state) -> void:
	if str(state.active_side) == "player" and int(state.round) == 1 \
		and int(ZheyuFormatScript.three_point_seq_of(state)) == 0 \
		and state.find_unit("p_zhe1") != null and state.find_unit("p_zhe2") != null \
		and state.find_unit("e_dummy") != null and state.find_unit("e_kill") != null:
		if int(state.get_player("player").gold) != INITIAL_GOLD:
			_fail("client setup player gold mismatch")
			return
		_client_saw_setup = true
		print("LAN_ZHEYU_CLIENT_SAW_SETUP format=37 tp_seq=0 freeze_seq=0")


func _client_tick_miss(state) -> void:
	if int(ZheyuFormatScript.three_point_seq_of(state)) == 1 \
		and bool(state.find_unit("p_zhe1").has_acted_this_turn):
		if not _check_three_point_event(state, 0, false, 0, 40.0):
			return
		var dummy = state.find_unit("e_dummy")
		if dummy == null or int(dummy.hp) != 20:
			_fail("client miss changed target HP")
			return
		_client_saw_miss = true
		print("LAN_ZHEYU_CLIENT_SAW_MISS tp_seq=1 damage=0")


func _client_tick_cast(state) -> void:
	if int(ZheyuFormatScript.three_point_seq_of(state)) == 2 \
		and ThreePointRulesScript.next_shot_buff(state.find_unit("p_zhe2")):
		if not _check_three_point_event(state, 1, false, 0, 0.0):
			return
		if int(state.get_player("player").gold) != INITIAL_GOLD - 3 \
			or bool(state.find_unit("p_zhe2").has_acted_this_turn):
			_fail("client cast should cost 3 gold and not consume action")
			return
		_client_saw_cast = true
		print("LAN_ZHEYU_CLIENT_SAW_CAST tp_seq=2 gold=%d acted=false" % int(state.get_player("player").gold))


func _client_tick_kill(state) -> void:
	if int(ZheyuFormatScript.three_point_seq_of(state)) == 3 \
		and state.find_unit("e_kill") == null:
		if not _check_three_point_event(state, 2, true, 2, 90.0):
			return
		_client_saw_kill = true
		print("LAN_ZHEYU_CLIENT_SAW_KILL tp_seq=3 e_kill_removed=true")


func _client_tick_freeze(state) -> void:
	if int(ZheyuFormatScript.freeze_seq_of(state)) == 1 \
		and FreezeRulesScript.frozen_turns(state.find_unit("p_zhe2")) == 2:
		var event: Dictionary = ZheyuFormatScript.freeze_events_of(state)[0]
		if str(event.get("type", "")) != "freeze_applied" \
			or str(event.get("reason", "")) != "three_point_kill":
			_fail("client freeze event mismatch: %s" % str(event))
			return
		_client_saw_freeze = true
		print("LAN_ZHEYU_CLIENT_SAW_FREEZE freeze_seq=1 reason=three_point_kill frozen=2")


func _client_tick_frozen_reject(state, delta: float) -> void:
	if str(state.active_side) == "enemy" and int(state.round) == 1:
		_client_saw_frozen_reject = true
		_client_send_forged(state)
		_client_rejection_wait = 0.0
		return
	_client_rejection_wait += delta
	if _client_rejection_wait > 6.0:
		_fail("wait for enemy turn to send forged commands timed out")


func _client_send_forged(state) -> void:
	_client_forged = true
	_client_forge_base = _client_snapshot_count
	if not NetSession.send_match_command("set_gold", {"side": "enemy", "gold": 9999}):
		_fail("client could not send forged set_gold")
		return
	if not NetSession.send_match_command("set_three_point_events", {
		"three_point_seq": 99, "three_point_events": [],
	}):
		_fail("client could not send forged set_three_point_events")
		return
	if not NetSession.send_match_command("set_freeze_events", {
		"freeze_seq": 99, "freeze_events": [],
	}):
		_fail("client could not send forged set_freeze_events")
		return
	if int(state.get_player("enemy").gold) != INITIAL_GOLD \
		or int(ZheyuFormatScript.three_point_seq_of(state)) != 3 \
		or int(ZheyuFormatScript.freeze_seq_of(state)) != 1:
		_fail("client locally applied forged command before host snapshot")
		return
	print("LAN_ZHEYU_CLIENT_FORGED_SENT active=%s" % str(state.active_side))


func _client_tick_rejection(state, delta: float) -> void:
	_client_rejection_wait += delta
	if _client_snapshot_count >= _client_forge_base + 3:
		_client_rejection_checked = true
		if int(state.get_player("enemy").gold) != INITIAL_GOLD \
			or int(ZheyuFormatScript.three_point_seq_of(state)) != 3 \
			or int(ZheyuFormatScript.freeze_seq_of(state)) != 1:
			_fail("forged commands changed authoritative state")
			return
		print("LAN_ZHEYU_CLIENT_SAW_REJECTION resync=%d tp_seq=3 freeze_seq=1" % [
			_client_snapshot_count - _client_forge_base
		])
		# 客机真实 end_turn 命令：敌方回合结束 → 玩家回合 2；冻结仍在（2 回合）。
		if str(state.active_side) != "enemy":
			_fail("client end_turn expected enemy turn")
			return
		_flow._sync.on_end_turn_pressed()
		print("LAN_ZHEYU_CLIENT_END_TURN")
		return
	if _client_rejection_wait > 5.0:
		_fail("forged commands should trigger authoritative resync (got %d)" % [
			_client_snapshot_count - _client_forge_base
		])


func _client_tick_expire(state) -> void:
	if str(state.active_side) == "enemy" and int(state.round) == 2 \
		and int(ZheyuFormatScript.freeze_seq_of(state)) == 2 \
		and FreezeRulesScript.frozen_turns(state.find_unit("p_zhe2")) == 0:
		var event: Dictionary = ZheyuFormatScript.freeze_events_of(state)[1]
		if str(event.get("type", "")) != "freeze_expired":
			_fail("client expire event mismatch: %s" % str(event))
			return
		_client_saw_expire = true
		print("LAN_ZHEYU_CLIENT_SAW_EXPIRE freeze_seq=2 frozen=0")


func _client_tick_final(state, delta: float) -> void:
	if not _client_final_checked:
		if _client_saw_expire:
			_client_final_checked = true
			_client_finish_wait = 0.0
			var presentation = _flow._snapshot_apply._zheyu_presentation
			print("LAN_ZHEYU_CLIENT_REPLAY tp=%d freeze=%d" % [
				(presentation._three_point_seen as Dictionary).size(),
				(presentation._freeze_seen as Dictionary).size()
			])
			print("LAN_ZHEYU_CLIENT_FINAL round=2 tp_seq=3 freeze_seq=2 frozen=0")
		return
	_client_finish_wait += delta
	if _client_finish_wait > 1.5:
		_ok(state, "client")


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
	print("LAN_ZHEYU_READY role=%s local_side=%s" % [_role, str(NetSession.local_side)])


func _ok(state, role: String) -> void:
	if _done:
		return
	_done = true
	print("LAN_ZHEYU_OK role=%s active=%s round=%d tp_seq=%d freeze_seq=%d" % [
		role, str(state.active_side), int(state.round),
		int(ZheyuFormatScript.three_point_seq_of(state)),
		int(ZheyuFormatScript.freeze_seq_of(state))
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
	printerr("LAN_ZHEYU_FAIL role=%s: %s" % [_role, message])
	NetSession.leave_session()
	get_tree().quit(1)


func _fail_bool(message: String) -> bool:
	_fail(message)
	return false


func _read_arg(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback
