extends Node

## 局域网胖子（format 35 引入、当前快照 format 37：turn_start_seq/turn_start_events 回合开始被动 self_damage_gold，
## 恰好 13 字段 + players[].temp_turn_gold 本回合临时金币）双进程协议验收（真实命令链路）：
##   godot --headless --path . res://tests/net/lan_pang_zi_pair.tscn -- --role=host
##   godot --headless --path . res://tests/net/lan_pang_zi_pair.tscn -- --role=client --delay=0.8
## 期望（format 37 契约，无新命令 / 无新 signal / 无新隐藏信息）：
##   1) 房主 setup（测试态金币 100）：p_pz（胖子 1★ hp 6）(2,6)、p_pz_weak（胖子 1★ hp 3）(3,6)、
##      e_pz（敌方胖子 1★ hp 6）(5,1)；英雄 player (3,7) / enemy (4,0)；快照 format 37、
##      turn_start_seq=0 / turn_start_events=[]、players.*.temp_turn_gold=0、无 shop_pool_remaining；
##   2) 房主真实 end_turn（玩家回合 1 结束）：敌方回合 1 开始 → e_pz 触发（hp 6→3、金 100→101、
##      temp 1）；turn_start_events 1 条 13 字段；客机镜像一致；
##   3) 客机伪造 set_temp_turn_gold / set_turn_start_events / set_gold → 房主拒绝 + resync 3 次、
##      状态不变；客机真实 end_turn → 玩家回合 2 开始：p_pz_weak 自伤致死（hp 3-3=0 → died=true、
##      单位移除、金币仍发）→ p_pz（hp 6→3），金 100→102、temp 2、seq=3；
##   4) 房主真实 end_turn（玩家回合 2 结束）：结束后玩家临时金币清零（金 102→100、temp 0）；
##      敌方回合 2 开始 → e_pz 再触发（hp 3-3=0 → died=true、移除，金 100→101、temp 1）、seq=4；
##   5) 客机只发命令 / 应用快照、不本地执行规则 / 不预测 / 不回滚；客机先退出、房主按权威状态
##      完成即通过。打印 LAN_PANGZI_OK。

const DEFAULT_PORT := 27049
const TIMEOUT := 90.0
const FLOW_SCRIPT := preload("res://scripts/match/online_turn_flow.gd")
const BOARD_SCRIPT := preload("res://scripts/board.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const SnapshotScript := preload("res://core/net/match_snapshot.gd")
const SnapshotFormatScript := preload("res://core/net/match_snapshot_format.gd")
const DanchaFormatScript := preload("res://core/net/match_snapshot_format_dancha.gd")
const StarRulesScript := preload("res://core/rules/star_rules.gd")

const PIECE_PANG_ZI := "pang_zi"
const ABILITY_PANG_ZI := "pang_zi_jianfei"
const P_PZ_ID := "p_pz"
const P_PZ_WEAK_ID := "p_pz_weak"
const E_PZ_ID := "e_pz"
const P_PZ_CELL := Vector2i(2, 6)
const P_PZ_WEAK_CELL := Vector2i(3, 6)
const E_PZ_CELL := Vector2i(5, 1)
const PANG_ZI_BASE_HP := 6
const PANG_ZI_WEAK_HP := 3
const HP_COST_1 := 3
const GOLD_GAIN_1 := 1
const HERO_BASE_HP := 30
const INITIAL_GOLD := 100
const TURN_START_EVENT_FIELDS := [
	"type", "side", "unit_id", "ability_id", "star", "hp_cost", "hp_before",
	"hp_after", "gold_gain", "gold_after", "temp_gold_after", "cell", "died",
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
var _client_saw_enemy_start := false
var _client_forged := false
var _client_forge_base := 0
var _client_rejection_wait := 0.0
var _client_rejection_checked := false
var _client_sent_end_1 := false
var _client_saw_player_start := false
var _client_sent_end_2 := false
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
		var result: Dictionary = NetSession.host_lan(port, "胖子测试房")
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "host failed")))
			return
		print("LAN_PANGZI_HOST_READY port=%d" % port)
	else:
		await get_tree().create_timer(delay).timeout
		var result: Dictionary = NetSession.join_lan("127.0.0.1", port)
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "client failed")))
			return
		print("LAN_PANGZI_CLIENT_JOINED")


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
# 房主：真实 end_turn 触发胖子回合开始被动 → 广播快照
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
		_host_end_turn_1(state)
		return
	# 等客机完成伪造拒绝 + 真实 end_turn → 玩家回合 2 开始（胖子自伤致死仍发金币）。
	if _host_stage == 2 and str(state.active_side) == "player" and int(state.round) >= 2:
		_host_stage = 21
		_host_stage_wait = 0.0
		_host_round2_check(state)
		return
	if _host_stage == 21 and _host_stage_wait > 1.2:
		_host_stage = 3
		_host_stage_wait = 0.0
		_host_end_turn_2(state)
		return
	if _host_final_checked:
		_host_finish_wait += delta
		if _host_finish_wait > 2.0 and _host_state_complete(state):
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
	var player = state.get_player("player")
	if int(player.gold) != INITIAL_GOLD:
		_fail("host initial player gold mismatch: %d" % int(player.gold))
		return
	var config = get_node_or_null("/root/ConfigDB")
	if config == null:
		_fail("ConfigDB missing for pang_zi setup")
		return
	var pz_data: Dictionary = config.get_piece(PIECE_PANG_ZI)
	if pz_data.is_empty():
		_fail("ConfigDB missing pang_zi")
		return
	# 先摆弱胖子再摆满血胖子（entry_seq 顺序决定玩家回合 2 的事件顺序：weak 在前）。
	_add_unit(state, P_PZ_WEAK_ID, PIECE_PANG_ZI, pz_data, "player", P_PZ_WEAK_CELL, PANG_ZI_WEAK_HP)
	_add_unit(state, P_PZ_ID, PIECE_PANG_ZI, pz_data, "player", P_PZ_CELL, PANG_ZI_BASE_HP)
	_add_unit(state, E_PZ_ID, PIECE_PANG_ZI, pz_data, "enemy", E_PZ_CELL, PANG_ZI_BASE_HP)
	_expect_unit(state, P_PZ_ID, PANG_ZI_BASE_HP, PANG_ZI_BASE_HP)
	_expect_unit(state, P_PZ_WEAK_ID, PANG_ZI_WEAK_HP, PANG_ZI_BASE_HP)
	_expect_unit(state, E_PZ_ID, PANG_ZI_BASE_HP, PANG_ZI_BASE_HP)
	_expect_hero(state, "player", HERO_BASE_HP)
	_expect_hero(state, "enemy", HERO_BASE_HP)
	if int(state.turn_start_seq) != 0 or not (state.turn_start_events as Array).is_empty():
		_fail("host setup expected empty turn_start events: seq=%d events=%d" % [
			int(state.turn_start_seq), (state.turn_start_events as Array).size()
		])
		return
	if int(player.temp_turn_gold) != 0 or int(state.get_player("enemy").temp_turn_gold) != 0:
		_fail("host setup expected temp_turn_gold 0 for both sides")
		return
	if not _host_check_snapshot(state, 0):
		return
	_broadcast()
	print("LAN_PANGZI_HOST_SETUP active=player gold=%d p_pz_hp=%d p_pz_weak_hp=%d e_pz_hp=%d format=%d" % [
		INITIAL_GOLD, PANG_ZI_BASE_HP, PANG_ZI_WEAK_HP, PANG_ZI_BASE_HP,
		int(SnapshotFormatScript.FORMAT_VERSION)
	])


func _host_end_turn_1(state) -> void:
	if str(state.active_side) != "player":
		_fail("host end turn 1 expected player turn, got %s" % str(state.active_side))
		return
	_flow._on_end_turn_pressed()
	if str(state.active_side) != "enemy" or int(state.round) != 1:
		_fail("host end turn 1 should switch to enemy round 1, got active=%s round=%d" % [
			str(state.active_side), int(state.round)
		])
		return
	# 敌方回合 1 开始：e_pz 触发（hp 6→3、金 100→101、temp 1）；玩家侧未触发。
	var enemy = state.get_player("enemy")
	if int(state.turn_start_seq) != 1 or (state.turn_start_events as Array).size() != 1:
		_fail("host enemy turn start expected seq=1 / 1 event, got %d / %d" % [
			int(state.turn_start_seq), (state.turn_start_events as Array).size()
		])
		return
	if not _host_check_turn_start_event(state, 0, {
		"side": "enemy", "unit_id": E_PZ_ID, "hp_cost": HP_COST_1,
		"hp_before": PANG_ZI_BASE_HP, "hp_after": PANG_ZI_BASE_HP - HP_COST_1,
		"gold_gain": GOLD_GAIN_1, "gold_after": INITIAL_GOLD + GOLD_GAIN_1,
		"temp_gold_after": GOLD_GAIN_1, "cell": E_PZ_CELL, "died": false,
	}):
		return
	if int(enemy.gold) != INITIAL_GOLD + GOLD_GAIN_1 \
		or int(enemy.temp_turn_gold) != GOLD_GAIN_1:
		_fail("host enemy gold/temp mismatch: gold=%d temp=%d" % [
			int(enemy.gold), int(enemy.temp_turn_gold)
		])
		return
	if int(state.get_player("player").temp_turn_gold) != 0:
		_fail("host player temp gold should stay 0 during enemy turn")
		return
	if not _expect_unit(state, E_PZ_ID, PANG_ZI_BASE_HP - HP_COST_1, PANG_ZI_BASE_HP):
		return
	if not _host_check_snapshot(state, 1):
		return
	print("LAN_PANGZI_HOST_TURN_START_ENEMY seq=1 unit=%s hp=%d gold=%d temp=%d" % [
		E_PZ_ID, PANG_ZI_BASE_HP - HP_COST_1, INITIAL_GOLD + GOLD_GAIN_1, GOLD_GAIN_1
	])


func _host_round2_check(state) -> void:
	var player = state.get_player("player")
	# 客机真实 end_turn（敌方回合 1 结束）+ 玩家回合 2 开始：p_pz_weak 自伤致死后移除仍发金，
	# p_pz 6→3；金 100→102、temp 2、seq=3。
	if int(state.turn_start_seq) != 3 or (state.turn_start_events as Array).size() != 3:
		_fail("host player round 2 expected seq=3 / 3 events, got %d / %d" % [
			int(state.turn_start_seq), (state.turn_start_events as Array).size()
		])
		return
	if state.find_unit(P_PZ_WEAK_ID) != null:
		_fail("host player round 2: weak pang_zi should die from self-damage and be removed")
		return
	if not _expect_unit(state, P_PZ_ID, PANG_ZI_BASE_HP - HP_COST_1, PANG_ZI_BASE_HP):
		return
	if int(player.gold) != INITIAL_GOLD + GOLD_GAIN_1 * 2 \
		or int(player.temp_turn_gold) != GOLD_GAIN_1 * 2:
		_fail("host player round 2 gold/temp mismatch: gold=%d temp=%d" % [
			int(player.gold), int(player.temp_turn_gold)
		])
		return
	# 敌方回合 1 结束清掉敌方临时金币（101 - 1 = 100，temp 0）。
	var enemy = state.get_player("enemy")
	if int(enemy.gold) != INITIAL_GOLD or int(enemy.temp_turn_gold) != 0:
		_fail("host enemy temp gold should clear on end_turn: gold=%d temp=%d" % [
			int(enemy.gold), int(enemy.temp_turn_gold)
		])
		return
	if not _host_check_turn_start_event(state, 0, {
		"side": "enemy", "unit_id": E_PZ_ID, "hp_before": PANG_ZI_BASE_HP,
		"hp_after": PANG_ZI_BASE_HP - HP_COST_1, "died": false,
		"gold_after": INITIAL_GOLD + GOLD_GAIN_1, "temp_gold_after": GOLD_GAIN_1,
	}):
		return
	if not _host_check_turn_start_event(state, 1, {
		"side": "player", "unit_id": P_PZ_WEAK_ID, "hp_before": PANG_ZI_WEAK_HP,
		"hp_after": 0, "died": true,
		"gold_after": INITIAL_GOLD + GOLD_GAIN_1, "temp_gold_after": GOLD_GAIN_1,
		"cell": P_PZ_WEAK_CELL,
	}):
		return
	if not _host_check_turn_start_event(state, 2, {
		"side": "player", "unit_id": P_PZ_ID, "hp_before": PANG_ZI_BASE_HP,
		"hp_after": PANG_ZI_BASE_HP - HP_COST_1, "died": false,
		"gold_after": INITIAL_GOLD + GOLD_GAIN_1 * 2, "temp_gold_after": GOLD_GAIN_1 * 2,
		"cell": P_PZ_CELL,
	}):
		return
	if not _host_check_snapshot(state, 3):
		return
	print("LAN_PANGZI_HOST_TURN_START_PLAYER seq=3 died=1 gold=%d temp=%d p_pz_hp=%d" % [
		INITIAL_GOLD + GOLD_GAIN_1 * 2, GOLD_GAIN_1 * 2, PANG_ZI_BASE_HP - HP_COST_1
	])


func _host_end_turn_2(state) -> void:
	var player = state.get_player("player")
	if str(state.active_side) != "player":
		_fail("host end turn 2 expected player turn, got %s" % str(state.active_side))
		return
	_flow._on_end_turn_pressed()
	if str(state.active_side) != "enemy" or int(state.round) != 2:
		_fail("host end turn 2 should switch to enemy round 2, got active=%s round=%d" % [
			str(state.active_side), int(state.round)
		])
		return
	# 玩家回合 2 结束：临时金币清零（102 - 2 = 100，temp 0）。
	if int(player.gold) != INITIAL_GOLD or int(player.temp_turn_gold) != 0:
		_fail("host player end_turn should clear temp gold: gold=%d temp=%d" % [
			int(player.gold), int(player.temp_turn_gold)
		])
		return
	# 敌方回合 2 开始：e_pz 再触发（hp 3 - 3 = 0 → died、移除），金 100→101、temp 1；seq=4。
	if int(state.turn_start_seq) != 4 or (state.turn_start_events as Array).size() != 4:
		_fail("host enemy round 2 expected seq=4 / 4 events, got %d / %d" % [
			int(state.turn_start_seq), (state.turn_start_events as Array).size()
		])
		return
	if state.find_unit(E_PZ_ID) != null:
		_fail("host enemy round 2: e_pz should die from self-damage and be removed")
		return
	var enemy = state.get_player("enemy")
	if int(enemy.gold) != INITIAL_GOLD + GOLD_GAIN_1 \
		or int(enemy.temp_turn_gold) != GOLD_GAIN_1:
		_fail("host enemy round 2 gold/temp mismatch: gold=%d temp=%d" % [
			int(enemy.gold), int(enemy.temp_turn_gold)
		])
		return
	if not _host_check_turn_start_event(state, 3, {
		"side": "enemy", "unit_id": E_PZ_ID, "hp_before": PANG_ZI_BASE_HP - HP_COST_1,
		"hp_after": 0, "died": true,
		"gold_after": INITIAL_GOLD + GOLD_GAIN_1, "temp_gold_after": GOLD_GAIN_1,
		"cell": E_PZ_CELL,
	}):
		return
	if not _host_check_snapshot(state, 4):
		return
	print("LAN_PANGZI_HOST_ENEMY_DIED seq=4 died=1 player_gold=%d player_temp=%d enemy_gold=%d enemy_temp=%d" % [
		int(player.gold), int(player.temp_turn_gold), int(enemy.gold), int(enemy.temp_turn_gold)
	])
	_host_final_checked = true
	_host_finish_wait = 0.0


func _host_check_turn_start_event(state, index: int, expected: Dictionary) -> bool:
	var events: Array = state.turn_start_events
	if index < 0 or index >= events.size():
		return _fail_bool("host turn_start_events missing index %d (size %d)" % [index, events.size()])
	var event: Dictionary = events[index]
	if event.size() != 13:
		return _fail_bool("host turn_start event %d should have exactly 13 fields, got %d" % [
			index, event.size()
		])
	for field in TURN_START_EVENT_FIELDS:
		if not event.has(field):
			return _fail_bool("host turn_start event %d missing field %s" % [index, field])
	if str(event.get("type", "")) != "self_damage_gold":
		return _fail_bool("host turn_start event %d type mismatch: %s" % [index, str(event)])
	if str(event.get("ability_id", "")) != ABILITY_PANG_ZI:
		return _fail_bool("host turn_start event %d ability_id mismatch" % index)
	if int(event.get("star", 0)) != 1 or int(event.get("gold_gain", 0)) != GOLD_GAIN_1:
		return _fail_bool("host turn_start event %d star/gold_gain mismatch" % index)
	for key in ["side", "unit_id"]:
		if str(event.get(key, "")) != str(expected.get(key, "")):
			return _fail_bool("host turn_start event %d %s=%s expect %s" % [
				index, key, str(event.get(key, "")), str(expected.get(key, ""))
			])
	for key in ["hp_cost", "hp_before", "hp_after", "gold_after", "temp_gold_after"]:
		if expected.has(key) and int(event.get(key, -999999)) != int(expected.get(key, 0)):
			return _fail_bool("host turn_start event %d %s=%s expect %s" % [
				index, key, str(event.get(key)), str(expected.get(key))
			])
	if bool(event.get("died", false)) != bool(expected.get("died", false)):
		return _fail_bool("host turn_start event %d died mismatch" % index)
	if expected.has("cell") and _event_cell(event, "cell") != expected.get("cell", Vector2i(-1, -1)):
		return _fail_bool("host turn_start event %d cell mismatch: %s" % [index, str(event.get("cell"))])
	return true


func _host_check_snapshot(state, expected_seq: int) -> bool:
	var snapshot: Dictionary = SnapshotScript.capture(state, "enemy")
	var format := int(snapshot.get("format", 0))
	if format < 37:
		_fail("host snapshot format expected >= 37, got %d" % format)
		return false
	if not SnapshotScript.is_valid(snapshot):
		_fail("host captured format 37 snapshot invalid")
		return false
	if snapshot.has("shop_pool_remaining"):
		_fail("host online snapshot must not leak shop pool remaining")
		return false
	if not snapshot.has("turn_start_seq") or not snapshot.has("turn_start_events") \
		or not snapshot.has("heal_seq") or not snapshot.has("heal_events"):
		_fail("host format 37 snapshot missing turn_start / heal fields")
		return false
	if int(snapshot.get("turn_start_seq", -1)) != expected_seq \
		or (snapshot.get("turn_start_events", []) as Array).size() != expected_seq:
		_fail("host snapshot turn_start_seq/events mismatch: seq=%d events=%d expect %d" % [
			int(snapshot.get("turn_start_seq", -1)),
			(snapshot.get("turn_start_events", []) as Array).size(), expected_seq
		])
		return false
	if not (snapshot.get("heal_events", []) as Array).is_empty():
		_fail("host snapshot heal_events should stay empty")
		return false
	for raw in snapshot.get("turn_start_events", []):
		if typeof(raw) != TYPE_DICTIONARY or (raw as Dictionary).size() != 13:
			_fail("host snapshot turn_start event should expose exactly 13 fields")
			return false
	var players: Dictionary = snapshot.get("players", {})
	for side in ["player", "enemy"]:
		var info: Dictionary = players[side]
		if not info.has("temp_turn_gold") or typeof(info.get("temp_turn_gold")) != TYPE_INT:
			_fail("host snapshot players.%s missing public temp_turn_gold int" % side)
			return false
	if (players["player"] as Dictionary).has("shop_slots") \
		or (players["player"] as Dictionary).has("shop_locked"):
		_fail("host snapshot leaked opponent shop to viewer=enemy")
		return false
	if not (players["enemy"] as Dictionary).has("shop_slots"):
		_fail("host snapshot missing viewer own shop_slots")
		return false
	return true


func _expect_unit(state, unit_id: String, hp: int, max_hp: int) -> bool:
	var unit = state.find_unit(unit_id)
	if unit == null:
		return _fail_bool("host/mirror missing unit %s" % unit_id)
	if int(unit.hp) != hp or int(unit.max_hp) != max_hp:
		return _fail_bool("unit %s expected hp=%d max_hp=%d, got hp=%d max_hp=%d" % [
			unit_id, hp, max_hp, int(unit.hp), int(unit.max_hp)
		])
	return true


func _expect_hero(state, side: String, hp: int) -> bool:
	var hero = state.get_hero(side)
	if hero == null:
		return _fail_bool("missing %s hero" % side)
	if int(hero.hp) != hp or int(hero.max_hp) != hp:
		return _fail_bool("%s hero expected %d/%d, got %d/%d" % [
			side, hp, hp, int(hero.hp), int(hero.max_hp)
		])
	return true


func _event_cell(event: Dictionary, key: String) -> Vector2i:
	var cell = event.get(key, null)
	if typeof(cell) == TYPE_DICTIONARY:
		var info: Dictionary = cell
		return Vector2i(int(info.get("col", -1)), int(info.get("row", -1)))
	if typeof(cell) == TYPE_VECTOR2I:
		return cell
	return Vector2i(-1, -1)


func _add_unit(
	state, unit_id: String, piece_id: String, data: Dictionary, side: String,
	cell: Vector2i, hp: int
) -> void:
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, piece_id, data, side, cell, 1)
	StarRulesScript.apply_to_unit(unit, data)
	if hp >= 0:
		unit.hp = hp
	unit.entry_seq = state.next_entry_seq()
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.has_acted_this_turn = false
	state.get_player(side).add_unit(unit)
	if not state.board.place(unit_id, cell):
		_fail("host could not place %s at %s" % [unit_id, str(cell)])


func _host_state_complete(state) -> bool:
	if not _host_final_checked:
		return false
	var player = state.get_player("player")
	var enemy = state.get_player("enemy")
	return str(state.active_side) == "enemy" and int(state.round) == 2 \
		and int(state.turn_start_seq) == 4 and int(player.gold) == INITIAL_GOLD \
		and int(player.temp_turn_gold) == 0 and int(enemy.gold) == INITIAL_GOLD + GOLD_GAIN_1 \
		and int(enemy.temp_turn_gold) == GOLD_GAIN_1


func _broadcast() -> void:
	_flow._broadcast_snapshot()
	_flow._refresh()


# ---------------------------------------------------------------------------
# 客机：只读公开快照（format 37 + turn_start 事件 + temp_turn_gold），不本地执行规则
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
	for key in ["turn_start_seq", "turn_start_events", "heal_seq", "heal_events"]:
		if not snapshot.has(key):
			return "format 37 snapshot missing %s" % key
	if int(snapshot.get("turn_start_seq", -1)) \
		!= (snapshot.get("turn_start_events", []) as Array).size():
		return "format 37 snapshot turn_start_seq != turn_start_events.size()"
	if int(snapshot.get("heal_seq", -1)) != (snapshot.get("heal_events", []) as Array).size():
		return "format 37 snapshot heal_seq != heal_events.size()"
	var players = snapshot.get("players", {})
	if typeof(players) != TYPE_DICTIONARY:
		return "snapshot missing players"
	for side in ["player", "enemy"]:
		if not (players[side] as Dictionary).has("temp_turn_gold"):
			return "format 37 snapshot missing players.%s.temp_turn_gold" % side
	if (players["player"] as Dictionary).has("shop_slots") \
		or (players["player"] as Dictionary).has("shop_locked"):
		return "snapshot leaked opponent shop to viewer=enemy"
	if not SnapshotScript.is_valid(snapshot):
		return "format 37 snapshot failed validation"
	return ""


func _client_tick(state, delta: float) -> void:
	if not _client_saw_format:
		return
	var player = state.get_player("player")
	var enemy = state.get_player("enemy")
	if player == null or enemy == null:
		return
	if not _client_saw_setup:
		if int(state.round) == 1 and str(state.active_side) == "player" \
			and int(state.turn_start_seq) == 0 \
			and state.find_unit(P_PZ_ID) != null and state.find_unit(P_PZ_WEAK_ID) != null \
			and state.find_unit(E_PZ_ID) != null:
			if not _client_check_setup(state):
				return
			_client_saw_setup = true
			print("LAN_PANGZI_CLIENT_SAW_SETUP format=%d turn_start_seq=0 temp=0" % int(_client_last_snapshot.get("format", 0)))
		return
	if not _client_saw_enemy_start:
		if str(state.active_side) == "enemy" and int(state.round) == 1 \
			and int(state.turn_start_seq) == 1:
			if not _client_check_enemy_start(state):
				return
			_client_saw_enemy_start = true
			print("LAN_PANGZI_CLIENT_SAW_TURN_START seq=1 side=enemy temp=%d gold=%d" % [
				GOLD_GAIN_1, INITIAL_GOLD + GOLD_GAIN_1
			])
			_client_send_forged(state)
		return
	if not _client_rejection_checked:
		_client_rejection_wait += delta
		if _client_snapshot_count >= _client_forge_base + 3:
			_client_rejection_checked = true
			if not _client_check_rejection(state):
				return
			print("LAN_PANGZI_CLIENT_SAW_REJECTION resync=%d turn_start_seq=1 gold=%d" % [
				_client_snapshot_count - _client_forge_base, INITIAL_GOLD + GOLD_GAIN_1
			])
			_client_send_end_turn_1()
			return
		if _client_rejection_wait > 5.0:
			_fail("forged commands should trigger authoritative resync snapshots (got %d)" % [
				_client_snapshot_count - _client_forge_base
			])
		return
	if not _client_saw_player_start:
		if str(state.active_side) == "player" and int(state.round) >= 2 \
			and int(state.turn_start_seq) == 3:
			if not _client_check_player_start(state):
				return
			_client_saw_player_start = true
			print("LAN_PANGZI_CLIENT_SAW_TURN_START_PLAYER seq=3 temp=%d gold=%d died=1" % [
				GOLD_GAIN_1 * 2, INITIAL_GOLD + GOLD_GAIN_1 * 2
			])
			_client_send_end_turn_2()
		return
	if not _client_final_checked:
		if str(state.active_side) == "enemy" and int(state.round) >= 2 \
			and int(state.turn_start_seq) == 4:
			if not _client_check_final(state):
				return
			_client_final_checked = true
			_client_finish_wait = 0.0
			print("LAN_PANGZI_CLIENT_SAW_TEMP_CLEARED player_temp=%d player_gold=%d enemy_temp=%d" % [
				int(player.temp_turn_gold), int(player.gold), int(enemy.temp_turn_gold)
			])
			print("LAN_PANGZI_CLIENT_FINAL round=%d seq=4" % int(state.round))
		return
	_client_finish_wait += delta
	if _client_finish_wait > 1.5:
		_ok(state, "client")


func _client_check_setup(state) -> bool:
	var player = state.get_player("player")
	if int(player.gold) != INITIAL_GOLD:
		return _fail_bool("client setup player gold expected %d, got %d" % [
			INITIAL_GOLD, int(player.gold)
		])
	if int(player.temp_turn_gold) != 0 or int(state.get_player("enemy").temp_turn_gold) != 0:
		return _fail_bool("client setup temp_turn_gold should be 0")
	if int(state.turn_start_seq) != 0 or not (state.turn_start_events as Array).is_empty():
		return _fail_bool("client setup turn_start state should be empty")
	if not _expect_unit(state, P_PZ_ID, PANG_ZI_BASE_HP, PANG_ZI_BASE_HP) \
		or not _expect_unit(state, P_PZ_WEAK_ID, PANG_ZI_WEAK_HP, PANG_ZI_BASE_HP) \
		or not _expect_unit(state, E_PZ_ID, PANG_ZI_BASE_HP, PANG_ZI_BASE_HP):
		return false
	if not _expect_hero(state, "player", HERO_BASE_HP) \
		or not _expect_hero(state, "enemy", HERO_BASE_HP):
		return false
	var snapshot := _client_last_snapshot
	if int(snapshot.get("format", 0)) < 37 or int(snapshot.get("turn_start_seq", -1)) != 0 \
		or not (snapshot.get("turn_start_events", []) as Array).is_empty():
		return _fail_bool("client setup snapshot fields mismatch: %s" % str(snapshot))
	return true


func _client_check_enemy_start(state) -> bool:
	var enemy = state.get_player("enemy")
	if int(state.turn_start_seq) != 1 or (state.turn_start_events as Array).size() != 1:
		return _fail_bool("client enemy start expected seq=1 / 1 event, got %d / %d" % [
			int(state.turn_start_seq), (state.turn_start_events as Array).size()
		])
	if not _check_event_fields(state, 0, {
		"side": "enemy", "unit_id": E_PZ_ID, "hp_before": PANG_ZI_BASE_HP,
		"hp_after": PANG_ZI_BASE_HP - HP_COST_1, "died": false,
		"gold_after": INITIAL_GOLD + GOLD_GAIN_1, "temp_gold_after": GOLD_GAIN_1,
		"cell": E_PZ_CELL,
	}):
		return false
	if int(enemy.gold) != INITIAL_GOLD + GOLD_GAIN_1 \
		or int(enemy.temp_turn_gold) != GOLD_GAIN_1:
		return _fail_bool("client mirror enemy gold/temp mismatch: gold=%d temp=%d" % [
			int(enemy.gold), int(enemy.temp_turn_gold)
		])
	if int(state.get_player("player").temp_turn_gold) != 0:
		return _fail_bool("client mirror player temp should stay 0")
	var snapshot := _client_last_snapshot
	if int(snapshot.get("turn_start_seq", -1)) != 1:
		return _fail_bool("client enemy start last snapshot seq mismatch")
	var enemy_snap: Dictionary = (snapshot.get("players", {}) as Dictionary)["enemy"]
	if int(enemy_snap.get("temp_turn_gold", -1)) != GOLD_GAIN_1 \
		or int(enemy_snap.get("gold", -1)) != INITIAL_GOLD + GOLD_GAIN_1:
		return _fail_bool("client enemy start snapshot players mismatch: %s" % str(enemy_snap))
	return _expect_unit(state, E_PZ_ID, PANG_ZI_BASE_HP - HP_COST_1, PANG_ZI_BASE_HP)


func _client_send_forged(state) -> void:
	_client_forged = true
	_client_forge_base = _client_snapshot_count
	if not NetSession.send_match_command("set_temp_turn_gold", {"side": "enemy", "temp_turn_gold": 99}):
		_fail("client could not send forged set_temp_turn_gold")
		return
	if not NetSession.send_match_command("set_turn_start_events", {
		"turn_start_seq": 99, "turn_start_events": [],
	}):
		_fail("client could not send forged set_turn_start_events")
		return
	if not NetSession.send_match_command("set_gold", {"side": "enemy", "gold": 9999}):
		_fail("client could not send forged set_gold")
		return
	# 客机只发命令：发送后本地镜像不得预先改变（不本地预测 / 不本地改事件或金币）。
	if int(state.turn_start_seq) != 1 or (state.turn_start_events as Array).size() != 1 \
		or int(state.get_player("enemy").gold) != INITIAL_GOLD + GOLD_GAIN_1 \
		or int(state.get_player("enemy").temp_turn_gold) != GOLD_GAIN_1:
		_fail("client locally applied forged command before host snapshot")
		return
	print("LAN_PANGZI_CLIENT_FORGED_SENT active=%s" % str(state.active_side))


func _client_check_rejection(state) -> bool:
	var enemy = state.get_player("enemy")
	if int(state.turn_start_seq) != 1 or (state.turn_start_events as Array).size() != 1:
		return _fail_bool("forged commands changed turn_start state: seq=%d events=%d" % [
			int(state.turn_start_seq), (state.turn_start_events as Array).size()
		])
	if int(enemy.gold) != INITIAL_GOLD + GOLD_GAIN_1 \
		or int(enemy.temp_turn_gold) != GOLD_GAIN_1:
		return _fail_bool("forged commands changed gold/temp: gold=%d temp=%d" % [
			int(enemy.gold), int(enemy.temp_turn_gold)
		])
	if str(state.active_side) != "enemy" or int(state.round) != 1:
		return _fail_bool("forged commands changed turn: %s round %d" % [
			str(state.active_side), int(state.round)
		])
	return _expect_unit(state, E_PZ_ID, PANG_ZI_BASE_HP - HP_COST_1, PANG_ZI_BASE_HP)


func _client_send_end_turn_1() -> void:
	_client_sent_end_1 = true
	_flow._sync.on_end_turn_pressed()
	print("LAN_PANGZI_CLIENT_END_TURN_1")


func _client_check_player_start(state) -> bool:
	var player = state.get_player("player")
	if int(state.turn_start_seq) != 3 or (state.turn_start_events as Array).size() != 3:
		return _fail_bool("client player start expected seq=3 / 3 events, got %d / %d" % [
			int(state.turn_start_seq), (state.turn_start_events as Array).size()
		])
	if state.find_unit(P_PZ_WEAK_ID) != null:
		return _fail_bool("client mirror: weak pang_zi should be removed after self-damage death")
	if not _expect_unit(state, P_PZ_ID, PANG_ZI_BASE_HP - HP_COST_1, PANG_ZI_BASE_HP):
		return false
	if int(player.gold) != INITIAL_GOLD + GOLD_GAIN_1 * 2 \
		or int(player.temp_turn_gold) != GOLD_GAIN_1 * 2:
		return _fail_bool("client mirror player gold/temp mismatch: gold=%d temp=%d" % [
			int(player.gold), int(player.temp_turn_gold)
		])
	# 敌方回合 1 结束清掉敌方临时金币；敌方单位保留（e_pz hp 3）。
	var enemy = state.get_player("enemy")
	if int(enemy.gold) != INITIAL_GOLD or int(enemy.temp_turn_gold) != 0:
		return _fail_bool("client mirror enemy temp should clear: gold=%d temp=%d" % [
			int(enemy.gold), int(enemy.temp_turn_gold)
		])
	if not _expect_unit(state, E_PZ_ID, PANG_ZI_BASE_HP - HP_COST_1, PANG_ZI_BASE_HP):
		return false
	if not _check_event_fields(state, 1, {
		"side": "player", "unit_id": P_PZ_WEAK_ID, "hp_before": PANG_ZI_WEAK_HP,
		"hp_after": 0, "died": true,
		"gold_after": INITIAL_GOLD + GOLD_GAIN_1, "temp_gold_after": GOLD_GAIN_1,
		"cell": P_PZ_WEAK_CELL,
	}):
		return false
	if not _check_event_fields(state, 2, {
		"side": "player", "unit_id": P_PZ_ID, "hp_before": PANG_ZI_BASE_HP,
		"hp_after": PANG_ZI_BASE_HP - HP_COST_1, "died": false,
		"gold_after": INITIAL_GOLD + GOLD_GAIN_1 * 2, "temp_gold_after": GOLD_GAIN_1 * 2,
		"cell": P_PZ_CELL,
	}):
		return false
	var snapshot := _client_last_snapshot
	if int(snapshot.get("turn_start_seq", -1)) != 3:
		return _fail_bool("client player start last snapshot seq mismatch")
	var p_snap: Dictionary = (snapshot.get("players", {}) as Dictionary)["player"]
	if int(p_snap.get("temp_turn_gold", -1)) != GOLD_GAIN_1 * 2 \
		or int(p_snap.get("gold", -1)) != INITIAL_GOLD + GOLD_GAIN_1 * 2:
		return _fail_bool("client player start snapshot players mismatch: %s" % str(p_snap))
	return true


func _client_send_end_turn_2() -> void:
	_client_sent_end_2 = true
	_flow._sync.on_end_turn_pressed()
	print("LAN_PANGZI_CLIENT_END_TURN_2")


func _client_check_final(state) -> bool:
	var player = state.get_player("player")
	var enemy = state.get_player("enemy")
	if int(state.turn_start_seq) != 4 or (state.turn_start_events as Array).size() != 4:
		return _fail_bool("client final expected seq=4 / 4 events, got %d / %d" % [
			int(state.turn_start_seq), (state.turn_start_events as Array).size()
		])
	# 玩家回合 2 结束：临时金币清零（100、temp 0）。
	if int(player.gold) != INITIAL_GOLD or int(player.temp_turn_gold) != 0:
		return _fail_bool("client final player temp gold should be cleared: gold=%d temp=%d" % [
			int(player.gold), int(player.temp_turn_gold)
		])
	# 敌方回合 2 开始：e_pz 致死后移除，金 100→101、temp 1。
	if state.find_unit(E_PZ_ID) != null:
		return _fail_bool("client final mirror: e_pz should be removed after self-damage death")
	if int(enemy.gold) != INITIAL_GOLD + GOLD_GAIN_1 \
		or int(enemy.temp_turn_gold) != GOLD_GAIN_1:
		return _fail_bool("client final enemy gold/temp mismatch: gold=%d temp=%d" % [
			int(enemy.gold), int(enemy.temp_turn_gold)
		])
	if not _check_event_fields(state, 3, {
		"side": "enemy", "unit_id": E_PZ_ID, "hp_before": PANG_ZI_BASE_HP - HP_COST_1,
		"hp_after": 0, "died": true,
		"gold_after": INITIAL_GOLD + GOLD_GAIN_1, "temp_gold_after": GOLD_GAIN_1,
		"cell": E_PZ_CELL,
	}):
		return false
	if not _check_event_fields(state, 0, {
		"side": "enemy", "unit_id": E_PZ_ID, "hp_before": PANG_ZI_BASE_HP,
		"hp_after": PANG_ZI_BASE_HP - HP_COST_1, "died": false,
		"gold_after": INITIAL_GOLD + GOLD_GAIN_1, "temp_gold_after": GOLD_GAIN_1,
		"cell": E_PZ_CELL,
	}):
		return false
	if not _expect_unit(state, P_PZ_ID, PANG_ZI_BASE_HP - HP_COST_1, PANG_ZI_BASE_HP):
		return false
	var snapshot := _client_last_snapshot
	if int(snapshot.get("turn_start_seq", -1)) != 4:
		return _fail_bool("client final last snapshot seq mismatch")
	var p_snap: Dictionary = (snapshot.get("players", {}) as Dictionary)["player"]
	var e_snap: Dictionary = (snapshot.get("players", {}) as Dictionary)["enemy"]
	if int(p_snap.get("temp_turn_gold", -1)) != 0 or int(p_snap.get("gold", -1)) != INITIAL_GOLD \
		or int(e_snap.get("temp_turn_gold", -1)) != GOLD_GAIN_1:
		return _fail_bool("client final snapshot players mismatch: %s / %s" % [str(p_snap), str(e_snap)])
	return true


func _check_event_fields(state, index: int, expected: Dictionary) -> bool:
	var events: Array = state.turn_start_events
	if index < 0 or index >= events.size():
		return _fail_bool("client turn_start_events missing index %d (size %d)" % [
			index, events.size()
		])
	var event: Dictionary = events[index]
	if event.size() != 13:
		return _fail_bool("client turn_start event %d should have exactly 13 fields, got %d" % [
			index, event.size()
		])
	for field in TURN_START_EVENT_FIELDS:
		if not event.has(field):
			return _fail_bool("client turn_start event %d missing field %s" % [index, field])
	if str(event.get("type", "")) != "self_damage_gold":
		return _fail_bool("client turn_start event %d type mismatch: %s" % [index, str(event)])
	if str(event.get("ability_id", "")) != ABILITY_PANG_ZI:
		return _fail_bool("client turn_start event %d ability_id mismatch" % index)
	if int(event.get("star", 0)) != 1 or int(event.get("gold_gain", 0)) != GOLD_GAIN_1:
		return _fail_bool("client turn_start event %d star/gold_gain mismatch" % index)
	for key in ["side", "unit_id"]:
		if str(event.get(key, "")) != str(expected.get(key, "")):
			return _fail_bool("client turn_start event %d %s=%s expect %s" % [
				index, key, str(event.get(key, "")), str(expected.get(key, ""))
			])
	for key in ["hp_cost", "hp_before", "hp_after", "gold_after", "temp_gold_after"]:
		if expected.has(key) and int(event.get(key, -999999)) != int(expected.get(key, 0)):
			return _fail_bool("client turn_start event %d %s=%s expect %s" % [
				index, key, str(event.get(key)), str(expected.get(key))
			])
	if bool(event.get("died", false)) != bool(expected.get("died", false)):
		return _fail_bool("client turn_start event %d died mismatch" % index)
	if expected.has("cell") and _event_cell(event, "cell") != expected.get("cell", Vector2i(-1, -1)):
		return _fail_bool("client turn_start event %d cell mismatch: %s" % [
			index, str(event.get("cell"))
		])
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
	print("LAN_PANGZI_READY role=%s local_side=%s" % [_role, str(NetSession.local_side)])


func _ok(state, role: String) -> void:
	if _done:
		return
	_done = true
	var player = state.get_player("player")
	var enemy = state.get_player("enemy")
	print("LAN_PANGZI_OK role=%s active=%s round=%d turn_start_seq=%d events=%d player_gold=%d player_temp=%d enemy_gold=%d enemy_temp=%d" % [
		role, str(state.active_side), int(state.round), int(state.turn_start_seq),
		(state.turn_start_events as Array).size(), int(player.gold), int(player.temp_turn_gold),
		int(enemy.gold), int(enemy.temp_turn_gold)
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
		and _flow.director.state != null and _host_state_complete(_flow.director.state):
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
	printerr("LAN_PANGZI_FAIL role=%s: %s" % [_role, message])
	NetSession.leave_session()
	get_tree().quit(1)


func _read_arg(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback
