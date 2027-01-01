extends Node

## 局域网卵神抛硬币（format 29 字段；当前快照 format 34）双进程协议验收（真实命令链路）：
##   godot --headless --path . res://tests/net/lan_luan_shen_pair.tscn -- --role=host
##   godot --headless --path . res://tests/net/lan_luan_shen_pair.tscn -- --role=client --delay=0.8
## 期望（decisions/0044 §8 / coinflip 字段 format 29 契约；当前快照 format 34）：
##   1) 真实 command 链路：房主本地 request_attack_unit 让卵神 p_luan 普攻敌方卵神 e_luan
##      （镜像双被动：被动1 out + 被动2 in 同批各掷一次）→ 房主核心真实产出 2 条公开事件
##      （coin_flip_out → coin_flip_in），无手工注入 / 无新命令；
##      顶层 coinflip_seq == coinflip_events.size()，快照 format 34、每条事件仅 10 个公开字段；
##   2) 客机是行动方时再发真实 attack_unit 命令：e_luan_atk 普攻 p_target 触发被动1 → 房主核心
##      真实产出第 3 条 coin_flip_out；全量累积 seq=3，客机新切片回放不重播（历史前两条不变），
##      双方公开事件/字段/倍率/前后伤害/公开 cell{col,row} 逐字段一致，无新隐藏信息（池余量私有）；
##   3) 客机在**自己行动回合内**伪造命令：冒充 attack_unit 携带 coinflip 字段（非己方/非法攻击者）
##      与未知 set_coinflip 命令 → 房主均拒绝并回权威快照（resync），coinflip_seq/事件不变；
##      未知命令不是侧别早退，而是走到命令分发末尾 resync_client 拒绝；
##   4) 客机不本地掷骰 / 不预测 / 不回滚；
##   5) 断线 v1 不重连：客机先退出、房主按权威状态完成即通过。
## 打印 LAN_LUAN_SHEN_OK。

const DEFAULT_PORT := 27042
const TIMEOUT := 70.0
const FLOW_SCRIPT := preload("res://scripts/match/online_turn_flow.gd")
const BOARD_SCRIPT := preload("res://scripts/board.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const SnapshotFormatScript := preload("res://core/net/match_snapshot_format.gd")
const CoinFlipDataScript := preload("res://core/rules/coin_flip_rules_data.gd")

const P_LUAN_ID := "p_luan"
const E_LUAN_ID := "e_luan"
const E_ATTACKER_ID := "e_luan_atk"
const P_TARGET_ID := "p_target"
const P_LUAN_CELL := Vector2i(2, 6)
const E_LUAN_CELL := Vector2i(2, 5)
const E_ATTACKER_CELL := Vector2i(5, 3)
const P_TARGET_CELL := Vector2i(5, 4)
const PUBLIC_FIELD_COUNT := 10
const REQUIRED_FIELDS := [
	"type", "caster_id", "source_id", "target_id", "result",
	"multiplier_num", "multiplier_den", "damage_before", "damage_after", "cell",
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
var _host_attacked := false
var _host_ended := false
var _host_saved_batch: Array = []
var _host_client_attack_checked := false
var _host_finish_wait := 0.0

# 客机阶段
var _client_snapshot_count := 0
var _client_saw_format33 := false
var _client_saw_setup := false
var _client_saw_host_attack := false
var _client_first_batch: Array = []
var _client_sent_real_attack := false
var _client_saw_real_attack := false
var _client_saved_all: Array = []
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
		var result: Dictionary = NetSession.host_lan(port, "卵神抛硬币测试房")
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "host failed")))
			return
		print("LAN_LUAN_SHEN_HOST_READY port=%d" % port)
	else:
		await get_tree().create_timer(delay).timeout
		var result: Dictionary = NetSession.join_lan("127.0.0.1", port)
		if not bool(result.get("ok", false)):
			_fail(str(result.get("message", "client failed")))
			return
		print("LAN_LUAN_SHEN_CLIENT_JOINED")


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
# 房主：真实攻击命令 → 核心真实掷骰/写公开事件 → 广播快照
# ---------------------------------------------------------------------------

func _host_tick(state, delta: float) -> void:
	if not _host_setup and _since_start > 1.2:
		_host_setup = true
		_add_units(state)
		_broadcast()
		print("LAN_LUAN_SHEN_HOST_SETUP active=%s" % str(state.active_side))
		return

	if _host_setup and not _host_attacked and _since_start > 2.0:
		_host_attacked = true
		_host_real_attack(state)
		return

	# 两条公开抛币事件串行表现 2×1.35 = 2.70s（输入锁），等解锁后再点结束回合（真实守卫门控）。
	if _host_attacked and not _host_ended and _since_start > 2.8 and not _board.is_locked():
		_host_ended = true
		_flow._on_end_turn_pressed()
		if state.active_side != "enemy":
			_fail("host end turn should switch active side to enemy, got %s" % str(state.active_side))
			return
		print("LAN_LUAN_SHEN_HOST_END_TURN active=enemy")
		return

	if _host_ended and not _host_client_attack_checked \
		and SnapshotFormatScript.coinflip_seq_of(state) >= 3:
		_host_client_attack_checked = true
		if not _check_host_client_attack(state):
			return
		return

	if _host_client_attack_checked:
		_host_finish_wait += delta
		# 留出窗口给客机伪造命令 + 校验拒绝，避免房主先退出导致客机误判断线。
		if _host_finish_wait > 3.0 and _host_state_complete(state):
			_ok(state, "host")


## 房主本地真实命令：p_luan（卵神）普攻 e_luan（敌方卵神）→ 被动1 out + 被动2 in
## 由核心 AttackRules/CombatResolution/CoinFlipRules 真实产出 2 条公开事件。
func _host_real_attack(state) -> void:
	if str(state.active_side) != "player":
		_fail("host expected player turn, got %s" % str(state.active_side))
		return
	if not _flow.request_attack_unit(P_LUAN_ID, E_LUAN_ID):
		_fail("host request_attack_unit p_luan -> e_luan failed")
		return
	var events := SnapshotFormatScript.coinflip_events_of(state)
	if SnapshotFormatScript.coinflip_seq_of(state) != 2 or events.size() != 2:
		_fail("host real attack should produce seq=2 / 2 events, got seq=%d events=%d" % [
			SnapshotFormatScript.coinflip_seq_of(state), events.size()
		])
		return
	var out_event: Dictionary = events[0]
	var in_event: Dictionary = events[1]
	if not _event_shape_ok(out_event) or not _event_shape_ok(in_event):
		_fail("host real attack events shape mismatch: %s / %s" % [str(out_event), str(in_event)])
		return
	if str(out_event.get("type", "")) != "coin_flip_out" \
		or str(out_event.get("caster_id", "")) != P_LUAN_ID \
		or str(out_event.get("source_id", "")) != P_LUAN_ID \
		or str(out_event.get("target_id", "")) != E_LUAN_ID \
		or _event_cell(out_event) != P_LUAN_CELL:
		_fail("host coin_flip_out fields mismatch: %s" % str(out_event))
		return
	if str(in_event.get("type", "")) != "coin_flip_in" \
		or str(in_event.get("caster_id", "")) != E_LUAN_ID \
		or str(in_event.get("source_id", "")) != P_LUAN_ID \
		or str(in_event.get("target_id", "")) != E_LUAN_ID \
		or _event_cell(in_event) != E_LUAN_CELL:
		_fail("host coin_flip_in fields mismatch: %s" % str(in_event))
		return
	# 核心真实产出顺序：被动1(out) 在 damage_cut 之前，被动2(in) 在之后。
	if int(in_event.get("damage_before", -1)) != int(out_event.get("damage_after", -2)):
		_fail("in.damage_before should equal out.damage_after (out=%d in=%d)" % [
			int(out_event.get("damage_after", 0)), int(in_event.get("damage_before", 0))
		])
		return
	_host_saved_batch = events.duplicate(true)
	print("LAN_LUAN_SHEN_HOST_REAL_ATTACK seq=2 out=%s in=%s" % [
		str(out_event.get("result", "")), str(in_event.get("result", ""))
	])


## 客机在自己行动回合发送真实 attack_unit 命令：e_luan_atk 普攻 p_target 触发被动1。
func _check_host_client_attack(state) -> bool:
	var events := SnapshotFormatScript.coinflip_events_of(state)
	if events.size() != 3 or SnapshotFormatScript.coinflip_seq_of(state) != 3:
		_fail("host cumulative should be seq=3 / 3 events, got seq=%d events=%d" % [
			SnapshotFormatScript.coinflip_seq_of(state), events.size()
		])
		return false
	if not _events_equal([events[0], events[1]], [_host_saved_batch[0], _host_saved_batch[1]]):
		_fail("host history events mutated after client attack")
		return false
	var third: Dictionary = events[2]
	if not _event_shape_ok(third):
		_fail("client attack event shape mismatch: %s" % str(third))
		return false
	if str(third.get("type", "")) != "coin_flip_out" \
		or str(third.get("caster_id", "")) != E_ATTACKER_ID \
		or str(third.get("source_id", "")) != E_ATTACKER_ID \
		or str(third.get("target_id", "")) != P_TARGET_ID \
		or _event_cell(third) != E_ATTACKER_CELL:
		_fail("client real attack coin_flip_out fields mismatch: %s" % str(third))
		return false
	print("LAN_LUAN_SHEN_HOST_SAW_CLIENT_ATTACK seq=3 result=%s" % str(third.get("result", "")))
	return true


func _host_state_complete(state) -> bool:
	return _host_client_attack_checked \
		and SnapshotFormatScript.coinflip_seq_of(state) == 3 \
		and SnapshotFormatScript.coinflip_events_of(state).size() == 3


func _add_units(state) -> void:
	var config = get_node_or_null("/root/ConfigDB")
	if config == null:
		_fail("ConfigDB missing for luan shen setup")
		return
	var luan_def: Dictionary = config.get_piece("luan_shen")
	# 宿主方卵神：攻击者（被动1 out）；敌方卵神：镜像目标（被动2 in）。
	_add_unit(state, P_LUAN_ID, "luan_shen", luan_def, "player", P_LUAN_CELL)
	_add_unit(state, E_LUAN_ID, "luan_shen", luan_def, "enemy", E_LUAN_CELL)
	_add_unit(state, E_ATTACKER_ID, "luan_shen", luan_def, "enemy", E_ATTACKER_CELL)
	# 客机行动回合的真实攻击目标：rarity 4 普通棋子（满足被动1 target_rarity_or_star_gte_self）。
	_add_unit(state, P_TARGET_ID, "ink_blade", {
		"stats": {"hp": 60, "atk": 2, "mov": 1, "rng": 1},
		"attack_pattern": "any",
		"move_pattern": "any",
		"rarity": 4,
		"abilities": ["basic_attack"],
	}, "player", P_TARGET_CELL)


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
# 客机：只读公开快照 + 公开事件回放（不本地掷骰 / 不预测 / 不回滚）
# ---------------------------------------------------------------------------

func _on_snapshot_received(snapshot: Dictionary) -> void:
	_client_snapshot_count += 1
	var format := int(snapshot.get("format", 0))
	if format < 37:
		_fail("client expected format >= 37, got %d" % format)
		return
	_client_saw_format33 = true
	if not snapshot.has("coinflip_seq") or typeof(snapshot.get("coinflip_events")) != TYPE_ARRAY:
		_fail("format 35 snapshot missing coinflip_seq / coinflip_events")
		return
	var events: Array = snapshot.get("coinflip_events", [])
	if int(snapshot.get("coinflip_seq", 0)) != events.size():
		_fail("client coinflip_seq != events size: %d vs %d" % [
			int(snapshot.get("coinflip_seq", 0)), events.size()
		])
		return
	for i in events.size():
		if not _event_shape_ok(events[i]):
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
	if not _client_saw_setup and state.find_unit(P_LUAN_ID) != null:
		_client_saw_setup = true
		if not _client_saw_format33:
			_fail("client never saw format >= 37 snapshot")
			return
		if SnapshotFormatScript.coinflip_seq_of(state) != 0:
			_fail("setup snapshot should have seq=0, got %d" % SnapshotFormatScript.coinflip_seq_of(state))
			return
		print("LAN_LUAN_SHEN_CLIENT_SAW_SETUP seq=0")
		return

	# 房主真实攻击 p_luan → e_luan：一对镜像事件（out + in），客机镜像字段一致。
	if _client_saw_setup and not _client_saw_host_attack \
		and SnapshotFormatScript.coinflip_seq_of(state) >= 2:
		_client_saw_host_attack = true
		var events: Array = SnapshotFormatScript.coinflip_events_of(state)
		if events.size() != 2 or SnapshotFormatScript.coinflip_seq_of(state) != 2:
			_fail("client host-attack snapshot should mirror 2 events, got %d" % events.size())
			return
		var out_event: Dictionary = events[0]
		var in_event: Dictionary = events[1]
		if not _event_shape_ok(out_event) or not _event_shape_ok(in_event):
			_fail("client host-attack events shape mismatch")
			return
		if str(out_event.get("type", "")) != "coin_flip_out" \
			or str(out_event.get("caster_id", "")) != P_LUAN_ID \
			or str(out_event.get("target_id", "")) != E_LUAN_ID \
			or _event_cell(out_event) != P_LUAN_CELL \
			or str(in_event.get("type", "")) != "coin_flip_in" \
			or str(in_event.get("caster_id", "")) != E_LUAN_ID \
			or str(in_event.get("source_id", "")) != P_LUAN_ID \
			or _event_cell(in_event) != E_LUAN_CELL:
			_fail("client host-attack event fields mismatch: %s / %s" % [str(out_event), str(in_event)])
			return
		if int(in_event.get("damage_before", -1)) != int(out_event.get("damage_after", -2)):
			_fail("client in.damage_before != out.damage_after")
			return
		_client_first_batch = events.duplicate(true)
		print("LAN_LUAN_SHEN_CLIENT_SAW_HOST_ATTACK seq=2 out=%s in=%s" % [
			str(out_event.get("result", "")), str(in_event.get("result", ""))
		])
		return

	# 客机是行动方：发真实 attack_unit 命令（e_luan_atk → p_target，触发被动1 out）。
	if _client_saw_host_attack and not _client_sent_real_attack \
		and str(state.active_side) == "enemy":
		_client_sent_real_attack = true
		if not _flow.request_attack_unit(E_ATTACKER_ID, P_TARGET_ID):
			_fail("client request_attack_unit e_luan_atk -> p_target failed")
			return
		print("LAN_LUAN_SHEN_CLIENT_SENT_ATTACK")
		return

	# 验证房主核心真实产出第 3 条事件且客机镜像历史前两条不变（新切片回放不重播）。
	if _client_sent_real_attack and not _client_saw_real_attack \
		and SnapshotFormatScript.coinflip_seq_of(state) >= 3:
		_client_saw_real_attack = true
		var cumulative: Array = SnapshotFormatScript.coinflip_events_of(state)
		if cumulative.size() != 3 or SnapshotFormatScript.coinflip_seq_of(state) != 3:
			_fail("client cumulative should be 3 events, got %d (seq=%d)" % [
				cumulative.size(), SnapshotFormatScript.coinflip_seq_of(state)
			])
			return
		if not _events_equal([cumulative[0], cumulative[1]],
			[_client_first_batch[0], _client_first_batch[1]]):
			_fail("client history events mutated on cumulative snapshot")
			return
		var third: Dictionary = cumulative[2]
		if not _event_shape_ok(third):
			_fail("client third event shape mismatch: %s" % str(third))
			return
		if str(third.get("type", "")) != "coin_flip_out" \
			or str(third.get("caster_id", "")) != E_ATTACKER_ID \
			or str(third.get("source_id", "")) != E_ATTACKER_ID \
			or str(third.get("target_id", "")) != P_TARGET_ID \
			or _event_cell(third) != E_ATTACKER_CELL:
			_fail("client third event fields mismatch: %s" % str(third))
			return
		_client_saved_all = cumulative.duplicate(true)
		print("LAN_LUAN_SHEN_CLIENT_SAW_REAL_ATTACK seq=3 result=%s" % str(third.get("result", "")))
		return

	# 客机在自己行动回合内伪造：冒充 attack_unit 携带 coinflip 字段（非法攻击者）
	# + 未知 set_coinflip 命令（走命令分发末尾 resync_client 拒绝，不是侧别早退）。
	if _client_saw_real_attack and not _client_forged:
		_client_forged = true
		_client_forge_snapshot_base = _client_snapshot_count
		var forged := _client_saved_all.duplicate(true)
		for event in forged:
			(event as Dictionary)["result"] = "heads"
		if not NetSession.send_match_command("attack_unit", {
			"attacker": P_LUAN_ID, "target": P_TARGET_ID,
			"coinflip_seq": 999, "coinflip_events": forged,
		}):
			_fail("client could not send forged attack_unit")
			return
		if not NetSession.send_match_command("set_coinflip", {
			"coinflip_seq": 999, "coinflip_events": forged,
		}):
			_fail("client could not send forged set_coinflip")
			return
		print("LAN_LUAN_SHEN_CLIENT_FORGED_SENT active=enemy")
		return

	if _client_forged and not _client_rejection_checked:
		_client_rejection_wait += delta
		# 两条被拒命令各触发一次 resync 快照（未知命令路径确实进入 host 拒绝分支）。
		if _client_snapshot_count >= _client_forge_snapshot_base + 2:
			_client_rejection_checked = true
			if SnapshotFormatScript.coinflip_seq_of(state) != 3 \
				or SnapshotFormatScript.coinflip_events_of(state).size() != 3:
				_fail("forged commands must not change coinflip seq/events (seq=%d)" % [
					SnapshotFormatScript.coinflip_seq_of(state)
				])
				return
			if not _events_equal(SnapshotFormatScript.coinflip_events_of(state), _client_saved_all):
				_fail("forged coinflip fields leaked into client mirror")
				return
			print("LAN_LUAN_SHEN_CLIENT_SAW_REJECTION seq=3 resync=%d" % [
				_client_snapshot_count - _client_forge_snapshot_base
			])
			_ok(state, "client")
		elif _client_rejection_wait > 4.0:
			_fail("forged commands should trigger authoritative resync snapshots (got %d)" % [
				_client_snapshot_count - _client_forge_snapshot_base
			])


# ---------------------------------------------------------------------------
# 公开字段校验 / 相等比较（只读公开事件，不在客户端执行规则 / 掷骰）
# ---------------------------------------------------------------------------

static func _event_shape_ok(raw) -> bool:
	if typeof(raw) != TYPE_DICTIONARY:
		return false
	var event: Dictionary = raw
	for field in REQUIRED_FIELDS:
		if not event.has(field):
			return false
	var event_type := str(event.get("type", ""))
	if not SnapshotFormatScript.COINFLIP_EVENT_TYPES.has(event_type):
		return false
	var result := str(event.get("result", ""))
	if not SnapshotFormatScript.COINFLIP_RESULTS.has(result):
		return false
	for field in ["caster_id", "source_id", "target_id"]:
		if typeof(event.get(field, null)) != TYPE_STRING or str(event.get(field, "")) == "":
			return false
	var num := int(event.get("multiplier_num", 0))
	var den := int(event.get("multiplier_den", 0))
	if num < 1 or den < 1:
		return false
	var before := int(event.get("damage_before", -1))
	var after := int(event.get("damage_after", -1))
	if before < 0 or after < 0:
		return false
	# 公开倍率方向与结果自洽（out heads=3/1 tails=1/3；in heads=1/3 tails=3/1）。
	var expected_num := 3 if (result == "heads") == (event_type == "coin_flip_out") else 1
	var expected_den := 1 if expected_num == 3 else 3
	if num != expected_num or den != expected_den:
		return false
	if after != CoinFlipDataScript.apply_multiplier(before, num, den, "ceil"):
		return false
	var cell = event.get(SnapshotFormatScript.COINFLIP_CELL_FIELD, null)
	if typeof(cell) != TYPE_DICTIONARY:
		return false
	var cell_info: Dictionary = cell
	for axis in ["col", "row"]:
		var amount = cell_info.get(axis, null)
		if typeof(amount) != TYPE_INT and typeof(amount) != TYPE_FLOAT:
			return false
		if int(amount) < 0 or int(amount) > SnapshotFormatScript.COINFLIP_CELL_MAX:
			return false
	return true


static func _events_equal(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		var left: Dictionary = a[i]
		var right: Dictionary = b[i]
		for field in REQUIRED_FIELDS:
			if not right.has(field) or str(left.get(field, "")) != str(right.get(field, "")):
				return false
	return true


static func _event_cell(event: Dictionary) -> Vector2i:
	var raw = event.get(SnapshotFormatScript.COINFLIP_CELL_FIELD, null)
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
	print("LAN_LUAN_SHEN_READY role=%s local_side=%s" % [_role, str(NetSession.local_side)])


func _ok(state, role: String) -> void:
	if _done:
		return
	_done = true
	print("LAN_LUAN_SHEN_OK role=%s active=%s seq=%d events=%d" % [
		role, state.active_side, SnapshotFormatScript.coinflip_seq_of(state),
		SnapshotFormatScript.coinflip_events_of(state).size()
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
	printerr("LAN_LUAN_SHEN_FAIL role=%s: %s" % [_role, message])
	NetSession.leave_session()
	get_tree().quit(1)


func _read_arg(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.substr(key.length() + 1)
	return fallback
