extends Node

## 局域网「反击」（通用关键词 counterattack，新棋子保安 bao_an）双进程协议验收（format 31）：
##   godot --headless --path . res://tests/net/lan_counterattack_pair.tscn -- --role=host
##   godot --headless --path . res://tests/net/lan_counterattack_pair.tscn -- --role=client --delay=0.8
## 期望（decisions/0045 / format 31 契约，无新命令 / 无新隐藏信息）：
##   1) 真实 command 链路：房主本地 request_attack_unit 让 p_attacker（风怒 1★ 20血 1攻）
##      普攻敌方保安 e_bao_an（1★ 12血 2攻 2射程，带 counterattack）→ 保安反击：
##      顶层 counterattack_seq == counterattack_events.size()，事件恰好 12 公开字段
##      （attacker_id=e_bao_an / target_id=p_attacker / trigger=attack / damage=2 /
##       hp_lost=2 / target_hp=18 / ranged=true / cell{2,5} / target_cell{3,5}），
##       e_bao_an hp 12→11、p_attacker hp 20→18，双方快照一致；
##   2) 风怒第二击再触发一次 → seq=2（不重播历史，客机按新切片回放）；
##   3) end_turn 换手到客机（enemy）→ 客机发真实 attack_unit（e_attacker 普攻 p_bao_an）
##      → p_bao_an 反击 e_attacker，房主核心真实产出第 3 条事件，seq=3；
##   4) 客机在自己行动回合内伪造命令（冒充 attack_unit 携带 counterattack 字段 + 未知
##      set_counterattack）→ 房主均拒绝并回权威快照（resync），seq/事件不变；
##   5) 客机不本地判定反击 / 不预测 / 不回滚；断线 v1 不重连。
## 打印 LAN_COUNTERATTACK_OK。

const DEFAULT_PORT := 27043
const TIMEOUT := 70.0
const FLOW_SCRIPT := preload("res://scripts/match/online_turn_flow.gd")
const BOARD_SCRIPT := preload("res://scripts/board.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const SnapshotFormatScript := preload("res://core/net/match_snapshot_format.gd")

const E_BAO_AN_ID := "e_bao_an"
const P_BAO_AN_ID := "p_bao_an"
const P_ATTACKER_ID := "p_probe"
const E_ATTACKER_ID := "e_probe"
const E_BAO_AN_CELL := Vector2i(2, 5)
const P_ATTACKER_CELL := Vector2i(3, 5)
const P_BAO_AN_CELL := Vector2i(4, 4)
const E_ATTACKER_CELL := Vector2i(5, 4)
const PROBE_HP := 20
const BAO_AN_HP := 12
const BAO_AN_ATK := 2
const PROBE_ATK := 1
const PUBLIC_FIELD_COUNT := 12
const PUBLIC_FIELDS := [
	"type", "attacker_id", "target_id", "trigger", "cell", "target_cell",
	"damage", "hp_lost", "blocked", "target_hp", "reflected", "ranged",
]

var _role := "host"
var _elapsed := 0.0
var _since_start := 0.0
var _done := false
var _starting := false
var _flow = null
var _board = null

# 房主阶段
var _host_setup := false
var _host_first_attack := false
var _host_second_attack := false
var _host_ended := false
var _host_saved_batch: Array = []
var _host_client_attack_checked := false
var _host_finish_wait := 0.0

# 客机阶段
var _client_snapshot_count := 0
var _client_saw_format33 := false
var _client_saw_setup := false
var _client_saw_first := false
var _client_first_event: Dictionary = {}
var _client_saw_second := false
var _client_saved_two: Array = []
var _client_sent_real_attack := false
var _client_saw_third := false
var _client_saved_all: Array = []
var _client_dispatched := 0
var _client_forged := false
var _client_forge_snapshot_base := 0
var _client_rejection_checked := false
var _client_rejection_wait := 0.0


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
		var result: Dictionary = NetSession.host_lan(port, "保安反击测试房")
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "host failed")))
			return
		print("LAN_COUNTERATTACK_HOST_READY port=%d" % port)
	else:
		await get_tree().create_timer(delay).timeout
		var result: Dictionary = NetSession.join_lan("127.0.0.1", port)
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "client failed")))
			return
		print("LAN_COUNTERATTACK_CLIENT_JOINED")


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
# 房主：真实攻击命令 → 核心真实结算反击 → 广播快照
# ---------------------------------------------------------------------------

func _host_tick(state, delta: float) -> void:
	if not _host_setup and _since_start > 1.2:
		_host_setup = true
		_add_units(state)
		_broadcast()
		print("LAN_COUNTERATTACK_HOST_SETUP active=%s" % str(state.active_side))
		return

	if _host_setup and not _host_first_attack and _since_start > 2.0:
		_host_first_attack = true
		_host_real_attack_first(state)
		return

	if _host_first_attack and not _host_second_attack and _since_start > 2.8:
		_host_second_attack = true
		_host_real_attack_second(state)
		return

	if _host_second_attack and not _host_ended and _since_start > 3.6:
		_host_ended = true
		_flow._on_end_turn_pressed()
		if state.active_side != "enemy":
			_fail("host end turn should switch active side to enemy, got %s" % str(state.active_side))
			return
		print("LAN_COUNTERATTACK_HOST_END_TURN active=enemy")
		return

	if _host_ended and not _host_client_attack_checked \
		and SnapshotFormatScript.counterattack_seq_of(state) >= 3:
		_host_client_attack_checked = true
		_check_host_client_attack(state)
		return

	if _host_client_attack_checked:
		_host_finish_wait += delta
		# 留窗口给客机伪造命令 + 校验拒绝，避免房主先退出导致客机误判断线。
		if _host_finish_wait > 3.0 and _host_state_complete(state):
			_ok(state, "host")


## 房主第一次真实命令：p_probe 普攻 e_bao_an → 保安反击（trigger=attack）。
func _host_real_attack_first(state) -> void:
	if str(state.active_side) != "player":
		_fail("host expected player turn, got %s" % str(state.active_side))
		return
	if not _flow.request_attack_unit(P_ATTACKER_ID, E_BAO_AN_ID):
		_fail("host request_attack_unit p_probe -> e_bao_an failed")
		return
	var events := SnapshotFormatScript.counterattack_events_of(state)
	if SnapshotFormatScript.counterattack_seq_of(state) != 1 or events.size() != 1:
		_fail("host first attack should produce seq=1 / 1 event, got seq=%d events=%d" % [
			SnapshotFormatScript.counterattack_seq_of(state), events.size()
		])
		return
	var event: Dictionary = events[0]
	if not _event_shape_ok(event):
		_fail("host first counterattack event shape mismatch: %s" % str(event))
		return
	if str(event.get("type", "")) != "counterattack" \
		or str(event.get("attacker_id", "")) != E_BAO_AN_ID \
		or str(event.get("target_id", "")) != P_ATTACKER_ID \
		or str(event.get("trigger", "")) != "attack" \
		or _event_cell(event, "cell") != E_BAO_AN_CELL \
		or _event_cell(event, "target_cell") != P_ATTACKER_CELL \
		or int(event.get("damage", -1)) != BAO_AN_ATK \
		or int(event.get("hp_lost", -1)) != BAO_AN_ATK \
		or bool(event.get("blocked", true)) \
		or int(event.get("target_hp", -1)) != PROBE_HP - BAO_AN_ATK \
		or int(event.get("reflected", -1)) != 0 \
		or not bool(event.get("ranged", false)):
		_fail("host first counterattack event fields mismatch: %s" % str(event))
		return
	if not _host_hp_matches(state, E_BAO_AN_ID, BAO_AN_HP - PROBE_ATK, P_ATTACKER_ID, PROBE_HP - BAO_AN_ATK):
		return
	_host_saved_batch = [event.duplicate(true)]
	print("LAN_COUNTERATTACK_HOST_FIRST seq=1 target_hp=%d" % int(event.get("target_hp", 0)))


## 风怒第二击：同一攻击者再普攻一次 → 保安再次反击，seq=2。
func _host_real_attack_second(state) -> void:
	if not _flow.request_attack_unit(P_ATTACKER_ID, E_BAO_AN_ID):
		_fail("host second request_attack_unit (windfury) failed")
		return
	var events := SnapshotFormatScript.counterattack_events_of(state)
	if SnapshotFormatScript.counterattack_seq_of(state) != 2 or events.size() != 2:
		_fail("host second attack should produce seq=2 / 2 events, got seq=%d events=%d" % [
			SnapshotFormatScript.counterattack_seq_of(state), events.size()
		])
		return
	if not _events_equal([events[0]], _host_saved_batch):
		_fail("host first event mutated after second attack")
		return
	var second: Dictionary = events[1]
	if not _event_shape_ok(second) \
		or str(second.get("attacker_id", "")) != E_BAO_AN_ID \
		or str(second.get("target_id", "")) != P_ATTACKER_ID \
		or str(second.get("trigger", "")) != "attack" \
		or int(second.get("target_hp", -1)) != PROBE_HP - BAO_AN_ATK * 2:
		_fail("host second counterattack event mismatch: %s" % str(second))
		return
	if not _host_hp_matches(state, E_BAO_AN_ID, BAO_AN_HP - PROBE_ATK * 2,
		P_ATTACKER_ID, PROBE_HP - BAO_AN_ATK * 2):
		return
	_host_saved_batch = [events[0].duplicate(true), second.duplicate(true)]
	print("LAN_COUNTERATTACK_HOST_SECOND seq=2 target_hp=%d" % int(second.get("target_hp", 0)))


## 客机行动回合（enemy）发真实命令：e_probe 普攻 p_bao_an → p_bao_an 反击 e_probe。
func _check_host_client_attack(state) -> bool:
	var events := SnapshotFormatScript.counterattack_events_of(state)
	if events.size() != 3 or SnapshotFormatScript.counterattack_seq_of(state) != 3:
		_fail("host cumulative should be seq=3 / 3 events, got seq=%d events=%d" % [
			SnapshotFormatScript.counterattack_seq_of(state), events.size()
		])
		return false
	if not _events_equal([events[0], events[1]], _host_saved_batch):
		_fail("host history events mutated after client attack")
		return false
	var third: Dictionary = events[2]
	if not _event_shape_ok(third):
		_fail("client attack counterattack event shape mismatch: %s" % str(third))
		return false
	if str(third.get("type", "")) != "counterattack" \
		or str(third.get("attacker_id", "")) != P_BAO_AN_ID \
		or str(third.get("target_id", "")) != E_ATTACKER_ID \
		or str(third.get("trigger", "")) != "attack" \
		or _event_cell(third, "cell") != P_BAO_AN_CELL \
		or _event_cell(third, "target_cell") != E_ATTACKER_CELL \
		or int(third.get("damage", -1)) != BAO_AN_ATK \
		or int(third.get("hp_lost", -1)) != BAO_AN_ATK \
		or int(third.get("target_hp", -1)) != PROBE_HP - BAO_AN_ATK \
		or not bool(third.get("ranged", false)):
		_fail("client real attack counterattack event mismatch: %s" % str(third))
		return false
	if not _host_hp_matches(state, P_BAO_AN_ID, BAO_AN_HP - PROBE_ATK,
		E_ATTACKER_ID, PROBE_HP - BAO_AN_ATK):
		return false
	print("LAN_COUNTERATTACK_HOST_SAW_CLIENT_ATTACK seq=3")
	return true


func _host_hp_matches(state, id_a: String, hp_a: int, id_b: String, hp_b: int) -> bool:
	var unit_a = state.find_unit(id_a)
	var unit_b = state.find_unit(id_b)
	if unit_a == null or unit_b == null:
		_fail("host missing unit %s / %s" % [id_a, id_b])
		return false
	if int(unit_a.hp) != hp_a or int(unit_b.hp) != hp_b:
		_fail("host hp mismatch: %s=%d (expect %d) %s=%d (expect %d)" % [
			id_a, int(unit_a.hp), hp_a, id_b, int(unit_b.hp), hp_b
		])
		return false
	return true


func _host_state_complete(state) -> bool:
	return _host_client_attack_checked \
		and SnapshotFormatScript.counterattack_seq_of(state) == 3 \
		and SnapshotFormatScript.counterattack_events_of(state).size() == 3


func _add_units(state) -> void:
	var config = get_node_or_null("/root/ConfigDB")
	if config == null:
		_fail("ConfigDB missing for counterattack setup")
		return
	var guard_def: Dictionary = config.get_piece("bao_an")
	# 敌方保安：被 p_probe 普攻 → 反击（attack 触发）。
	_add_unit(state, E_BAO_AN_ID, "bao_an", guard_def, "enemy", E_BAO_AN_CELL)
	# 己方保安：被 e_probe 普攻（客机行动回合真实命令）→ 反击。
	_add_unit(state, P_BAO_AN_ID, "bao_an", guard_def, "player", P_BAO_AN_CELL)
	# 己方攻击探针：风怒两击（20 血 1 攻）。
	_add_unit(state, P_ATTACKER_ID, "ink_blade", {
		"stats": {"hp": PROBE_HP, "atk": PROBE_ATK, "mov": 1, "rng": 1},
		"attack_pattern": "any",
		"move_pattern": "any",
		"rarity": 1,
		"traits": ["windfury"],
		"abilities": ["basic_attack"],
	}, "player", P_ATTACKER_CELL)
	# 敌方攻击探针（客机行动回合真实命令攻击 p_bao_an）。
	_add_unit(state, E_ATTACKER_ID, "ink_blade", {
		"stats": {"hp": PROBE_HP, "atk": PROBE_ATK, "mov": 1, "rng": 1},
		"attack_pattern": "any",
		"move_pattern": "any",
		"rarity": 1,
		"abilities": ["basic_attack"],
	}, "enemy", E_ATTACKER_CELL)


func _add_unit(state, unit_id: String, def_id: String, data: Dictionary, side: String, cell: Vector2i) -> void:
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, def_id, data, side, cell, 1)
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
# 客机：只读公开快照 + 公开事件切片回放（不本地判定反击 / 不预测 / 不回滚）
# ---------------------------------------------------------------------------

func _on_snapshot_received(snapshot: Dictionary) -> void:
	_client_snapshot_count += 1
	var format := int(snapshot.get("format", 0))
	if format < 37:
		_fail("client expected format >= 37, got %d" % format)
		return
	_client_saw_format33 = true
	if not snapshot.has("counterattack_seq") or typeof(snapshot.get("counterattack_events")) != TYPE_ARRAY:
		_fail("format 35 snapshot missing counterattack_seq / counterattack_events")
		return
	var events: Array = snapshot.get("counterattack_events", [])
	if int(snapshot.get("counterattack_seq", 0)) != events.size():
		_fail("client counterattack_seq != events size: %d vs %d" % [
			int(snapshot.get("counterattack_seq", 0)), events.size()
		])
		return
	for i in events.size():
		if not _event_shape_ok(events[i], true):
			_fail("client event %d shape mismatch: %s" % [i, str(events[i])])
			return
		if typeof(events[i]) == TYPE_DICTIONARY \
			and (events[i] as Dictionary).size() != PUBLIC_FIELD_COUNT:
			_fail("client event %d should expose exactly %d public fields: %s" % [
				i, PUBLIC_FIELD_COUNT, str(events[i])
			])
			return
	# 无新隐藏信息：按客机视角裁剪的快照仍带同一份公开事件、池余量私有。
	if snapshot.has("shop_pool_remaining"):
		_fail("online snapshot must not leak shop pool remaining")


func _client_tick(state, delta: float) -> void:
	if not _client_saw_setup and state.find_unit(E_BAO_AN_ID) != null:
		_client_saw_setup = true
		if not _client_saw_format33:
			_fail("client never saw format >= 37 snapshot")
			return
		if SnapshotFormatScript.counterattack_seq_of(state) != 0:
			_fail("setup snapshot should have seq=0, got %d" % [
				SnapshotFormatScript.counterattack_seq_of(state)
			])
			return
		print("LAN_COUNTERATTACK_CLIENT_SAW_SETUP seq=0")
		return
	if not _client_saw_setup:
		return

	# 切片回放：只处理 [_client_dispatched, seq) 的新事件，同一 seq 重投不重播历史。
	var seq: int = SnapshotFormatScript.counterattack_seq_of(state)
	var all: Array = SnapshotFormatScript.counterattack_events_of(state)
	if all.size() != seq:
		_fail("client slice seq != events size (%d vs %d)" % [seq, all.size()])
		return
	while _client_dispatched < seq:
		var index := _client_dispatched
		if not _dispatch_event(state, index, all):
			return
		_client_dispatched = index + 1

	# 客机是行动方（enemy）：发真实 attack_unit（e_probe → p_bao_an，触发 p_bao_an 反击）。
	if _client_saw_second and not _client_sent_real_attack \
		and str(state.active_side) == "enemy":
		_client_sent_real_attack = true
		if not _flow.request_attack_unit(E_ATTACKER_ID, P_BAO_AN_ID):
			_fail("client request_attack_unit e_probe -> p_bao_an failed")
			return
		print("LAN_COUNTERATTACK_CLIENT_SENT_ATTACK")
		return

	# 客机在自己行动回合内伪造：冒充 attack_unit 携带 counterattack 字段（非法攻击者）
	# + 未知 set_counterattack 命令（走命令分发末尾 resync_client 拒绝，不是侧别早退）。
	if _client_saw_third and not _client_forged:
		_client_forged = true
		_client_forge_snapshot_base = _client_snapshot_count
		var forged := _client_saved_all.duplicate(true)
		if not forged.is_empty() and typeof(forged[0]) == TYPE_DICTIONARY:
			(forged[0] as Dictionary)["target_hp"] = 999
		if not NetSession.send_match_command("attack_unit", {
			"attacker": P_ATTACKER_ID, "target": E_BAO_AN_ID,
			"counterattack_seq": 999, "counterattack_events": forged,
		}):
			_fail("client could not send forged attack_unit")
			return
		if not NetSession.send_match_command("set_counterattack", {
			"counterattack_seq": 999, "counterattack_events": forged,
		}):
			_fail("client could not send forged set_counterattack")
			return
		print("LAN_COUNTERATTACK_CLIENT_FORGED_SENT active=enemy")
		return

	if _client_forged and not _client_rejection_checked:
		_client_rejection_wait += delta
		# 两条被拒命令各触发一次 resync 快照（未知命令路径确实进入 host 拒绝分支）。
		if _client_snapshot_count >= _client_forge_snapshot_base + 2:
			_client_rejection_checked = true
			if SnapshotFormatScript.counterattack_seq_of(state) != 3 \
				or SnapshotFormatScript.counterattack_events_of(state).size() != 3:
				_fail("forged commands must not change counterattack seq/events (seq=%d)" % [
					SnapshotFormatScript.counterattack_seq_of(state)
				])
				return
			if not _events_equal(SnapshotFormatScript.counterattack_events_of(state), _client_saved_all):
				_fail("forged counterattack fields leaked into client mirror")
				return
			# 同一 seq 重投不产生新切片（不重播）。
			if _client_dispatched != seq:
				_fail("replayed slice on resync snapshot")
				return
			print("LAN_COUNTERATTACK_CLIENT_SAW_REJECTION seq=3 resync=%d" % [
				_client_snapshot_count - _client_forge_snapshot_base
			])
			_ok(state, "client")
		elif _client_rejection_wait > 4.0:
			_fail("forged commands should trigger authoritative resync snapshots (got %d)" % [
				_client_snapshot_count - _client_forge_snapshot_base
			])


## 逐条回放新切片事件（只读公开字段；index 0/1/2 分别对应三次反击）。
func _dispatch_event(state, index: int, all: Array) -> bool:
	var event: Dictionary = all[index]
	if not _event_shape_ok(event, true):
		_fail("client event %d shape mismatch: %s" % [index, str(event)])
		return false
	match index:
		0:
			if str(event.get("attacker_id", "")) != E_BAO_AN_ID \
				or str(event.get("target_id", "")) != P_ATTACKER_ID \
				or str(event.get("trigger", "")) != "attack" \
				or _event_cell(event, "cell") != E_BAO_AN_CELL \
				or _event_cell(event, "target_cell") != P_ATTACKER_CELL \
				or int(event.get("damage", -1)) != BAO_AN_ATK \
				or int(event.get("hp_lost", -1)) != BAO_AN_ATK \
				or int(event.get("target_hp", -1)) != PROBE_HP - BAO_AN_ATK \
				or not bool(event.get("ranged", false)):
				_fail("client first counterattack event fields mismatch: %s" % str(event))
				return false
			if all.size() == 1 and not _client_hp_matches(state, E_BAO_AN_ID, BAO_AN_HP - PROBE_ATK,
				P_ATTACKER_ID, PROBE_HP - BAO_AN_ATK):
				return false
			_client_first_event = event.duplicate(true)
			_client_saw_first = true
			print("LAN_COUNTERATTACK_CLIENT_SAW_FIRST seq=1")
		1:
			if str(event.get("attacker_id", "")) != E_BAO_AN_ID \
				or str(event.get("target_id", "")) != P_ATTACKER_ID \
				or str(event.get("trigger", "")) != "attack" \
				or int(event.get("target_hp", -1)) != PROBE_HP - BAO_AN_ATK * 2:
				_fail("client second counterattack event mismatch: %s" % str(event))
				return false
			if not _events_equal([all[0]], [_client_first_event]):
				_fail("client first event mutated on cumulative snapshot")
				return false
			if all.size() == 2 and not _client_hp_matches(state, E_BAO_AN_ID, BAO_AN_HP - PROBE_ATK * 2,
				P_ATTACKER_ID, PROBE_HP - BAO_AN_ATK * 2):
				return false
			_client_saved_two = [all[0].duplicate(true), event.duplicate(true)]
			_client_saw_second = true
			print("LAN_COUNTERATTACK_CLIENT_SAW_SECOND seq=2")
		2:
			if str(event.get("attacker_id", "")) != P_BAO_AN_ID \
				or str(event.get("target_id", "")) != E_ATTACKER_ID \
				or str(event.get("trigger", "")) != "attack" \
				or _event_cell(event, "cell") != P_BAO_AN_CELL \
				or _event_cell(event, "target_cell") != E_ATTACKER_CELL \
				or int(event.get("damage", -1)) != BAO_AN_ATK \
				or int(event.get("hp_lost", -1)) != BAO_AN_ATK \
				or int(event.get("target_hp", -1)) != PROBE_HP - BAO_AN_ATK \
				or not bool(event.get("ranged", false)):
				_fail("client third counterattack event fields mismatch: %s" % str(event))
				return false
			if not _events_equal([all[0], all[1]], _client_saved_two):
				_fail("client history events mutated on cumulative snapshot")
				return false
			if not _client_hp_matches(state, P_BAO_AN_ID, BAO_AN_HP - PROBE_ATK,
				E_ATTACKER_ID, PROBE_HP - BAO_AN_ATK):
				return false
			_client_saved_all = all.duplicate(true)
			_client_saw_third = true
			print("LAN_COUNTERATTACK_CLIENT_SAW_THIRD seq=3")
		_:
			_fail("client unexpected counterattack event index %d" % index)
			return false
	return true


func _client_hp_matches(state, id_a: String, hp_a: int, id_b: String, hp_b: int) -> bool:
	var unit_a = state.find_unit(id_a)
	var unit_b = state.find_unit(id_b)
	if unit_a == null or unit_b == null:
		_fail("client missing unit %s / %s" % [id_a, id_b])
		return false
	if int(unit_a.hp) != hp_a or int(unit_b.hp) != hp_b:
		_fail("client hp mismatch: %s=%d (expect %d) %s=%d (expect %d)" % [
			id_a, int(unit_a.hp), hp_a, id_b, int(unit_b.hp), hp_b
		])
		return false
	return true


# ---------------------------------------------------------------------------
# 公开字段校验 / 相等比较（只读公开事件，不在客户端执行规则 / 本地判定反击）
# ---------------------------------------------------------------------------

## 形状校验：房主侧核心内部事件 cell 可为 Vector2i；客户端公开快照必须为 {col,row} 字典。
static func _event_shape_ok(raw, require_dict_cell := false) -> bool:
	if typeof(raw) != TYPE_DICTIONARY:
		return false
	var event: Dictionary = raw
	for field in PUBLIC_FIELDS:
		if not event.has(field):
			return false
	if str(event.get("type", "")) != "counterattack":
		return false
	if not SnapshotFormatScript.COUNTERATTACK_TRIGGERS.has(str(event.get("trigger", ""))):
		return false
	for field in ["attacker_id", "target_id"]:
		if typeof(event.get(field, null)) != TYPE_STRING or str(event.get(field, "")) == "":
			return false
	for field in SnapshotFormatScript.COUNTERATTACK_NUMERIC_FIELDS:
		var amount = event.get(field, null)
		if typeof(amount) != TYPE_INT and typeof(amount) != TYPE_FLOAT:
			return false
		if int(amount) < 0:
			return false
	for field in SnapshotFormatScript.COUNTERATTACK_BOOL_FIELDS:
		if typeof(event.get(field, null)) != TYPE_BOOL:
			return false
	for field in SnapshotFormatScript.COUNTERATTACK_CELL_FIELDS:
		var cell = event.get(field, null)
		if typeof(cell) == TYPE_VECTOR2I:
			if require_dict_cell:
				return false
			var raw_cell: Vector2i = cell
			if raw_cell.x < 0 or raw_cell.y < 0 \
				or raw_cell.x > SnapshotFormatScript.COUNTERATTACK_CELL_MAX \
				or raw_cell.y > SnapshotFormatScript.COUNTERATTACK_CELL_MAX:
				return false
			continue
		if typeof(cell) != TYPE_DICTIONARY:
			return false
		var cell_info: Dictionary = cell
		for axis in ["col", "row"]:
			var amount = cell_info.get(axis, null)
			if typeof(amount) != TYPE_INT and typeof(amount) != TYPE_FLOAT:
				return false
			if int(amount) < 0 or int(amount) > SnapshotFormatScript.COUNTERATTACK_CELL_MAX:
				return false
	return true


static func _events_equal(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		if typeof(a[i]) != TYPE_DICTIONARY or typeof(b[i]) != TYPE_DICTIONARY:
			return false
		var left: Dictionary = a[i]
		var right: Dictionary = b[i]
		for field in PUBLIC_FIELDS:
			if not right.has(field):
				return false
			if str(left.get(field, "")) != str(right.get(field, "")):
				return false
	return true


static func _event_cell(event: Dictionary, field: String) -> Vector2i:
	var raw = event.get(field, null)
	if typeof(raw) == TYPE_VECTOR2I:
		var vec: Vector2i = raw
		return vec
	if typeof(raw) != TYPE_DICTIONARY:
		return Vector2i(-1, -1)
	var cell: Dictionary = raw
	return Vector2i(int(cell.get("col", -1)), int(cell.get("row", -1)))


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
	print("LAN_COUNTERATTACK_READY role=%s local_side=%s" % [_role, str(NetSession.local_side)])


func _ok(state, role: String) -> void:
	if _done:
		return
	_done = true
	print("LAN_COUNTERATTACK_OK role=%s active=%s seq=%d events=%d" % [
		role, state.active_side, SnapshotFormatScript.counterattack_seq_of(state),
		SnapshotFormatScript.counterattack_events_of(state).size()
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
	_fail(reason)


func _fail(message: String) -> void:
	if _done:
		return
	_done = true
	printerr("LAN_COUNTERATTACK_FAIL role=%s: %s" % [_role, message])
	NetSession.leave_session()
	get_tree().quit(1)


func _read_arg(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback
