extends "res://tests/test_case.gd"

## 客机身外化身公开事件消费链路（shenwai 字段自 format 28 起；当前快照 format 33 仍兼容）：
## - 旧快照（format 29）无 shenwai_seq / shenwai_events → 缺省 0，不报错、不回放；
## - 只在 shenwai_seq 增长时按公开事件逐条分发一次（一次批量召唤 4 分身 → 一条 summon 事件，
##   同批多条 move/attack 不吞）；
## - 同一 seq 的重复快照不重播；重赛首帧抑制；
## - 客机只读快照 / 不本地掷骰 / 不预测 / 不回滚 / 不执行规则（召唤/伤害全由房主事件给出）。
## 无新隐藏信息（格子 {col,row} 与伤害都是公开棋盘信息）。

const SnapshotApplyScript := preload("res://scripts/match/online_turn_snapshot.gd")
const SnapshotScript := preload("res://core/net/match_snapshot.gd")
const FormatScript := preload("res://core/net/match_snapshot_format.gd")
const MatchStateScript := preload("res://core/model/match_state.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const ParsersScript := preload("res://scripts/match/online_command_parsers.gd")
const HostCommandsScript := preload("res://scripts/match/online_turn_host_commands.gd")

const SHENWAI_ID := "monkey_enhance_shenwaihuashen"
const CASTER_ID := "p_caster"
const CLONE_ID := "shenwai_p_caster_1"


class FakeDirector extends RefCounted:
	var state = null
	var treasures: Dictionary = {}


## 最小 flow 替身：只提供 on_snapshot_received 会读写的字段 / 方法与信号。
class FakeFlow extends Node:
	signal merge_visual_requested(events: Array)
	signal skill_visual_requested(events: Array)
	signal cloud_visual_requested(events: Array)
	signal huoyan_visual_requested(events: Array)
	signal transform_visual_requested(events: Array)
	signal shield_visual_requested(events: Array)
	signal immobilize_visual_requested(events: Array)
	signal fatian_visual_requested(events: Array)
	signal shenwai_visual_requested(events: Array)
	signal attack_visual_requested(a: String, b: String, c: int, d: bool, e: int, f: String, g: bool, cell: Vector2i)
	signal thorns_visual_requested(event: Dictionary)

	var _host := false
	var director = null
	var _pending := false
	var _suppress_rematch_visual := false
	var last_client_attack_immune_units: Array = []
	var received: Array = []

	func _init() -> void:
		shenwai_visual_requested.connect(_on_shenwai)

	func _on_shenwai(events: Array) -> void:
		for raw in events:
			received.append((raw as Dictionary).duplicate(true))

	func _clear_selection() -> void:
		pass

	func _refresh() -> void:
		pass


## 房主命令链路替身：记录 use_enhancement 收到的载荷（无 target）。
class SpyDirector extends RefCounted:
	var state = null
	var enhancement_calls: Array = []
	var move_calls: Array = []

	func use_enhancement(caster: String, enhancement: String, target := "") -> Dictionary:
		enhancement_calls.append({
			"caster": caster, "enhancement": enhancement, "target": target
		})
		return {"ok": true, "error_code": ""}

	func move_unit(unit_id: String, cell: Vector2i) -> Dictionary:
		move_calls.append({"unit_id": unit_id, "cell": cell})
		return {"ok": true, "error_code": ""}


class FakeHostFlow extends RefCounted:
	var _host := true
	var director = null
	var _net = RefCounted.new()
	var broadcasts := 0

	func _get(property: StringName):
		var name := String(property)
		if name.begins_with("COMMAND_"):
			return name.substr(8).to_lower()
		return null

	func _clear_selection() -> void:
		pass

	func _broadcast_snapshot() -> void:
		broadcasts += 1

	func _refresh() -> void:
		pass


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


func _state():
	var state = MatchStateScript.new()
	var ok: bool = state.setup(
		{
			"first_side": "player",
			"max_rounds": 5,
			"heroes": {"player": "h_p", "enemy": "h_e"},
		},
		{"h_p": _hero_def(), "h_e": _hero_def()},
		{
			"cols": 8,
			"rows": 8,
			"hero_start": {
				"player": {"col": 3, "row": 7},
				"enemy": {"col": 4, "row": 0},
			},
		}
	)
	assert_true(ok, "state setup")
	return state


func _mirror_flow(mirror):
	var flow := FakeFlow.new()
	var director := FakeDirector.new()
	director.state = mirror
	flow.director = director
	var apply = SnapshotApplyScript.new()
	apply.setup(flow)
	return [flow, apply]


func _add_clone(state) -> void:
	var caster := BattleUnitScript.new()
	caster.setup_from_data(CASTER_ID, "monkey_king", {
		"rarity": 3,
		"stats": {"hp": 12, "atk": 12, "mov": 2, "rng": 1},
	}, "player", Vector2i(3, 6), 3)
	caster.entry_seq = state.next_entry_seq()
	state.get_player("player").add_unit(caster)
	assert_true(state.board.place(CASTER_ID, caster.pos), "place caster")

	var clone := BattleUnitScript.new()
	clone.setup_from_data(CLONE_ID, "monkey_king_clone", {
		"rarity": 1,
		"stats": {"hp": 6, "atk": 6, "mov": 1, "rng": 1},
	}, "player", Vector2i(2, 6), 3)
	clone.entry_seq = state.next_entry_seq()
	clone.shenwai_caster_id = CASTER_ID
	clone.shenwai_born_turn = 1
	state.get_player("player").add_unit(clone)
	assert_true(state.board.place(CLONE_ID, clone.pos), "place clone")


func _summon_event() -> Dictionary:
	return {
		"type": "shenwai_summon",
		"caster_id": CASTER_ID,
		"clones": [{
			"unit_id": CLONE_ID, "cell": {"col": 2, "row": 6},
			"atk": 6, "max_hp": 6
		}],
		"count": 1,
	}


## events 为本局全量累积数组；seq 缺省 = 数组长度（与房主核心 record_events 一致）。
func _seed_host(state, events: Array, seq := -1) -> Dictionary:
	MatchFlowScript.start_match(state)
	_add_clone(state)
	var safe_seq := events.size() if seq < 0 else seq
	FormatScript.set_shenwai_events(state, safe_seq, events)
	var snapshot := SnapshotScript.capture(state)
	assert_true(SnapshotScript.is_valid(snapshot), "seeded snapshot valid")
	return snapshot


func _attack_event() -> Dictionary:
	return {
		"type": "shenwai_attack", "clone_id": CLONE_ID,
		"target_id": "e_hero", "target_cell": {"col": 3, "row": 3},
		"damage": 3, "target_died": false,
	}


func _move_event() -> Dictionary:
	return {
		"type": "shenwai_move", "clone_id": CLONE_ID,
		"from": {"col": 2, "row": 6}, "to": {"col": 2, "row": 5},
	}


func _dispel_event(reason := "caster_death") -> Dictionary:
	return {"type": "shenwai_dispel", "clone_id": CLONE_ID, "reason": reason}


func test_missing_seq_defaults_to_zero() -> void:
	var apply = SnapshotApplyScript.new()
	var state = RefCounted.new()
	assert_eq(FormatScript.shenwai_seq_of(state), 0, "missing field defaults to 0")
	assert_eq(FormatScript.shenwai_seq_of(null), 0, "null state defaults to 0")
	var dict_state := {"shenwai_seq": 2}
	assert_eq(FormatScript.shenwai_seq_of(dict_state), 2, "dict state reads seq")


## 核心新契约：shenwai_events 是全量累积数组、seq == 长度；客机只回放 [before:after] 新切片。
func test_accumulated_events_only_replay_new_slice() -> void:
	var host = _state()
	var snapshot := _seed_host(host, [_summon_event()])
	var mirror = _state()
	var parts = _mirror_flow(mirror)
	var flow = parts[0]
	var apply = parts[1]

	apply.on_snapshot_received(snapshot)
	assert_eq(flow.received.size(), 1, "summon event dispatched once")
	var got: Dictionary = flow.received[0]
	assert_eq(str(got.get("type", "")), "shenwai_summon", "summon event type")
	assert_eq(str(got.get("caster_id", "")), CASTER_ID, "caster id public")
	var clones: Array = got.get("clones", [])
	assert_eq((clones[0] as Dictionary).get("cell", {}), {"col": 2, "row": 6}, "clone cell public")
	assert_eq(str(mirror.find_unit(CLONE_ID).shenwai_caster_id), CASTER_ID, "mirror clone caster id")

	# 同一 seq 的重复快照不重播。
	apply.on_snapshot_received(snapshot)
	assert_eq(flow.received.size(), 1, "same seq does not replay")

	# 同一 end_turn 命令产生 attack + move 两类事件，追加到累积数组尾部；
	# 客机一次 seq 跳变只收到新切片 [1:3]（attack→move），不重播历史 summon。
	var newer := snapshot.duplicate(true)
	newer["shenwai_events"] = [_summon_event(), _attack_event(), _move_event()]
	newer["shenwai_seq"] = 3
	apply.on_snapshot_received(newer)
	assert_eq(flow.received.size(), 3, "only 2 new events dispatched, no history replay")
	assert_eq(str((flow.received[1] as Dictionary).get("type", "")), "shenwai_attack", "attack first")
	assert_eq(str((flow.received[2] as Dictionary).get("type", "")), "shenwai_move", "move after attack")
	var attack: Dictionary = flow.received[1]
	assert_eq(attack.get("target_cell", {}), {"col": 3, "row": 3}, "attack target_cell preserved")
	assert_eq(int(attack.get("damage", 0)), 3, "damage from public event (no local recompute)")
	assert_false(bool(attack.get("target_died", true)), "target_died from public event")

	# 再追加一条 dispel：只回放新切片 [3:4]。
	var newer2 := newer.duplicate(true)
	newer2["shenwai_events"] = [_summon_event(), _attack_event(), _move_event(), _dispel_event()]
	newer2["shenwai_seq"] = 4
	apply.on_snapshot_received(newer2)
	assert_eq(flow.received.size(), 4, "only dispel appended")
	assert_eq(str((flow.received[3] as Dictionary).get("type", "")), "shenwai_dispel", "dispel slice")
	assert_eq(str((flow.received[3] as Dictionary).get("reason", "")), "caster_death", "dispel reason")


## 首帧就是累积 [summon, attack, move] seq=3：客机一次收到全部 3 条（不吞、不重播）。
func test_first_accumulated_snapshot_dispatches_all_three() -> void:
	var host = _state()
	var snapshot := _seed_host(
		host, [_summon_event(), _attack_event(), _move_event()]
	)
	var mirror = _state()
	var parts = _mirror_flow(mirror)
	var flow = parts[0]
	var apply = parts[1]
	apply.on_snapshot_received(snapshot)
	assert_eq(flow.received.size(), 3, "first accumulated snapshot dispatches 3 events")
	assert_eq(str((flow.received[0] as Dictionary).get("type", "")), "shenwai_summon", "summon")
	assert_eq(str((flow.received[1] as Dictionary).get("type", "")), "shenwai_attack", "attack")
	assert_eq(str((flow.received[2] as Dictionary).get("type", "")), "shenwai_move", "move")
	apply.on_snapshot_received(snapshot)
	assert_eq(flow.received.size(), 3, "same accumulated seq does not replay")


func test_rematch_suppresses_dispatch() -> void:
	var host = _state()
	var snapshot := _seed_host(host, [_summon_event()], 1)
	var mirror = _state()
	var parts = _mirror_flow(mirror)
	var flow = parts[0]
	var apply = parts[1]
	apply.on_snapshot_received(snapshot)
	assert_eq(flow.received.size(), 1, "summon dispatched before rematch")

	var newer := snapshot.duplicate(true)
	newer["shenwai_events"] = [_summon_event(), _dispel_event()]
	newer["shenwai_seq"] = 2
	flow._suppress_rematch_visual = true
	apply.on_snapshot_received(newer)
	assert_eq(flow.received.size(), 1, "no replay during rematch")
	# 抑制位复位后照常回放新切片 [2:3]。
	var newer2 := newer.duplicate(true)
	newer2["shenwai_events"] = [_summon_event(), _dispel_event(), _dispel_event("rematch")]
	newer2["shenwai_seq"] = 3
	apply.on_snapshot_received(newer2)
	assert_eq(flow.received.size(), 2, "dispatch resumes after rematch")
	assert_eq(str((flow.received[1] as Dictionary).get("reason", "")), "rematch", "only new slice")


func test_legacy_format27_snapshot_defaults_and_clears_stale() -> void:
	var host = _state()
	var snapshot := _seed_host(
		host, [_summon_event(), _attack_event(), _move_event()]
	)
	var mirror = _state()
	var parts = _mirror_flow(mirror)
	var flow = parts[0]
	var apply = parts[1]
	apply.on_snapshot_received(snapshot)
	assert_eq(flow.received.size(), 3, "seeded dispatch (accumulated array)")
	assert_eq(int(FormatScript.shenwai_seq_of(mirror)), 3, "seeded seq")

	# 旧快照（format 31）无 shenwai 字段 → 回落 0 / 空事件，不回放、清残留。
	var legacy := snapshot.duplicate(true)
	legacy["format"] = 32
	legacy.erase("shenwai_seq")
	legacy.erase("shenwai_events")
	legacy.erase("counterattack_seq")
	legacy.erase("counterattack_events")
	legacy.erase("walls")
	legacy.erase("wall_seq")
	legacy.erase("wall_events")
	apply.on_snapshot_received(legacy)
	assert_eq(flow.received.size(), 3, "no replay on legacy snapshot")
	assert_eq(int(FormatScript.shenwai_seq_of(mirror)), 0, "stale seq cleared")
	assert_eq(FormatScript.shenwai_events_of(mirror).size(), 0, "stale events cleared")


## use_enhancement 无 target：parser 不设 target 也能通过；房主透传空串 target，
## 伪造 gold / shenwai 字段被 parser 丢弃；越权方（非 active_side）被房主拒绝并回快照。
func test_host_enhancement_forwards_no_target_and_rejects_forged_side() -> void:
	var host = _state()
	MatchFlowScript.start_match(host)  # active_side = player
	var spy := SpyDirector.new()
	spy.state = host
	var flow := FakeHostFlow.new()
	flow.director = spy
	var cmd = HostCommandsScript.new()
	cmd.setup(flow)

	# 越权：enemy 不是当前行动方 → 拒绝、回快照、不调用 director。
	cmd.on_command_received("enemy", "use_enhancement", {
		"caster": CASTER_ID, "enhancement": SHENWAI_ID,
	})
	assert_eq(spy.enhancement_calls.size(), 0, "non-active side enhancement rejected")
	assert_gt(flow.broadcasts, 0, "rejection resyncs authoritative snapshot")

	# 合法：player → 无 target 也透传空串；伪造额外字段不影响命令形状。
	cmd.on_command_received("player", "use_enhancement", {
		"caster": CASTER_ID, "enhancement": SHENWAI_ID,
		"gold": 9999, "shenwai_seq": 999, "shenwai_events": [],
	})
	assert_eq(spy.enhancement_calls.size(), 1, "valid side enhancement forwarded")
	var call: Dictionary = spy.enhancement_calls[0]
	assert_eq(str(call.get("caster", "")), CASTER_ID, "caster forwarded")
	assert_eq(str(call.get("enhancement", "")), SHENWAI_ID, "enhancement forwarded")
	assert_eq(str(call.get("target", "x")), "", "no target forwarded as empty string")


## 硬规则 5/18：身外化身不可被玩家操控。恶意客机命名己方分身发 move_unit，
## 房主命令处理器按公开 shenwai_caster_id 判 is_clone 显式拒绝，不落到 director.move_unit；
## 普通单位仍可正常移动（不回归）。
func test_host_rejects_move_unit_on_clone() -> void:
	var host = _state()
	MatchFlowScript.start_match(host)  # active_side = player
	_add_clone(host)
	var spy := SpyDirector.new()
	spy.state = host
	var flow := FakeHostFlow.new()
	flow.director = spy
	var cmd = HostCommandsScript.new()
	cmd.setup(flow)

	# 分身（公开带 shenwai_caster_id）：拒绝、回快照、不调用 director。
	cmd.on_command_received("player", "move_unit", {
		"unit_id": CLONE_ID, "to": {"col": 0, "row": 0}
	})
	assert_eq(spy.move_calls.size(), 0, "clone move_unit rejected at host command layer")
	assert_gt(flow.broadcasts, 0, "clone move rejection resyncs authoritative snapshot")

	# 普通单位（caster，无分身绑定）：照常透传，不回归。
	cmd.on_command_received("player", "move_unit", {
		"unit_id": CASTER_ID, "to": {"col": 2, "row": 4}
	})
	assert_eq(spy.move_calls.size(), 1, "normal unit move_unit still forwarded")
	assert_eq(str((spy.move_calls[0] as Dictionary).get("unit_id", "")), CASTER_ID, "normal unit id")
