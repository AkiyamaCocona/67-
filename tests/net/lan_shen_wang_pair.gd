extends Node

## 局域网肾王（format 33 引入、当前快照 format 36：被动「补肾」永久金币上限加成）双进程协议验收（真实命令链路）：
##   godot --headless --path . res://tests/net/lan_shen_wang_pair.tscn -- --role=host
##   godot --headless --path . res://tests/net/lan_shen_wang_pair.tscn -- --role=client --delay=0.8
## 期望（decisions/0048 / format 36 契约，无新命令 / 无新 signal / 无新事件数组 / 无隐藏信息）：
##   1) 房主 setup：1★ 达标肾王 p_kidney_a（1★ atk 1 + bonuses.atk 5 = 6，阈值 6）在盘、
##      1★ 不达标 p_kidney_low（atk 1）在盘、备战席 1 只达标肾王（不触发）；
##      快照 format 36、players.player.gold_cap_bonus=0 / players.enemy.gold_cap_bonus=0
##      （双方公开字段均存在）、玩家初始金币 100（测试模式 test_economy）；
##   2) 房主 end_turn 1：仅 1 只达标 → players.player.gold_cap_bonus=1；不达标 / 备战席不触发；
##      房主金币仍 100（回合结束不重置）、enemy 回合开始金币 100、enemy bonus=0；
##   3) 客机在己方回合真实观察：镜像 gold_cap_bonus=1 / gold=100 / bonus=0；随后伪造未知
##      set_gold_cap_bonus / set_gold（非白名单命令）→ 房主拒绝 + resync（2 次），
##      镜像 gold_cap_bonus / gold / 回合 / active_side 均不变（客机不本地预测 / 不本地改上限）；
##   4) 客机真实 end_turn 1 → 回到房主回合 2 开始：房主 gold=101（100 + 1）、
##      gold_cap_bonus=1、own_turn_index=2；快照 players.player.gold=101 / gold_cap_bonus=1，
##      客机镜像一致；
##   5) 房主回合 2 再加第 2 只 1★ 达标肾王 p_kidney_b（atk 6）→ end_turn 2：
##      gold_cap_bonus=3（1 → 3：两只 1★ 各 +1，兼验多只独立叠加 + 永久累加）；金币仍 101；
##   6) 客机真实 end_turn 2 → 房主回合 3 开始 gold=103（100 + 3）；再加 2★ 达标肾王
##      p_kidney_2star（2★ atk 2 + bonuses.atk 10 = 12，阈值 12 → +2）→ end_turn 3：
##      gold_cap_bonus=7（两只 1★ +1/+1 + 2★ +2）；客机 end_turn 3 → 房主回合 4 开始
##      gold=107（100 + 7）、gold_cap_bonus=7、round=4；快照与客机镜像一致；
##   7) 客机只发命令 / 应用快照，不本地执行规则 / 不预测 / 不回滚；公开字段双方都有、
##      对手商店 / 池余量仍私有；断线 v1 不重连；客机先退出、房主按权威状态完成即通过；
##   8) 金币总上限封顶 999（2026-12-30 用户确认；正式 / 测试模式均封顶）：
##      房主权威测试态在回合 4 开始把 players.player.gold_cap_bonus 设为 994（模拟长期累计，
##      客机仅通过快照看到），房主真实 end_turn 4：两只 1★ +1/+1 + 2★ +2 → bonus=998（< 999，
##      证明封顶在金币总上限而非 bonus 存储）、玩家金币仍 107、enemy 回合 4；
##      客机真实 end_turn 4 → 房主回合 5 开始：玩家回合开始发放 = min(100 + 998 = 1098, 999) = 999
##      （gold_cap_bonus 仍 998 未到 999，确证总上限封顶）；快照 players.player.gold=999 /
##      gold_cap_bonus=998、客机镜像一致（客机不本地算封顶、不预测）。
## 打印 LAN_SHENWANG_OK。

const DEFAULT_PORT := 27047
const TIMEOUT := 90.0
const FLOW_SCRIPT := preload("res://scripts/match/online_turn_flow.gd")
const BOARD_SCRIPT := preload("res://scripts/board.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const SnapshotScript := preload("res://core/net/match_snapshot.gd")
const SnapshotFormatScript := preload("res://core/net/match_snapshot_format.gd")
const StarRulesScript := preload("res://core/rules/star_rules.gd")

const PIECE_ID := "shen_wang"
const P_KIDNEY_A_ID := "p_kidney_a"
const P_KIDNEY_LOW_ID := "p_kidney_low"
const P_KIDNEY_B_ID := "p_kidney_b"
const P_KIDNEY_2STAR_ID := "p_kidney_2star"
const P_KIDNEY_A_CELL := Vector2i(1, 4)
const P_KIDNEY_LOW_CELL := Vector2i(2, 4)
const P_KIDNEY_B_CELL := Vector2i(3, 4)
const P_KIDNEY_2STAR_CELL := Vector2i(4, 4)
const BENCH_INDEX := 0
const BASE_GOLD := 100
const LOW_ATK := 1
const QUALIFY_ATK := 6
const STAR2_ATK := 12
const STAR2_BONUS_ATK := 10
const INITIAL_GOLD := 100
const TURN2_GOLD := 101
const TURN3_GOLD := 103
const TURN4_GOLD := 107
## 封顶阶段（2026-12-30）：房主测试态预置 bonus 994；真实 end_turn 4 再 +4 → 998（< 999）；
## 回合 5 开始发放 min(100 + 998, 999) = 999（总上限封顶，未封顶会是 1098）。
const CAP_PREP_BONUS := 994
const CAP_END_TURN_BONUS := 998
const CAP_TOTAL_GOLD := 999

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
var _host_round4_checked := false
var _host_final_checked := false
var _host_finish_wait := 0.0

# 客机阶段
var _client_snapshot_count := 0
var _client_last_snapshot: Dictionary = {}
var _client_saw_format33 := false
var _client_saw_setup := false
var _client_saw_first_trigger := false
var _client_forged := false
var _client_forge_snapshot_base := 0
var _client_rejection_wait := 0.0
var _client_rejection_checked := false
var _client_saw_second_turn_gold := false
var _client_saw_second_unit := false
var _client_saw_stacked := false
var _client_saw_third_turn_gold := false
var _client_saw_star2_unit := false
var _client_saw_star2_stacked := false
var _client_final_checked := false
var _client_saw_cap_prep := false
var _client_saw_cap_end_turn := false
var _client_cap_final_checked := false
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
		var result: Dictionary = NetSession.host_lan(port, "肾王测试房")
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "host failed")))
			return
		print("LAN_SHENWANG_HOST_READY port=%d" % port)
	else:
		await get_tree().create_timer(delay).timeout
		var result: Dictionary = NetSession.join_lan("127.0.0.1", port)
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "client failed")))
			return
		print("LAN_SHENWANG_CLIENT_JOINED")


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
# 房主：真实 end_turn → 核心真实结算肾王被动 → 广播快照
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
	if _host_stage == 2 and str(state.active_side) == "player" and int(state.round) >= 2:
		_host_stage = 3
		_host_stage_wait = 0.0
		_host_round_two_start(state)
		return
	if _host_stage == 3 and _host_stage_wait > 0.8:
		_host_stage = 4
		_host_stage_wait = 0.0
		_host_end_turn_2(state)
		return
	if _host_stage == 4 and str(state.active_side) == "player" and int(state.round) >= 3:
		_host_stage = 5
		_host_stage_wait = 0.0
		_host_round_three_start(state)
		return
	if _host_stage == 5 and _host_stage_wait > 0.8:
		_host_stage = 6
		_host_stage_wait = 0.0
		_host_end_turn_3(state)
		return
	if _host_stage == 6 and str(state.active_side) == "player" and int(state.round) >= 4:
		_host_stage = 7
		_host_stage_wait = 0.0
		_host_round_four_start(state)
		return
	if _host_stage == 7 and _host_round4_checked and _host_stage_wait > 0.8:
		_host_stage = 8
		_host_stage_wait = 0.0
		_host_cap_prep(state)
		return
	if _host_stage == 8 and _host_stage_wait > 0.8:
		_host_stage = 9
		_host_stage_wait = 0.0
		_host_end_turn_4(state)
		return
	if _host_stage == 9 and str(state.active_side) == "player" and int(state.round) >= 5:
		_host_stage = 10
		_host_stage_wait = 0.0
		_host_round_five_start(state)
		return
	if _host_final_checked:
		_host_finish_wait += delta
		if _host_finish_wait > 2.0 and _host_state_complete(state):
			_ok(state, "host")


func _host_setup(state) -> void:
	if int(SnapshotFormatScript.FORMAT_VERSION) < 36:
		_fail("host expected snapshot format >= 36, got %d" % int(SnapshotFormatScript.FORMAT_VERSION))
		return
	if str(state.active_side) != "player" or int(state.round) != 1:
		_fail("host expected player round 1 at setup, got active=%s round=%d" % [
			str(state.active_side), int(state.round)
		])
		return
	var player = state.get_player("player")
	if int(player.gold) != INITIAL_GOLD or int(player.gold_cap_bonus) != 0:
		_fail("host initial state mismatch: gold=%d bonus=%d" % [
			int(player.gold), int(player.gold_cap_bonus)
		])
		return
	var config = get_node_or_null("/root/ConfigDB")
	if config == null:
		_fail("ConfigDB missing for shen_wang setup")
		return
	var data: Dictionary = config.get_piece(PIECE_ID)
	if data.is_empty():
		_fail("ConfigDB missing piece %s" % PIECE_ID)
		return
	# 1★ atk 1 + bonuses.atk 5 = 6 → 达标（阈值 6，+1）。
	_add_unit(state, P_KIDNEY_A_ID, data, "player", P_KIDNEY_A_CELL, 1, {"atk": 5})
	# 1★ atk 1（不达标，不触发）。
	_add_unit(state, P_KIDNEY_LOW_ID, data, "player", P_KIDNEY_LOW_CELL, 1)
	# 备战席达标肾王（atk 6 仅数据存在，备战席不触发任意回合结束）。
	player.set_bench_piece(BENCH_INDEX, PIECE_ID, 1, {"atk": 5})
	var unit_a = state.find_unit(P_KIDNEY_A_ID)
	var unit_low = state.find_unit(P_KIDNEY_LOW_ID)
	if unit_a == null or int(unit_a.atk) != QUALIFY_ATK:
		_fail("host p_kidney_a atk should be %d, got %s" % [
			QUALIFY_ATK, str(unit_a.atk) if unit_a != null else "missing"
		])
		return
	if unit_low == null or int(unit_low.atk) != LOW_ATK:
		_fail("host p_kidney_low atk should be %d, got %s" % [
			LOW_ATK, str(unit_low.atk) if unit_low != null else "missing"
		])
		return
	if not _host_check_snapshot(state, INITIAL_GOLD, 0, 0, 0):
		return
	if not _host_check_bench(state):
		return
	_broadcast()
	print("LAN_SHENWANG_HOST_SETUP active=%s gold=%d bonus=0 a_atk=%d low_atk=%d" % [
		str(state.active_side), INITIAL_GOLD, int(unit_a.atk), int(unit_low.atk)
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
	var player = state.get_player("player")
	var enemy = state.get_player("enemy")
	if int(player.gold_cap_bonus) != 1:
		_fail("host end turn 1 should give exactly +1 (only p_kidney_a qualifies), got %d" % [
			int(player.gold_cap_bonus)
		])
		return
	if int(player.gold) != INITIAL_GOLD:
		_fail("host end turn 1 must not reset player gold, got %d" % int(player.gold))
		return
	if int(enemy.gold_cap_bonus) != 0 or int(enemy.gold) != 100:
		_fail("host enemy turn start mismatch: gold=%d bonus=%d" % [
			int(enemy.gold), int(enemy.gold_cap_bonus)
		])
		return
	if int(enemy.own_turn_index) != 1 or int(player.own_turn_index) != 1:
		_fail("host own_turn_index mismatch after turn 1: player=%d enemy=%d" % [
			int(player.own_turn_index), int(enemy.own_turn_index)
		])
		return
	if not _host_check_snapshot(state, INITIAL_GOLD, 1, 100, 0):
		return
	if not _host_check_bench(state):
		return
	print("LAN_SHENWANG_HOST_END_TURN_1 active=enemy bonus=1 player_gold=100 enemy_gold=100")


func _host_round_two_start(state) -> void:
	var player = state.get_player("player")
	var enemy = state.get_player("enemy")
	if int(player.gold_cap_bonus) != 1 or int(player.gold) != TURN2_GOLD:
		_fail("host round 2 start expected gold=%d bonus=1, got gold=%d bonus=%d" % [
			TURN2_GOLD, int(player.gold), int(player.gold_cap_bonus)
		])
		return
	if int(player.own_turn_index) != 2 or int(enemy.own_turn_index) != 1:
		_fail("host round 2 own_turn_index mismatch: player=%d enemy=%d" % [
			int(player.own_turn_index), int(enemy.own_turn_index)
		])
		return
	if int(enemy.gold_cap_bonus) != 0:
		_fail("host enemy bonus must stay 0, got %d" % int(enemy.gold_cap_bonus))
		return
	if not _host_check_snapshot(state, TURN2_GOLD, 1, 100, 0):
		return
	print("LAN_SHENWANG_HOST_ROUND2_START gold=%d bonus=1" % TURN2_GOLD)
	# 第 2 只 1★ 达标肾王（永久累加 + 多只各自独立触发）。
	var config = get_node_or_null("/root/ConfigDB")
	var data: Dictionary = config.get_piece(PIECE_ID)
	_add_unit(state, P_KIDNEY_B_ID, data, "player", P_KIDNEY_B_CELL, 1, {"atk": 5})
	var unit_b = state.find_unit(P_KIDNEY_B_ID)
	if unit_b == null or int(unit_b.atk) != QUALIFY_ATK:
		_fail("host p_kidney_b atk should be %d" % QUALIFY_ATK)
		return
	_broadcast()
	print("LAN_SHENWANG_HOST_ADD_SECOND unit=%s atk=%d" % [P_KIDNEY_B_ID, int(unit_b.atk)])


func _host_end_turn_2(state) -> void:
	if str(state.active_side) != "player":
		_fail("host end turn 2 expected player turn, got %s" % str(state.active_side))
		return
	_flow._on_end_turn_pressed()
	if str(state.active_side) != "enemy" or int(state.round) != 2:
		_fail("host end turn 2 should switch to enemy round 2, got active=%s round=%d" % [
			str(state.active_side), int(state.round)
		])
		return
	var player = state.get_player("player")
	var enemy = state.get_player("enemy")
	if int(player.gold_cap_bonus) != 3:
		_fail("host end turn 2 should stack to +3 (two 1★ kidneys), got %d" % [
			int(player.gold_cap_bonus)
		])
		return
	if int(player.gold) != TURN2_GOLD:
		_fail("host end turn 2 must not reset player gold, got %d" % int(player.gold))
		return
	if int(enemy.gold_cap_bonus) != 0 or int(enemy.gold) != 100:
		_fail("host enemy state after turn 2 mismatch: gold=%d bonus=%d" % [
			int(enemy.gold), int(enemy.gold_cap_bonus)
		])
		return
	if not _host_check_snapshot(state, TURN2_GOLD, 3, 100, 0):
		return
	if not _host_check_bench(state):
		return
	print("LAN_SHENWANG_HOST_END_TURN_2 active=enemy bonus=3 player_gold=%d" % TURN2_GOLD)


func _host_round_three_start(state) -> void:
	var player = state.get_player("player")
	var enemy = state.get_player("enemy")
	if int(player.gold_cap_bonus) != 3 or int(player.gold) != TURN3_GOLD:
		_fail("host round 3 start expected gold=%d bonus=3, got gold=%d bonus=%d" % [
			TURN3_GOLD, int(player.gold), int(player.gold_cap_bonus)
		])
		return
	if int(player.own_turn_index) != 3 or int(enemy.own_turn_index) != 2:
		_fail("host round 3 own_turn_index mismatch: player=%d enemy=%d" % [
			int(player.own_turn_index), int(enemy.own_turn_index)
		])
		return
	if int(enemy.gold_cap_bonus) != 0:
		_fail("host enemy bonus must stay 0, got %d" % int(enemy.gold_cap_bonus))
		return
	if not _host_check_snapshot(state, TURN3_GOLD, 3, 100, 0):
		return
	print("LAN_SHENWANG_HOST_ROUND3_START gold=%d bonus=3" % TURN3_GOLD)
	# 第 3 只：2★ 达标肾王（2★ base atk 2 + bonuses.atk 10 = 12，阈值 12 → +2）。
	var config = get_node_or_null("/root/ConfigDB")
	var data: Dictionary = config.get_piece(PIECE_ID)
	_add_unit(state, P_KIDNEY_2STAR_ID, data, "player", P_KIDNEY_2STAR_CELL, 2,
		{"atk": STAR2_BONUS_ATK})
	var unit_star2 = state.find_unit(P_KIDNEY_2STAR_ID)
	var star2_desc := "missing"
	if unit_star2 != null:
		star2_desc = "star=%d atk=%d" % [int(unit_star2.star), int(unit_star2.atk)]
	if unit_star2 == null or int(unit_star2.star) != 2 \
		or int(unit_star2.atk) != STAR2_ATK:
		_fail("host p_kidney_2star should be 2★ atk %d, got %s" % [
			STAR2_ATK, star2_desc
		])
		return
	_broadcast()
	print("LAN_SHENWANG_HOST_ADD_STAR2 unit=%s star=2 atk=%d" % [
		P_KIDNEY_2STAR_ID, int(unit_star2.atk)
	])


func _host_end_turn_3(state) -> void:
	if str(state.active_side) != "player":
		_fail("host end turn 3 expected player turn, got %s" % str(state.active_side))
		return
	_flow._on_end_turn_pressed()
	if str(state.active_side) != "enemy" or int(state.round) != 3:
		_fail("host end turn 3 should switch to enemy round 3, got active=%s round=%d" % [
			str(state.active_side), int(state.round)
		])
		return
	var player = state.get_player("player")
	var enemy = state.get_player("enemy")
	if int(player.gold_cap_bonus) != 7:
		_fail("host end turn 3 should stack to +7 (1★+1, 1★+1, 2★+2 over 3 → 7), got %d" % [
			int(player.gold_cap_bonus)
		])
		return
	if int(player.gold) != TURN3_GOLD:
		_fail("host end turn 3 must not reset player gold, got %d" % int(player.gold))
		return
	if int(enemy.gold_cap_bonus) != 0 or int(enemy.gold) != 100:
		_fail("host enemy state after turn 3 mismatch: gold=%d bonus=%d" % [
			int(enemy.gold), int(enemy.gold_cap_bonus)
		])
		return
	if not _host_check_snapshot(state, TURN3_GOLD, 7, 100, 0):
		return
	if not _host_check_bench(state):
		return
	print("LAN_SHENWANG_HOST_END_TURN_3 active=enemy bonus=7 player_gold=%d" % TURN3_GOLD)


func _host_round_four_start(state) -> void:
	var player = state.get_player("player")
	var enemy = state.get_player("enemy")
	if int(player.gold_cap_bonus) != 7 or int(player.gold) != TURN4_GOLD:
		_fail("host round 4 start expected gold=%d bonus=7, got gold=%d bonus=%d" % [
			TURN4_GOLD, int(player.gold), int(player.gold_cap_bonus)
		])
		return
	if int(player.own_turn_index) != 4 or int(enemy.own_turn_index) != 3:
		_fail("host round 4 own_turn_index mismatch: player=%d enemy=%d" % [
			int(player.own_turn_index), int(enemy.own_turn_index)
		])
		return
	if int(enemy.gold_cap_bonus) != 0 or int(enemy.gold) != 100:
		_fail("host enemy state at round 4 mismatch: gold=%d bonus=%d" % [
			int(enemy.gold), int(enemy.gold_cap_bonus)
		])
		return
	if not _host_check_snapshot(state, TURN4_GOLD, 7, 100, 0):
		return
	if not _host_check_bench(state):
		return
	_host_round4_checked = true
	_host_stage_wait = 0.0
	print("LAN_SHENWANG_HOST_FINAL round=%d gold=%d bonus=7" % [
		int(state.round), TURN4_GOLD
	])


## 封顶阶段（2026-12-30）：房主权威测试态把永久金币上限加成预置为 994（模拟长期累计），
## 随后由真实 end_turn 4 让 3 只达标肾王再 +4 → 998（bonus 存储本身未到 999），
## 客机回合 → 房主回合 5 开始按 EconomyRules 总上限封顶 999（未封顶会是 100 + 998 = 1098）。
func _host_cap_prep(state) -> void:
	if str(state.active_side) != "player" or int(state.round) != 4:
		_fail("host cap prep expected player round 4, got active=%s round=%d" % [
			str(state.active_side), int(state.round)
		])
		return
	var player = state.get_player("player")
	if int(player.gold_cap_bonus) != 7 or int(player.gold) != TURN4_GOLD:
		_fail("host cap prep expected bonus=7 gold=%d, got bonus=%d gold=%d" % [
			TURN4_GOLD, int(player.gold_cap_bonus), int(player.gold)
		])
		return
	player.gold_cap_bonus = CAP_PREP_BONUS
	if int(player.gold) != TURN4_GOLD:
		_fail("host cap prep set bonus must not change gold, got %d" % int(player.gold))
		return
	if not _host_check_snapshot(state, TURN4_GOLD, CAP_PREP_BONUS, 100, 0):
		return
	if not _host_check_bench(state):
		return
	_broadcast()
	print("LAN_SHENWANG_HOST_CAP_PREP round=%d bonus=%d gold=%d" % [
		int(state.round), CAP_PREP_BONUS, TURN4_GOLD
	])


func _host_end_turn_4(state) -> void:
	if str(state.active_side) != "player":
		_fail("host end turn 4 expected player turn, got %s" % str(state.active_side))
		return
	_flow._on_end_turn_pressed()
	if str(state.active_side) != "enemy" or int(state.round) != 4:
		_fail("host end turn 4 should switch to enemy round 4, got active=%s round=%d" % [
			str(state.active_side), int(state.round)
		])
		return
	var player = state.get_player("player")
	var enemy = state.get_player("enemy")
	if int(player.gold_cap_bonus) != CAP_END_TURN_BONUS:
		_fail("host end turn 4 should stack %d + 4 = %d (below 999 storage max), got %d" % [
			CAP_PREP_BONUS, CAP_END_TURN_BONUS, int(player.gold_cap_bonus)
		])
		return
	if int(player.gold) != TURN4_GOLD:
		_fail("host end turn 4 must not reset player gold, got %d" % int(player.gold))
		return
	if int(enemy.gold_cap_bonus) != 0 or int(enemy.gold) != 100:
		_fail("host enemy state after turn 4 mismatch: gold=%d bonus=%d" % [
			int(enemy.gold), int(enemy.gold_cap_bonus)
		])
		return
	if not _host_check_snapshot(state, TURN4_GOLD, CAP_END_TURN_BONUS, 100, 0):
		return
	if not _host_check_bench(state):
		return
	print("LAN_SHENWANG_HOST_CAP_END_TURN active=enemy bonus=%d player_gold=%d" % [
		CAP_END_TURN_BONUS, TURN4_GOLD
	])


func _host_round_five_start(state) -> void:
	var player = state.get_player("player")
	var enemy = state.get_player("enemy")
	var uncapped := 100 + CAP_END_TURN_BONUS
	if int(player.gold_cap_bonus) >= CAP_TOTAL_GOLD:
		_fail("host cap check needs bonus below %d to prove total cap, got %d" % [
			CAP_TOTAL_GOLD, int(player.gold_cap_bonus)
		])
		return
	if int(player.gold) != CAP_TOTAL_GOLD or int(player.gold_cap_bonus) != CAP_END_TURN_BONUS:
		_fail("host round 5 start expected capped gold=%d (uncapped would be %d) bonus=%d, got gold=%d bonus=%d" % [
			CAP_TOTAL_GOLD, uncapped, CAP_END_TURN_BONUS,
			int(player.gold), int(player.gold_cap_bonus)
		])
		return
	if int(player.own_turn_index) != 5 or int(enemy.own_turn_index) != 4:
		_fail("host round 5 own_turn_index mismatch: player=%d enemy=%d" % [
			int(player.own_turn_index), int(enemy.own_turn_index)
		])
		return
	if int(enemy.gold_cap_bonus) != 0 or int(enemy.gold) != 100:
		_fail("host enemy state at round 5 mismatch: gold=%d bonus=%d" % [
			int(enemy.gold), int(enemy.gold_cap_bonus)
		])
		return
	if not _host_check_snapshot(state, CAP_TOTAL_GOLD, CAP_END_TURN_BONUS, 100, 0):
		return
	if not _host_check_bench(state):
		return
	_host_final_checked = true
	_host_finish_wait = 0.0
	print("LAN_SHENWANG_HOST_CAP_FINAL round=%d gold=%d bonus=%d uncapped=%d" % [
		int(state.round), CAP_TOTAL_GOLD, CAP_END_TURN_BONUS, uncapped
	])


func _host_check_snapshot(
	state, player_gold: int, player_bonus: int, enemy_gold: int, enemy_bonus: int
) -> bool:
	var snapshot: Dictionary = SnapshotScript.capture(state, "enemy")
	if int(snapshot.get("format", 0)) < 36:
		_fail("host snapshot format expected >= 36, got %d" % int(snapshot.get("format", 0)))
		return false
	if snapshot.has("shop_pool_remaining"):
		_fail("host online snapshot must not leak shop pool remaining")
		return false
	if typeof(snapshot.get("players", null)) != TYPE_DICTIONARY:
		_fail("host snapshot missing players")
		return false
	var players: Dictionary = snapshot.get("players", {})
	for side in ["player", "enemy"]:
		var info = players.get(side, null)
		if typeof(info) != TYPE_DICTIONARY:
			_fail("host snapshot missing players.%s" % side)
			return false
		if not (info as Dictionary).has("gold_cap_bonus"):
			_fail("format 36 snapshot missing players.%s.gold_cap_bonus" % side)
			return false
		var bonus = (info as Dictionary).get("gold_cap_bonus")
		if typeof(bonus) != TYPE_INT and typeof(bonus) != TYPE_FLOAT:
			_fail("players.%s.gold_cap_bonus not numeric: %s" % [side, str(bonus)])
			return false
		if int(bonus) < 0 or int(bonus) > SnapshotFormatScript.GOLD_CAP_BONUS_MAX:
			_fail("players.%s.gold_cap_bonus out of range: %d" % [side, int(bonus)])
			return false
		var gold = (info as Dictionary).get("gold", null)
		if typeof(gold) != TYPE_INT and typeof(gold) != TYPE_FLOAT:
			_fail("players.%s.gold not numeric: %s" % [side, str(gold)])
			return false
	if int((players["player"] as Dictionary).get("gold_cap_bonus", -1)) != player_bonus:
		_fail("host snapshot players.player.gold_cap_bonus=%d expect %d" % [
			int((players["player"] as Dictionary).get("gold_cap_bonus", -1)), player_bonus
		])
		return false
	if int((players["enemy"] as Dictionary).get("gold_cap_bonus", -1)) != enemy_bonus:
		_fail("host snapshot players.enemy.gold_cap_bonus=%d expect %d" % [
			int((players["enemy"] as Dictionary).get("gold_cap_bonus", -1)), enemy_bonus
		])
		return false
	if int((players["player"] as Dictionary).get("gold", -1)) != player_gold:
		_fail("host snapshot players.player.gold=%d expect %d" % [
			int((players["player"] as Dictionary).get("gold", -1)), player_gold
		])
		return false
	if int((players["enemy"] as Dictionary).get("gold", -1)) != enemy_gold:
		_fail("host snapshot players.enemy.gold=%d expect %d" % [
			int((players["enemy"] as Dictionary).get("gold", -1)), enemy_gold
		])
		return false
	# 隐藏信息不变：对手（player）商店格 / 锁定状态不发给客机（viewer=enemy），池余量私有。
	if (players["player"] as Dictionary).has("shop_slots") \
		or (players["player"] as Dictionary).has("shop_locked"):
		_fail("host snapshot leaked opponent shop to viewer=enemy")
		return false
	if not (players["enemy"] as Dictionary).has("shop_slots"):
		_fail("host snapshot missing viewer own shop_slots")
		return false
	return true


func _host_check_bench(state) -> bool:
	var player = state.get_player("player")
	if str(player.bench_piece(BENCH_INDEX)) != PIECE_ID:
		_fail("host bench kidney should stay in bench slot %d, got %s" % [
			BENCH_INDEX, str(player.bench_piece(BENCH_INDEX))
		])
		return false
	if int(player.bench_star(BENCH_INDEX)) != 1 \
		or int(player.bench_bonuses(BENCH_INDEX).get("atk", 0)) != 5:
		_fail("host bench kidney data mismatch: star=%d bonuses=%s" % [
			int(player.bench_star(BENCH_INDEX)), str(player.bench_bonuses(BENCH_INDEX))
		])
		return false
	return true


func _add_unit(
	state, unit_id: String, data: Dictionary, side: String, cell: Vector2i,
	star := 1, bonuses: Dictionary = {}
) -> void:
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, PIECE_ID, data, side, cell, star, bonuses)
	# 直接注入单位按星级解析最终属性（含 stats_by_star 与永久加成 bonuses）。
	StarRulesScript.apply_to_unit(unit, data)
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
	return str(state.active_side) == "player" and int(state.round) == 5 \
		and int(player.gold_cap_bonus) == CAP_END_TURN_BONUS and int(player.gold) == CAP_TOTAL_GOLD \
		and int(enemy.gold_cap_bonus) == 0 and int(enemy.gold) == 100


func _broadcast() -> void:
	_flow._broadcast_snapshot()
	_flow._refresh()


# ---------------------------------------------------------------------------
# 客机：只读公开快照（format 36 + players[].gold_cap_bonus），不本地执行规则
# ---------------------------------------------------------------------------

func _on_snapshot_received(snapshot: Dictionary) -> void:
	_client_snapshot_count += 1
	_client_last_snapshot = snapshot.duplicate(true)
	var problem := _validate_snapshot(snapshot)
	if problem != "":
		_fail(problem)
		return
	_client_saw_format33 = true


func _validate_snapshot(snapshot: Dictionary) -> String:
	var format := int(snapshot.get("format", 0))
	if format < 36:
		return "client expected format >= 36, got %d" % format
	if snapshot.has("shop_pool_remaining"):
		return "online snapshot must not leak shop pool remaining"
	if typeof(snapshot.get("players", null)) != TYPE_DICTIONARY:
		return "snapshot missing players"
	var players: Dictionary = snapshot.get("players", {})
	for side in ["player", "enemy"]:
		var info = players.get(side, null)
		if typeof(info) != TYPE_DICTIONARY:
			return "snapshot missing players.%s" % side
		if not (info as Dictionary).has("gold_cap_bonus"):
			return "format 36 snapshot missing players.%s.gold_cap_bonus" % side
		var bonus = (info as Dictionary).get("gold_cap_bonus")
		if typeof(bonus) != TYPE_INT and typeof(bonus) != TYPE_FLOAT:
			return "players.%s.gold_cap_bonus not numeric: %s" % [side, str(bonus)]
		if float(bonus) != floor(float(bonus)) or int(bonus) < 0 \
			or int(bonus) > SnapshotFormatScript.GOLD_CAP_BONUS_MAX:
			return "players.%s.gold_cap_bonus out of range: %s" % [side, str(bonus)]
		var gold = (info as Dictionary).get("gold", null)
		if typeof(gold) != TYPE_INT and typeof(gold) != TYPE_FLOAT:
			return "players.%s.gold not numeric: %s" % [side, str(gold)]
		if int(gold) < 0:
			return "players.%s.gold negative: %d" % [side, int(gold)]
	# 隐藏信息不变：客机（enemy）不收到对手（player）商店格 / 锁定状态。
	if (players["player"] as Dictionary).has("shop_slots") \
		or (players["player"] as Dictionary).has("shop_locked"):
		return "snapshot leaked opponent shop to viewer=enemy"
	return ""


func _client_tick(state, delta: float) -> void:
	if not _client_saw_format33:
		return
	var player = state.get_player("player")
	var enemy = state.get_player("enemy")
	if player == null or enemy == null:
		return
	if not _client_saw_setup:
		if state.find_unit(P_KIDNEY_A_ID) != null and state.find_unit(P_KIDNEY_LOW_ID) != null:
			if not _client_check_setup(state, player, enemy):
				return
			_client_saw_setup = true
			print("LAN_SHENWANG_CLIENT_SAW_SETUP format=%d gold=100 bonus=0" % int(_client_last_snapshot.get("format", 0)))
		return
	if not _client_saw_first_trigger:
		if str(state.active_side) == "enemy" and int(state.round) == 1:
			if not _client_check_first_trigger(state, player, enemy):
				return
			_client_saw_first_trigger = true
			print("LAN_SHENWANG_CLIENT_SAW_FIRST_TRIGGER bonus=1 gold=100")
			_client_send_forged(state, player, enemy)
		return
	if not _client_rejection_checked:
		_client_rejection_wait += delta
		if _client_snapshot_count >= _client_forge_snapshot_base + 2:
			_client_rejection_checked = true
			if not _client_check_rejection(state, player, enemy):
				return
			_flow._sync.on_end_turn_pressed()
			print("LAN_SHENWANG_CLIENT_END_TURN_1")
			return
		if _client_rejection_wait > 5.0:
			_fail("forged commands should trigger authoritative resync snapshots (got %d)" % [
				_client_snapshot_count - _client_forge_snapshot_base
			])
		return
	if not _client_saw_second_turn_gold:
		if str(state.active_side) == "player" and int(state.round) >= 2:
			if not _client_check_second_turn(state, player, enemy):
				return
			_client_saw_second_turn_gold = true
			print("LAN_SHENWANG_CLIENT_SAW_SECOND_TURN gold=%d bonus=1" % TURN2_GOLD)
		return
	if not _client_saw_second_unit:
		if state.find_unit(P_KIDNEY_B_ID) != null:
			var unit_b = state.find_unit(P_KIDNEY_B_ID)
			if int(unit_b.atk) != QUALIFY_ATK:
				_fail("client p_kidney_b atk expected %d, got %d" % [
					QUALIFY_ATK, int(unit_b.atk)
				])
				return
			_client_saw_second_unit = true
			print("LAN_SHENWANG_CLIENT_SAW_SECOND_UNIT atk=%d" % int(unit_b.atk))
		return
	if not _client_saw_stacked:
		if str(state.active_side) == "enemy" and int(state.round) >= 2:
			if not _client_check_stacked(state, player, enemy, 3, TURN2_GOLD):
				return
			_client_saw_stacked = true
			print("LAN_SHENWANG_CLIENT_SAW_STACKED bonus=3 gold=%d" % TURN2_GOLD)
			_flow._sync.on_end_turn_pressed()
			print("LAN_SHENWANG_CLIENT_END_TURN_2")
		return
	if not _client_saw_third_turn_gold:
		if str(state.active_side) == "player" and int(state.round) >= 3:
			if not _client_check_third_turn(state, player, enemy):
				return
			_client_saw_third_turn_gold = true
			print("LAN_SHENWANG_CLIENT_SAW_THIRD_TURN gold=%d bonus=3" % TURN3_GOLD)
		return
	if not _client_saw_star2_unit:
		if state.find_unit(P_KIDNEY_2STAR_ID) != null:
			var unit_star2 = state.find_unit(P_KIDNEY_2STAR_ID)
			if int(unit_star2.star) != 2 or int(unit_star2.atk) != STAR2_ATK:
				_fail("client p_kidney_2star expected star=2 atk=%d, got star=%d atk=%d" % [
					STAR2_ATK, int(unit_star2.star), int(unit_star2.atk)
				])
				return
			_client_saw_star2_unit = true
			print("LAN_SHENWANG_CLIENT_SAW_STAR2_UNIT star=2 atk=%d" % int(unit_star2.atk))
		return
	if not _client_saw_star2_stacked:
		if str(state.active_side) == "enemy" and int(state.round) >= 3:
			if not _client_check_stacked(state, player, enemy, 7, TURN3_GOLD):
				return
			_client_saw_star2_stacked = true
			print("LAN_SHENWANG_CLIENT_SAW_STAR2_STACKED bonus=7 gold=%d" % TURN3_GOLD)
			_flow._sync.on_end_turn_pressed()
			print("LAN_SHENWANG_CLIENT_END_TURN_3")
		return
	if not _client_final_checked:
		if str(state.active_side) == "player" and int(state.round) >= 4:
			if not _client_check_final(state, player, enemy):
				return
			_client_final_checked = true
			print("LAN_SHENWANG_CLIENT_FINAL round=%d gold=%d bonus=7" % [
				int(state.round), TURN4_GOLD
			])
		return
	if not _client_saw_cap_prep:
		if str(state.active_side) == "player" and int(state.round) == 4 \
			and int(player.gold_cap_bonus) == CAP_PREP_BONUS:
			if not _client_check_cap_prep(state, player, enemy):
				return
			_client_saw_cap_prep = true
			print("LAN_SHENWANG_CLIENT_SAW_CAP_PREP round=4 bonus=%d gold=%d" % [
				CAP_PREP_BONUS, TURN4_GOLD
			])
		return
	if not _client_saw_cap_end_turn:
		if str(state.active_side) == "enemy" and int(state.round) >= 4:
			if not _client_check_stacked(state, player, enemy, CAP_END_TURN_BONUS, TURN4_GOLD):
				return
			_client_saw_cap_end_turn = true
			print("LAN_SHENWANG_CLIENT_SAW_CAP_END_TURN bonus=%d gold=%d" % [
				CAP_END_TURN_BONUS, TURN4_GOLD
			])
			_flow._sync.on_end_turn_pressed()
			print("LAN_SHENWANG_CLIENT_END_TURN_4")
		return
	if not _client_cap_final_checked:
		if str(state.active_side) == "player" and int(state.round) >= 5:
			if not _client_check_cap_final(state, player, enemy):
				return
			_client_cap_final_checked = true
			_client_finish_wait = 0.0
			print("LAN_SHENWANG_CLIENT_CAP_FINAL round=%d gold=%d bonus=%d" % [
				int(state.round), CAP_TOTAL_GOLD, CAP_END_TURN_BONUS
			])
		return
	_client_finish_wait += delta
	if _client_finish_wait > 1.5:
		_ok(state, "client")


func _client_check_setup(state, player, enemy) -> bool:
	if not _client_saw_format33:
		return _fail_bool("client never saw format >= 36 snapshot")
	if int(state.round) != 1 or str(state.active_side) != "player":
		return _fail_bool("client setup expected player round 1, got %s round %d" % [
			str(state.active_side), int(state.round)
		])
	if int(player.gold) != INITIAL_GOLD or int(player.gold_cap_bonus) != 0:
		return _fail_bool("client mirror setup player mismatch: gold=%d bonus=%d" % [
			int(player.gold), int(player.gold_cap_bonus)
		])
	if int(enemy.gold_cap_bonus) != 0:
		return _fail_bool("client mirror setup enemy bonus mismatch: %d" % int(enemy.gold_cap_bonus))
	var unit_a = state.find_unit(P_KIDNEY_A_ID)
	var unit_low = state.find_unit(P_KIDNEY_LOW_ID)
	if unit_a == null or int(unit_a.atk) != QUALIFY_ATK:
		return _fail_bool("client mirror p_kidney_a atk expected %d" % QUALIFY_ATK)
	if unit_low == null or int(unit_low.atk) != LOW_ATK:
		return _fail_bool("client mirror p_kidney_low atk expected %d" % LOW_ATK)
	# 公开备战席：对手备战席的达标肾王可见，但不参与触发。
	if str(player.bench_piece(BENCH_INDEX)) != PIECE_ID \
		or int(player.bench_star(BENCH_INDEX)) != 1 \
		or int(player.bench_bonuses(BENCH_INDEX).get("atk", 0)) != 5:
		return _fail_bool("client mirror bench kidney mismatch: %s" % str(
			player.bench_entry(BENCH_INDEX)
		))
	var snapshot := _client_last_snapshot
	if int(snapshot.get("format", 0)) < 36:
		return _fail_bool("client last snapshot format mismatch")
	var snap_players: Dictionary = snapshot.get("players", {})
	if int((snap_players["player"] as Dictionary).get("gold_cap_bonus", -1)) != 0 \
		or int((snap_players["enemy"] as Dictionary).get("gold_cap_bonus", -1)) != 0:
		return _fail_bool("client setup snapshot gold_cap_bonus mismatch: %s" % str(snap_players))
	var bench: Array = (snap_players["player"] as Dictionary).get("bench", [])
	if bench.is_empty() or str((bench[BENCH_INDEX] as Dictionary).get("piece_id", "")) != PIECE_ID:
		return _fail_bool("client setup snapshot bench missing kidney: %s" % str(bench))
	return true


func _client_check_first_trigger(state, player, enemy) -> bool:
	if int(player.gold_cap_bonus) != 1 or int(enemy.gold_cap_bonus) != 0:
		return _fail_bool("client first trigger bonus mismatch: player=%d enemy=%d" % [
			int(player.gold_cap_bonus), int(enemy.gold_cap_bonus)
		])
	if int(player.gold) != INITIAL_GOLD or int(enemy.gold) != 100:
		return _fail_bool("client first trigger gold mismatch: player=%d enemy=%d" % [
			int(player.gold), int(enemy.gold)
		])
	if int(player.own_turn_index) != 1 or int(enemy.own_turn_index) != 1:
		return _fail_bool("client first trigger own_turn_index mismatch: player=%d enemy=%d" % [
			int(player.own_turn_index), int(enemy.own_turn_index)
		])
	return _client_check_last_snapshot(1, INITIAL_GOLD, 100, 0, "first trigger")


func _client_send_forged(state, player, enemy) -> void:
	_client_forged = true
	_client_forge_snapshot_base = _client_snapshot_count
	if not NetSession.send_match_command("set_gold_cap_bonus", {
		"side": "player", "gold_cap_bonus": 99,
	}):
		_fail("client could not send forged set_gold_cap_bonus")
		return
	if not NetSession.send_match_command("set_gold", {
		"side": "player", "gold": 9999,
	}):
		_fail("client could not send forged set_gold")
		return
	# 客机只发命令：发送后本地镜像不得预先改变（不本地预测 / 不本地改金币上限）。
	if int(player.gold_cap_bonus) != 1 or int(enemy.gold_cap_bonus) != 0 \
		or int(player.gold) != INITIAL_GOLD:
		_fail("client locally applied forged command before host snapshot")
		return
	print("LAN_SHENWANG_CLIENT_FORGED_SENT active=%s" % str(state.active_side))


func _client_check_rejection(state, player, enemy) -> bool:
	if int(player.gold_cap_bonus) != 1 or int(enemy.gold_cap_bonus) != 0:
		return _fail_bool("forged commands changed gold_cap_bonus: player=%d enemy=%d" % [
			int(player.gold_cap_bonus), int(enemy.gold_cap_bonus)
		])
	if int(player.gold) != INITIAL_GOLD or int(enemy.gold) != 100:
		return _fail_bool("forged commands changed gold: player=%d enemy=%d" % [
			int(player.gold), int(enemy.gold)
		])
	if str(state.active_side) != "enemy" or int(state.round) != 1:
		return _fail_bool("forged commands changed turn: %s round %d" % [
			str(state.active_side), int(state.round)
		])
	if not _client_check_last_snapshot(1, INITIAL_GOLD, 100, 0, "rejection"):
		return false
	print("LAN_SHENWANG_CLIENT_SAW_REJECTION resync=%d bonus=1 gold=%d" % [
		_client_snapshot_count - _client_forge_snapshot_base, INITIAL_GOLD
	])
	return true


func _client_check_second_turn(state, player, enemy) -> bool:
	if int(player.gold_cap_bonus) != 1 or int(enemy.gold_cap_bonus) != 0:
		return _fail_bool("client round 2 bonus mismatch: player=%d enemy=%d" % [
			int(player.gold_cap_bonus), int(enemy.gold_cap_bonus)
		])
	if int(player.gold) != TURN2_GOLD or int(enemy.gold) != 100:
		return _fail_bool("client round 2 gold mismatch: player=%d enemy=%d (expect %d)" % [
			int(player.gold), int(enemy.gold), TURN2_GOLD
		])
	if int(player.own_turn_index) != 2:
		return _fail_bool("client round 2 player own_turn_index expected 2, got %d" % int(
			player.own_turn_index
		))
	return _client_check_last_snapshot(1, TURN2_GOLD, 100, 0, "second turn")


func _client_check_stacked(
	state, player, enemy, expected_bonus: int, expected_gold: int
) -> bool:
	if str(state.active_side) != "enemy":
		return _fail_bool("client stacked check expected enemy turn, got %s" % str(state.active_side))
	if int(player.gold_cap_bonus) != expected_bonus or int(enemy.gold_cap_bonus) != 0:
		return _fail_bool("client stacked bonus mismatch: player=%d (expect %d) enemy=%d" % [
			int(player.gold_cap_bonus), expected_bonus, int(enemy.gold_cap_bonus)
		])
	if int(player.gold) != expected_gold or int(enemy.gold) != 100:
		return _fail_bool("client stacked gold mismatch: player=%d (expect %d) enemy=%d" % [
			int(player.gold), expected_gold, int(enemy.gold)
		])
	return _client_check_last_snapshot(
		expected_bonus, expected_gold, 100, 0, "stacked bonus %d" % expected_bonus
	)


func _client_check_third_turn(state, player, enemy) -> bool:
	if int(player.gold_cap_bonus) != 3 or int(enemy.gold_cap_bonus) != 0:
		return _fail_bool("client round 3 bonus mismatch: player=%d enemy=%d" % [
			int(player.gold_cap_bonus), int(enemy.gold_cap_bonus)
		])
	if int(player.gold) != TURN3_GOLD or int(enemy.gold) != 100:
		return _fail_bool("client round 3 gold mismatch: player=%d enemy=%d (expect %d)" % [
			int(player.gold), int(enemy.gold), TURN3_GOLD
		])
	if int(player.own_turn_index) != 3:
		return _fail_bool("client round 3 player own_turn_index expected 3, got %d" % int(
			player.own_turn_index
		))
	return _client_check_last_snapshot(3, TURN3_GOLD, 100, 0, "third turn")


func _client_check_final(state, player, enemy) -> bool:
	if str(state.active_side) != "player" or int(state.round) != 4:
		return _fail_bool("client final expected player round 4, got %s round %d" % [
			str(state.active_side), int(state.round)
		])
	if int(player.gold_cap_bonus) != 7 or int(enemy.gold_cap_bonus) != 0:
		return _fail_bool("client final bonus mismatch: player=%d (expect 7) enemy=%d" % [
			int(player.gold_cap_bonus), int(enemy.gold_cap_bonus)
		])
	if int(player.gold) != TURN4_GOLD or int(enemy.gold) != 100:
		return _fail_bool("client final gold mismatch: player=%d (expect %d) enemy=%d" % [
			int(player.gold), TURN4_GOLD, int(enemy.gold)
		])
	if int(player.own_turn_index) != 4 or int(enemy.own_turn_index) != 3:
		return _fail_bool("client final own_turn_index mismatch: player=%d enemy=%d" % [
			int(player.own_turn_index), int(enemy.own_turn_index)
		])
	# 三只肾王都应为公开单位、备战席肾王仍在。
	for unit_id in [P_KIDNEY_LOW_ID, P_KIDNEY_B_ID, P_KIDNEY_2STAR_ID]:
		if state.find_unit(unit_id) == null:
			return _fail_bool("client final missing unit %s" % unit_id)
	if str(player.bench_piece(BENCH_INDEX)) != PIECE_ID:
		return _fail_bool("client final bench kidney lost")
	return _client_check_last_snapshot(7, TURN4_GOLD, 100, 0, "final")


func _client_check_cap_prep(state, player, enemy) -> bool:
	if str(state.active_side) != "player" or int(state.round) != 4:
		return _fail_bool("client cap prep expected player round 4, got %s round %d" % [
			str(state.active_side), int(state.round)
		])
	if int(player.gold_cap_bonus) != CAP_PREP_BONUS or int(enemy.gold_cap_bonus) != 0:
		return _fail_bool("client cap prep bonus mismatch: player=%d (expect %d) enemy=%d" % [
			int(player.gold_cap_bonus), CAP_PREP_BONUS, int(enemy.gold_cap_bonus)
		])
	if int(player.gold) != TURN4_GOLD or int(enemy.gold) != 100:
		return _fail_bool("client cap prep gold mismatch: player=%d (expect %d) enemy=%d" % [
			int(player.gold), TURN4_GOLD, int(enemy.gold)
		])
	if int(player.own_turn_index) != 4:
		return _fail_bool("client cap prep player own_turn_index expected 4, got %d" % int(
			player.own_turn_index
		))
	# 客机只镜像房主快照：bonus=994 但金币仍 107（不本地预算封顶 / 不预测上限）。
	return _client_check_last_snapshot(CAP_PREP_BONUS, TURN4_GOLD, 100, 0, "cap prep")


func _client_check_cap_final(state, player, enemy) -> bool:
	if str(state.active_side) != "player" or int(state.round) != 5:
		return _fail_bool("client cap final expected player round 5, got %s round %d" % [
			str(state.active_side), int(state.round)
		])
	var uncapped := 100 + CAP_END_TURN_BONUS
	if int(player.gold_cap_bonus) >= CAP_TOTAL_GOLD:
		return _fail_bool("client cap final bonus should stay below %d to prove gold total cap, got %d" % [
			CAP_TOTAL_GOLD, int(player.gold_cap_bonus)
		])
	if int(player.gold) != CAP_TOTAL_GOLD:
		return _fail_bool("client cap final gold expected %d (capped from %d), got %d" % [
			CAP_TOTAL_GOLD, uncapped, int(player.gold)
		])
	if int(player.gold_cap_bonus) != CAP_END_TURN_BONUS:
		return _fail_bool("client cap final gold_cap_bonus expected %d, got %d" % [
			CAP_END_TURN_BONUS, int(player.gold_cap_bonus)
		])
	if int(enemy.gold_cap_bonus) != 0 or int(enemy.gold) != 100:
		return _fail_bool("client cap final enemy mismatch: gold=%d bonus=%d" % [
			int(enemy.gold), int(enemy.gold_cap_bonus)
		])
	if int(player.own_turn_index) != 5 or int(enemy.own_turn_index) != 4:
		return _fail_bool("client cap final own_turn_index mismatch: player=%d enemy=%d" % [
			int(player.own_turn_index), int(enemy.own_turn_index)
		])
	for unit_id in [P_KIDNEY_LOW_ID, P_KIDNEY_B_ID, P_KIDNEY_2STAR_ID]:
		if state.find_unit(unit_id) == null:
			return _fail_bool("client cap final missing unit %s" % unit_id)
	if str(player.bench_piece(BENCH_INDEX)) != PIECE_ID:
		return _fail_bool("client cap final bench kidney lost")
	return _client_check_last_snapshot(CAP_END_TURN_BONUS, CAP_TOTAL_GOLD, 100, 0, "cap final")


func _client_check_last_snapshot(
	expected_player_bonus: int, expected_player_gold: int,
	expected_enemy_gold: int, expected_enemy_bonus: int, label: String
) -> bool:
	var snapshot := _client_last_snapshot
	if int(snapshot.get("format", 0)) < 36:
		return _fail_bool("client %s last snapshot format expected >= 36" % label)
	var players = snapshot.get("players", null)
	if typeof(players) != TYPE_DICTIONARY:
		return _fail_bool("client %s last snapshot missing players" % label)
	var p: Dictionary = (players as Dictionary).get("player", {})
	var e: Dictionary = (players as Dictionary).get("enemy", {})
	if not p.has("gold_cap_bonus") or not e.has("gold_cap_bonus"):
		return _fail_bool("client %s last snapshot missing gold_cap_bonus" % label)
	if int(p.get("gold_cap_bonus", -1)) != expected_player_bonus:
		return _fail_bool("client %s snapshot player gold_cap_bonus=%d expect %d" % [
			label, int(p.get("gold_cap_bonus", -1)), expected_player_bonus
		])
	if int(e.get("gold_cap_bonus", -1)) != expected_enemy_bonus:
		return _fail_bool("client %s snapshot enemy gold_cap_bonus=%d expect %d" % [
			label, int(e.get("gold_cap_bonus", -1)), expected_enemy_bonus
		])
	if int(p.get("gold", -1)) != expected_player_gold:
		return _fail_bool("client %s snapshot player gold=%d expect %d" % [
			label, int(p.get("gold", -1)), expected_player_gold
		])
	if int(e.get("gold", -1)) != expected_enemy_gold:
		return _fail_bool("client %s snapshot enemy gold=%d expect %d" % [
			label, int(e.get("gold", -1)), expected_enemy_gold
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
	print("LAN_SHENWANG_READY role=%s local_side=%s" % [_role, str(NetSession.local_side)])


func _ok(state, role: String) -> void:
	if _done:
		return
	_done = true
	var player = state.get_player("player")
	var enemy = state.get_player("enemy")
	print("LAN_SHENWANG_OK role=%s active=%s round=%d bonus=%d enemy_bonus=%d gold=%d enemy_gold=%d" % [
		role, str(state.active_side), int(state.round), int(player.gold_cap_bonus),
		int(enemy.gold_cap_bonus), int(player.gold), int(enemy.gold)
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
	if _role == "client" and _client_cap_final_checked:
		_ok(_flow.director.state, "client")
		return
	_fail(reason)


func _fail(message: String) -> void:
	if _done:
		return
	_done = true
	printerr("LAN_SHENWANG_FAIL role=%s: %s" % [_role, message])
	NetSession.leave_session()
	get_tree().quit(1)


func _read_arg(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback
