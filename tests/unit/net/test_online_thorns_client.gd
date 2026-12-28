extends TestCase

## 客机荆棘/金刚不坏公开事件消费链路（thorns 字段自 format 24 起；当前快照 format 30）：
## - 旧快照无 thorns_seq / thorns_events → 缺省为 0，不报错、不回放；
## - 每条公开事件逐条调用 coder-ui 的 on_client_thorns_visual（风怒两条不吞）；
## - 重赛进行中不回放；无表现入口时安全跳过；
## - 同一 thorns_seq 批可含最多两条 thorns_events（原攻击荆棘 + 嵌套反击内荆棘），
##   客机按 seq 增长循环逐条 emit、同 seq 不重播；同批叠有 counterattack 公开事件时，
##   荆棘事件先按数组顺序逐条发射，反击事件走状态驱动切片回放（新切片不重播）。

const SnapshotApplyScript := preload("res://scripts/match/online_turn_snapshot.gd")
const CombatVisualsScript := preload("res://scripts/main_combat_visuals.gd")
const SnapshotScript := preload("res://core/net/match_snapshot.gd")
const FormatScript := preload("res://core/net/match_snapshot_format.gd")
const MatchStateScript := preload("res://core/model/match_state.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")


class ThornsSpy extends RefCounted:
	var events: Array = []
	func on_client_thorns_visual(event: Dictionary) -> void:
		events.append(event.duplicate(true))


class FakeMain extends Node:
	var _jingang_visuals = null
	var _thorns_visuals = null
	var _rematch_in_progress := false
	# coder-ui 把金印亮字 helper 合并进 main_combat_visuals 时会读 _board；给个无该方法的替身。
	var _board = RefCounted.new()


## 客机最小 flow 替身：提供 online_turn_snapshot 读取的信号/字段与 thorns 收集。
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
		a: String, b: String, c: int, d: bool, e: int, f: String, g: bool, cell: Vector2i
	)
	signal thorns_visual_requested(event: Dictionary)

	var _host := false
	var director = null
	var _pending := true
	var _suppress_rematch_visual := false
	var last_client_attack_immune_units: Array = []
	var thorns: Array = []

	func _init() -> void:
		thorns_visual_requested.connect(_on_thorns)

	func _on_thorns(event: Dictionary) -> void:
		thorns.append(event.duplicate(true))

	func _clear_selection() -> void:
		pass

	func _refresh() -> void:
		pass


class FakeDirector extends RefCounted:
	var state = null
	var treasures: Dictionary = {}


## 反击事件状态驱动切片回放替身（与 counterattack_presentation.check 同契约：
## 全量累积数组按 [dispatched:seq] 只取新切片，同 seq 不重播，seq 回退重置）。
class CounterattackSliceSpy extends RefCounted:
	const FMT := preload("res://core/net/match_snapshot_format.gd")
	var dispatched := 0

	func consume(state) -> Array:
		var seq: int = FMT.counterattack_seq_of(state)
		var events: Array = FMT.counterattack_events_of(state)
		if seq < dispatched:
			dispatched = 0
		var end := mini(seq, events.size())
		var slice: Array = []
		for i in range(dispatched, end):
			slice.append((events[i] as Dictionary).duplicate(true))
		dispatched = maxi(dispatched, end)
		return slice


func _make_visuals(spy) -> Array:
	var fake_main := FakeMain.new()
	fake_main._jingang_visuals = spy
	var visuals = CombatVisualsScript.new()
	visuals._m = fake_main
	return [visuals, fake_main]


func _event(target_id: String, value: int) -> Dictionary:
	return {
		"source_id": "enemy_thorns",
		"target_id": target_id,
		"value": value,
		"damage": value / 2,
		"jingang_halved": true,
		"blocked": false,
		"hp_lost": value / 2,
		"cell": {"col": 6, "row": 5},
	}


func test_missing_seq_defaults_to_zero() -> void:
	var apply = SnapshotApplyScript.new()
	var state = RefCounted.new()
	assert_eq(apply._snapshot_seq(state, "thorns_seq"), 0, "missing field defaults to 0")
	assert_eq(apply._snapshot_seq(null, "thorns_seq"), 0, "null state defaults to 0")
	var dict_state := {"thorns_seq": 3}
	assert_eq(apply._snapshot_seq(dict_state, "thorns_seq"), 3, "dict state reads seq")


func test_each_thorns_event_dispatched_in_order() -> void:
	var spy := ThornsSpy.new()
	var parts := _make_visuals(spy)
	var visuals = parts[0]
	visuals.on_client_thorns_events(_event("attacker_a", 2))
	visuals.on_client_thorns_events(_event("attacker_b", 4))
	assert_eq(spy.events.size(), 2, "both events dispatched (no dedup by unit)")
	assert_eq(str((spy.events[0] as Dictionary).get("target_id", "")), "attacker_a", "first event order")
	assert_eq(str((spy.events[1] as Dictionary).get("target_id", "")), "attacker_b", "second event order")
	assert_eq(int((spy.events[1] as Dictionary).get("damage", 0)), 2, "public halved damage passed through")


func test_rematch_suppresses_dispatch() -> void:
	var spy := ThornsSpy.new()
	var parts := _make_visuals(spy)
	var visuals = parts[0]
	var fake_main = parts[1]
	fake_main._rematch_in_progress = true
	visuals.on_client_thorns_events(_event("attacker_a", 2))
	assert_eq(spy.events.size(), 0, "no replay during rematch")


func test_self_helper_without_board_is_safe() -> void:
	var fake_main := FakeMain.new()
	var visuals = CombatVisualsScript.new()
	visuals._m = fake_main
	# 没有外部表现控制器时回落到本类 helper；棋盘无 play_jingang_flash → 安全跳过。
	visuals.on_client_thorns_events(_event("attacker_a", 2))
	visuals.on_client_thorns_events({})
	assert_true(true, "self helper fallback and empty event are safe no-ops")


# ---------------------------------------------------------------------------
# G2：真实 online_turn_snapshot 应用路径 —— 同一 thorns_seq 批含 2 条事件
#（原攻击荆棘 + 嵌套反击内荆棘），以及同批叠加 counterattack 公开事件时的
# 发射顺序与切片回放语义（不执行规则 / 只读公开字段）。
# ---------------------------------------------------------------------------

func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"attack_pattern": "any",
		"move_pattern": "any",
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


func _make_client() -> Array:
	var mirror = _state()
	var flow := ClientFlow.new()
	var director := FakeDirector.new()
	director.state = mirror
	flow.director = director
	var apply = SnapshotApplyScript.new()
	apply.setup(flow)
	return [mirror, flow, apply, director]


func _thorns_event(source_id: String, target_id: String, value: int, cell: Dictionary) -> Dictionary:
	return {
		"source_id": source_id,
		"target_id": target_id,
		"value": value,
		"damage": value / 2,
		"jingang_halved": true,
		"blocked": false,
		"hp_lost": value / 2,
		"cell": cell,
	}


func _counterattack_event(target_id: String, target_hp: int) -> Dictionary:
	return {
		"type": "counterattack",
		"attacker_id": "p_bao_an",
		"target_id": target_id,
		"trigger": "attack",
		"cell": {"col": 3, "row": 4},
		"target_cell": {"col": 2, "row": 5},
		"damage": 2,
		"hp_lost": 2,
		"blocked": false,
		"target_hp": target_hp,
		"reflected": 0,
		"ranged": true,
	}


func _host_snapshot(thorns_seq: int, thorns_events: Array, counter_events: Array = []) -> Dictionary:
	var host = _state()
	MatchFlowScript.start_match(host)
	host.thorns_seq = thorns_seq
	host.thorns_events = thorns_events.duplicate(true)
	if not counter_events.is_empty():
		FormatScript.set_counterattack_events(host, counter_events.size(), counter_events)
	var snapshot := SnapshotScript.capture(host)
	assert_true(SnapshotScript.is_valid(snapshot), "host snapshot valid")
	return snapshot


## 同一 thorns_seq 批含 2 条事件（原攻击荆棘 + 嵌套反击内荆棘）→ 客机逐条 emit 2 次，
## 内容/顺序正确；同 seq 重复快照不重播；seq 增长后只 emit 新批。
func test_same_seq_batch_with_two_thorns_events_emits_both_and_no_replay() -> void:
	var outer := _thorns_event("e_thorns", "p_attacker", 4, {"col": 2, "row": 6})
	var nested := _thorns_event("p_bao_an", "e_thorns", 2, {"col": 3, "row": 4})
	var snap := _host_snapshot(2, [outer, nested])
	var parts := _make_client()
	var mirror = parts[0]
	var flow: ClientFlow = parts[1]
	var apply = parts[2]

	apply.on_snapshot_received(snap)
	assert_eq(flow.thorns.size(), 2, "both events in one thorns_seq batch emitted")
	assert_eq(str((flow.thorns[0] as Dictionary).get("source_id", "")), "e_thorns",
		"outer thorns first (array order)")
	assert_eq(str((flow.thorns[0] as Dictionary).get("target_id", "")), "p_attacker", "outer target")
	assert_eq(int((flow.thorns[0] as Dictionary).get("damage", 0)), 2, "outer public damage")
	assert_eq((flow.thorns[0] as Dictionary).get("cell", {}), {"col": 2, "row": 6}, "outer cell")
	assert_eq(str((flow.thorns[1] as Dictionary).get("source_id", "")), "p_bao_an",
		"nested counterattack thorns second")
	assert_eq(str((flow.thorns[1] as Dictionary).get("target_id", "")), "e_thorns", "nested target")
	assert_eq(int((flow.thorns[1] as Dictionary).get("hp_lost", 0)), 1, "nested public hp_lost")
	assert_eq((flow.thorns[1] as Dictionary).get("cell", {}), {"col": 3, "row": 4}, "nested cell")

	# 同一 thorns_seq 的重复快照不重播。
	apply.on_snapshot_received(snap)
	assert_eq(flow.thorns.size(), 2, "same thorns_seq does not replay")

	# seq 增长（新一批）只 emit 新批事件。
	var newer := _host_snapshot(3, [
		_thorns_event("e_new", "p_other", 6, {"col": 5, "row": 2}),
	])
	apply.on_snapshot_received(newer)
	assert_eq(flow.thorns.size(), 3, "new thorns_seq batch emits once")
	assert_eq(str((flow.thorns[2] as Dictionary).get("source_id", "")), "e_new", "new batch content")
	flow.free()


## 同批叠加 counterattack 公开事件：荆棘事件先按数组顺序逐条 emit，反击事件按
## 状态驱动切片回放（新切片不重播、历史不变）；下一次快照 seq 增长只回放新切片。
func test_thorns_batch_with_counterattack_events_slice_semantics_and_order() -> void:
	var outer := _thorns_event("e_thorns", "p_attacker", 4, {"col": 2, "row": 6})
	var nested := _thorns_event("p_bao_an", "e_thorns", 2, {"col": 3, "row": 4})
	var first_counter := _counterattack_event("e_thorns", 8)
	var snap := _host_snapshot(1, [outer, nested], [first_counter])
	assert_eq(int(snap.get("thorns_seq", 0)), 1, "thorns_seq captured")
	assert_eq((snap.get("thorns_events", []) as Array).size(), 2, "two thorns events in batch")
	assert_eq(int(snap.get("counterattack_seq", 0)), 1, "counterattack_seq captured")
	var parts := _make_client()
	var mirror = parts[0]
	var flow: ClientFlow = parts[1]
	var apply = parts[2]
	var slice_spy := CounterattackSliceSpy.new()
	var order_log: Array = []

	# 客机真实快照链路：online_turn_snapshot 同步 emit thorns（先）；
	# 反击由随后状态驱动的 sync_all → check_counterattack 按公开事件切片回放（后）。
	apply.on_snapshot_received(snap)
	for i in flow.thorns.size():
		order_log.append("thorns:%s" % str((flow.thorns[i] as Dictionary).get("source_id", "")))
	var first_slice: Array = slice_spy.consume(mirror)
	for raw in first_slice:
		order_log.append("counterattack:%s" % str((raw as Dictionary).get("target_id", "")))
	assert_eq(order_log,
		["thorns:e_thorns", "thorns:p_bao_an", "counterattack:e_thorns"],
		"thorns batch emitted in order, then counterattack slice replay (no duplicate)")
	assert_eq(int(FormatScript.counterattack_seq_of(mirror)), 1, "mirror counterattack seq")
	assert_eq(FormatScript.counterattack_events_of(mirror).size(), 1, "mirror counterattack events")
	assert_eq(flow.thorns.size(), 2, "both thorns events emitted before counterattack replay")

	# 同一快照重投：thorns 不重播、反击切片为空（同 seq 不重播）。
	apply.on_snapshot_received(snap)
	var replay_slice: Array = slice_spy.consume(mirror)
	assert_eq(flow.thorns.size(), 2, "thorns not replayed on resync")
	assert_eq(replay_slice.size(), 0, "counterattack slice empty on same seq")
	assert_eq(FormatScript.counterattack_events_of(mirror).size(), 1, "counterattack history unchanged")

	# 下一次快照：thorns_seq 未变（无新荆棘批），counterattack_seq 增长到 2。
	# → thorns 不再 emit；反击只回放新切片 [1:2]，历史第 1 条不重播。
	var second_counter := _counterattack_event("e_other", 5)
	second_counter["trigger"] = "skill"
	var newer := _host_snapshot(
		1, [outer, nested], [first_counter, second_counter]
	)
	apply.on_snapshot_received(newer)
	assert_eq(flow.thorns.size(), 2, "unchanged thorns_seq emits nothing")
	var next_slice: Array = slice_spy.consume(mirror)
	assert_eq(next_slice.size(), 1, "only new counterattack event in slice")
	assert_eq(str((next_slice[0] as Dictionary).get("trigger", "")), "skill", "new slice event content")
	assert_eq(str((next_slice[0] as Dictionary).get("target_id", "")), "e_other", "new slice target")
	assert_eq(int(FormatScript.counterattack_seq_of(mirror)), 2, "mirror seq advanced to 2")
	var mirrored_events: Array = FormatScript.counterattack_events_of(mirror)
	assert_eq(mirrored_events.size(), 2, "cumulative history mirrored")
	assert_eq(str((mirrored_events[0] as Dictionary).get("target_id", "")), "e_thorns",
		"history first event preserved")
	flow.free()
