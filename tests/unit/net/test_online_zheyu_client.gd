extends "res://tests/test_case.gd"

## 客机哲宇·炎之男 / 通用冻结（format 37）公开事件消费链路与快照契约：
## - FORMAT_VERSION = 37 / ACCEPTED_FORMATS = [36, 37]，旧 36 缺省兼容并清残留，
##   旧 35 / 未来 38 拒收；
## - 顶层公开全量累积 three_point_seq / three_point_events（17 字段）与
##   freeze_seq / freeze_events（9 字段），units[].next_shot_buff / frozen_turns；
## - 白名单捕获、属性 + meta 双写、公开视角一致、无新隐藏信息；
## - 负例（seq != size、缺字段、非法 bool/float/int 混用、坏格、未知 reason、只缺其一）；
## - 客机按 [before:after] 新切片回放游标幂等（不本地掷骰 / 不预测 / 不回滚）；
## - three_point_rng 由 shop_pool_seed 派生、房主权威、同种子确定性；
## - online_turn_snapshot.setup 对无 get_parent 的最小 RefCounted flow 替身安全
##   （守卫回归，消除 FakeFlow.get_parent() SCRIPT ERROR），真实 Node flow 父节点照接。

const MatchStateScript = preload("res://core/model/match_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const SnapshotScript = preload("res://core/net/match_snapshot.gd")
const FormatScript = preload("res://core/net/match_snapshot_format.gd")
const ZheyuFormat = preload("res://core/net/match_snapshot_format_zheyu.gd")
const ThreePointRulesScript = preload("res://core/rules/three_point_rules.gd")
const ThreePointEventsScript = preload("res://core/rules/three_point_events_rules.gd")
const FreezeRulesScript = preload("res://core/rules/freeze_rules.gd")
const ZheyuPresentationScript = preload("res://scripts/match/zheyu_presentation.gd")
const OnlineSnapshotScript = preload("res://scripts/match/online_turn_snapshot.gd")

const THREE_POINT_FIELDS := [
	"type", "caster_id", "target_id", "cell", "target_cell",
	"hit", "chance", "roll", "multiplier", "buffed", "chase",
	"damage", "hp_lost", "target_hp", "dodged", "immune", "frozen_turns",
]
const FREEZE_FIELDS := [
	"type", "caster_id", "unit_id", "side", "owner_side",
	"reason", "remaining_turns", "cell", "effect_id",
]


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


func _piece_def() -> Dictionary:
	return {
		"is_hero": false,
		"rarity": 2,
		"cost": 3,
		"stats": {"hp": 8, "atk": 4, "mov": 3, "rng": 3},
		"attack_pattern": "any",
		"move_pattern": "orthogonal",
		"abilities": ["basic_attack", "zheyu_sanfen", "zheyu_zhuifen", "zheyu_yanzhisanfen"],
	}


func _state(seed_value := 12345):
	var state = MatchStateScript.new()
	assert_true(state.setup(
		{"first_side": "player", "max_rounds": 5, "heroes": {"player": "h_p", "enemy": "h_e"}},
		{"h_p": _hero_def(), "h_e": _hero_def()},
		{
			"cols": 8,
			"rows": 8,
			"hero_start": {
				"player": {"col": 3, "row": 7},
				"enemy": {"col": 4, "row": 0},
			},
		}
	), "state setup")
	MatchFlowScript.start_match(state)
	state.shop_pool_seed = seed_value
	return state


func _add_unit(state, unit_id: String, side: String, cell: Vector2i):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, "zhe_yu", _piece_def(), side, cell, 1)
	unit.entry_seq = state.next_entry_seq()
	unit.entered_board_this_turn = false
	state.get_player(side).add_unit(unit)
	assert_true(state.board.place(unit_id, cell), "place " + unit_id)
	return unit


func _shot_event(
	event_type := "three_point_shot", hit := false, frozen_turns := 0
) -> Dictionary:
	return {
		"type": event_type,
		"caster_id": "p_zhe",
		"target_id": "e_zhe",
		"cell": {"col": 2, "row": 6},
		"target_cell": {"col": 2, "row": 2},
		"hit": hit,
		"chance": 90.0,
		"roll": 35.5,
		"multiplier": 3.0,
		"buffed": true,
		"chase": false,
		"damage": 12 if hit else 0,
		"hp_lost": 8 if hit else 0,
		"target_hp": 4 if hit else 12,
		"dodged": false,
		"immune": false,
		"frozen_turns": frozen_turns,
		"core_only": "drop",
	}


func _freeze_event(event_type := "freeze_applied", reason := "three_point_kill") -> Dictionary:
	return {
		"type": event_type,
		"caster_id": "p_zhe",
		"unit_id": "p_zhe",
		"side": "player",
		"owner_side": "player",
		"reason": reason,
		"remaining_turns": 2,
		"cell": {"col": 2, "row": 6},
		"effect_id": 7,
		"core_only": "drop",
	}


func _seed_state():
	var state = _state()
	var caster = _add_unit(state, "p_zhe", "player", Vector2i(2, 6))
	_add_unit(state, "e_zhe", "enemy", Vector2i(2, 2))
	caster.three_point_buff_active = true
	FreezeRulesScript.apply(state, caster, 2, "three_point_kill", "p_zhe")
	ThreePointEventsScript.record_events(state, [
		_shot_event("three_point_cast", false, 0),
		_shot_event("three_point_shot", true, 2),
	])
	return state


## 1) format 37 契约 + capture→validate→apply roundtrip（公开事件 17/9 字段 + units 公开字段）。
func test_format37_three_point_and_freeze_roundtrip() -> void:
	assert_eq(FormatScript.FORMAT_VERSION, 37, "FORMAT_VERSION is 37")
	assert_eq(FormatScript.ACCEPTED_FORMATS, [36, 37], "ACCEPTED_FORMATS is [36, 37]")
	assert_eq(ZheyuFormat.THREE_POINT_EVENT_FIELDS.size(), 17, "three point event has 17 fields")
	assert_eq(ZheyuFormat.FREEZE_EVENT_FIELDS.size(), 9, "freeze event has 9 fields")

	var state = _seed_state()
	var snapshot := SnapshotScript.capture(state, "enemy")
	assert_eq(int(snapshot.get("format", 0)), 37, "format 37 snapshot")
	assert_true(SnapshotScript.is_valid(snapshot), "format 37 snapshot valid")
	assert_eq(int(snapshot.get("three_point_seq", -1)), 2, "three_point_seq == events size")
	assert_eq(int(snapshot.get("freeze_seq", -1)), 1, "freeze_seq == events size")
	assert_eq((snapshot.get("three_point_events", []) as Array).size(), 2, "two three point events")
	assert_eq((snapshot.get("freeze_events", []) as Array).size(), 1, "one freeze event")
	for raw in snapshot.get("three_point_events", []):
		assert_eq((raw as Dictionary).size(), 17, "three point event whitelist 17 fields")
		for field in THREE_POINT_FIELDS:
			assert_true((raw as Dictionary).has(field), "three point event has " + field)
	for raw in snapshot.get("freeze_events", []):
		assert_eq((raw as Dictionary).size(), 9, "freeze event whitelist 9 fields")
		for field in FREEZE_FIELDS:
			assert_true((raw as Dictionary).has(field), "freeze event has " + field)
	var units: Array = snapshot.get("units", [])
	var p_zhe: Dictionary = {}
	for raw in units:
		if str((raw as Dictionary).get("id", "")) == "p_zhe":
			p_zhe = raw
	assert_true(bool(p_zhe.get("next_shot_buff", false)), "next_shot_buff captured")
	assert_eq(int(p_zhe.get("frozen_turns", 0)), 2, "frozen_turns captured")

	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply format 37 snapshot")
	assert_eq(ZheyuFormat.three_point_seq_of(mirror), 2, "mirror three_point_seq")
	assert_eq(ZheyuFormat.freeze_seq_of(mirror), 1, "mirror freeze_seq")
	assert_eq(ZheyuFormat.three_point_events_of(mirror).size(), 2, "mirror three_point_events")
	assert_eq(ZheyuFormat.freeze_events_of(mirror).size(), 1, "mirror freeze_events")
	assert_eq(str((ZheyuFormat.freeze_events_of(mirror)[0] as Dictionary).get("reason", "")),
		"three_point_kill", "mirror freeze reason")
	var m_zhe = mirror.find_unit("p_zhe")
	assert_true(ThreePointRulesScript.next_shot_buff(m_zhe), "mirror next_shot_buff restored")
	assert_eq(FreezeRulesScript.frozen_turns(m_zhe), 2, "mirror frozen_turns restored")

	# 属性 + meta 双写一致、公开视角不泄露商店私有。
	assert_eq(int(mirror.get_meta("three_point_seq", -1)), 2, "meta three_point_seq")
	assert_eq(int(mirror.get_meta("freeze_seq", -1)), 1, "meta freeze_seq")
	var players: Dictionary = snapshot.get("players", {})
	assert_false((players["player"] as Dictionary).has("shop_slots"), "no opponent shop leak")
	assert_true((players["enemy"] as Dictionary).has("shop_slots"), "viewer own shop present")
	assert_false(snapshot.has("shop_pool_remaining"), "no shop pool remaining leak")


## 2) 旧 format 36 缺省兼容 + 清残留；旧 35 / 未来 38 拒收。
func test_format37_legacy_36_defaults_and_clears_residue() -> void:
	var state = _seed_state()
	var snapshot := SnapshotScript.capture(state, "enemy")
	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "seed mirror with format 37")

	var legacy := snapshot.duplicate(true)
	legacy["format"] = 36
	for key in ["three_point_seq", "three_point_events", "freeze_seq", "freeze_events"]:
		legacy.erase(key)
	for entry in legacy.get("units", []):
		(entry as Dictionary).erase("next_shot_buff")
		(entry as Dictionary).erase("frozen_turns")
	assert_true(SnapshotScript.is_valid(legacy), "legacy format 36 valid")
	assert_true(SnapshotScript.apply(legacy, mirror), "apply legacy format 36")
	assert_eq(ZheyuFormat.three_point_seq_of(mirror), 0, "stale three_point seq cleared")
	assert_eq(ZheyuFormat.three_point_events_of(mirror).size(), 0, "stale three_point cleared")
	assert_eq(ZheyuFormat.freeze_seq_of(mirror), 0, "stale freeze seq cleared")
	assert_eq(ZheyuFormat.freeze_events_of(mirror).size(), 0, "stale freeze cleared")
	assert_eq(int(mirror.get_meta("three_point_seq", -1)), 0, "meta three_point seq cleared")
	assert_eq(int(mirror.get_meta("freeze_seq", -1)), 0, "meta freeze seq cleared")
	assert_false(ThreePointRulesScript.next_shot_buff(mirror.find_unit("p_zhe")),
		"stale next_shot_buff cleared")
	assert_eq(FreezeRulesScript.frozen_turns(mirror.find_unit("p_zhe")), 0,
		"stale frozen_turns cleared")

	for bad_format in [35, 38]:
		var bad := snapshot.duplicate(true)
		bad["format"] = bad_format
		assert_false(SnapshotScript.is_valid(bad),
			"format %d rejected by ACCEPTED [36,37]" % bad_format)


## 3) 负例：成对 / seq == size / 17·9 必填字段 / 严格类型 / 格与枚举。
func test_format37_negative_validation() -> void:
	var base := SnapshotScript.capture(_seed_state(), "enemy")
	assert_true(SnapshotScript.is_valid(base), "base format 37 snapshot valid")

	for pair in [["three_point_seq", "three_point_events"], ["freeze_seq", "freeze_events"]]:
		var missing_events := base.duplicate(true)
		missing_events.erase(pair[1])
		assert_false(SnapshotScript.is_valid(missing_events), "seq without events rejected")
		var missing_seq := base.duplicate(true)
		missing_seq.erase(pair[0])
		assert_false(SnapshotScript.is_valid(missing_seq), "events without seq rejected")
		var mismatch := base.duplicate(true)
		mismatch[pair[0]] = 99
		assert_false(SnapshotScript.is_valid(mismatch), "seq != size rejected")

	var bad_seq := base.duplicate(true)
	bad_seq["three_point_seq"] = "2"
	assert_false(SnapshotScript.is_valid(bad_seq), "string seq rejected")
	var too_many := base.duplicate(true)
	var events: Array = too_many["three_point_events"]
	for i in 4096:
		events.append(events[0].duplicate(true))
	too_many["three_point_seq"] = events.size()
	assert_false(SnapshotScript.is_valid(too_many), "over 4096 events rejected")

	for field in THREE_POINT_FIELDS:
		var missing := base.duplicate(true)
		((missing["three_point_events"] as Array)[0] as Dictionary).erase(field)
		assert_false(SnapshotScript.is_valid(missing), "missing three point field rejected: " + field)
	for field in FREEZE_FIELDS:
		var missing := base.duplicate(true)
		((missing["freeze_events"] as Array)[0] as Dictionary).erase(field)
		assert_false(SnapshotScript.is_valid(missing), "missing freeze field rejected: " + field)

	var bad_hit := base.duplicate(true)
	((bad_hit["three_point_events"] as Array)[0] as Dictionary)["hit"] = 1
	assert_false(SnapshotScript.is_valid(bad_hit), "int in bool field rejected")
	var bad_damage := base.duplicate(true)
	((bad_damage["three_point_events"] as Array)[1] as Dictionary)["damage"] = 12.5
	assert_false(SnapshotScript.is_valid(bad_damage), "float in int field rejected")
	var bad_chance := base.duplicate(true)
	((bad_chance["three_point_events"] as Array)[0] as Dictionary)["chance"] = 101.0
	assert_false(SnapshotScript.is_valid(bad_chance), "chance > 100 rejected")
	var bad_cell := base.duplicate(true)
	((bad_cell["three_point_events"] as Array)[0] as Dictionary)["cell"] = {"col": 8, "row": 0}
	assert_false(SnapshotScript.is_valid(bad_cell), "cell > 7 rejected")
	var bad_reason := base.duplicate(true)
	((bad_reason["freeze_events"] as Array)[0] as Dictionary)["reason"] = "unknown"
	assert_false(SnapshotScript.is_valid(bad_reason), "unknown freeze reason rejected")
	var bad_buff := base.duplicate(true)
	(bad_buff["units"][0] as Dictionary)["next_shot_buff"] = "true"
	assert_false(SnapshotScript.is_valid(bad_buff), "string next_shot_buff rejected")
	var bad_frozen := base.duplicate(true)
	(bad_frozen["units"][0] as Dictionary)["frozen_turns"] = 2.0
	assert_false(SnapshotScript.is_valid(bad_frozen), "float frozen_turns rejected")


## 4) 客机按公开事件新切片回放、seq 幂等、seq 回退 reset（不本地掷骰）。
func test_zheyu_client_replay_new_slice_only_and_no_double_play() -> void:
	var fake = _FakeMain.new()
	var presentation = ZheyuPresentationScript.new()
	presentation.setup(fake)

	var state = _seed_state()
	presentation.check(state)
	assert_eq(fake.kinds.size(), 3, "one cast + one shot + one freeze enqueued")
	assert_eq(fake.kinds[0], "three_point", "cast comes first")
	assert_eq(fake.kinds[2], "freeze", "freeze comes after shot")

	# 同 seq 重复同步不重播。
	presentation.check(state)
	assert_eq(fake.kinds.size(), 3, "same seq never replays")

	# 新增一条打铁公开事件：只播新增切片，不重播历史。
	ThreePointEventsScript.record_events(state, [_shot_event("three_point_shot", false, 0)])
	assert_eq(ZheyuFormat.three_point_seq_of(state), 3, "three point seq grew to 3")
	presentation.check(state)
	assert_eq(fake.kinds.size(), 4, "only new slice enqueued")
	assert_eq(fake.kinds[3], "three_point", "new miss enqueued")

	# 重赛 seq 回退：reset 后重新计数，不吞新局事件。
	var fresh = _state()
	ThreePointEventsScript.record_events(fresh, [_shot_event("three_point_shot", true, 0)])
	presentation.check(fresh)
	assert_eq(fake.kinds.size(), 5, "new match first shot plays after seq rollback")

	# 重赛首帧静默推进游标：不回放旧局事件。
	presentation.sync_without_play(state)
	presentation.check(state)
	assert_eq(fake.kinds.size(), 5, "sync_without_play does not replay")


## 5) three_point_rng 由 shop_pool_seed 派生、房主权威、同种子确定性。
func test_three_point_rng_deterministic_and_reset() -> void:
	var a = _state(424242)
	var b = _state(424242)
	var rng_a = ThreePointRulesScript.rng_for(a)
	var rng_b = ThreePointRulesScript.rng_for(b)
	assert_eq(rng_a.randf(), rng_b.randf(), "same seed yields same roll")
	assert_true(a.has_meta("three_point_seed"), "seed written to meta")
	ThreePointRulesScript.reset_rng(a)
	assert_false(a.has_meta("three_point_rng"), "reset_rng clears rng meta")
	assert_eq(rng_a.randf(), rng_b.randf(), "rng stream reproducible after reset")


## 6) online_turn_snapshot.setup 对没有 get_parent 的最小 RefCounted flow 替身安全
## （回归：旧实现无条件 _f.get_parent()，test_dinghai_attack_visual 的 FakeFlow 在
## setup 阶段刷 13 条 Nonexistent function 'get_parent' SCRIPT ERROR）；
## 真实 Node flow 仍把主场景父节点注入哲宇表现调度，重复 setup 不重建调度。
func test_snapshot_setup_guards_flow_without_get_parent() -> void:
	var snapshot = OnlineSnapshotScript.new()
	var bare := RefCounted.new()  # 故意不提供 get_parent / director
	snapshot.setup(bare)  # 旧实现在此对 RefCounted 调 get_parent → SCRIPT ERROR
	var presentation = snapshot._zheyu_presentation
	assert_true(presentation != null, "zheyu presentation created")
	assert_eq(presentation._m, null, "bare fake wires no parent")

	# 重复 setup 复用同一表现调度（游标 / 去重状态不丢）。
	snapshot.setup(bare)
	assert_eq(snapshot._zheyu_presentation, presentation, "presentation reused across setup")

	# 真实流程形状：Node flow 挂在 Node 主场景下 → 父节点正常注入。
	var main := Node.new()
	var flow := Node.new()
	main.add_child(flow)
	snapshot.setup(flow)
	assert_eq(presentation._m, main, "node flow parent wired to presentation")
	main.free()


class _FakeMain:
	var _board = _FakeBoard.new()
	var _combat_visuals = _FakeVisuals.new()
	var kinds: Array = []

	func _init() -> void:
		_combat_visuals.owner = self


class _FakeVisuals:
	var owner = null

	func _enqueue(kind: String, play: Callable, _estimate: float) -> void:
		if owner != null:
			owner.kinds.append(kind)
		play.call()


class _FakeBoard extends RefCounted:
	func cell_global_center(_cell: Vector2i) -> Vector2:
		return Vector2(100.0, 100.0)
	func cell_global_rect(_cell: Vector2i) -> Rect2:
		return Rect2(0.0, 0.0, 80.0, 80.0)
	func add_fx(_node) -> void:
		pass
