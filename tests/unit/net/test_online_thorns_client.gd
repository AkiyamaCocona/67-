extends TestCase

## 客机反伤/金刚不坏公开事件消费链路（format 24）：
## - 旧快照无 thorns_seq / thorns_events → 缺省为 0，不报错、不回放；
## - 每条公开事件逐条调用 coder-ui 的 on_client_thorns_visual（风怒两条不吞）；
## - 重赛进行中不回放；无表现入口时安全跳过。

const SnapshotApplyScript := preload("res://scripts/match/online_turn_snapshot.gd")
const CombatVisualsScript := preload("res://scripts/main_combat_visuals.gd")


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
