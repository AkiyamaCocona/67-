extends Node

## 局域网 3★ 安检墙（1×5 / 每格 60 / 满 300）双进程协议验收（format 仍 31；当前快照 format 34）：
##   godot --headless --path . res://tests/net/lan_anjian_star3_pair.tscn -- --role=host
##   godot --headless --path . res://tests/net/lan_anjian_star3_pair.tscn -- --role=client --delay=0.8
## 期望（spec §9.3 / decisions/0046 3★ 升级，无新字段 / 无新命令 / 无新 signal / 无隐藏信息）：
##   1) 房主 3★ 保安真实 request_use_ability(caster, "bao_an_anjian", "", 中格) → 连续 1×5 墙
##      wall_1（cells (1..5,5)，hp=max_hp=300）→ 快照 walls[] 5 格 / wall_seq=1 / spawn 7 字段；
##   2) 客机算法按当前快照 format 34、切片回放 [0:1]（不重播）；
##   3) 错误时机（房主回合）伪造 use_ability / attack_wall → 房主拒绝 + resync，seq/墙血不变；
##   4) 客机回合真实 request_attack_wall（160 攻风怒）两次命中墙格 (4,5)：
##      先 damaged（160→hp 140）再 damaged（140→hp 0）+ destroyed，seq 4、墙从 walls[] 消失、
##      5 格全释放、历史事件不变、同 seq 不重播；
##   5) 客机回合内非法 attack_wall（不存在墙 / 非法 target_cell / 己方墙用墙主阵营攻击者）→
##      各被拒 + resync，seq/墙血/攻击者 acted 不变；
##   6) 客机只读公开状态/事件，不本地判定 / 不预测 / 不回滚；断线 v1 不重连。
## 打印 LAN_ANJIAN_STAR3_OK。

const DEFAULT_PORT := 27045
const TIMEOUT := 90.0
const FLOW_SCRIPT := preload("res://scripts/match/online_turn_flow.gd")
const BOARD_SCRIPT := preload("res://scripts/board.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const SnapshotFormatScript := preload("res://core/net/match_snapshot_format.gd")

const P_BAO_ID := "p_bao3"
const E_PROBE_ID := "e_probe"
const P_BAO_CELL := Vector2i(3, 6)
const E_PROBE_CELL := Vector2i(3, 4)
const WALL_CENTER := Vector2i(3, 5)
const WALL_ID := "wall_1"
const ABILITY_ID := "bao_an_anjian"
const PROBE_ATK := 160
const WALL_MAX_HP := 300
const WALL1_CELLS := [
	Vector2i(1, 5), Vector2i(2, 5), Vector2i(3, 5), Vector2i(4, 5), Vector2i(5, 5),
]
const WALL1_CELLS_PUBLIC := [
	{"col": 1, "row": 5}, {"col": 2, "row": 5}, {"col": 3, "row": 5},
	{"col": 4, "row": 5}, {"col": 5, "row": 5},
]
const ATTACK_CELL := Vector2i(4, 5)

const WALL_PUBLIC_FIELDS := ["wall_id", "owner_id", "owner_side", "cells", "hp", "max_hp"]
const WALL_EVENT_FIELDS := {
	"spawn": ["type", "wall_id", "owner_id", "owner_side", "cells", "hp", "max_hp"],
	"damaged": [
		"type", "wall_id", "owner_id", "owner_side", "attacker_id", "target_cell",
		"cells", "damage", "hp", "max_hp", "ranged",
	],
	"destroyed": ["type", "wall_id", "owner_id", "owner_side", "cells"],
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
var _host_first_hit_checked := false
var _host_destroy_checked := false
var _host_finish_wait := 0.0

# 客机阶段
var _client_snapshot_count := 0
var _client_last_snapshot: Dictionary = {}
var _client_saw_setup := false
var _client_dispatched := 0
var _client_saw_cast := false
var _client_out_forged := false
var _client_out_forge_base := 0
var _client_out_checked := false
var _client_out_wait := 0.0
var _client_saw_enemy_turn := false
var _client_invalid_sent := false
var _client_invalid_base := 0
var _client_invalid_checked := false
var _client_invalid_wait := 0.0
var _client_attack_cell := Vector2i(-1, -1)
var _client_saw_first_hit := false
var _client_saw_destroy := false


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
		var result: Dictionary = NetSession.host_lan(port, "3星保安安检测试房")
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "host failed")))
			return
		print("LAN_ANJIAN_STAR3_HOST_READY port=%d" % port)
	else:
		await get_tree().create_timer(delay).timeout
		var result: Dictionary = NetSession.join_lan("127.0.0.1", port)
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "client failed")))
			return
		print("LAN_ANJIAN_STAR3_CLIENT_JOINED")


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
# 房主：真实命令 → 核心 3★ 1×5/60 结算 → 广播快照
# ---------------------------------------------------------------------------

func _host_tick(state, delta: float) -> void:
	if _host_stage == 0 and _since_start > 1.2:
		_host_stage = 1
		_add_units(state)
		_broadcast()
		print("LAN_ANJIAN_STAR3_HOST_SETUP active=%s" % str(state.active_side))
		return

	if _host_stage == 1 and _since_start > 2.0:
		_host_stage = 2
		_host_cast(state)
		return

	# 留足窗口给客机完成「错误时机伪造 → resync」再换手。
	if _host_stage == 2 and _since_start > 4.2:
		_host_stage = 3
		_flow._on_end_turn_pressed()
		if str(state.active_side) != "enemy":
			_fail("host end turn should switch active side to enemy, got %s" % str(state.active_side))
			return
		print("LAN_ANJIAN_STAR3_HOST_END_TURN active=enemy")
		return

	if _host_stage < 3:
		return
	var seq := SnapshotFormatScript.wall_seq_of(state)
	if not _host_first_hit_checked and seq >= 2:
		_host_first_hit_checked = true
		if not _check_host_first_hit(state):
			return
	if not _host_destroy_checked and seq >= 4:
		_host_destroy_checked = true
		if not _check_host_destroy(state):
			return
	if _host_destroy_checked:
		_host_finish_wait += delta
		if _host_finish_wait > 3.0 and _host_state_complete(state):
			_ok(state, "host")


func _host_cast(state) -> void:
	if str(state.active_side) != "player":
		_fail("host expected player turn, got %s" % str(state.active_side))
		return
	if not _flow.request_use_ability(P_BAO_ID, ABILITY_ID, "", WALL_CENTER):
		_fail("host 3★ request_use_ability anjian failed")
		return
	var events: Array = SnapshotFormatScript.wall_events_of(state)
	var walls: Array = state.board.all_walls()
	if SnapshotFormatScript.wall_seq_of(state) != 1 or events.size() != 1 or walls.size() != 1:
		_fail("host 3★ cast should be seq=1 / 1 event / 1 wall, got seq=%d events=%d walls=%d" % [
			SnapshotFormatScript.wall_seq_of(state), events.size(), walls.size()
		])
		return
	if not _event_shape_ok(events[0], false):
		_fail("host 3★ spawn event shape mismatch: %s" % str(events[0]))
		return
	var spawn: Dictionary = events[0]
	if str(spawn.get("type", "")) != "spawn" or str(spawn.get("wall_id", "")) != WALL_ID \
		or str(spawn.get("owner_id", "")) != P_BAO_ID \
		or str(spawn.get("owner_side", "")) != "player" \
		or _cells_to_public(spawn.get("cells", [])) != WALL1_CELLS_PUBLIC \
		or int(spawn.get("hp", 0)) != WALL_MAX_HP or int(spawn.get("max_hp", 0)) != WALL_MAX_HP:
		_fail("host 3★ spawn event fields mismatch: %s" % str(spawn))
		return
	var wall_info: Dictionary = state.board.wall_info(WALL_ID)
	if wall_info.is_empty() or _cells_to_public(wall_info.get("cells", [])) != WALL1_CELLS_PUBLIC \
		or int(wall_info.get("hp", 0)) != WALL_MAX_HP \
		or int(wall_info.get("max_hp", 0)) != WALL_MAX_HP:
		_fail("host 3★ wall state mismatch: %s" % str(wall_info))
		return
	var caster = state.find_unit(P_BAO_ID)
	if caster == null or not bool(caster.has_acted_this_turn):
		_fail("host 3★ cast should consume caster action")
		return
	_broadcast()
	print("LAN_ANJIAN_STAR3_HOST_CAST seq=1 cells=5 hp=300")


func _check_host_first_hit(state) -> bool:
	var events: Array = SnapshotFormatScript.wall_events_of(state)
	if events.size() != 2 or SnapshotFormatScript.wall_seq_of(state) != 2:
		_fail("host 3★ first hit should be seq=2 / 2 events, got seq=%d events=%d" % [
			SnapshotFormatScript.wall_seq_of(state), events.size()
		])
		return false
	var damaged: Dictionary = events[1]
	if not _event_shape_ok(damaged, false):
		_fail("host 3★ damaged event shape mismatch: %s" % str(damaged))
		return false
	if str(damaged.get("type", "")) != "damaged" \
		or str(damaged.get("wall_id", "")) != WALL_ID \
		or str(damaged.get("owner_id", "")) != P_BAO_ID \
		or str(damaged.get("owner_side", "")) != "player" \
		or str(damaged.get("attacker_id", "")) != E_PROBE_ID \
		or _cell_to_vec(damaged.get("target_cell")) != ATTACK_CELL \
		or _cells_to_public(damaged.get("cells", [])) != WALL1_CELLS_PUBLIC \
		or int(damaged.get("damage", -1)) != PROBE_ATK \
		or int(damaged.get("hp", -1)) != WALL_MAX_HP - PROBE_ATK \
		or int(damaged.get("max_hp", -1)) != WALL_MAX_HP \
		or bool(damaged.get("ranged", true)):
		_fail("host 3★ first damaged event mismatch: %s" % str(damaged))
		return false
	if int(state.board.wall_info(WALL_ID).get("hp", 0)) != WALL_MAX_HP - PROBE_ATK:
		_fail("host 3★ wall hp should be %d after first hit" % (WALL_MAX_HP - PROBE_ATK))
		return false
	print("LAN_ANJIAN_STAR3_HOST_FIRST_HIT seq=2 hp=%d" % (WALL_MAX_HP - PROBE_ATK))
	return true


func _check_host_destroy(state) -> bool:
	var events: Array = SnapshotFormatScript.wall_events_of(state)
	if events.size() != 4 or SnapshotFormatScript.wall_seq_of(state) != 4:
		_fail("host 3★ destroy should be seq=4 / 4 events, got seq=%d events=%d" % [
			SnapshotFormatScript.wall_seq_of(state), events.size()
		])
		return false
	var damaged: Dictionary = events[2]
	var lethal := WALL_MAX_HP - PROBE_ATK
	if str(damaged.get("type", "")) != "damaged" or int(damaged.get("damage", -1)) != lethal \
		or int(damaged.get("hp", -1)) != 0 or _cell_to_vec(damaged.get("target_cell")) != ATTACK_CELL:
		_fail("host 3★ lethal damaged event mismatch: %s" % str(damaged))
		return false
	var destroyed: Dictionary = events[3]
	if not _event_shape_ok(destroyed, false):
		_fail("host 3★ destroyed event shape mismatch: %s" % str(destroyed))
		return false
	if str(destroyed.get("type", "")) != "destroyed" \
		or str(destroyed.get("wall_id", "")) != WALL_ID \
		or str(destroyed.get("owner_side", "")) != "player" \
		or _cells_to_public(destroyed.get("cells", [])) != WALL1_CELLS_PUBLIC:
		_fail("host 3★ destroyed event mismatch: %s" % str(destroyed))
		return false
	if not state.board.wall_info(WALL_ID).is_empty():
		_fail("host 3★ wall_1 should be removed after destroy")
		return false
	for cell in WALL1_CELLS:
		if state.board.is_occupied(cell):
			_fail("host 3★ destroyed wall cell %s should be free" % str(cell))
			return false
	print("LAN_ANJIAN_STAR3_HOST_DESTROYED seq=4 walls=0")
	return true


func _host_state_complete(state) -> bool:
	return _host_destroy_checked and SnapshotFormatScript.wall_seq_of(state) == 4


func _add_units(state) -> void:
	var config = get_node_or_null("/root/ConfigDB")
	if config == null:
		_fail("ConfigDB missing for star3 anjian setup")
		return
	state.get_player("player").gold = 10
	state.get_player("enemy").gold = 10
	# 房主 3★ 保安（star=3 → wall_cells_by_star 5 / hp_per_cell_by_star 60 → 1×5 300）。
	_add_unit(state, P_BAO_ID, "bao_an", {
		"rarity": 2,
		"stats": {"hp": 48, "atk": 8, "mov": 1, "rng": 2},
		"abilities": ["basic_attack", ABILITY_ID],
	}, "player", P_BAO_CELL, 3)
	# 客机攻击探针：风怒 160 攻（300→140，再 140→0 摧毁）。
	_add_unit(state, E_PROBE_ID, "ink_blade", {
		"stats": {"hp": 40, "atk": PROBE_ATK, "mov": 1, "rng": 1},
		"attack_pattern": "any",
		"rarity": 1,
		"traits": ["windfury"],
		"abilities": ["basic_attack"],
	}, "enemy", E_PROBE_CELL)


func _add_unit(
	state, unit_id: String, def_id: String, data: Dictionary, side: String,
	cell: Vector2i, star := 1
) -> void:
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, def_id, data, side, cell, star)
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
# 客机：只读公开快照 + 公开事件切片回放（不本地判定 / 不预测 / 不回滚）
# ---------------------------------------------------------------------------

func _on_snapshot_received(snapshot: Dictionary) -> void:
	_client_snapshot_count += 1
	_client_last_snapshot = snapshot.duplicate(true)
	var format := int(snapshot.get("format", 0))
	if format < 36:
		_fail("client expected format >= 36, got %d" % format)
		return
	if not snapshot.has("walls") or typeof(snapshot.get("walls")) != TYPE_ARRAY:
		_fail("format 35 snapshot missing walls array")
		return
	if not snapshot.has("wall_seq") or not snapshot.has("wall_events") \
		or typeof(snapshot.get("wall_events")) != TYPE_ARRAY:
		_fail("format 35 snapshot missing wall_seq / wall_events")
		return
	var events: Array = snapshot.get("wall_events", [])
	if int(snapshot.get("wall_seq", 0)) != events.size():
		_fail("client wall_seq != events size: %d vs %d" % [
			int(snapshot.get("wall_seq", 0)), events.size()
		])
		return
	if snapshot.has("shop_pool_remaining"):
		_fail("online snapshot must not leak shop pool remaining")
		return
	for raw_wall in snapshot.get("walls", []):
		if not _wall_public_shape_ok(raw_wall):
			_fail("client snapshot wall shape mismatch: %s" % str(raw_wall))
			return
	for i in events.size():
		if not _event_shape_ok(events[i], true):
			_fail("client event %d shape mismatch: %s" % [i, str(events[i])])
			return
		var event: Dictionary = events[i]
		var event_type := str(event.get("type", ""))
		var expected_size: int = (WALL_EVENT_FIELDS[event_type] as Array).size()
		if event.size() != expected_size:
			_fail("client event %d should expose exactly %d fields: %s" % [
				i, expected_size, str(event)
			])
			return


func _client_tick(state, delta: float) -> void:
	if not _client_saw_setup:
		if state.find_unit(P_BAO_ID) != null and state.find_unit(E_PROBE_ID) != null:
			if _client_snapshot_count <= 0:
				_fail("client never saw format >= 36 snapshot")
				return
			if SnapshotFormatScript.wall_seq_of(state) != 0 \
				or not state.board.wall_ids().is_empty():
				_fail("setup snapshot should have seq=0 / no walls")
				return
			_client_saw_setup = true
			print("LAN_ANJIAN_STAR3_CLIENT_SAW_SETUP seq=0")
		return
	if not _consume_slices(state):
		return

	# 阶段 A：房主 3★ 施放 → 5 格墙 300；校验公开/镜像后发错误时机伪造命令。
	if not _client_saw_cast:
		if SnapshotFormatScript.wall_seq_of(state) >= 1:
			if not _client_check_cast(state):
				return
			_client_saw_cast = true
			_client_out_forge_base = _client_snapshot_count
			_client_out_forged = true
			if not NetSession.send_match_command("use_ability", {
				"caster": P_BAO_ID, "ability": ABILITY_ID, "target": "",
				"target_cell": {"col": 2, "row": 2},
			}):
				_fail("client could not send forged use_ability")
				return
			if not NetSession.send_match_command("attack_wall", {
				"attacker": E_PROBE_ID, "wall": WALL_ID,
				"target_cell": {"col": ATTACK_CELL.x, "row": ATTACK_CELL.y},
			}):
				_fail("client could not send forged attack_wall")
				return
			print("LAN_ANJIAN_STAR3_CLIENT_FORGED_OUT_OF_TURN_SENT")
		return

	# 阶段 B：两条错误时机伪造各触发 resync，3★ 墙/seq/切片不变。
	if not _client_out_checked:
		if _client_snapshot_count >= _client_out_forge_base + 2:
			_client_out_checked = true
			if SnapshotFormatScript.wall_seq_of(state) != 1 \
				or SnapshotFormatScript.wall_events_of(state).size() != 1 \
				or state.board.wall_ids() != [WALL_ID] \
				or int(state.board.wall_info(WALL_ID).get("hp", 0)) != WALL_MAX_HP \
				or bool(state.find_unit(E_PROBE_ID).has_acted_this_turn):
				_fail("out-of-turn forged commands must not change 3★ wall state (seq=%d)" % [
					SnapshotFormatScript.wall_seq_of(state)
				])
				return
			if _client_dispatched != 1:
				_fail("out-of-turn resync replayed wall slice (%d)" % _client_dispatched)
				return
			print("LAN_ANJIAN_STAR3_CLIENT_SAW_OUT_OF_TURN_REJECTION seq=1 resync=%d" % [
				_client_snapshot_count - _client_out_forge_base
			])
		else:
			_client_out_wait += delta
			if _client_out_wait > 4.0:
				_fail("out-of-turn forged commands should trigger resync snapshots")
		return

	# 阶段 C：客机回合 → 发 3 条非法伪造 attack_wall（不存在墙 / 非法格 / 己方墙主阵营攻击者）。
	if not _client_saw_enemy_turn:
		if str(state.active_side) == "enemy" and not _flow._pending:
			_client_saw_enemy_turn = true
			_client_invalid_base = _client_snapshot_count
			_client_invalid_sent = true
			var sends: Array = [
				{"attacker": E_PROBE_ID, "wall": "wall_99",
					"target_cell": {"col": ATTACK_CELL.x, "row": ATTACK_CELL.y}},
				{"attacker": E_PROBE_ID, "wall": WALL_ID,
					"target_cell": {"col": 0, "row": 0}},
				{"attacker": P_BAO_ID, "wall": WALL_ID,
					"target_cell": {"col": ATTACK_CELL.x, "row": ATTACK_CELL.y}},
			]
			for payload in sends:
				if not NetSession.send_match_command("attack_wall", payload):
					_fail("client could not send invalid attack_wall")
					return
			print("LAN_ANJIAN_STAR3_CLIENT_INVALID_SENT seq=1")
		return

	# 阶段 D：3 条非法命令各被拒 resync，状态不变；随后发真实 attack_wall（300→140）。
	if not _client_invalid_checked:
		if _client_snapshot_count >= _client_invalid_base + 3:
			_client_invalid_checked = true
			if SnapshotFormatScript.wall_seq_of(state) != 1 \
				or int(state.board.wall_info(WALL_ID).get("hp", 0)) != WALL_MAX_HP \
				or bool(state.find_unit(E_PROBE_ID).has_acted_this_turn):
				_fail("invalid attack_wall must not change 3★ wall state (seq=%d)" % [
					SnapshotFormatScript.wall_seq_of(state)
				])
				return
			if _client_dispatched != 1:
				_fail("invalid attack resync replayed wall slice (%d)" % _client_dispatched)
				return
			print("LAN_ANJIAN_STAR3_CLIENT_SAW_IN_TURN_REJECTION seq=1 resync=%d" % [
				_client_snapshot_count - _client_invalid_base
			])
			if not _flow.request_attack_wall(E_PROBE_ID, WALL_ID, _client_attack_cell):
				_fail("client request_attack_wall 3★ wall first hit failed")
				return
			print("LAN_ANJIAN_STAR3_CLIENT_SENT_ATTACK_1 cell=%s" % str(_client_attack_cell))
		else:
			_client_invalid_wait += delta
			if _client_invalid_wait > 5.0:
				_fail("invalid attack_wall commands should trigger resync snapshots (got %d)" % [
					_client_snapshot_count - _client_invalid_base
				])
		return

	# 阶段 E：首次真实攻击后 damaged（hp 140）；再发第二击（风怒）摧毁。
	if not _client_saw_first_hit:
		if SnapshotFormatScript.wall_seq_of(state) >= 2:
			if not _client_check_first_hit(state):
				return
			_client_saw_first_hit = true
			if not _flow.request_attack_wall(E_PROBE_ID, WALL_ID, _client_attack_cell):
				_fail("client request_attack_wall 3★ wall second hit failed")
				return
			print("LAN_ANJIAN_STAR3_CLIENT_SENT_ATTACK_2")
		return

	# 阶段 F：第二击后 damaged(hp 0)+destroyed（seq 4），5 格释放。
	if not _client_saw_destroy:
		if SnapshotFormatScript.wall_seq_of(state) >= 4:
			if not _client_check_destroy(state):
				return
			_client_saw_destroy = true
			print("LAN_ANJIAN_STAR3_CLIENT_SAW_DESTROY seq=4 walls=0")
			_ok(state, "client")


func _client_check_cast(state) -> bool:
	var mirror: Dictionary = state.board.wall_info(WALL_ID)
	if mirror.is_empty() or mirror.get("cells", []) != WALL1_CELLS \
		or int(mirror.get("hp", 0)) != WALL_MAX_HP \
		or int(mirror.get("max_hp", 0)) != WALL_MAX_HP:
		_fail("client 3★ mirror wall mismatch: %s" % str(mirror))
		return false
	var event: Dictionary = state.wall_events[0]
	if not _event_shape_ok(event, false) or str(event.get("type", "")) != "spawn" \
		or event.get("cells", []) != WALL1_CELLS \
		or int(event.get("hp", 0)) != WALL_MAX_HP \
		or int(event.get("max_hp", 0)) != WALL_MAX_HP:
		_fail("client 3★ spawn event mismatch: %s" % str(event))
		return false
	var raw_walls: Array = _client_last_snapshot.get("walls", [])
	if raw_walls.size() != 1 or not _wall_public_shape_ok(raw_walls[0]):
		_fail("client 3★ public walls mismatch: %s" % str(raw_walls))
		return false
	var public_wall: Dictionary = raw_walls[0]
	if public_wall.get("cells", []) != WALL1_CELLS_PUBLIC \
		or int(public_wall.get("hp", 0)) != WALL_MAX_HP \
		or int(public_wall.get("max_hp", 0)) != WALL_MAX_HP:
		_fail("client 3★ public wall fields mismatch: %s" % str(public_wall))
		return false
	# 目标格取公开 cells 第 4 格 (4,5)（紧邻敌方探针、非中心格）。
	var cells: Array = public_wall.get("cells", [])
	var picked: Dictionary = cells[3]
	_client_attack_cell = Vector2i(int(picked.get("col", -1)), int(picked.get("row", -1)))
	if _client_attack_cell != ATTACK_CELL:
		_fail("client 3★ pick cell should be (4,5), got %s" % str(_client_attack_cell))
		return false
	print("LAN_ANJIAN_STAR3_CLIENT_SAW_CAST seq=1 cells=5 hp=300")
	return true


func _client_check_first_hit(state) -> bool:
	var event: Dictionary = state.wall_events[1]
	if not _event_shape_ok(event, false) or str(event.get("type", "")) != "damaged" \
		or str(event.get("wall_id", "")) != WALL_ID \
		or str(event.get("attacker_id", "")) != E_PROBE_ID \
		or _cell_to_vec(event.get("target_cell")) != ATTACK_CELL \
		or event.get("cells", []) != WALL1_CELLS \
		or int(event.get("damage", -1)) != PROBE_ATK \
		or int(event.get("hp", -1)) != WALL_MAX_HP - PROBE_ATK \
		or int(event.get("max_hp", -1)) != WALL_MAX_HP \
		or bool(event.get("ranged", true)):
		_fail("client 3★ first damaged event mismatch: %s" % str(event))
		return false
	if int(state.board.wall_info(WALL_ID).get("hp", 0)) != WALL_MAX_HP - PROBE_ATK:
		_fail("client 3★ mirror wall hp mismatch after first hit")
		return false
	var raw_walls: Array = _client_last_snapshot.get("walls", [])
	if raw_walls.size() != 1 \
		or int((raw_walls[0] as Dictionary).get("hp", 0)) != WALL_MAX_HP - PROBE_ATK:
		_fail("client 3★ public walls hp should be %d" % (WALL_MAX_HP - PROBE_ATK))
		return false
	print("LAN_ANJIAN_STAR3_CLIENT_SAW_HIT seq=2 hp=%d" % (WALL_MAX_HP - PROBE_ATK))
	return true


func _client_check_destroy(state) -> bool:
	var events: Array = state.wall_events
	if events.size() != 4:
		_fail("client 3★ wall_events should be 4 after destroy, got %d" % events.size())
		return false
	var lethal := WALL_MAX_HP - PROBE_ATK
	var damaged: Dictionary = events[2]
	if str(damaged.get("type", "")) != "damaged" \
		or int(damaged.get("damage", -1)) != lethal \
		or int(damaged.get("hp", -1)) != 0 \
		or _cell_to_vec(damaged.get("target_cell")) != ATTACK_CELL:
		_fail("client 3★ lethal damaged event mismatch: %s" % str(damaged))
		return false
	var destroyed: Dictionary = events[3]
	if not _event_shape_ok(destroyed, false) or str(destroyed.get("type", "")) != "destroyed" \
		or str(destroyed.get("wall_id", "")) != WALL_ID \
		or destroyed.get("cells", []) != WALL1_CELLS:
		_fail("client 3★ destroyed event mismatch: %s" % str(destroyed))
		return false
	if not state.board.wall_ids().is_empty():
		_fail("client 3★ mirror should have no walls, got %s" % str(state.board.wall_ids()))
		return false
	for cell in WALL1_CELLS:
		if state.board.is_occupied(cell):
			_fail("client 3★ destroyed wall cell %s should be free" % str(cell))
			return false
	if (_client_last_snapshot.get("walls", []) as Array).size() != 0:
		_fail("client 3★ public walls should be empty after destroy")
		return false
	if str((events[0] as Dictionary).get("type", "")) != "spawn" \
		or int((events[0] as Dictionary).get("hp", 0)) != WALL_MAX_HP \
		or int((events[1] as Dictionary).get("hp", 0)) != WALL_MAX_HP - PROBE_ATK:
		_fail("client 3★ history wall events mutated after destroy")
		return false
	return true


## 切片回放（与 coder-ui 状态驱动 check_walls 同口径）：只消费 [_client_dispatched:seq)。
func _consume_slices(state) -> bool:
	var seq: int = SnapshotFormatScript.wall_seq_of(state)
	var all: Array = SnapshotFormatScript.wall_events_of(state)
	if all.size() != seq:
		_fail("client slice seq != events size (%d vs %d)" % [seq, all.size()])
		return false
	if seq < _client_dispatched:
		_fail("client wall_seq regressed unexpectedly (%d < %d)" % [seq, _client_dispatched])
		return false
	while _client_dispatched < seq:
		var index := _client_dispatched
		if not _event_shape_ok(all[index], false):
			_fail("client slice event %d shape mismatch: %s" % [index, str(all[index])])
			return false
		_client_dispatched = index + 1
	return true


# ---------------------------------------------------------------------------
# 形状校验 / 单元格工具（只读公开字段；3★ 墙 cells 1..5 连续）
# ---------------------------------------------------------------------------

static func _wall_public_shape_ok(raw) -> bool:
	if typeof(raw) != TYPE_DICTIONARY:
		return false
	var wall: Dictionary = raw
	if wall.size() != WALL_PUBLIC_FIELDS.size():
		return false
	for field in WALL_PUBLIC_FIELDS:
		if not wall.has(field):
			return false
	for field in ["wall_id", "owner_id"]:
		if typeof(wall.get(field, null)) != TYPE_STRING or str(wall.get(field, "")) == "":
			return false
	var side := str(wall.get("owner_side", ""))
	if side != "player" and side != "enemy":
		return false
	if not _public_cells_ok(wall.get("cells", null)):
		return false
	for field in ["hp", "max_hp"]:
		if not _is_number(wall.get(field, null)):
			return false
	var hp := int(wall.get("hp", 0))
	var max_hp := int(wall.get("max_hp", 0))
	return max_hp >= 1 and hp >= 1 and hp <= max_hp


static func _event_shape_ok(raw, require_public_cells := false) -> bool:
	if typeof(raw) != TYPE_DICTIONARY:
		return false
	var event: Dictionary = raw
	var event_type := str(event.get("type", ""))
	if not WALL_EVENT_FIELDS.has(event_type):
		return false
	for field in WALL_EVENT_FIELDS[event_type]:
		if not event.has(field):
			return false
	for field in ["wall_id", "owner_id"]:
		if typeof(event.get(field, null)) != TYPE_STRING or str(event.get(field, "")) == "":
			return false
	var side := str(event.get("owner_side", ""))
	if side != "player" and side != "enemy":
		return false
	if not _cells_list_ok(event.get("cells", null), require_public_cells):
		return false
	if event_type == "destroyed":
		return true
	for field in ["hp", "max_hp"]:
		if not _is_number(event.get(field, null)):
			return false
	var hp := int(event.get("hp", 0))
	var max_hp := int(event.get("max_hp", 0))
	if hp < 0 or max_hp < 1 or hp > max_hp:
		return false
	if event_type == "damaged":
		if typeof(event.get("attacker_id", null)) != TYPE_STRING \
			or str(event.get("attacker_id", "")) == "":
			return false
		if not _cell_ok(event.get("target_cell", null), require_public_cells):
			return false
		if not _is_number(event.get("damage", null)) or int(event.get("damage", 0)) < 1:
			return false
		if typeof(event.get("ranged", null)) != TYPE_BOOL:
			return false
	return true


## 公开 cells：1..WALL_CELLS_MAX(5) 项、8×8、互不重复、同 row 且列连续。
static func _public_cells_ok(raw) -> bool:
	if typeof(raw) != TYPE_ARRAY:
		return false
	var cells: Array = raw
	if cells.size() < 1 or cells.size() > SnapshotFormatScript.WALL_CELLS_MAX:
		return false
	var seen: Dictionary = {}
	var row := -1
	var min_col := 99
	var max_col := -1
	for item in cells:
		if typeof(item) != TYPE_DICTIONARY:
			return false
		var cell: Dictionary = item
		for axis in ["col", "row"]:
			if not _is_number(cell.get(axis, null)):
				return false
		var col := int(cell.get("col", -1))
		var r := int(cell.get("row", -1))
		if col < 0 or r < 0 or col > 7 or r > 7:
			return false
		if row == -1:
			row = r
		elif r != row:
			return false
		var key := "%d,%d" % [col, r]
		if seen.has(key):
			return false
		seen[key] = true
		min_col = mini(min_col, col)
		max_col = maxi(max_col, col)
	return (max_col - min_col + 1) == cells.size()


static func _cells_list_ok(raw, require_public := false) -> bool:
	if typeof(raw) != TYPE_ARRAY:
		return false
	for item in raw:
		if not _cell_ok(item, require_public):
			return false
	return _public_cells_ok(_cells_to_public(raw))


static func _cell_ok(raw, require_public := false) -> bool:
	if typeof(raw) == TYPE_VECTOR2I:
		if require_public:
			return false
		var vec: Vector2i = raw
		return vec.x >= 0 and vec.y >= 0 and vec.x <= 7 and vec.y <= 7
	if typeof(raw) != TYPE_DICTIONARY:
		return false
	var cell: Dictionary = raw
	for axis in ["col", "row"]:
		if not _is_number(cell.get(axis, null)):
			return false
	var col := int(cell.get("col", -1))
	var row := int(cell.get("row", -1))
	return col >= 0 and row >= 0 and col <= 7 and row <= 7


static func _cell_to_vec(raw) -> Vector2i:
	if typeof(raw) == TYPE_VECTOR2I:
		return raw
	if typeof(raw) != TYPE_DICTIONARY:
		return Vector2i(-1, -1)
	var cell: Dictionary = raw
	return Vector2i(int(cell.get("col", -1)), int(cell.get("row", -1)))


static func _cells_to_public(raw) -> Array:
	var out: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	for item in raw:
		var cell := _cell_to_vec(item)
		out.append({"col": cell.x, "row": cell.y})
	return out


static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT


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
	print("LAN_ANJIAN_STAR3_READY role=%s local_side=%s" % [_role, str(NetSession.local_side)])


func _ok(state, role: String) -> void:
	if _done:
		return
	_done = true
	print("LAN_ANJIAN_STAR3_OK role=%s active=%s seq=%d events=%d walls=%d" % [
		role, str(state.active_side), SnapshotFormatScript.wall_seq_of(state),
		SnapshotFormatScript.wall_events_of(state).size(), state.board.wall_ids().size()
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
	printerr("LAN_ANJIAN_STAR3_FAIL role=%s: %s" % [_role, message])
	NetSession.leave_session()
	get_tree().quit(1)


func _read_arg(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback
