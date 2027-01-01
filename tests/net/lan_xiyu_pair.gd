extends Node

## 局域网贝宁 / 犀玉（format 34 引入、当前快照 format 37：summon_seq/summon_events 公开召唤事件 + pending_merge_queue）双进程协议验收（真实命令链路）：
##   godot --headless --path . res://tests/net/lan_xiyu_pair.tscn -- --role=host
##   godot --headless --path . res://tests/net/lan_xiyu_pair.tscn -- --role=client --delay=0.8
## 期望（format 37 契约，无新命令 / 无新 signal / 无新隐藏信息）：
##   1) 房主 setup：测试态玩家/对手金币 100；p_bn（贝宁 1★）在 (3,6)、p_ally（墨刀客 1★ hp 70）在 (5,6)、
##      e_bn（敌方贝宁 1★）在 (5,1)；英雄 player (3,7) / enemy (4,0)；快照 format 37、
##      summon_seq=0 / summon_events=[] / pending_merge_queue=[]、无 shop_pool_remaining / 不泄露对手商店；
##   2) 房主真实 request_use_ability(p_bn, beining_huanxi, "")：金 100→97、p_bn acted/action_skill_used、
##      右格 (4,6) 出现 1★ 犀玉 player_xiyu_1（entered/summoned=true）；summon_events 恰好 8 字段、
##      cell={col:4,row:6}、star=1、summon_seq=1；客机镜像一致、不本地执行；
##   3) 房主真实 end_turn（玩家回合 1 结束）：犀玉玉润触发 → p_bn 4/4 / p_ally 71/71 bonuses.hp=1，
##      英雄不变 30/30、犀玉自身不变 7/7；客机镜像一致；切到客机回合（enemy round 1）；
##   4) 客机在己方回合伪造 set_gold / 未知 set_summon_events → 房主拒绝 + resync 2 次、状态不变；
##   5) 客机真实 request_use_ability(e_bn, beining_huanxi, "") → 房主执行：敌方金 100→97、
##      side-aware 右格 col-1 → (4,1) 出现 enemy_xiyu_1；summon_events 长度 2（seq=2，side=enemy）；
##      客机真实 end_turn → 敌方玉润触发 e_bn 4/4 bonuses.hp=1、敌方英雄不变、切回房主回合 2；
##   6) 房主回合 2：真实 commit_move 把 player_xiyu_1 移到 (4,5) 空出右格 → 再次 request_use_ability：
##      金 100→97、出现 player_xiyu_2 于 (4,6)、summon_events 长度 3（seq=3、cell={4,6}）；
##      end_turn 2 → 两只犀玉各触发一次：p_bn 6/6 / p_ally 73/73 bonuses.hp=3、xiyu1 8/8 / xiyu2 8/8
##      bonuses.hp=1、英雄仍 30/30；客机镜像一致；
##   7) 客机真实 end_turn 2 → 房主回合 3：敌方玉润再触发 e_bn 5/5 bonuses.hp=2；房主在回合 3 对
##      p_bn 再次施放（右格 (4,6) 被 xiyu2 占用）→ 被拒 ERR_SUMMON_CELL_BLOCKED、零副作用
##      （金仍 100 / summon_events 仍 3 / p_bn 未 acted）；客机只发命令 / 应用快照、不本地执行规则 /
##      不预测 / 不回滚；客机先退出、房主按权威状态完成即通过。打印 LAN_XIYU_OK。

const DEFAULT_PORT := 27048
const TIMEOUT := 90.0
const FLOW_SCRIPT := preload("res://scripts/match/online_turn_flow.gd")
const BOARD_SCRIPT := preload("res://scripts/board.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const SnapshotScript := preload("res://core/net/match_snapshot.gd")
const SnapshotFormatScript := preload("res://core/net/match_snapshot_format.gd")
const StarRulesScript := preload("res://core/rules/star_rules.gd")
const SummonUnitRulesScript := preload("res://core/rules/summon_unit_rules.gd")

const PIECE_BEINING := "beining"
const PIECE_XIYU := "xiyu"
const PIECE_ALLY := "ink_blade"
const ABILITY_BEINING := "beining_huanxi"
const P_BN_ID := "p_bn"
const P_ALLY_ID := "p_ally"
const E_BN_ID := "e_bn"
const P_BN_CELL := Vector2i(3, 6)
const P_ALLY_CELL := Vector2i(5, 6)
const E_BN_CELL := Vector2i(5, 1)
const XIYU1_ID := "player_xiyu_1"
const XIYU2_ID := "player_xiyu_2"
const E_XIYU_ID := "enemy_xiyu_1"
const P_XY_CELL := Vector2i(4, 6)
const P_XY_MOVED_CELL := Vector2i(4, 5)
const E_XY_CELL := Vector2i(4, 1)
const BEINING_BASE_HP := 3
const ALLY_BASE_HP := 70
const XIYU_BASE_HP := 7
const HERO_BASE_HP := 30
const INITIAL_GOLD := 100
const AFTER_CAST_GOLD := 97
const SUMMON_EVENT_FIELDS := [
	"type", "caster_id", "ability_id", "unit_id", "def_id", "star", "side", "cell",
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
var _client_saw_format34 := false
var _client_saw_setup := false
var _client_saw_summon1 := false
var _client_saw_aura1 := false
var _client_forged := false
var _client_forge_base := 0
var _client_rejection_wait := 0.0
var _client_rejection_checked := false
var _client_sent_enemy_cast := false
var _client_saw_enemy_summon := false
var _client_sent_enemy_end := false
var _client_saw_enemy_aura := false
var _client_saw_summon2 := false
var _client_saw_aura2 := false
var _client_sent_second_end := false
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
		var result: Dictionary = NetSession.host_lan(port, "贝宁犀玉测试房")
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "host failed")))
			return
		print("LAN_XIYU_HOST_READY port=%d" % port)
	else:
		await get_tree().create_timer(delay).timeout
		var result: Dictionary = NetSession.join_lan("127.0.0.1", port)
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "client failed")))
			return
		print("LAN_XIYU_CLIENT_JOINED")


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
# 房主：真实命令 → 核心真实结算召唤 / 玉润 → 广播快照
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
		_host_cast_player(state)
		return
	if _host_stage == 2 and _host_stage_wait > 1.5:
		_host_stage = 3
		_host_stage_wait = 0.0
		_host_end_turn_player_1(state)
		return
	# 等客机完成伪造拒绝 + 敌方贝宁召唤 + 客机 end_turn → 回房主回合 2。
	if _host_stage == 3 and str(state.active_side) == "player" and int(state.round) >= 2:
		_host_stage = 31
		_host_stage_wait = 0.0
		return
	if _host_stage == 31 and _host_stage_wait > 0.6:
		_host_stage = 4
		_host_stage_wait = 0.0
		_host_round2_actions(state)
		return
	if _host_stage == 4 and _host_stage_wait > 1.5:
		_host_stage = 5
		_host_stage_wait = 0.0
		_host_end_turn_player_2(state)
		return
	if _host_stage == 5 and str(state.active_side) == "player" and int(state.round) >= 3:
		_host_stage = 6
		_host_stage_wait = 0.0
		_host_round3_check(state)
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
	# 测试模式：玩家开局 100 金；对手尚未开始自己的回合（begin_turn 才发放，开局为 0）。
	if int(player.gold) != INITIAL_GOLD:
		_fail("host initial player gold mismatch: %d" % int(player.gold))
		return
	var config = get_node_or_null("/root/ConfigDB")
	if config == null:
		_fail("ConfigDB missing for xiyu setup")
		return
	var bn_data: Dictionary = config.get_piece(PIECE_BEINING)
	var ally_data: Dictionary = config.get_piece(PIECE_ALLY)
	if bn_data.is_empty() or ally_data.is_empty():
		_fail("ConfigDB missing beining / ink_blade")
		return
	_add_unit(state, P_BN_ID, PIECE_BEINING, bn_data, "player", P_BN_CELL)
	_add_unit(state, P_ALLY_ID, PIECE_ALLY, ally_data, "player", P_ALLY_CELL)
	_add_unit(state, E_BN_ID, PIECE_BEINING, bn_data, "enemy", E_BN_CELL)
	_expect_unit(state, P_BN_ID, BEINING_BASE_HP, BEINING_BASE_HP, 0)
	_expect_unit(state, P_ALLY_ID, ALLY_BASE_HP, ALLY_BASE_HP, 0)
	_expect_unit(state, E_BN_ID, BEINING_BASE_HP, BEINING_BASE_HP, 0)
	_expect_hero(state, "player", HERO_BASE_HP)
	_expect_hero(state, "enemy", HERO_BASE_HP)
	if state.summon_seq != 0 or not (state.summon_events as Array).is_empty() \
		or not (state.pending_merge_queue as Array).is_empty():
		_fail("host setup expected empty summon/queue state: seq=%d events=%d queue=%d" % [
			int(state.summon_seq), (state.summon_events as Array).size(),
			(state.pending_merge_queue as Array).size()
		])
		return
	if not _host_check_snapshot(state, 0, 0):
		return
	_broadcast()
	print("LAN_XIYU_HOST_SETUP active=player gold=%d p_bn_hp=%d p_ally_hp=%d e_bn_hp=%d format=%d" % [
		INITIAL_GOLD, BEINING_BASE_HP, ALLY_BASE_HP, BEINING_BASE_HP,
		int(SnapshotFormatScript.FORMAT_VERSION)
	])


func _host_cast_player(state) -> void:
	if str(state.active_side) != "player":
		_fail("host cast 1 expected player turn, got %s" % str(state.active_side))
		return
	if not _flow.request_use_ability(P_BN_ID, ABILITY_BEINING, ""):
		_fail("host request_use_ability huanxi (player) failed")
		return
	var player = state.get_player("player")
	if int(player.gold) != AFTER_CAST_GOLD:
		_fail("host cast 1 should cost 3 gold (100 -> 97), got %d" % int(player.gold))
		return
	var xiyu = state.find_unit(XIYU1_ID)
	if xiyu == null:
		_fail("host cast 1 missing summoned unit %s" % XIYU1_ID)
		return
	if str(xiyu.def_id) != PIECE_XIYU or int(xiyu.star) != 1 \
		or xiyu.pos != P_XY_CELL or not bool(xiyu.entered_board_this_turn) \
		or not bool(xiyu.summoned_this_turn):
		_fail("host cast 1 unit fields mismatch: %s" % str({
			"def": xiyu.def_id, "star": xiyu.star, "pos": xiyu.pos,
			"entered": xiyu.entered_board_this_turn, "summoned": xiyu.summoned_this_turn,
		}))
		return
	_expect_unit(state, XIYU1_ID, XIYU_BASE_HP, XIYU_BASE_HP, 0)
	var caster = state.find_unit(P_BN_ID)
	if caster == null or not bool(caster.has_acted_this_turn) \
		or not bool(caster.action_skill_used_this_turn):
		_fail("host cast 1 caster acted/action_skill_used not set")
		return
	if state.summon_seq != 1 or (state.summon_events as Array).size() != 1:
		_fail("host cast 1 expected summon_seq=1 / 1 event, got %d / %d" % [
			int(state.summon_seq), (state.summon_events as Array).size()
		])
		return
	if not _host_check_summon_event(state, 0, {
		"caster_id": P_BN_ID, "ability_id": ABILITY_BEINING, "unit_id": XIYU1_ID,
		"def_id": PIECE_XIYU, "star": 1, "side": "player", "cell": P_XY_CELL,
	}):
		return
	if not _host_check_snapshot(state, 1, 0):
		return
	print("LAN_XIYU_HOST_SUMMON_1 seq=1 unit=%s cell=%d,%d gold=%d" % [
		XIYU1_ID, P_XY_CELL.x, P_XY_CELL.y, AFTER_CAST_GOLD
	])


func _host_end_turn_player_1(state) -> void:
	if str(state.active_side) != "player":
		_fail("host end turn 1 expected player turn, got %s" % str(state.active_side))
		return
	_flow._on_end_turn_pressed()
	if str(state.active_side) != "enemy" or int(state.round) != 1:
		_fail("host end turn 1 should switch to enemy round 1, got active=%s round=%d" % [
			str(state.active_side), int(state.round)
		])
		return
	if not _host_check_aura1(state):
		return
	if not _host_check_snapshot(state, 1, 0):
		return
	print("LAN_XIYU_HOST_AURA_1 p_ally=%d p_bn=%d hero=%d active=enemy" % [
		ALLY_BASE_HP + 1, BEINING_BASE_HP + 1, HERO_BASE_HP
	])


func _host_check_aura1(state) -> bool:
	# 回合结束玉润：仅 xiyu1 触发；p_bn / p_ally 永 +1 HP，英雄与犀玉自身不变。
	if not _expect_unit(state, P_ALLY_ID, ALLY_BASE_HP + 1, ALLY_BASE_HP + 1, 1):
		return false
	if not _expect_unit(state, P_BN_ID, BEINING_BASE_HP + 1, BEINING_BASE_HP + 1, 1):
		return false
	if not _expect_unit(state, XIYU1_ID, XIYU_BASE_HP, XIYU_BASE_HP, 0):
		return false
	if not _expect_hero(state, "player", HERO_BASE_HP):
		return false
	if not _expect_hero(state, "enemy", HERO_BASE_HP):
		return false
	return _expect_unit(state, E_BN_ID, BEINING_BASE_HP, BEINING_BASE_HP, 0)


func _host_round2_actions(state) -> void:
	var player = state.get_player("player")
	if str(state.active_side) != "player" or int(state.round) != 2:
		_fail("host round 2 expected player round 2, got active=%s round=%d" % [
			str(state.active_side), int(state.round)
		])
		return
	if int(player.gold) != INITIAL_GOLD:
		_fail("host round 2 start expected player gold %d, got %d" % [
			INITIAL_GOLD, int(player.gold)
		])
		return
	# 房主回合 2 开始：回合开始重置 p_bn 行动标记；先真实移动 xiyu1 腾出右格。
	var caster = state.find_unit(P_BN_ID)
	if caster == null or bool(caster.action_skill_used_this_turn) or bool(caster.has_acted_this_turn):
		_fail("host round 2 p_bn should be refreshed at begin_turn")
		return
	if not _flow._move_wiring.commit_move(XIYU1_ID, P_XY_MOVED_CELL):
		_fail("host round 2 failed to move xiyu1 to %s" % str(P_XY_MOVED_CELL))
		return
	var xiyu1 = state.find_unit(XIYU1_ID)
	if xiyu1 == null or xiyu1.pos != P_XY_MOVED_CELL:
		_fail("host round 2 xiyu1 should move to %s, got %s" % [
			str(P_XY_MOVED_CELL), str(xiyu1.pos) if xiyu1 != null else "missing"
		])
		return
	# 再次真实施放唤犀：右格 (4,6) 已空 → 第 2 只犀玉。
	if not _flow.request_use_ability(P_BN_ID, ABILITY_BEINING, ""):
		_fail("host round 2 second request_use_ability huanxi failed")
		return
	if int(player.gold) != AFTER_CAST_GOLD:
		_fail("host cast 2 should cost 3 gold (100 -> 97), got %d" % int(player.gold))
		return
	var xiyu2 = state.find_unit(XIYU2_ID)
	if xiyu2 == null:
		_fail("host cast 2 missing summoned unit %s" % XIYU2_ID)
		return
	if str(xiyu2.def_id) != PIECE_XIYU or int(xiyu2.star) != 1 \
		or xiyu2.pos != P_XY_CELL or not bool(xiyu2.entered_board_this_turn) \
		or not bool(xiyu2.summoned_this_turn):
		_fail("host cast 2 unit fields mismatch: %s" % str({
			"def": xiyu2.def_id, "star": xiyu2.star, "pos": xiyu2.pos,
			"entered": xiyu2.entered_board_this_turn, "summoned": xiyu2.summoned_this_turn,
		}))
		return
	if state.summon_seq != 3 or (state.summon_events as Array).size() != 3:
		_fail("host cast 2 expected summon_seq=3 / 3 events, got %d / %d" % [
			int(state.summon_seq), (state.summon_events as Array).size()
		])
		return
	if not _host_check_summon_event(state, 2, {
		"caster_id": P_BN_ID, "ability_id": ABILITY_BEINING, "unit_id": XIYU2_ID,
		"def_id": PIECE_XIYU, "star": 1, "side": "player", "cell": P_XY_CELL,
	}):
		return
	# 前两条事件保持累积不变（含敌方贝宁召唤）。
	if not _host_check_summon_event(state, 1, {
		"caster_id": E_BN_ID, "ability_id": ABILITY_BEINING, "unit_id": E_XIYU_ID,
		"def_id": PIECE_XIYU, "star": 1, "side": "enemy", "cell": E_XY_CELL,
	}):
		return
	if not _host_check_snapshot(state, 3, 0):
		return
	print("LAN_XIYU_HOST_SUMMON_2 seq=3 unit=%s cell=%d,%d gold=%d xiyu1_cell=%d,%d" % [
		XIYU2_ID, P_XY_CELL.x, P_XY_CELL.y, AFTER_CAST_GOLD,
		P_XY_MOVED_CELL.x, P_XY_MOVED_CELL.y
	])


func _host_end_turn_player_2(state) -> void:
	if str(state.active_side) != "player":
		_fail("host end turn 2 expected player turn, got %s" % str(state.active_side))
		return
	_flow._on_end_turn_pressed()
	if str(state.active_side) != "enemy" or int(state.round) != 2:
		_fail("host end turn 2 should switch to enemy round 2, got active=%s round=%d" % [
			str(state.active_side), int(state.round)
		])
		return
	# 两只相邻犀玉各自触发一次且互相 +1：p_bn/p_ally 各 +2（累计 +3），xiyu1/xiyu2 各 +1。
	if not _expect_unit(state, P_ALLY_ID, ALLY_BASE_HP + 3, ALLY_BASE_HP + 3, 3):
		return
	if not _expect_unit(state, P_BN_ID, BEINING_BASE_HP + 3, BEINING_BASE_HP + 3, 3):
		return
	if not _expect_unit(state, XIYU1_ID, XIYU_BASE_HP + 1, XIYU_BASE_HP + 1, 1):
		return
	if not _expect_unit(state, XIYU2_ID, XIYU_BASE_HP + 1, XIYU_BASE_HP + 1, 1):
		return
	if not _expect_hero(state, "player", HERO_BASE_HP):
		return
	# 敌方上一回合的犀玉在敌方回合结束触发过一次（e_bn 4/4 bonuses.hp=1）；本回合尚未结束。
	if not _expect_unit(state, E_BN_ID, BEINING_BASE_HP + 1, BEINING_BASE_HP + 1, 1):
		return
	if not _expect_unit(state, E_XIYU_ID, XIYU_BASE_HP, XIYU_BASE_HP, 0):
		return
	if not _expect_hero(state, "enemy", HERO_BASE_HP):
		return
	if not _host_check_snapshot(state, 3, 0):
		return
	print("LAN_XIYU_HOST_AURA_2 p_ally=%d p_bn=%d xiyu1=%d xiyu2=%d hero=%d active=enemy" % [
		ALLY_BASE_HP + 3, BEINING_BASE_HP + 3, XIYU_BASE_HP + 1, XIYU_BASE_HP + 1, HERO_BASE_HP
	])


func _host_round3_check(state) -> void:
	var player = state.get_player("player")
	if str(state.active_side) != "player" or int(state.round) != 3:
		_fail("host round 3 expected player round 3, got active=%s round=%d" % [
			str(state.active_side), int(state.round)
		])
		return
	# 客机 end_turn 2：敌方犀玉再次触发 e_bn 4→5（bonuses.hp=2）；玩家侧不变。
	if not _expect_unit(state, E_BN_ID, BEINING_BASE_HP + 2, BEINING_BASE_HP + 2, 2):
		return
	if not _expect_unit(state, E_XIYU_ID, XIYU_BASE_HP, XIYU_BASE_HP, 0):
		return
	if not _expect_hero(state, "enemy", HERO_BASE_HP):
		return
	if not _expect_unit(state, P_ALLY_ID, ALLY_BASE_HP + 3, ALLY_BASE_HP + 3, 3):
		return
	if not _expect_unit(state, P_BN_ID, BEINING_BASE_HP + 3, BEINING_BASE_HP + 3, 3):
		return
	if not _expect_unit(state, XIYU1_ID, XIYU_BASE_HP + 1, XIYU_BASE_HP + 1, 1):
		return
	if not _expect_unit(state, XIYU2_ID, XIYU_BASE_HP + 1, XIYU_BASE_HP + 1, 1):
		return
	if not _expect_hero(state, "player", HERO_BASE_HP):
		return
	if int(player.gold) != INITIAL_GOLD:
		_fail("host round 3 start expected player gold %d, got %d" % [
			INITIAL_GOLD, int(player.gold)
		])
		return
	# 召唤失败零副作用：回合 3 p_bn 行动已刷新，但右格 (4,6) 被 xiyu2 占用 → 被拒、不扣金、不记事件。
	var gold_before := int(player.gold)
	var events_before := (state.summon_events as Array).size()
	var failed: Dictionary = _flow.director.use_ability(
		P_BN_ID, ABILITY_BEINING, "", Vector2i(-1, -1)
	)
	if bool(failed.get("ok", false)) \
		or str(failed.get("error_code", "")) != SummonUnitRulesScript.ERR_SUMMON_CELL_BLOCKED:
		_fail("host round 3 blocked summon should fail ERR_SUMMON_CELL_BLOCKED, got %s" % str(failed))
		return
	if int(player.gold) != gold_before \
		or (state.summon_events as Array).size() != events_before \
		or int(state.summon_seq) != 3:
		_fail("host blocked summon must have zero side effects: gold=%d events=%d seq=%d" % [
			int(player.gold), (state.summon_events as Array).size(), int(state.summon_seq)
		])
		return
	var caster = state.find_unit(P_BN_ID)
	if caster == null or bool(caster.has_acted_this_turn) \
		or bool(caster.action_skill_used_this_turn):
		_fail("host blocked summon must not consume p_bn action")
		return
	if state.find_unit("player_xiyu_3") != null:
		_fail("host blocked summon unexpectedly created player_xiyu_3")
		return
	if not _host_check_snapshot(state, 3, 0):
		return
	print("LAN_XIYU_HOST_FAILURE error=%s gold=%d events=%d seq=3" % [
		SummonUnitRulesScript.ERR_SUMMON_CELL_BLOCKED, int(player.gold), events_before
	])
	print("LAN_XIYU_HOST_FINAL round=%d e_bn=%d summon_seq=3" % [
		int(state.round), BEINING_BASE_HP + 2
	])
	_host_final_checked = true
	_host_finish_wait = 0.0


func _host_check_summon_event(state, index: int, expected: Dictionary) -> bool:
	var events: Array = state.summon_events
	if index < 0 or index >= events.size():
		return _fail_bool("host summon_events missing index %d (size %d)" % [
			index, events.size()
		])
	var event: Dictionary = events[index]
	if event.size() != 8:
		return _fail_bool("host summon event %d should have exactly 8 fields, got %d" % [
			index, event.size()
		])
	for field in SUMMON_EVENT_FIELDS:
		if not event.has(field):
			return _fail_bool("host summon event %d missing field %s" % [index, field])
	if str(event.get("type", "")) != "summon":
		return _fail_bool("host summon event %d type mismatch: %s" % [index, str(event)])
	for key in ["caster_id", "ability_id", "unit_id", "def_id", "side"]:
		if str(event.get(key, "")) != str(expected.get(key, "")):
			return _fail_bool("host summon event %d %s=%s expect %s" % [
				index, key, str(event.get(key, "")), str(expected.get(key, ""))
			])
	if int(event.get("star", 0)) != int(expected.get("star", 0)):
		return _fail_bool("host summon event %d star mismatch: %s" % [index, str(event.get("star"))])
	if _event_cell(event) != expected.get("cell", Vector2i(-1, -1)):
		return _fail_bool("host summon event %d cell mismatch: %s" % [
			index, str(event.get("cell"))
		])
	return true


func _host_check_snapshot(state, expected_seq: int, expected_queue: int) -> bool:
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
	if not snapshot.has("summon_seq") or not snapshot.has("summon_events") \
		or not snapshot.has("pending_merge_queue"):
		_fail("host format 37 snapshot missing summon_seq / summon_events / pending_merge_queue")
		return false
	if int(snapshot.get("summon_seq", -1)) != expected_seq \
		or (snapshot.get("summon_events", []) as Array).size() != expected_seq:
		_fail("host snapshot summon_seq/events mismatch: seq=%d events=%d expect %d" % [
			int(snapshot.get("summon_seq", -1)),
			(snapshot.get("summon_events", []) as Array).size(), expected_seq
		])
		return false
	if typeof(snapshot.get("pending_merge_queue")) != TYPE_ARRAY \
		or (snapshot.get("pending_merge_queue", []) as Array).size() != expected_queue:
		_fail("host snapshot pending_merge_queue mismatch: %s" % str(snapshot.get("pending_merge_queue")))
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


func _expect_unit(
	state, unit_id: String, hp: int, max_hp: int, bonuses_hp: int
) -> bool:
	var unit = state.find_unit(unit_id)
	if unit == null:
		return _fail_bool("host/mirror missing unit %s" % unit_id)
	if int(unit.hp) != hp or int(unit.max_hp) != max_hp \
		or int((unit.bonuses as Dictionary).get("hp", 0)) != bonuses_hp:
		return _fail_bool(
			"unit %s expected hp=%d max_hp=%d bonuses.hp=%d, got hp=%d max_hp=%d bonuses=%s" % [
				unit_id, hp, max_hp, bonuses_hp, int(unit.hp), int(unit.max_hp), str(unit.bonuses)
			]
		)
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


func _event_cell(event: Dictionary) -> Vector2i:
	var cell = event.get("cell", null)
	if typeof(cell) == TYPE_DICTIONARY:
		var info: Dictionary = cell
		return Vector2i(int(info.get("col", -1)), int(info.get("row", -1)))
	if typeof(cell) == TYPE_VECTOR2I:
		return cell
	return Vector2i(-1, -1)


func _add_unit(
	state, unit_id: String, piece_id: String, data: Dictionary, side: String, cell: Vector2i
) -> void:
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, piece_id, data, side, cell, 1)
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
	return str(state.active_side) == "player" and int(state.round) == 3 \
		and int(state.summon_seq) == 3 and int(player.gold) == INITIAL_GOLD \
		and int(player.own_turn_index) == 3 and int(enemy.own_turn_index) == 2


func _broadcast() -> void:
	_flow._broadcast_snapshot()
	_flow._refresh()


# ---------------------------------------------------------------------------
# 客机：只读公开快照（format 37 + summon + queue），不本地执行规则
# ---------------------------------------------------------------------------

func _on_snapshot_received(snapshot: Dictionary) -> void:
	_client_snapshot_count += 1
	_client_last_snapshot = snapshot.duplicate(true)
	var problem := _validate_snapshot(snapshot)
	if problem != "":
		_fail(problem)
		return
	_client_saw_format34 = true


func _validate_snapshot(snapshot: Dictionary) -> String:
	var format := int(snapshot.get("format", 0))
	if format < 37:
		return "client expected format >= 37, got %d" % format
	if snapshot.has("shop_pool_remaining"):
		return "online snapshot must not leak shop pool remaining"
	if not snapshot.has("summon_seq") or not snapshot.has("summon_events"):
		return "format 37 snapshot missing summon_seq / summon_events"
	if typeof(snapshot.get("pending_merge_queue")) != TYPE_ARRAY:
		return "format 37 snapshot missing pending_merge_queue array"
	if int(snapshot.get("summon_seq", -1)) != (snapshot.get("summon_events", []) as Array).size():
		return "format 37 snapshot summon_seq != summon_events.size()"
	if not SnapshotScript.is_valid(snapshot):
		return "format 37 snapshot failed validation"
	var players = snapshot.get("players", {})
	if typeof(players) != TYPE_DICTIONARY:
		return "snapshot missing players"
	if (players["player"] as Dictionary).has("shop_slots") \
		or (players["player"] as Dictionary).has("shop_locked"):
		return "snapshot leaked opponent shop to viewer=enemy"
	return ""


func _client_tick(state, delta: float) -> void:
	if not _client_saw_format34:
		return
	var player = state.get_player("player")
	var enemy = state.get_player("enemy")
	if player == null or enemy == null:
		return
	if not _client_saw_setup:
		if int(state.round) == 1 and str(state.active_side) == "player" \
			and int(state.summon_seq) == 0 \
			and state.find_unit(P_BN_ID) != null and state.find_unit(P_ALLY_ID) != null \
			and state.find_unit(E_BN_ID) != null:
			if not _client_check_setup(state):
				return
			_client_saw_setup = true
			print("LAN_XIYU_CLIENT_SAW_SETUP format=%d summon_seq=0 gold=100" % int(_client_last_snapshot.get("format", 0)))
		return
	if not _client_saw_summon1:
		if int(state.summon_seq) >= 1 and state.find_unit(XIYU1_ID) != null:
			if not _client_check_summon1(state):
				return
			_client_saw_summon1 = true
			print("LAN_XIYU_CLIENT_SAW_SUMMON seq=1 unit=%s cell=%d,%d" % [
				XIYU1_ID, P_XY_CELL.x, P_XY_CELL.y
			])
		return
	if not _client_saw_aura1:
		if str(state.active_side) == "enemy" and int(state.round) == 1 \
			and _unit_hp_max(state, P_ALLY_ID) == Vector2i(ALLY_BASE_HP + 1, ALLY_BASE_HP + 1):
			if not _client_check_aura1(state):
				return
			_client_saw_aura1 = true
			print("LAN_XIYU_CLIENT_SAW_AURA_1 p_ally=%d p_bn=%d hero=%d" % [
				ALLY_BASE_HP + 1, BEINING_BASE_HP + 1, HERO_BASE_HP
			])
			_client_send_forged(state)
		return
	if not _client_rejection_checked:
		_client_rejection_wait += delta
		if _client_snapshot_count >= _client_forge_base + 2:
			_client_rejection_checked = true
			if not _client_check_rejection(state):
				return
			print("LAN_XIYU_CLIENT_SAW_REJECTION resync=%d summon_seq=1 gold=%d" % [
				_client_snapshot_count - _client_forge_base, AFTER_CAST_GOLD
			])
			_client_send_enemy_cast()
			return
		if _client_rejection_wait > 5.0:
			_fail("forged commands should trigger authoritative resync snapshots (got %d)" % [
				_client_snapshot_count - _client_forge_base
			])
		return
	if not _client_saw_enemy_summon:
		if int(state.summon_seq) >= 2 and state.find_unit(E_XIYU_ID) != null:
			if not _client_check_enemy_summon(state):
				return
			_client_saw_enemy_summon = true
			print("LAN_XIYU_CLIENT_SAW_ENEMY_SUMMON seq=2 cell=%d,%d unit=%s" % [
				E_XY_CELL.x, E_XY_CELL.y, E_XIYU_ID
			])
			_client_send_enemy_end_turn()
		return
	if not _client_saw_enemy_aura:
		if str(state.active_side) == "player" and int(state.round) >= 2 \
			and _unit_hp_max(state, E_BN_ID) == Vector2i(
				BEINING_BASE_HP + 1, BEINING_BASE_HP + 1
			):
			if not _client_check_enemy_aura(state):
				return
			_client_saw_enemy_aura = true
			print("LAN_XIYU_CLIENT_SAW_ENEMY_AURA round=2 e_bn=%d" % (BEINING_BASE_HP + 1))
		return
	if not _client_saw_summon2:
		if int(state.summon_seq) >= 3 and state.find_unit(XIYU2_ID) != null:
			if not _client_check_summon2(state):
				return
			_client_saw_summon2 = true
			print("LAN_XIYU_CLIENT_SAW_SUMMON_2 seq=3 unit=%s cell=%d,%d" % [
				XIYU2_ID, P_XY_CELL.x, P_XY_CELL.y
			])
		return
	if not _client_saw_aura2:
		if str(state.active_side) == "enemy" and int(state.round) == 2 \
			and _unit_hp_max(state, P_ALLY_ID) == Vector2i(ALLY_BASE_HP + 3, ALLY_BASE_HP + 3):
			if not _client_check_aura2(state):
				return
			_client_saw_aura2 = true
			print("LAN_XIYU_CLIENT_SAW_AURA_2 p_ally=%d p_bn=%d xiyu1=%d xiyu2=%d" % [
				ALLY_BASE_HP + 3, BEINING_BASE_HP + 3, XIYU_BASE_HP + 1, XIYU_BASE_HP + 1
			])
			_client_send_second_end_turn()
		return
	if not _client_final_checked:
		if str(state.active_side) == "player" and int(state.round) >= 3 \
			and _unit_hp_max(state, E_BN_ID) == Vector2i(
				BEINING_BASE_HP + 2, BEINING_BASE_HP + 2
			):
			if not _client_check_final(state):
				return
			_client_final_checked = true
			_client_finish_wait = 0.0
			print("LAN_XIYU_CLIENT_FINAL round=%d e_bn=%d summon_seq=3" % [
				int(state.round), BEINING_BASE_HP + 2
			])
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
	if int(state.summon_seq) != 0 or not (state.summon_events as Array).is_empty():
		return _fail_bool("client setup summon state should be empty")
	if not (state.pending_merge_queue as Array).is_empty():
		return _fail_bool("client setup pending_merge_queue should be empty")
	if not _expect_unit(state, P_BN_ID, BEINING_BASE_HP, BEINING_BASE_HP, 0):
		return false
	if not _expect_unit(state, P_ALLY_ID, ALLY_BASE_HP, ALLY_BASE_HP, 0):
		return false
	if not _expect_unit(state, E_BN_ID, BEINING_BASE_HP, BEINING_BASE_HP, 0):
		return false
	if not _expect_hero(state, "player", HERO_BASE_HP) \
		or not _expect_hero(state, "enemy", HERO_BASE_HP):
		return false
	var snapshot := _client_last_snapshot
	if int(snapshot.get("format", 0)) < 37 or int(snapshot.get("summon_seq", -1)) != 0 \
		or not (snapshot.get("summon_events", []) as Array).is_empty() \
		or not (snapshot.get("pending_merge_queue", []) as Array).is_empty():
		return _fail_bool("client setup snapshot fields mismatch: %s" % str(snapshot))
	return true


func _client_check_summon1(state) -> bool:
	var player = state.get_player("player")
	if int(state.summon_seq) != 1 or (state.summon_events as Array).size() != 1:
		return _fail_bool("client summon1 expected seq=1 / 1 event, got %d / %d" % [
			int(state.summon_seq), (state.summon_events as Array).size()
		])
	if not _check_event_fields(state, 0, {
		"caster_id": P_BN_ID, "ability_id": ABILITY_BEINING, "unit_id": XIYU1_ID,
		"def_id": PIECE_XIYU, "star": 1, "side": "player", "cell": P_XY_CELL,
	}):
		return false
	var xiyu = state.find_unit(XIYU1_ID)
	if xiyu == null or str(xiyu.def_id) != PIECE_XIYU or int(xiyu.star) != 1 \
		or xiyu.pos != P_XY_CELL or not bool(xiyu.entered_board_this_turn) \
		or not bool(xiyu.summoned_this_turn):
		return _fail_bool("client mirror xiyu1 fields mismatch")
	if int(player.gold) != AFTER_CAST_GOLD:
		return _fail_bool("client mirror player gold expected %d, got %d" % [
			AFTER_CAST_GOLD, int(player.gold)
		])
	var caster = state.find_unit(P_BN_ID)
	if caster == null or not bool(caster.has_acted_this_turn) \
		or not bool(caster.action_skill_used_this_turn):
		return _fail_bool("client mirror p_bn acted flags not mirrored")
	return _expect_unit(state, XIYU1_ID, XIYU_BASE_HP, XIYU_BASE_HP, 0)


func _client_check_aura1(state) -> bool:
	if int(state.summon_seq) != 1 or not (state.pending_merge_queue as Array).is_empty():
		return _fail_bool("client aura1 event state mutated unexpectedly")
	if not _expect_unit(state, P_ALLY_ID, ALLY_BASE_HP + 1, ALLY_BASE_HP + 1, 1):
		return false
	if not _expect_unit(state, P_BN_ID, BEINING_BASE_HP + 1, BEINING_BASE_HP + 1, 1):
		return false
	if not _expect_unit(state, XIYU1_ID, XIYU_BASE_HP, XIYU_BASE_HP, 0):
		return false
	if not _expect_hero(state, "player", HERO_BASE_HP) \
		or not _expect_hero(state, "enemy", HERO_BASE_HP):
		return false
	if not _expect_unit(state, E_BN_ID, BEINING_BASE_HP, BEINING_BASE_HP, 0):
		return false
	var snapshot := _client_last_snapshot
	if int(snapshot.get("summon_seq", -1)) != 1:
		return _fail_bool("client aura1 last snapshot summon_seq mismatch")
	return true


func _client_send_forged(state) -> void:
	_client_forged = true
	_client_forge_base = _client_snapshot_count
	var player = state.get_player("player")
	if not NetSession.send_match_command("set_gold", {"side": "player", "gold": 9999}):
		_fail("client could not send forged set_gold")
		return
	if not NetSession.send_match_command("set_summon_events", {
		"summon_seq": 99, "summon_events": [],
	}):
		_fail("client could not send forged set_summon_events")
		return
	# 客机只发命令：发送后本地镜像不得预先改变（不本地预测 / 不本地改事件或金币）。
	if int(state.summon_seq) != 1 or (state.summon_events as Array).size() != 1 \
		or int(player.gold) != AFTER_CAST_GOLD:
		_fail("client locally applied forged command before host snapshot")
		return
	print("LAN_XIYU_CLIENT_FORGED_SENT active=%s" % str(state.active_side))


func _client_check_rejection(state) -> bool:
	var player = state.get_player("player")
	if int(state.summon_seq) != 1 or (state.summon_events as Array).size() != 1:
		return _fail_bool("forged commands changed summon state: seq=%d events=%d" % [
			int(state.summon_seq), (state.summon_events as Array).size()
		])
	if int(player.gold) != AFTER_CAST_GOLD:
		return _fail_bool("forged commands changed gold: %d" % int(player.gold))
	if str(state.active_side) != "enemy" or int(state.round) != 1:
		return _fail_bool("forged commands changed turn: %s round %d" % [
			str(state.active_side), int(state.round)
		])
	if not _expect_unit(state, P_ALLY_ID, ALLY_BASE_HP + 1, ALLY_BASE_HP + 1, 1):
		return false
	return true


func _client_send_enemy_cast() -> void:
	_client_sent_enemy_cast = true
	if not _flow.request_use_ability(E_BN_ID, ABILITY_BEINING, ""):
		_fail("client request_use_ability huanxi (enemy beining) failed")
		return
	print("LAN_XIYU_CLIENT_SENT_ENEMY_CAST caster=%s" % E_BN_ID)


func _client_check_enemy_summon(state) -> bool:
	var enemy = state.get_player("enemy")
	if int(state.summon_seq) != 2 or (state.summon_events as Array).size() != 2:
		return _fail_bool("client enemy summon expected seq=2 / 2 events, got %d / %d" % [
			int(state.summon_seq), (state.summon_events as Array).size()
		])
	if not _check_event_fields(state, 1, {
		"caster_id": E_BN_ID, "ability_id": ABILITY_BEINING, "unit_id": E_XIYU_ID,
		"def_id": PIECE_XIYU, "star": 1, "side": "enemy", "cell": E_XY_CELL,
	}):
		return false
	var xiyu = state.find_unit(E_XIYU_ID)
	if xiyu == null or str(xiyu.def_id) != PIECE_XIYU or int(xiyu.star) != 1 \
		or xiyu.pos != E_XY_CELL or not bool(xiyu.entered_board_this_turn) \
		or not bool(xiyu.summoned_this_turn):
		return _fail_bool("client mirror enemy xiyu fields mismatch (side-aware col-1)")
	if int(enemy.gold) != AFTER_CAST_GOLD:
		return _fail_bool("client mirror enemy gold expected %d, got %d" % [
			AFTER_CAST_GOLD, int(enemy.gold)
		])
	var caster = state.find_unit(E_BN_ID)
	if caster == null or not bool(caster.has_acted_this_turn) \
		or not bool(caster.action_skill_used_this_turn):
		return _fail_bool("client mirror e_bn acted flags not mirrored")
	# 第 1 条玩家召唤事件保持不变（全量累积）。
	return _check_event_fields(state, 0, {
		"caster_id": P_BN_ID, "ability_id": ABILITY_BEINING, "unit_id": XIYU1_ID,
		"def_id": PIECE_XIYU, "star": 1, "side": "player", "cell": P_XY_CELL,
	})


func _client_send_enemy_end_turn() -> void:
	_client_sent_enemy_end = true
	_flow._sync.on_end_turn_pressed()
	print("LAN_XIYU_CLIENT_END_TURN_1")


func _client_check_enemy_aura(state) -> bool:
	var player = state.get_player("player")
	var enemy = state.get_player("enemy")
	if str(state.active_side) != "player" or int(state.round) != 2:
		return _fail_bool("client enemy aura expected player round 2, got %s round %d" % [
			str(state.active_side), int(state.round)
		])
	if not _expect_unit(state, E_BN_ID, BEINING_BASE_HP + 1, BEINING_BASE_HP + 1, 1):
		return false
	if not _expect_unit(state, E_XIYU_ID, XIYU_BASE_HP, XIYU_BASE_HP, 0):
		return false
	if not _expect_hero(state, "enemy", HERO_BASE_HP):
		return false
	# 玩家侧在敌方回合结束不触发（只有当前回合方的犀玉生效）。
	if not _expect_unit(state, P_ALLY_ID, ALLY_BASE_HP + 1, ALLY_BASE_HP + 1, 1):
		return false
	if not _expect_unit(state, P_BN_ID, BEINING_BASE_HP + 1, BEINING_BASE_HP + 1, 1):
		return false
	if not _expect_hero(state, "player", HERO_BASE_HP):
		return false
	# 玩家回合 2 开始重置玩家金币 100；对手尚未开始自己回合 2，仍为召唤后 97。
	if int(player.gold) != INITIAL_GOLD or int(enemy.gold) != AFTER_CAST_GOLD:
		return _fail_bool("client round 2 gold mismatch: player=%d enemy=%d" % [
			int(player.gold), int(enemy.gold)
		])
	if int(player.own_turn_index) != 2 or int(enemy.own_turn_index) != 1:
		return _fail_bool("client round 2 own_turn_index mismatch: %d / %d" % [
			int(player.own_turn_index), int(enemy.own_turn_index)
		])
	if int(state.summon_seq) != 2 or (state.summon_events as Array).size() != 2:
		return _fail_bool("client round 2 summon state mismatch")
	return true


func _client_check_summon2(state) -> bool:
	var player = state.get_player("player")
	if int(state.summon_seq) != 3 or (state.summon_events as Array).size() != 3:
		return _fail_bool("client summon2 expected seq=3 / 3 events, got %d / %d" % [
			int(state.summon_seq), (state.summon_events as Array).size()
		])
	if not _check_event_fields(state, 2, {
		"caster_id": P_BN_ID, "ability_id": ABILITY_BEINING, "unit_id": XIYU2_ID,
		"def_id": PIECE_XIYU, "star": 1, "side": "player", "cell": P_XY_CELL,
	}):
		return false
	var xiyu1 = state.find_unit(XIYU1_ID)
	var xiyu2 = state.find_unit(XIYU2_ID)
	if xiyu1 == null or xiyu1.pos != P_XY_MOVED_CELL:
		return _fail_bool("client mirror xiyu1 should move to %s, got %s" % [
			str(P_XY_MOVED_CELL), str(xiyu1.pos) if xiyu1 != null else "missing"
		])
	if xiyu2 == null or xiyu2.pos != P_XY_CELL or not bool(xiyu2.entered_board_this_turn) \
		or not bool(xiyu2.summoned_this_turn) or int(xiyu2.star) != 1:
		return _fail_bool("client mirror xiyu2 fields mismatch")
	if int(player.gold) != AFTER_CAST_GOLD:
		return _fail_bool("client mirror player gold after second cast expected %d, got %d" % [
			AFTER_CAST_GOLD, int(player.gold)
		])
	return true


func _client_send_second_end_turn() -> void:
	_client_sent_second_end = true
	_flow._sync.on_end_turn_pressed()
	print("LAN_XIYU_CLIENT_END_TURN_2")


func _client_check_aura2(state) -> bool:
	if str(state.active_side) != "enemy" or int(state.round) != 2:
		return _fail_bool("client aura2 expected enemy round 2, got %s round %d" % [
			str(state.active_side), int(state.round)
		])
	if not _expect_unit(state, P_ALLY_ID, ALLY_BASE_HP + 3, ALLY_BASE_HP + 3, 3):
		return false
	if not _expect_unit(state, P_BN_ID, BEINING_BASE_HP + 3, BEINING_BASE_HP + 3, 3):
		return false
	if not _expect_unit(state, XIYU1_ID, XIYU_BASE_HP + 1, XIYU_BASE_HP + 1, 1):
		return false
	if not _expect_unit(state, XIYU2_ID, XIYU_BASE_HP + 1, XIYU_BASE_HP + 1, 1):
		return false
	if not _expect_hero(state, "player", HERO_BASE_HP):
		return false
	# 敌方侧在玩家回合结束不触发（e_bn 仍 4/4 bonuses.hp=1）。
	if not _expect_unit(state, E_BN_ID, BEINING_BASE_HP + 1, BEINING_BASE_HP + 1, 1):
		return false
	if not _expect_unit(state, E_XIYU_ID, XIYU_BASE_HP, XIYU_BASE_HP, 0):
		return false
	if not _expect_hero(state, "enemy", HERO_BASE_HP):
		return false
	if int(state.summon_seq) != 3:
		return _fail_bool("client aura2 summon_seq expected 3, got %d" % int(state.summon_seq))
	if not (state.pending_merge_queue as Array).is_empty():
		return _fail_bool("client aura2 pending_merge_queue should stay empty")
	return true


func _client_check_final(state) -> bool:
	var player = state.get_player("player")
	var enemy = state.get_player("enemy")
	if str(state.active_side) != "player" or int(state.round) != 3:
		return _fail_bool("client final expected player round 3, got %s round %d" % [
			str(state.active_side), int(state.round)
		])
	if not _expect_unit(state, E_BN_ID, BEINING_BASE_HP + 2, BEINING_BASE_HP + 2, 2):
		return false
	if not _expect_unit(state, E_XIYU_ID, XIYU_BASE_HP, XIYU_BASE_HP, 0):
		return false
	if not _expect_hero(state, "enemy", HERO_BASE_HP):
		return false
	if not _expect_unit(state, P_ALLY_ID, ALLY_BASE_HP + 3, ALLY_BASE_HP + 3, 3):
		return false
	if not _expect_unit(state, P_BN_ID, BEINING_BASE_HP + 3, BEINING_BASE_HP + 3, 3):
		return false
	if not _expect_unit(state, XIYU1_ID, XIYU_BASE_HP + 1, XIYU_BASE_HP + 1, 1):
		return false
	if not _expect_unit(state, XIYU2_ID, XIYU_BASE_HP + 1, XIYU_BASE_HP + 1, 1):
		return false
	if not _expect_hero(state, "player", HERO_BASE_HP):
		return false
	if int(player.gold) != INITIAL_GOLD or int(enemy.gold) != INITIAL_GOLD:
		return _fail_bool("client final gold reset mismatch: player=%d enemy=%d" % [
			int(player.gold), int(enemy.gold)
		])
	if int(state.summon_seq) != 3 or (state.summon_events as Array).size() != 3:
		return _fail_bool("client final summon state mismatch")
	if not (state.pending_merge_queue as Array).is_empty():
		return _fail_bool("client final pending_merge_queue should stay empty")
	var snapshot := _client_last_snapshot
	if int(snapshot.get("format", 0)) < 37 or int(snapshot.get("summon_seq", -1)) != 3:
		return _fail_bool("client final snapshot fields mismatch")
	return true


func _check_event_fields(state, index: int, expected: Dictionary) -> bool:
	var events: Array = state.summon_events
	if index < 0 or index >= events.size():
		return _fail_bool("client summon_events missing index %d (size %d)" % [
			index, events.size()
		])
	var event: Dictionary = events[index]
	if event.size() != 8:
		return _fail_bool("client summon event %d should have exactly 8 fields, got %d" % [
			index, event.size()
		])
	for field in SUMMON_EVENT_FIELDS:
		if not event.has(field):
			return _fail_bool("client summon event %d missing field %s" % [index, field])
	if str(event.get("type", "")) != "summon":
		return _fail_bool("client summon event %d type mismatch: %s" % [index, str(event)])
	for key in ["caster_id", "ability_id", "unit_id", "def_id", "side"]:
		if str(event.get(key, "")) != str(expected.get(key, "")):
			return _fail_bool("client summon event %d %s=%s expect %s" % [
				index, key, str(event.get(key, "")), str(expected.get(key, ""))
			])
	if int(event.get("star", 0)) != int(expected.get("star", 0)):
		return _fail_bool("client summon event %d star mismatch: %s" % [
			index, str(event.get("star"))
		])
	if _event_cell(event) != expected.get("cell", Vector2i(-1, -1)):
		return _fail_bool("client summon event %d cell mismatch: %s" % [
			index, str(event.get("cell"))
		])
	return true


func _unit_hp_max(state, unit_id: String) -> Vector2i:
	var unit = state.find_unit(unit_id)
	if unit == null:
		return Vector2i(-1, -1)
	return Vector2i(int(unit.hp), int(unit.max_hp))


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
	print("LAN_XIYU_READY role=%s local_side=%s" % [_role, str(NetSession.local_side)])


func _ok(state, role: String) -> void:
	if _done:
		return
	_done = true
	var player = state.get_player("player")
	var enemy = state.get_player("enemy")
	print("LAN_XIYU_OK role=%s active=%s round=%d summon_seq=%d events=%d queue=%d p_ally=%d p_bn=%d e_bn=%d player_gold=%d" % [
		role, str(state.active_side), int(state.round), int(state.summon_seq),
		(state.summon_events as Array).size(), (state.pending_merge_queue as Array).size(),
		int(state.find_unit(P_ALLY_ID).max_hp), int(state.find_unit(P_BN_ID).max_hp),
		int(state.find_unit(E_BN_ID).max_hp), int(player.gold)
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
	printerr("LAN_XIYU_FAIL role=%s: %s" % [_role, message])
	NetSession.leave_session()
	get_tree().quit(1)


func _read_arg(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback
