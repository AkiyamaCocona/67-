extends "res://tests/test_case.gd"

## 客机 贝宁 / 犀玉（format 34）公开信息消费链路：
## - capture→validate→apply 镜像 summon_seq / summon_events（公开召唤事件，恰好 8 字段，
##   cell 保持 {col,row} 与房主核心同形）与 pending_merge_queue（三合排队，形状同 pending_merge）；
## - 旧 format 33 缺字段 → 0 / [] / [] 清残留；同快照重复 apply 幂等；新局 seq 归 0 清空；
## - 真实 scripts/match/online_turn_snapshot.gd：apply 后先恢复客机状态、_refresh() 时
##   state.summon_events / summon_seq 已可读（状态驱动，无新 signal、不预入队、不本地执行规则）；
## - 无新命令：既有 use_ability {caster, ability, target:""} 解析允许空 target（贝宁自施放），
##   房主权威、客机只发命令 / 应用快照、不本地预测 / 不回滚。

const SnapshotScript := preload("res://core/net/match_snapshot.gd")
const SnapshotApplyScript := preload("res://scripts/match/online_turn_snapshot.gd")
const XiyuFormatScript := preload("res://core/net/match_snapshot_format_xiyu.gd")
const ParsersScript := preload("res://scripts/match/online_command_parsers.gd")
const MatchStateScript := preload("res://core/model/match_state.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")

const SUMMON_EVENT_FIELDS := [
	"type", "caster_id", "ability_id", "unit_id", "def_id", "star", "side", "cell",
]


class FakeDirector extends RefCounted:
	var state = null
	var treasures: Dictionary = {}


class FakeMain extends Node:
	var log: Array = []
	var _combat_visuals = null

	func _sync_all() -> void:
		pass


class ClientFlow extends Node:
	signal merge_visual_requested(events: Array)
	signal skill_visual_requested(events: Array)
	signal cloud_visual_requested(events: Array)
	signal huoyan_visual_requested(events: Array)
	signal transform_visual_requested(events: Array)
	signal shield_visual_requested(events: Array)
	signal immobilize_visual_requested(events: Array)
	signal fatian_visual_requested(events: Array)
	signal shenwai_visual_requested(events: Array)
	signal attack_visual_requested(
		attacker_id: String, target_id: String, damage: int, ranged: bool,
		huoyan_bonus: int, attack_fx: String, true_damage: bool, target_cell: Vector2i
	)
	signal thorns_visual_requested(event: Dictionary)

	var main_ref: Node = null
	var _host := false
	var director = null
	var _pending := true
	var _suppress_rematch_visual := false
	var last_client_attack_immune_units: Array = []
	var emitted: Array = []

	func _init() -> void:
		for sig in [merge_visual_requested, skill_visual_requested, cloud_visual_requested,
			huoyan_visual_requested, transform_visual_requested, shield_visual_requested,
			immobilize_visual_requested, fatian_visual_requested, shenwai_visual_requested,
			thorns_visual_requested, attack_visual_requested]:
			sig.connect(func(_a = null, _b = null, _c = null, _d = null, _e = null,
				_f = null, _g = null, _h = null): emitted.append("event"))

	func _clear_selection() -> void:
		pass

	func _refresh() -> void:
		# 客机表现层在 _refresh() → main _sync_all() 里按状态驱动读 summon 字段。
		emitted.append("refresh")
		if director != null and director.state != null:
			main_ref.log.append({
				"seq": int(director.state.summon_seq),
				"events": (director.state.summon_events as Array).size(),
				"queue": (director.state.pending_merge_queue as Array).size(),
			})


func _hero_def() -> Dictionary:
	return {
		"is_hero": true, "rarity": 0, "attack_pattern": "any", "move_pattern": "any",
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


func _state():
	var state = MatchStateScript.new()
	var ok: bool = state.setup(
		{
			"first_side": "player", "max_rounds": 30,
			"heroes": {"player": "h_p", "enemy": "h_e"},
			"star_scaling": {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]},
		},
		{"h_p": _hero_def(), "h_e": _hero_def()},
		{
			"cols": 8, "rows": 8,
			"deployment": {"player": {"rows": [6, 7]}, "enemy": {"rows": [0, 1]}},
			"hero_start": {"player": {"col": 3, "row": 7}, "enemy": {"col": 4, "row": 0}},
		}
	)
	assert_true(ok, "state setup")
	return state


func _summon_event(
	unit_id := "player_xiyu_1", side := "player", cell := {"col": 4, "row": 6},
	caster_id := "p_bn", star := 1
) -> Dictionary:
	return {
		"type": "summon", "caster_id": caster_id, "ability_id": "beining_huanxi",
		"unit_id": unit_id, "def_id": "xiyu", "star": star, "side": side, "cell": cell,
	}


func _seed_host_state(events: Array, queue: Array):
	var host = _state()
	MatchFlowScript.start_match(host)
	XiyuFormatScript.set_summon_events(host, events.size(), events)
	if not queue.is_empty():
		# 不变量（G1）：三合队列非空时顶层 head pending_merge 必须非空。
		host.pending_merge = (queue[0] as Dictionary).duplicate(true)
	XiyuFormatScript.set_pending_merge_queue(host, queue)
	return host


func _make_client_flow(mirror) -> Array:
	var main := FakeMain.new()
	var flow := ClientFlow.new()
	flow.main_ref = main
	var director := FakeDirector.new()
	director.state = mirror
	flow.director = director
	main.add_child(flow)
	var apply = SnapshotApplyScript.new()
	apply.setup(flow)
	return [main, flow, apply]


func _cleanup(main: Node) -> void:
	if main.get_parent() != null:
		main.get_parent().remove_child(main)
	main.free()


## 1) capture→validate→apply：summon_seq/events（8 字段、cell 保持 {col,row}）与
##    pending_merge_queue 全部镜像；旧 format 33 缺字段清残留。
func test_apply_mirrors_xiyu_state_and_clears_legacy_residue() -> void:
	var events := [
		_summon_event(),
		_summon_event("enemy_xiyu_1", "enemy", {"col": 2, "row": 1}, "e_bn", 1),
	]
	var queue := [
		{"side": "player", "piece_id": "xiyu", "star": 2, "bonuses": {},
			"limited_used": ["xiaoxue_xuezhongmitu"]},
	]
	var host = _seed_host_state(events, queue)
	var snapshot := SnapshotScript.capture(host, "enemy")
	assert_eq(int(snapshot.get("format", 0)), 37, "format 34 snapshot")
	assert_true(SnapshotScript.is_valid(snapshot), "format 34 snapshot valid")
	assert_eq(int(snapshot.get("summon_seq", -1)), 2, "capture summon seq")
	assert_eq((snapshot.get("summon_events", []) as Array).size(), 2, "capture summon events")
	assert_eq((snapshot.get("pending_merge_queue", []) as Array).size(), 1, "capture queue")
	for raw in snapshot.get("summon_events", []):
		assert_eq((raw as Dictionary).size(), 8, "event exposes exactly 8 public fields")
		for field in SUMMON_EVENT_FIELDS:
			assert_true((raw as Dictionary).has(field), "field %s present" % field)

	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply snapshot to mirror")
	assert_eq(mirror.summon_seq, 2, "mirror summon_seq property")
	assert_eq((mirror.summon_events as Array).size(), 2, "mirror summon_events property")
	assert_eq((mirror.summon_events[0] as Dictionary).get("cell"), {"col": 4, "row": 6},
		"mirror cell stays {col,row} (same shape as host state)")
	assert_eq(str((mirror.summon_events[0] as Dictionary).get("unit_id", "")), "player_xiyu_1",
		"mirror event unit_id")
	assert_eq(XiyuFormatScript.summon_seq_of(mirror), 2, "mirror summon seq accessor")
	assert_eq(int(mirror.get_meta("summon_seq", -1)), 2, "mirror meta seq synced")
	assert_eq((mirror.pending_merge_queue as Array).size(), 1, "mirror pending_merge_queue")
	assert_eq((mirror.pending_merge_queue[0] as Dictionary).get("limited_used", []),
		["xiaoxue_xuezhongmitu"], "mirror queue limited_used")
	assert_eq(XiyuFormatScript.pending_merge_queue_of(mirror).size(), 1, "mirror queue accessor")

	# 同快照重复 apply 幂等（事件不重复、seq 不增长）。
	assert_true(SnapshotScript.apply(snapshot, mirror), "re-apply same snapshot")
	assert_eq(mirror.summon_seq, 2, "idempotent seq")
	assert_eq((mirror.summon_events as Array).size(), 2, "idempotent events")

	# 旧 format 33 缺三字段 → 合法、清残留（0 / [] / []）。
	var legacy := snapshot.duplicate(true)
	legacy["format"] = 36
	for key in ["summon_seq", "summon_events", "pending_merge_queue"]:
		legacy.erase(key)
	assert_true(SnapshotScript.is_valid(legacy), "legacy format 33 valid")
	assert_true(SnapshotScript.apply(legacy, mirror), "apply legacy format 33")
	assert_eq(mirror.summon_seq, 0, "legacy clears summon seq")
	assert_eq((mirror.summon_events as Array).size(), 0, "legacy clears summon events")
	assert_eq((mirror.pending_merge_queue as Array).size(), 0, "legacy clears merge queue")
	assert_eq(XiyuFormatScript.summon_seq_of(mirror), 0, "legacy clears accessor seq")
	assert_eq(XiyuFormatScript.pending_merge_queue_of(mirror).size(), 0,
		"legacy clears accessor queue")

	# 新局 seq 归 0 / 事件空 → 客机清空旧局残留。
	var fresh = _state()
	MatchFlowScript.start_match(fresh)
	var fresh_snap := SnapshotScript.capture(fresh, "enemy")
	assert_true(SnapshotScript.apply(snapshot, mirror), "re-seed mirror")
	assert_true(SnapshotScript.apply(fresh_snap, mirror), "apply new game empty snapshot")
	assert_eq(mirror.summon_seq, 0, "new game resets summon seq")
	assert_eq((mirror.summon_events as Array).size(), 0, "new game clears summon events")
	assert_eq((mirror.pending_merge_queue as Array).size(), 0, "new game clears merge queue")


## 2) 真实 online_turn_snapshot.gd：apply 后 _refresh() 时刻状态已恢复（状态驱动，无新 signal）；
##    客机不本地执行规则 / 不预测 / 不做任何召唤事件回放 signal。
func test_client_snapshot_restores_state_before_refresh_without_new_signal() -> void:
	var events := [_summon_event()]
	var queue := [{"side": "player", "piece_id": "xiyu", "star": 2, "bonuses": {}}]
	var host = _seed_host_state(events, queue)
	var snapshot := SnapshotScript.capture(host, "enemy")
	assert_true(SnapshotScript.is_valid(snapshot), "snapshot valid")

	var mirror = _state()
	var parts := _make_client_flow(mirror)
	var main: FakeMain = parts[0]
	var flow: ClientFlow = parts[1]
	var apply = parts[2]
	apply.on_snapshot_received(snapshot)
	assert_eq(flow.emitted, ["refresh"],
		"client only refreshes (state-driven); no summon-specific signal emitted")
	assert_eq(main.log.size(), 1, "refresh called once")
	var seen: Dictionary = main.log[0]
	assert_eq(int(seen["seq"]), 1, "summon_seq visible at refresh")
	assert_eq(int(seen["events"]), 1, "summon_events visible at refresh")
	assert_eq(int(seen["queue"]), 1, "pending_merge_queue visible at refresh")
	assert_eq((mirror.summon_events[0] as Dictionary).get("cell"), {"col": 4, "row": 6},
		"mirror event cell {col,row}")

	# 客机不本地预测：发送快照前镜像状态不变；再投同一快照不重复事件 / 不再出发表现。
	apply.on_snapshot_received(snapshot)
	assert_eq(mirror.summon_seq, 1, "same snapshot replay keeps seq")
	assert_eq((mirror.summon_events as Array).size(), 1, "same snapshot replay keeps events")
	assert_eq(flow.emitted, ["refresh", "refresh"], "still no presentation signal emitted")

	# 重赛首帧抑制：_suppress_rematch_visual=true 时仍镜像状态（apply 不跳过），只抑制表现信号。
	var rematch := snapshot.duplicate(true)
	rematch["summon_seq"] = 0
	rematch["summon_events"] = []
	rematch["pending_merge_queue"] = []
	flow._suppress_rematch_visual = true
	apply.on_snapshot_received(rematch)
	assert_eq(mirror.summon_seq, 0, "rematch snapshot mirrors reset seq")
	assert_eq((mirror.summon_events as Array).size(), 0, "rematch snapshot clears events")
	assert_false(flow._suppress_rematch_visual, "suppress flag consumed once")
	assert_eq(flow.emitted, ["refresh", "refresh", "refresh"],
		"rematch first frame still refreshes mirror state; emits no presentation signal")
	_cleanup(main)


## 3) 无新命令：贝宁自施放复用 use_ability，解析器允许空 target / 缺省 target。
func test_parse_ability_allows_empty_target_for_beining_self_cast() -> void:
	var parsed: Dictionary = ParsersScript.parse_ability({
		"caster": "p_bn", "ability": "beining_huanxi", "target": "",
	})
	assert_eq(str(parsed.get("caster", "")), "p_bn", "caster parsed")
	assert_eq(str(parsed.get("ability", "")), "beining_huanxi", "ability parsed")
	assert_eq(str(parsed.get("target", "x")), "", "empty target allowed")
	assert_eq(parsed.get("target_cell"), Vector2i(-1, -1), "target_cell defaults to sentinel")
	var no_target: Dictionary = ParsersScript.parse_ability({
		"caster": "p_bn", "ability": "beining_huanxi",
	})
	assert_eq(str(no_target.get("target", "x")), "", "missing target defaults empty")
	assert_true(ParsersScript.parse_ability({"caster": "", "ability": "beining_huanxi"}).is_empty(),
		"missing caster rejected")
	assert_true(ParsersScript.parse_ability({"caster": "p_bn", "ability": ""}).is_empty(),
		"missing ability rejected")
	# format 35 起解析层允许 target == caster（奶茶妹「续杯」可治疗自己）：规则合法性由房主
	# 核心 HealUnitRules 权威校验；原「自指目标拒绝」改为放行并保留原值。
	var self_target: Dictionary = ParsersScript.parse_ability({
		"caster": "p_bn", "ability": "beining_huanxi", "target": "p_bn",
	})
	assert_false(self_target.is_empty(), "target == caster allowed (self-heal)")
	assert_eq(str(self_target.get("target", "")), "p_bn", "self target kept verbatim")
