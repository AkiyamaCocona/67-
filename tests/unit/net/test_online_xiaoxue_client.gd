extends "res://tests/test_case.gd"

## 客机 小雪（format 32）公开信息消费链路：
## - capture→validate→apply 镜像三组事件（misdirect / confusion / dodge）属性 + meta、
##   players[].confusion_turns 两英雄恢复/清理、limited_used（units / bench / pending_merge）；
## - 旧 format 31 缺字段 → 0 / [] / 清残留；未知字段容忍；客机不本地掷骰 / 不预测 / 不回滚；
## - 真实 scripts/match/online_turn_snapshot.gd：apply 后先 check_xiaoxue_before_events(state)
##   （早于所有表现信号 emit，重赛首帧抑制），再按 misdirect 事件新切片直接 emit 攻击表现
##   （跳过 HP 差反推 / 射程 / 阵营过滤；immune → 免疫单位列表）；无 misdirect 事件维持旧
##   HP 差反推；同 seq 不重播、seq 增长只回放新切片；重赛抑制与重置；
## - 无新命令 / 无新 signal / 无隐藏信息（见 spec §5 / decisions/0047）。

const SnapshotScript := preload("res://core/net/match_snapshot.gd")
const SnapshotApplyScript := preload("res://scripts/match/online_turn_snapshot.gd")
const AttackInferScript := preload("res://scripts/match/online_turn_attack_infer.gd")
const RedirectScript := preload("res://scripts/match/online_turn_redirect_infer.gd")
const XFORMAT := preload("res://core/net/match_snapshot_format_xiaoxue.gd")
const MatchStateScript := preload("res://core/model/match_state.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const MisTargetRulesScript := preload("res://core/rules/mis_target_rules.gd")
const MisTargetRulesDataScript := preload("res://core/rules/mis_target_rules_data.gd")
const TargetConfusionRulesScript := preload("res://core/rules/target_confusion_rules.gd")
const TargetConfusionRulesDataScript := preload("res://core/rules/target_confusion_rules_data.gd")
const DodgeRulesScript := preload("res://core/rules/dodge_rules.gd")
const LimitedSkillRulesScript := preload("res://core/rules/limited_skill_rules.gd")

const LIMITED_ID := "xiaoxue_xuezhongmitu"


class FakeDirector extends RefCounted:
	var state = null
	var treasures: Dictionary = {}


class FakeMain extends Node:
	var log: Array = []
	var last_xiaoxue_state = null
	var _combat_visuals = null

	func _sync_all() -> void:
		pass

	func check_xiaoxue_before_events(state) -> void:
		last_xiaoxue_state = state
		log.append("xiaoxue")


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
	var attacks: Array = []

	func _init() -> void:
		attack_visual_requested.connect(_on_attack)
		merge_visual_requested.connect(func(_e): _record("merge"))
		skill_visual_requested.connect(func(_e): _record("skill"))

	func _record(kind: String) -> void:
		if main_ref != null:
			main_ref.log.append(kind)

	func _on_attack(
		a: String, b: String, c: int, d: bool, e: int, f: String, g: bool, cell: Vector2i
	) -> void:
		_record("attack")
		attacks.append({
			"attacker": a, "target": b, "damage": c, "ranged": d, "huoyan_bonus": e,
			"attack_fx": f, "true_damage": g, "target_cell": cell,
			"immune": last_client_attack_immune_units.duplicate(),
		})

	func _clear_selection() -> void:
		pass

	func _refresh() -> void:
		pass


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


func _piece_def() -> Dictionary:
	return {
		"rarity": 1, "attack_pattern": "any", "move_pattern": "any",
		"abilities": ["basic_attack"],
		"stats": {"hp": 20, "atk": 4, "mov": 3, "rng": 1},
	}


func _add_unit(state, unit_id: String, side: String, cell: Vector2i) -> void:
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, "ink_blade", _piece_def(), side, cell, 1)
	unit.entry_seq = state.next_entry_seq()
	state.get_player(side).add_unit(unit)
	assert_true(state.board.place(unit_id, cell), "place %s" % unit_id)


func _misdirect_event(
	actual_id := "e_other", immune := true, damage := 24, fx := "dinghai_strike"
) -> Dictionary:
	return MisTargetRulesDataScript.build_event(
		"p_xue", "e_target", Vector2i(2, 5), actual_id, Vector2i(4, 3),
		damage, damage, 16, true, true, 2, fx, false, immune
	)


func _confusion_cast() -> Dictionary:
	return TargetConfusionRulesDataScript.build_cast_event(
		"p_xue", "player", "enemy", Vector2i(4, 0), 1
	)


func _confusion_redirect() -> Dictionary:
	return TargetConfusionRulesDataScript.build_redirect_event(
		"e_probe", "enemy", "attack", "", "p_xue", Vector2i(2, 6),
		"p_other", Vector2i(3, 6)
	)


func _dodge_event() -> Dictionary:
	return {
		"type": "dodge", "unit_id": "p_xue", "source_id": "e_probe",
		"source_kind": "attack", "cell": Vector2i(2, 6),
	}


func _seed_full_host_state():
	var state = _state()
	MatchFlowScript.start_match(state)
	_add_unit(state, "p_xue", "player", Vector2i(2, 6))
	_add_unit(state, "e_probe", "enemy", Vector2i(4, 4))
	LimitedSkillRulesScript.mark_used(state.find_unit("p_xue"), LIMITED_ID)
	state.get_player("player").set_bench_piece(
		0, "xiaoxue", 3, {}, [], 0, {}, "", "", 0, {}, false, [LIMITED_ID]
	)
	state.pending_merge = {
		"side": "player", "piece_id": "xiaoxue", "star": 3, "bonuses": {},
		"limited_used": [LIMITED_ID],
	}
	state.get_hero("enemy").add_timed_effect("target_confusion", "player", 1, {
		"caster_id": "p_xue", "caster_side": "player", "chance": 0.5,
		"ability_id": LIMITED_ID,
	})
	MisTargetRulesScript.record_events(state, [_misdirect_event()])
	TargetConfusionRulesScript.record_events(state, [
		_confusion_cast(), _confusion_redirect(),
		{"type": "confusion_expired", "target_side": "enemy", "owner_side": "player",
			"reason": "expired"},
	])
	DodgeRulesScript.record_events(state, [_dodge_event()])
	return state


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


## 1) capture→validate→apply：三组事件属性 + meta、confusion_turns、limited_used 全部镜像。
func test_apply_mirrors_xiaoxue_state_and_clears_legacy_residue() -> void:
	var host = _seed_full_host_state()
	var snapshot := SnapshotScript.capture(host, "enemy")
	assert_eq(int(snapshot.get("format", 0)), 36, "format 34 snapshot")
	assert_true(SnapshotScript.is_valid(snapshot), "format 34 snapshot valid")
	assert_eq(int(snapshot.get("misdirect_seq", 0)), 1, "capture misdirect seq")
	assert_eq(int(snapshot.get("confusion_seq", 0)), 3, "capture confusion seq")
	assert_eq(int(snapshot.get("dodge_seq", 0)), 1, "capture dodge seq")

	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply snapshot to mirror")
	assert_eq(mirror.misdirect_seq, 1, "mirror misdirect seq attr")
	assert_eq((mirror.misdirect_events as Array).size(), 1, "mirror misdirect events attr")
	assert_eq((mirror.misdirect_events[0] as Dictionary).get("actual_cell"), Vector2i(4, 3),
		"mirror misdirect actual_cell Vector2i")
	assert_eq(mirror.confusion_seq, 3, "mirror confusion seq attr")
	assert_eq((mirror.confusion_events as Array).size(), 3, "mirror confusion events attr")
	assert_eq((mirror.confusion_events[1] as Dictionary).get("actual_cell"), Vector2i(3, 6),
		"mirror redirect actual_cell Vector2i")
	assert_eq(mirror.dodge_seq, 1, "mirror dodge seq attr")
	assert_eq((mirror.dodge_events[0] as Dictionary).get("cell"), Vector2i(2, 6),
		"mirror dodge cell Vector2i")
	assert_eq(int(mirror.get_meta("dodge_seq", -1)), 1, "mirror meta seq synced")
	assert_eq((mirror.get_meta("confusion_events", []) as Array).size(), 3,
		"mirror meta confusion events synced")
	assert_eq(TargetConfusionRulesScript.confusion_turns(mirror, "enemy"), 1,
		"mirror enemy hero confusion turns")
	assert_eq(TargetConfusionRulesScript.confusion_turns(mirror, "player"), 0,
		"mirror player hero untouched")
	assert_true(LimitedSkillRulesScript.is_used(mirror.find_unit("p_xue"), LIMITED_ID),
		"mirror unit limited_used")
	assert_eq(mirror.get_player("player").bench_limited_used(0), [LIMITED_ID],
		"mirror bench limited_used")
	assert_eq(mirror.pending_merge.get("limited_used", []), [LIMITED_ID],
		"mirror pending_merge limited_used")

	# 同 seq 再投：镜像 seq 不变（切片 [before:after] 为空）。
	var before_seq: int = int(mirror.misdirect_seq)
	var slice := AttackInferScript.slice_new_events(
		mirror.misdirect_events, before_seq, int(mirror.misdirect_seq)
	)
	assert_eq(slice.size(), 0, "same seq no new slice")

	# 旧 format 31 缺新字段 → 合法、清残留（0 / [] / 两英雄无效果 / limited 清除）。
	var legacy := snapshot.duplicate(true)
	legacy["format"] = 35
	for key in ["misdirect_seq", "misdirect_events", "confusion_seq", "confusion_events",
		"dodge_seq", "dodge_events"]:
		legacy.erase(key)
	for side in ["player", "enemy"]:
		((legacy["players"] as Dictionary)[side] as Dictionary).erase("confusion_turns")
	for raw in legacy.get("units", []):
		if typeof(raw) == TYPE_DICTIONARY:
			(raw as Dictionary).erase("limited_used")
	for raw in ((legacy["players"] as Dictionary)["player"] as Dictionary).get("bench", []):
		if typeof(raw) == TYPE_DICTIONARY:
			(raw as Dictionary).erase("limited_used")
	assert_true(SnapshotScript.is_valid(legacy), "legacy format 31 valid")
	assert_true(SnapshotScript.apply(legacy, mirror), "apply legacy format 31")
	assert_eq(mirror.misdirect_seq, 0, "legacy clears misdirect seq")
	assert_eq(mirror.misdirect_events.size(), 0, "legacy clears misdirect events")
	assert_eq(mirror.confusion_seq, 0, "legacy clears confusion seq")
	assert_eq(mirror.confusion_events.size(), 0, "legacy clears confusion events")
	assert_eq(mirror.dodge_seq, 0, "legacy clears dodge seq")
	assert_eq(mirror.dodge_events.size(), 0, "legacy clears dodge events")
	assert_eq(TargetConfusionRulesScript.confusion_turns(mirror, "enemy"), 0,
		"legacy clears confusion timed effect")
	assert_false(LimitedSkillRulesScript.is_used(mirror.find_unit("p_xue"), LIMITED_ID),
		"legacy clears stale unit limited_used")
	assert_eq(mirror.get_player("player").bench_limited_used(0).size(), 0,
		"legacy clears stale bench limited_used")


## 2) 客机用 misdirect 公开事件直接 emit 攻击表现（跳过 HP 差反推），
##    check_xiaoxue_before_events 先于任何表现信号；immune → 免疫单位列表；同 seq 不重播。
func test_client_snapshot_emits_misdirect_attack_and_precheck_order() -> void:
	var host = _seed_full_host_state()
	# 同时带一条公开 attack_event（实际目标格）但镜像目标 HP 未变 → 若走 HP 差反推会 0 次；
	# 走 misdirect 事件路径则按事件字段 emit 1 次（证明跳过反推、不双播）。
	host.set_meta("attack_events", [{
		"attacker_id": "p_xue", "target_id": "e_other", "target_cell": Vector2i(4, 3),
	}])
	host.set_meta("attack_seq", 1)
	var snapshot := SnapshotScript.capture(host, "enemy")
	assert_true(SnapshotScript.is_valid(snapshot), "snapshot valid")

	var mirror = _state()
	var parts := _make_client_flow(mirror)
	var main: FakeMain = parts[0]
	var flow: ClientFlow = parts[1]
	var apply = parts[2]
	apply.on_snapshot_received(snapshot)

	assert_eq(main.log, ["xiaoxue", "attack"], "client order: xiaoxue precheck before attack")
	assert_true(main.last_xiaoxue_state == mirror, "precheck received applied state")
	assert_eq(flow.attacks.size(), 1, "misdirect event emits exactly one attack visual")
	var attack: Dictionary = flow.attacks[0]
	assert_eq(str(attack["attacker"]), "p_xue", "attacker from event")
	assert_eq(str(attack["target"]), "e_other", "target = actual_target_id (not chosen)")
	assert_eq(int(attack["damage"]), 24, "damage from event (not HP diff)")
	assert_true(bool(attack["ranged"]), "ranged from event")
	assert_eq(int(attack["huoyan_bonus"]), 2, "huoyan_bonus from event")
	assert_eq(str(attack["attack_fx"]), "dinghai_strike", "attack_fx from event")
	assert_true(bool(attack["true_damage"]), "true_damage from event")
	assert_eq(attack["target_cell"], Vector2i(4, 3), "actual_cell Vector2i")
	assert_eq(attack["immune"], ["e_other"], "immune flag feeds immune unit list")

	# 同一 seq 重投：攻击表现不重播；precheck 每次非抑制快照都会调用（主场景内部按 seq 幂等）。
	apply.on_snapshot_received(snapshot)
	assert_eq(main.log, ["xiaoxue", "attack", "xiaoxue"],
		"same seq snapshot does not replay attack (precheck idempotent)")
	assert_eq(flow.attacks.size(), 1, "no duplicate attack on same seq")

	# 新一格误打（immune=false，appended）：只回放新切片 [1:2]。
	var second := _misdirect_event("e_other2", false, 10, "")
	MisTargetRulesScript.record_events(host, [second])
	var newer := SnapshotScript.capture(host, "enemy")
	assert_eq(int(newer.get("misdirect_seq", 0)), 2, "second snapshot misdirect seq 2")
	apply.on_snapshot_received(newer)
	assert_eq(flow.attacks.size(), 2, "new slice emits only one more attack")
	assert_eq(str((flow.attacks[1] as Dictionary)["target"]), "e_other2", "second slice target")
	assert_eq((flow.attacks[1] as Dictionary)["immune"], [], "immune false -> empty immune list")
	assert_eq(main.log, ["xiaoxue", "attack", "xiaoxue", "xiaoxue", "attack"],
		"new slice emits one more attack only; history not replayed")
	_cleanup(main)


## 3) 重赛首帧抑制（_suppress_rematch_visual）：不调 precheck、不发表现；随后新局正常回放。
func test_client_rematch_suppresses_xiaoxue_precheck_and_replay() -> void:
	var host = _seed_full_host_state()
	var snapshot := SnapshotScript.capture(host, "enemy")
	var mirror = _state()
	var parts := _make_client_flow(mirror)
	var main: FakeMain = parts[0]
	var flow: ClientFlow = parts[1]
	var apply = parts[2]
	apply.on_snapshot_received(snapshot)
	assert_eq(main.log, ["xiaoxue", "attack"], "first snapshot dispatches")

	# 重赛首帧：房主新局 seq 归 0，客机 _suppress_rematch_visual=true → 抑制且不调用 precheck。
	var rematch := snapshot.duplicate(true)
	rematch["misdirect_seq"] = 0
	rematch["misdirect_events"] = []
	rematch["confusion_seq"] = 0
	rematch["confusion_events"] = []
	rematch["dodge_seq"] = 0
	rematch["dodge_events"] = []
	rematch["attack_seq"] = 0
	rematch["attack_events"] = []
	flow._suppress_rematch_visual = true
	apply.on_snapshot_received(rematch)
	assert_eq(main.log, ["xiaoxue", "attack"], "rematch first frame suppressed")
	assert_eq(mirror.misdirect_seq, 0, "rematch mirror seq reset")
	assert_false(flow._suppress_rematch_visual, "suppress flag consumed once")

	# 新局第一条误打正常回放（mirror seq 0 → 1）。
	var fresh := snapshot.duplicate(true)
	fresh["misdirect_events"] = [snapshot["misdirect_events"][0]]
	fresh["misdirect_seq"] = 1
	fresh["confusion_seq"] = 0
	fresh["confusion_events"] = []
	fresh["dodge_seq"] = 0
	fresh["dodge_events"] = []
	fresh["attack_seq"] = 0
	fresh["attack_events"] = []
	apply.on_snapshot_received(fresh)
	assert_eq(main.log, ["xiaoxue", "attack", "xiaoxue", "attack"],
		"new game first event replayed after rematch reset")
	_cleanup(main)


## 4) 无 misdirect 事件时维持旧 HP 差反推（等价抽取回归保护）。
func test_client_snapshot_without_misdirect_keeps_hp_diff_inference() -> void:
	var host = _state()
	MatchFlowScript.start_match(host)
	_add_unit(host, "p_att", "player", Vector2i(4, 5))
	_add_unit(host, "e_target", "enemy", Vector2i(4, 4))
	var before_snapshot := SnapshotScript.capture(host, "enemy")
	assert_true(SnapshotScript.is_valid(before_snapshot), "before snapshot valid")

	# 模拟一次普通普攻：attacks_made/acted 变化 + 目标 HP 20 → 15 + 公开攻击事件。
	var after := before_snapshot.duplicate(true)
	for raw in after.get("units", []):
		var info: Dictionary = raw
		if str(info.get("id", "")) == "p_att":
			info["attacks_made"] = 1
			info["acted"] = true
		elif str(info.get("id", "")) == "e_target":
			info["hp"] = 15
	after["attack_seq"] = 1
	after["attack_events"] = [{
		"attacker_id": "p_att", "target_id": "e_target",
		"target_cell": {"col": 4, "row": 4},
	}]
	assert_true(SnapshotScript.is_valid(after), "after snapshot valid")

	var mirror = _state()
	var parts := _make_client_flow(mirror)
	var main: FakeMain = parts[0]
	var flow: ClientFlow = parts[1]
	var apply = parts[2]
	apply.on_snapshot_received(before_snapshot)
	assert_eq(flow.attacks.size(), 0, "before snapshot emits no attack")
	apply.on_snapshot_received(after)
	assert_eq(flow.attacks.size(), 1, "legacy HP-diff inference emits one attack")
	var attack: Dictionary = flow.attacks[0]
	assert_eq(str(attack["attacker"]), "p_att", "inferred attacker")
	assert_eq(str(attack["target"]), "e_target", "inferred target")
	assert_eq(int(attack["damage"]), 5, "inferred damage = HP diff")
	assert_eq(attack["target_cell"], Vector2i(4, 4), "target_cell from attack event")
	_cleanup(main)


# ---------------------------------------------------------------------------
# reviewer I1：仅被迷途重定向的普攻（无 misdirect_attack 事件）强制目标反推
# ---------------------------------------------------------------------------

func _add_custom_unit(
	state, unit_id: String, side: String, cell: Vector2i, stats: Dictionary
) -> void:
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, "ink_blade", {
		"rarity": 1, "attack_pattern": "any", "move_pattern": "any",
		"abilities": ["basic_attack"], "stats": stats,
	}, side, cell, 1)
	unit.entry_seq = state.next_entry_seq()
	state.get_player(side).add_unit(unit)
	assert_true(state.board.place(unit_id, cell), "place custom %s" % unit_id)


func _record_redirect_attack(
	host, actor_side: String, attacker_id: String, chosen_id: String,
	chosen_cell: Vector2i, actual_id: String, actual_cell: Vector2i
) -> void:
	TargetConfusionRulesScript.record_events(host, [
		TargetConfusionRulesDataScript.build_redirect_event(
			attacker_id, actor_side, "attack", "", chosen_id, chosen_cell,
			actual_id, actual_cell
		)
	])
	host.set_meta("attack_events", [{
		"attacker_id": attacker_id, "target_id": actual_id,
		"target_cell": Vector2i(actual_cell),
	}])
	host.set_meta("attack_seq", int(host.get_meta("attack_seq", 0)) + 1)


## a) 重定向到己方（同阵营）棋子：旧反推跳过同阵营 → 0 伤；强制反推用真实 HP 差。
func test_redirect_attack_same_side_target_forced_hp_diff() -> void:
	var host = _state()
	MatchFlowScript.start_match(host)
	_add_custom_unit(host, "e_probe", "enemy", Vector2i(0, 4), {
		"hp": 30, "atk": 9, "mov": 1, "rng": 7,
	})
	_add_custom_unit(host, "e_ally", "enemy", Vector2i(5, 4), {
		"hp": 20, "atk": 1, "mov": 1, "rng": 1,
	})
	var before := SnapshotScript.capture(host, "enemy")
	assert_true(SnapshotScript.is_valid(before), "before snapshot valid")
	var mirror = _state()
	var parts := _make_client_flow(mirror)
	var main: FakeMain = parts[0]
	var flow: ClientFlow = parts[1]
	var apply = parts[2]
	apply.on_snapshot_received(before)
	assert_eq(flow.attacks.size(), 0, "no attack before redirect")

	host.find_unit("e_ally").hp = 11
	_record_redirect_attack(host, "enemy", "e_probe", "player_hero", Vector2i(3, 7),
		"e_ally", Vector2i(5, 4))
	var after := SnapshotScript.capture(host, "enemy")
	assert_true(SnapshotScript.is_valid(after), "after snapshot valid")
	apply.on_snapshot_received(after)
	assert_eq(flow.attacks.size(), 1, "forced redirect emits one attack visual")
	var attack: Dictionary = flow.attacks[0]
	assert_eq(str(attack["attacker"]), "e_probe", "attacker from attack event")
	assert_eq(str(attack["target"]), "e_ally", "target = redirected same-side actual target")
	assert_eq(int(attack["damage"]), 9, "damage = real HP diff (20 -> 11), not 0")
	assert_eq(attack["target_cell"], Vector2i(5, 4), "target_cell preserved from event")
	assert_true(bool(attack["ranged"]), "ranged from attacker proxy rng 7")
	assert_false(bool(attack["true_damage"]), "no treasure -> not true damage")
	assert_eq(attack["immune"], [], "no shield info -> empty immune list")
	_cleanup(main)


## b) 重定向到射程外敌方目标：旧反推射程校验失败 → 0 伤；强制反推不校验射程。
func test_redirect_attack_out_of_range_enemy_target_forced_hp_diff() -> void:
	var host = _state()
	MatchFlowScript.start_match(host)
	_add_custom_unit(host, "e_probe", "enemy", Vector2i(0, 0), {
		"hp": 30, "atk": 5, "mov": 1, "rng": 1,
	})
	_add_custom_unit(host, "p_far", "player", Vector2i(7, 7), {
		"hp": 20, "atk": 1, "mov": 1, "rng": 1,
	})
	var before := SnapshotScript.capture(host, "enemy")
	assert_true(SnapshotScript.is_valid(before), "before snapshot valid")
	var mirror = _state()
	var parts := _make_client_flow(mirror)
	var main: FakeMain = parts[0]
	var flow: ClientFlow = parts[1]
	var apply = parts[2]
	apply.on_snapshot_received(before)
	assert_eq(flow.attacks.size(), 0, "no attack before redirect")

	host.find_unit("p_far").hp = 15
	_record_redirect_attack(host, "enemy", "e_probe", "player_hero", Vector2i(3, 7),
		"p_far", Vector2i(7, 7))
	var after := SnapshotScript.capture(host, "enemy")
	assert_true(SnapshotScript.is_valid(after), "after snapshot valid")
	apply.on_snapshot_received(after)
	assert_eq(flow.attacks.size(), 1, "forced redirect emits one attack visual")
	var attack: Dictionary = flow.attacks[0]
	assert_eq(str(attack["target"]), "p_far", "target = out-of-range redirected target")
	assert_eq(int(attack["damage"]), 5, "damage = real HP diff (20 -> 15) despite out-of-range")
	assert_eq(attack["target_cell"], Vector2i(7, 7), "target_cell preserved")
	assert_false(bool(attack["ranged"]), "ranged false for rng 1 attacker")
	_cleanup(main)


## c) 重定向 + 误打同快照：不双播，只 emit 一次 misdirect 直驱（实际目标以 misdirect 为准）。
func test_redirect_and_misdirect_same_snapshot_single_misdirect_emit() -> void:
	var host = _state()
	MatchFlowScript.start_match(host)
	_add_custom_unit(host, "p_xue", "player", Vector2i(2, 6), {
		"hp": 16, "atk": 12, "mov": 2, "rng": 2,
	})
	_add_custom_unit(host, "e_target", "enemy", Vector2i(4, 4), {
		"hp": 20, "atk": 1, "mov": 1, "rng": 1,
	})
	_add_custom_unit(host, "e_other", "enemy", Vector2i(6, 4), {
		"hp": 20, "atk": 1, "mov": 1, "rng": 1,
	})
	_add_custom_unit(host, "e_redirect", "enemy", Vector2i(5, 4), {
		"hp": 20, "atk": 1, "mov": 1, "rng": 1,
	})
	var before := SnapshotScript.capture(host, "enemy")
	assert_true(SnapshotScript.is_valid(before), "before snapshot valid")
	var mirror = _state()
	var parts := _make_client_flow(mirror)
	var main: FakeMain = parts[0]
	var flow: ClientFlow = parts[1]
	var apply = parts[2]
	apply.on_snapshot_received(before)

	host.find_unit("e_redirect").hp = 15
	host.find_unit("e_other").hp = 4
	_record_redirect_attack(host, "player", "p_xue", "e_target", Vector2i(4, 4),
		"e_redirect", Vector2i(5, 4))
	# 最终实际目标为误打选择的 e_other（attack_events 同目标，保持夹具自洽）。
	host.set_meta("attack_events", [{
		"attacker_id": "p_xue", "target_id": "e_other",
		"target_cell": Vector2i(6, 4),
	}])
	MisTargetRulesScript.record_events(host, [_misdirect_event("e_other", false, 16, "")])
	var after := SnapshotScript.capture(host, "enemy")
	assert_true(SnapshotScript.is_valid(after), "after snapshot valid")
	apply.on_snapshot_received(after)
	assert_eq(flow.attacks.size(), 1, "misdirect + redirect snapshot emits exactly once")
	var attack: Dictionary = flow.attacks[0]
	assert_eq(str(attack["target"]), "e_other", "misdirect priority over redirect")
	assert_eq(int(attack["damage"]), 16, "misdirect event damage used")
	assert_eq(attack["target_cell"], Vector2i(4, 3), "misdirect actual_cell used")
	_cleanup(main)


## d) 实际目标不在 units_before（异常夹具）→ 强制反推返回 {} → 安全回退旧反推（不 emit、不崩）。
func test_redirect_attack_missing_before_target_falls_back_safely() -> void:
	var host = _state()
	MatchFlowScript.start_match(host)
	_add_custom_unit(host, "e_probe", "enemy", Vector2i(0, 4), {
		"hp": 30, "atk": 5, "mov": 1, "rng": 7,
	})
	_add_custom_unit(host, "p_keep", "player", Vector2i(7, 7), {
		"hp": 20, "atk": 1, "mov": 1, "rng": 1,
	})
	var before := SnapshotScript.capture(host, "enemy")
	var mirror = _state()
	var parts := _make_client_flow(mirror)
	var main: FakeMain = parts[0]
	var flow: ClientFlow = parts[1]
	var apply = parts[2]
	apply.on_snapshot_received(before)
	_record_redirect_attack(host, "enemy", "e_probe", "player_hero", Vector2i(3, 7),
		"ghost_unit", Vector2i(7, 7))
	var after := SnapshotScript.capture(host, "enemy")
	assert_true(SnapshotScript.is_valid(after), "after snapshot valid")
	apply.on_snapshot_received(after)
	assert_eq(flow.attacks.size(), 0, "missing before target falls back safely without emit")
	_cleanup(main)


## e) 强制反推细节：护罩目标 → hp 不变 damage 0 + immune 名单；火眼标记 +2；格透传。
func test_forced_infer_marks_shielded_target_and_huoyan_bonus() -> void:
	var host = _state()
	MatchFlowScript.start_match(host)
	_add_custom_unit(host, "e_probe", "enemy", Vector2i(0, 4), {
		"hp": 30, "atk": 9, "mov": 1, "rng": 2,
	})
	_add_custom_unit(host, "e_ally", "enemy", Vector2i(5, 4), {
		"hp": 20, "atk": 1, "mov": 1, "rng": 1,
	})
	var units_before := {
		"e_probe": {
			"side": "enemy", "is_hero": false, "pos": Vector2i(0, 4),
			"hp": 30, "attack_pattern": "any", "rng": 2, "treasure_id": "",
			"transformed": false, "attacks_made": 0, "mark_turns": 1,
			"mark_target": "e_ally", "shielded": false, "thorns": 0,
		},
		"e_ally": {
			"side": "enemy", "is_hero": false, "pos": Vector2i(5, 4),
			"hp": 20, "shielded": true, "thorns": 0,
		},
	}
	var forced: Dictionary = RedirectScript.infer_forced_attack_visual(
		host, units_before, "e_probe", "e_ally", Vector2i(5, 4), {}
	)
	assert_true(not forced.is_empty(), "forced inference returns visual")
	assert_eq(int(forced.get("damage", -1)), 0, "shielded target hp unchanged -> damage 0")
	assert_eq(forced.get("shield_immune", []), ["e_ally"], "shielded target marked immune")
	assert_eq(int(forced.get("huoyan_bonus", -1)), 2, "huoyan mark bonus +2 on non-hero target")
	assert_true(bool(forced.get("ranged", false)), "ranged from attacker proxy rng 2")
	assert_eq(forced.get("target_cell"), Vector2i(5, 4), "target_cell passed through")
	# 缺省 target_cell 哨兵 → 回退目标 before 位置。
	var forced_pos: Dictionary = RedirectScript.infer_forced_attack_visual(
		host, units_before, "e_probe", "e_ally", Vector2i(-1, -1), {}
	)
	assert_eq(forced_pos.get("target_cell"), Vector2i(5, 4), "sentinel cell falls back to pos")
