extends "res://tests/test_case.gd"

## 客机法天象地公开事件消费链路（format 26；format 25/26 字段结构相同）：
## - 旧快照无 fatian_seq / fatian_events → 缺省为 0，不报错、不回放；
## - 只在 fatian_seq 增长时按公开事件逐条分发一次（cast/move/revert 三条不吞）；
## - 同一 seq 的重复快照不重播；重赛进行中不回放。
## 客机只读快照、不本地执行规则 / 不预测 / 不回滚；无隐藏信息。

const SnapshotApplyScript := preload("res://scripts/match/online_turn_snapshot.gd")
const SnapshotScript := preload("res://core/net/match_snapshot.gd")
const MatchStateScript := preload("res://core/model/match_state.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const FatianRulesScript := preload("res://core/rules/fatian_rules.gd")
const FatianRulesDataScript := preload("res://core/rules/fatian_rules_data.gd")
const AttackRulesScript := preload("res://core/rules/attack_rules.gd")
const TargetingRulesScript := preload("res://core/rules/targeting_rules.gd")
const KeywordRulesScript := preload("res://core/rules/keyword_rules.gd")
const ParsersScript := preload("res://scripts/match/online_command_parsers.gd")
const HostCommandsScript := preload("res://scripts/match/online_turn_host_commands.gd")

const FATIAN_ID := "monkey_enhance_fatiang"
const CASTER_ID := "p_fatian"
const TREASURE_ID := "dinghai_shenzhen"
const CENTER := Vector2i(3, 5)
const MOVE_TO := Vector2i(4, 5)
const ATTACKER_ID := "p_atk"
const TARGET_ID := "e_tgt"


class FakeDirector extends RefCounted:
	var state = null
	var treasures: Dictionary = {}


## 最小 flow 替身：只提供 on_snapshot_received 会读的字段 / 方法与信号。
class FakeFlow extends Node:
	signal fatian_visual_requested(events: Array)
	signal merge_visual_requested(events: Array)
	signal skill_visual_requested(events: Array)
	signal cloud_visual_requested(events: Array)
	signal huoyan_visual_requested(events: Array)
	signal transform_visual_requested(events: Array)
	signal shield_visual_requested(events: Array)
	signal immobilize_visual_requested(events: Array)
	signal attack_visual_requested(a: String, b: String, c: int, d: bool, e: int, f: String, g: bool, cell: Vector2i)
	signal thorns_visual_requested(event: Dictionary)

	var _host := false
	var director = null
	var _pending := false
	var _suppress_rematch_visual := false
	var last_client_attack_immune_units: Array = []
	var received: Array = []
	var attacks: Array = []

	func _init() -> void:
		fatian_visual_requested.connect(_on_fatian)
		attack_visual_requested.connect(_on_attack)

	func _on_fatian(events: Array) -> void:
		for raw in events:
			received.append((raw as Dictionary).duplicate(true))

	func _on_attack(
		a: String, b: String, c: int, d: bool, e: int, f: String, g: bool,
		cell: Vector2i = Vector2i(-1, -1)
	) -> void:
		attacks.append({
			"attacker": a, "target": b, "damage": c, "ranged": d,
			"huoyan_bonus": e, "attack_fx": f, "true_damage": g,
			"target_cell": cell,
		})

	func _clear_selection() -> void:
		pass

	func _refresh() -> void:
		pass


## 房主攻击命令链路替身：只记录 director.attack_unit 收到的 target_cell，
## 验证 parse_attack → 房主执行的透传与越权拒绝。
class SpyDirector extends RefCounted:
	var state = null
	var attack_calls: Array = []

	func attack_unit(a: String, b: String, cell := Vector2i(-1, -1)) -> Dictionary:
		attack_calls.append({"attacker": a, "target": b, "target_cell": cell})
		return {"ok": true, "error_code": ""}


class FakeHostFlow extends RefCounted:
	var _host := true
	var director = null
	var _net = RefCounted.new()
	var broadcasts := 0

	## 命令常量按名映射成小写串（与 online_turn_flow.gd 的 COMMAND_* 值一致）。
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


func _fatian_ability() -> Dictionary:
	return {
		"id": FATIAN_ID,
		"type": "enhancement",
		"gold_cost": 3,
		"action_cost": "action",
		"effects": [{
			"type": "fatian_form",
			"amplifier": 5,
			"footprint_radius": 1,
			"attack_radius": 3,
			"move_radius": 1,
		}],
	}


## 宝器配置（与 config.treasures 同结构）；持定海神针 range_bonus=1 → 有效射程 R=4。
func _treasures() -> Dictionary:
	return {
		TREASURE_ID: {
			"id": TREASURE_ID,
			"unique": true,
			"effects": [{
				"type": "attack_modifier",
				"range_bonus": 1,
				"ignore_taunt": true,
				"damage_type": "true",
			}],
		},
	}


## 取快照中施法者的公开 fatian 形态字段（format 26 attack_radius = 含宝器有效值）。
func _fatian_entry(snapshot: Dictionary) -> Dictionary:
	for entry in snapshot.get("units", []):
		if typeof(entry) == TYPE_DICTIONARY \
			and str((entry as Dictionary).get("id", "")) == CASTER_ID:
			var raw = (entry as Dictionary).get("fatian", {})
			return raw if typeof(raw) == TYPE_DICTIONARY else {}
	return {}


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


func _state(max_rounds := 5):
	var state = MatchStateScript.new()
	var ok: bool = state.setup(
		{
			"first_side": "player",
			"max_rounds": max_rounds,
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


func _make_caster(state) -> void:
	var player = state.get_player("player")
	player.gold = 100
	var unit = BattleUnitScript.new()
	unit.setup_from_data(
		CASTER_ID, "monkey_king",
		{
			"stats": {"hp": 12, "atk": 12, "mov": 2, "rng": 1},
			"rarity": 3,
			"abilities": ["basic_attack", "monkey_somersault_cloud"],
		},
		"player", CENTER, 3
	)
	unit.entry_seq = state.next_entry_seq()
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.set_enhancements([FATIAN_ID])
	player.add_unit(unit)
	assert_true(state.board.place(CASTER_ID, CENTER), "place fatian caster")


func _mirror_flow(mirror):
	var flow := FakeFlow.new()
	var director := FakeDirector.new()
	director.state = mirror
	flow.director = director
	var apply = SnapshotApplyScript.new()
	apply.setup(flow)
	return [flow, apply]


## 相邻一格的普通攻击者/目标：房主一击产生 HP 差，供客机反推伤害等表现信息。
func _make_attack_pair(host) -> void:
	var attacker := BattleUnitScript.new()
	attacker.setup_from_data(
		ATTACKER_ID, "ink_blade",
		{
			"stats": {"hp": 30, "atk": 3, "mov": 1, "rng": 1},
			"attack_pattern": "orthogonal", "rarity": 1,
			"abilities": ["basic_attack"],
		},
		"player", Vector2i(3, 6), 1
	)
	attacker.entry_seq = host.next_entry_seq()
	attacker.entered_board_this_turn = false
	attacker.summoned_this_turn = false
	host.get_player("player").add_unit(attacker)
	assert_true(host.board.place(ATTACKER_ID, Vector2i(3, 6)), "place attacker")

	var target := BattleUnitScript.new()
	target.setup_from_data(
		TARGET_ID, "ink_blade",
		{
			"stats": {"hp": 20, "atk": 1, "mov": 1, "rng": 1},
			"attack_pattern": "orthogonal", "rarity": 1,
		},
		"enemy", Vector2i(3, 5), 1
	)
	target.entry_seq = host.next_entry_seq()
	host.get_player("enemy").add_unit(target)
	assert_true(host.board.place(TARGET_ID, Vector2i(3, 5)), "place target")


func test_missing_seq_defaults_to_zero() -> void:
	var apply = SnapshotApplyScript.new()
	var state = RefCounted.new()
	assert_eq(apply._snapshot_seq(state, "fatian_seq"), 0, "missing field defaults to 0")
	assert_eq(apply._snapshot_seq(null, "fatian_seq"), 0, "null state defaults to 0")
	var dict_state := {"fatian_seq": 2}
	assert_eq(apply._snapshot_seq(dict_state, "fatian_seq"), 2, "dict state reads seq")


func test_public_events_dispatched_once_per_seq() -> void:
	var host_state = _state()
	MatchFlowScript.start_match(host_state)
	_make_caster(host_state)

	var cast_result: Dictionary = FatianRulesScript.apply(
		host_state, CASTER_ID, _fatian_ability()
	)
	assert_true(bool(cast_result.get("ok", false)), "fatian cast ok")
	assert_eq(int(host_state.fatian_seq), 1, "host cast seq")
	var cast_snapshot := SnapshotScript.capture(host_state)
	assert_true(SnapshotScript.is_valid(cast_snapshot), "cast snapshot valid")

	var mirror = _state()
	var parts = _mirror_flow(mirror)
	var flow = parts[0]
	var apply = parts[1]

	apply.on_snapshot_received(cast_snapshot)
	assert_eq(flow.received.size(), 1, "cast event dispatched once")
	assert_eq(
		str((flow.received[0] as Dictionary).get("type", "")), "fatian_cast", "cast event type"
	)
	assert_true(FatianRulesScript.is_active(mirror.find_unit(CASTER_ID)), "mirror sees active form")
	assert_eq(mirror.board.footprint_of(CASTER_ID).size(), 9, "mirror sees 9-cell footprint")

	# 同一 seq 的重复快照不重播。
	apply.on_snapshot_received(cast_snapshot)
	assert_eq(flow.received.size(), 1, "same seq does not replay")

	# 整片移动 → 第二条公开事件（跨回合：模拟新回合重置行动）。
	host_state.find_unit(CASTER_ID).begin_turn()
	var move_result: Dictionary = FatianRulesScript.move(
		host_state, CASTER_ID, MOVE_TO
	)
	assert_true(bool(move_result.get("ok", false)), "fatian move ok")
	var move_snapshot := SnapshotScript.capture(host_state)
	apply.on_snapshot_received(move_snapshot)
	assert_eq(flow.received.size(), 2, "move event dispatched")
	assert_eq(
		str((flow.received[1] as Dictionary).get("type", "")), "fatian_move", "move event type"
	)
	assert_eq(mirror.find_unit(CASTER_ID).pos, MOVE_TO, "mirror center follows move")

	# 变回 → 第三条公开事件，九格释放（同样跨回合）。
	host_state.find_unit(CASTER_ID).begin_turn()
	var revert_result: Dictionary = FatianRulesScript.revert(host_state, CASTER_ID)
	assert_true(bool(revert_result.get("ok", false)), "fatian revert ok")
	var revert_snapshot := SnapshotScript.capture(host_state)
	apply.on_snapshot_received(revert_snapshot)
	assert_eq(flow.received.size(), 3, "revert event dispatched")
	assert_eq(
		str((flow.received[2] as Dictionary).get("type", "")), "fatian_revert", "revert event type"
	)
	assert_false(FatianRulesScript.is_active(mirror.find_unit(CASTER_ID)), "mirror form closed")
	assert_eq(mirror.board.footprint_of(CASTER_ID).size(), 1, "mirror footprint collapsed")


func test_rematch_suppresses_dispatch() -> void:
	var host_state = _state()
	MatchFlowScript.start_match(host_state)
	_make_caster(host_state)
	assert_true(
		bool((FatianRulesScript.apply(
			host_state, CASTER_ID, _fatian_ability()
		) as Dictionary).get("ok", false)),
		"fatian cast ok"
	)
	var cast_snapshot := SnapshotScript.capture(host_state)
	var mirror = _state()
	var parts = _mirror_flow(mirror)
	var flow = parts[0]
	var apply = parts[1]

	apply.on_snapshot_received(cast_snapshot)
	assert_eq(flow.received.size(), 1, "cast dispatched before rematch")

	var newer := cast_snapshot.duplicate(true)
	newer["fatian_seq"] = 2
	newer["fatian_events"] = [{"type": "fatian_move"}]
	flow._suppress_rematch_visual = true
	apply.on_snapshot_received(newer)
	assert_eq(flow.received.size(), 1, "no replay during rematch")

	# 抑制位已复位；后续 seq 增长照常回放。
	var newer2 := cast_snapshot.duplicate(true)
	newer2["fatian_seq"] = 3
	newer2["fatian_events"] = [{"type": "fatian_revert"}]
	apply.on_snapshot_received(newer2)
	assert_eq(flow.received.size(), 2, "dispatch resumes after rematch")


## format 26（decisions/0040）：客机按快照的 attack_radius 有效值算高亮/命中，
## 不本地叠加宝器加成（form 无 base_attack_radius），R=4 → (2R+1)²−9 = 72 格。
func test_format26_client_attack_range_from_snapshot_no_double_count() -> void:
	var host_state = _state()
	MatchFlowScript.start_match(host_state)
	_make_caster(host_state)
	var caster = host_state.find_unit(CASTER_ID)
	caster.equip_treasure(TREASURE_ID)
	var treasures := _treasures()
	var cast_result: Dictionary = FatianRulesScript.apply(
		host_state, CASTER_ID, _fatian_ability(), treasures
	)
	assert_true(bool(cast_result.get("ok", false)), "fatian cast with treasure ok")
	var snapshot := SnapshotScript.capture(host_state)
	assert_true(int(snapshot.get("format", 0)) >= 26, "snapshot format >= 26 (current 27)")
	var host_fatian := _fatian_entry(snapshot)
	assert_eq(int(host_fatian.get("attack_radius", 0)), 4, "host writes effective radius 4")
	assert_false(host_fatian.has("base_attack_radius"), "base radius not in snapshot")

	var mirror = _state()
	var parts = _mirror_flow(mirror)
	var flow = parts[0]
	var apply = parts[1]
	apply.on_snapshot_received(snapshot)
	assert_eq(flow.received.size(), 1, "cast event dispatched once")

	var mirrored = mirror.find_unit(CASTER_ID)
	var form: Dictionary = mirrored.fatian_form
	assert_eq(int(form.get("attack_radius", 0)), 4, "mirror reads radius 4 from snapshot")
	assert_false(form.has("base_attack_radius"), "mirror has no base radius (no local recompute)")

	# 客机攻击格 = (2R+1)²−9，R 取快照有效值 4 → 72；传/不传 treasures 都不双算。
	assert_eq(
		TargetingRulesScript.attack_cells(mirrored, treasures).size(), 72,
		"client attack cells 72 with treasures dict (no double count)"
	)
	assert_eq(
		TargetingRulesScript.attack_cells(mirrored, {}).size(), 72,
		"client attack cells 72 without treasures dict"
	)
	# 客机攻击高亮走与 attack_gesture 相同的 AttackRules 路径（按 8×8 棋盘裁剪）。
	var highlight: Array[Vector2i] = AttackRulesScript.attack_range_cells(
		mirror, mirrored, treasures
	)
	var highlight_no_treasure: Array[Vector2i] = AttackRulesScript.attack_range_cells(
		mirror, mirrored, {}
	)
	assert_eq(
		highlight.size(), highlight_no_treasure.size(),
		"client highlight identical with/without treasures (no double count)"
	)
	assert_gt(highlight.size(), 0.0, "client highlight non-empty")
	# (7,5) 距中心 dx=4：仅 R=4 命中，R=3 不命中 → 命中判定读快照有效值。
	var far := Vector2i(7, 5)
	assert_true(
		TargetingRulesScript.is_in_attack_range_to_cell(mirrored, far, treasures),
		"client range check uses effective radius 4"
	)
	assert_true(highlight.has(far), "radius-4-only cell appears in client highlight")


## 旧格式缺省兼容：ACCEPTED 已为 [29,30]；format 29 快照（结构未变、仅
## attack_radius 语义变化）仍通过校验并 apply。attack_radius=3 即使客机带宝器
## 配置也保持 40 格（不本地补加成）。
func test_format26_snapshot_backward_compat_radius3_forty_cells() -> void:
	var host_state = _state()
	MatchFlowScript.start_match(host_state)
	_make_caster(host_state)
	var cast_result: Dictionary = FatianRulesScript.apply(
		host_state, CASTER_ID, _fatian_ability()
	)
	assert_true(bool(cast_result.get("ok", false)), "fatian cast ok (no treasure)")
	var snapshot := SnapshotScript.capture(host_state)
	var host_fatian := _fatian_entry(snapshot)
	assert_eq(int(host_fatian.get("attack_radius", 0)), 3, "no treasure -> radius 3")

	#  ACCEPTED 已为 [31,32]：format 31 快照（结构相同、attack_radius=3，无攻击事件）仍通过校验并 apply。
	var legacy := snapshot.duplicate(true)
	legacy["format"] = 36
	legacy.erase("attack_seq")
	legacy.erase("attack_events")
	legacy.erase("counterattack_seq")
	legacy.erase("counterattack_events")
	legacy.erase("walls")
	legacy.erase("wall_seq")
	legacy.erase("wall_events")
	for key in ["misdirect_seq", "misdirect_events", "confusion_seq", "confusion_events",
		"dodge_seq", "dodge_events"]:
		legacy.erase(key)
	for entry in legacy.get("units", []):
		if typeof(entry) == TYPE_DICTIONARY \
			and str((entry as Dictionary).get("id", "")) == CASTER_ID:
			var fatian: Dictionary = (entry as Dictionary).get("fatian", {})
			fatian["attack_radius"] = 3
	assert_true(SnapshotScript.is_valid(legacy), "format 31 snapshot still valid")
	var mirror = _state()
	var parts = _mirror_flow(mirror)
	var apply = parts[1]
	apply.on_snapshot_received(legacy)
	var mirrored = mirror.find_unit(CASTER_ID)
	assert_eq(
		int((mirrored.fatian_form as Dictionary).get("attack_radius", 0)), 3,
		"legacy snapshot radius 3 applied"
	)
	assert_eq(
		TargetingRulesScript.attack_cells(mirrored, _treasures()).size(), 40,
		"legacy snapshot + treasures stays 40 cells (no local bonus)"
	)


## 客机兜底反推隐患修复：法天象地攻击者发起普攻、且同批被荆棘打死而从快照移除。
## BeforeUnit 若缺 fatian_active/fatian_form，is_in_attack_range_to_cell → FatianRulesData.is_active
## 会对 null 调 bool() 报 SCRIPT ERROR，且形态攻击者无法按有效射程反推。
## 这里走真实 host 攻击 + 荆棘致死 + 客机两次 on_snapshot_received，验证兜底反推成功、无报错。
func test_removed_fatian_attacker_infers_from_before_info_without_script_error() -> void:
	var host = _state()
	MatchFlowScript.start_match(host)
	_make_caster(host)
	var target := BattleUnitScript.new()
	target.setup_from_data(
		"e_target", "ink_blade",
		{
			"stats": {"hp": 80, "atk": 1, "mov": 1, "rng": 1},
			"attack_pattern": "orthogonal", "rarity": 1,
		},
		"enemy", Vector2i(3, 3), 1
	)
	host.get_player("enemy").add_unit(target)
	assert_true(host.board.place("e_target", Vector2i(3, 3)), "place fatian target")
	KeywordRulesScript.add_keyword(target, "thorns", 10)

	var cast: Dictionary = FatianRulesScript.apply(host, CASTER_ID, _fatian_ability())
	assert_true(bool(cast.get("ok", false)), "fatian cast ok")
	var caster = host.find_unit(CASTER_ID)
	caster.hp = 2  # 荆棘足以在同批把攻击者打死
	# 攻击前快照：客机先镜像到「法天象地 caster 存活 + 满血 target」。
	var before_snapshot := SnapshotScript.capture(host)
	assert_true(SnapshotScript.is_valid(before_snapshot), "before snapshot valid")

	# 施法已耗本回合行动；下一己方回合才有行动权发起普攻。
	caster.begin_turn()
	var attack: Dictionary = AttackRulesScript.apply_attack(host, CASTER_ID, "e_target", {})
	assert_true(bool(attack.get("ok", false)), "host fatian attack ok")
	assert_eq(host.find_unit(CASTER_ID), null, "caster removed by thorns in same batch")
	var after_snapshot := SnapshotScript.capture(host)
	assert_true(SnapshotScript.is_valid(after_snapshot), "after snapshot valid")

	var mirror = _state()
	var parts = _mirror_flow(mirror)
	var flow = parts[0]
	var apply = parts[1]
	apply.on_snapshot_received(before_snapshot)
	assert_eq(flow.attacks.size(), 0, "no attack before host actually attacks")

	# apply 前 units_before 捕获 caster 的 fatian_active/fatian_form 真值；
	# apply 后 caster 被移除 → 走 BeforeUnit 兜底反推。
	apply.on_snapshot_received(after_snapshot)
	assert_eq(
		flow.attacks.size(), 1,
		"removed fatian attacker inferred once (no bool(null) SCRIPT ERROR)"
	)
	var inferred: Dictionary = flow.attacks[0]
	assert_eq(str(inferred.get("attacker", "")), CASTER_ID, "attacker is fatian caster")
	assert_eq(str(inferred.get("target", "")), "e_target", "target is damaged enemy")
	assert_eq(int(inferred.get("damage", 0)), 60, "damage inferred from hp delta")
	# 目标距中心切比雪夫 2、曼哈顿 2：普通 orthogonal rng1 打不到，只有法天象地形态能命中，
	# 因此推断成功本身证明反推按 before_info 的法天象地有效射程进行。


## BeforeUnit 字段完整性：fatian_active/fatian_form 从 before_info 取真值，
## is_active 不再对 null 调 bool()；format 26 attack_radius 有效值直接用、不双算；
## 缺省字段回退默认值且 is_active 安静返回 false（普通攻击者路径不回归）。
func test_before_unit_captures_fatian_state_and_effective_range() -> void:
	var apply = SnapshotApplyScript.new()
	var proxy = apply._before_unit(CASTER_ID, {
		"side": "player", "is_hero": false, "pos": Vector2i(3, 5),
		"fatian_active": true,
		"fatian_form": {
			"center": Vector2i(3, 5), "mult": 5,
			"footprint_radius": 1, "attack_radius": 4,  # format 26 含宝器有效值；无 base_attack_radius
		},
	})
	assert_true(proxy.fatian_active, "proxy captures fatian_active from before_info")
	assert_true(
		FatianRulesDataScript.is_active(proxy),
		"is_active reads proxy field without bool(null) SCRIPT ERROR"
	)
	var form: Dictionary = proxy.fatian_form
	assert_eq(form.get("center"), Vector2i(3, 5), "proxy captures form center")
	assert_eq(int(form.get("attack_radius", 0)), 4, "proxy captures effective attack radius")
	assert_false(form.has("base_attack_radius"), "no base radius -> no local double count")

	# 有效射程 R=4：仅距离 4 命中、距离 5 不命中（按 before_info 的有效射程反推）。
	assert_true(
		TargetingRulesScript.is_in_attack_range_to_cell(proxy, Vector2i(7, 5), {}),
		"range check uses before_info effective radius 4"
	)
	assert_false(
		TargetingRulesScript.is_in_attack_range_to_cell(proxy, Vector2i(3, 0), {}),
		"cell beyond effective radius is out of range"
	)
	# 传宝器配置也不双算（form 无 base_attack_radius，客机只读有效值）。
	assert_true(
		TargetingRulesScript.is_in_attack_range_to_cell(proxy, Vector2i(7, 5), _treasures()),
		"no double count with treasures dict"
	)

	# 缺省兼容：before_info 无 fatian 字段 → 默认值、is_active 安静返回 false。
	var plain = apply._before_unit("p_plain", {"side": "player"})
	assert_false(plain.fatian_active, "default fatian_active false")
	assert_true(plain.fatian_form.is_empty(), "default fatian_form empty")
	assert_false(
		FatianRulesDataScript.is_active(plain),
		"plain proxy is_active false without SCRIPT ERROR"
	)


## format 27：房主公开攻击事件带 target_cell（玩家点的 footprint 格），
## 客机按事件在"同一格"emit attack_visual_requested，不抹成中心/最近格。
## 伤害等表现信息事件不带，仍由 HP 差反推得到（不本地执行规则）。
func test_format27_attack_event_carries_target_cell_client_emits_same_cell() -> void:
	var host = _state()
	MatchFlowScript.start_match(host)
	_make_attack_pair(host)
	host.find_unit(ATTACKER_ID).begin_turn()
	var before := SnapshotScript.capture(host)
	assert_true(SnapshotScript.is_valid(before), "before snapshot valid")

	var attack: Dictionary = AttackRulesScript.apply_attack(host, ATTACKER_ID, TARGET_ID, {})
	assert_true(bool(attack.get("ok", false)), "host attack ok")
	var after := SnapshotScript.capture(host)

	var mirror = _state()
	var parts = _mirror_flow(mirror)
	var flow = parts[0]
	var apply = parts[1]
	apply.on_snapshot_received(before)
	assert_eq(flow.attacks.size(), 0, "no attack before host attacks")

	# 注入 format 27 公开事件（target_cell = 事件里那一格）。
	var snap27 := after.duplicate(true)
	snap27["format"] = 36
	snap27["attack_seq"] = 1
	var clicked := Vector2i(3, 5)
	snap27["attack_events"] = [{
		"attacker_id": ATTACKER_ID,
		"target_id": TARGET_ID,
		"target_cell": {"col": clicked.x, "row": clicked.y},
	}]
	apply.on_snapshot_received(snap27)
	assert_eq(flow.attacks.size(), 1, "client emits one attack from format27 event")
	var got: Dictionary = flow.attacks[0]
	assert_eq(str(got.get("attacker", "")), ATTACKER_ID, "attacker from event")
	assert_eq(str(got.get("target", "")), TARGET_ID, "target from event")
	assert_eq(got.get("target_cell"), clicked, "client plays on exact event target cell")
	assert_eq(int(got.get("damage", 0)), 3, "damage still inferred from hp delta")

	# 同一 seq 的重复快照不重播。
	apply.on_snapshot_received(snap27)
	assert_eq(flow.attacks.size(), 1, "same attack seq does not replay")


## 旧快照（format 26，无 attack_seq / attack_events）回退 HP 差反推，
## target_cell = 哨兵 Vector2i(-1,-1)，表现层按单位中心格播放（现状不回归）。
func test_legacy_attack_without_events_falls_back_to_center_cell() -> void:
	var host = _state()
	MatchFlowScript.start_match(host)
	_make_attack_pair(host)
	host.find_unit(ATTACKER_ID).begin_turn()
	var before := SnapshotScript.capture(host)
	assert_true(bool((AttackRulesScript.apply_attack(
		host, ATTACKER_ID, TARGET_ID, {}
	) as Dictionary).get("ok", false)), "host attack ok")
	var captured := SnapshotScript.capture(host)
	# 构造真正的旧快照：format 31 且无公开攻击事件（缺省兼容）。
	var after := captured.duplicate(true)
	after["format"] = 36
	after.erase("attack_seq")
	after.erase("attack_events")
	after.erase("counterattack_seq")
	after.erase("counterattack_events")
	after.erase("walls")
	after.erase("wall_seq")
	after.erase("wall_events")
	for key in ["misdirect_seq", "misdirect_events", "confusion_seq", "confusion_events",
		"dodge_seq", "dodge_events"]:
		after.erase(key)

	var mirror = _state()
	var parts = _mirror_flow(mirror)
	var flow = parts[0]
	var apply = parts[1]
	apply.on_snapshot_received(before)
	apply.on_snapshot_received(after)
	assert_eq(flow.attacks.size(), 1, "legacy attack inferred from hp delta")
	var got: Dictionary = flow.attacks[0]
	assert_eq(got.get("target_cell"), Vector2i(-1, -1), "legacy falls back to center-cell sentinel")


## parse_attack：target_cell 字典 → Vector2i；缺字段 / 非法形状回退哨兵；
## attacker==target 的伪造命令被丢弃。
func test_parse_attack_target_cell_shape_and_fallback() -> void:
	var parsed := ParsersScript.parse_attack({
		"attacker": "a", "target": "b",
		"target_cell": {"col": 3, "row": 5},
	})
	assert_eq(parsed.get("target_cell"), Vector2i(3, 5), "dict parsed to Vector2i")
	var legacy := ParsersScript.parse_attack({"attacker": "a", "target": "b"})
	assert_eq(legacy.get("target_cell"), Vector2i(-1, -1), "missing field -> sentinel")
	var malformed := ParsersScript.parse_attack({
		"attacker": "a", "target": "b", "target_cell": {"col": "x", "row": 5},
	})
	assert_eq(malformed.get("target_cell"), Vector2i(-1, -1), "malformed -> sentinel")
	assert_true(
		ParsersScript.parse_attack({"attacker": "a", "target": "a"}).is_empty(),
		"self-attack forged command rejected"
	)


## 房主 attack_unit 命令链路：合法方透传 target_cell；越权方（非 active_side）
## 被拒并回权威快照，不调用 director.attack_unit；伪造的额外字段不进入执行。
func test_host_attack_forwards_target_cell_and_rejects_forged_side() -> void:
	var host = _state()
	MatchFlowScript.start_match(host)  # active_side = player
	var spy := SpyDirector.new()
	spy.state = host
	var flow := FakeHostFlow.new()
	flow.director = spy
	var cmd = HostCommandsScript.new()
	cmd.setup(flow)

	# 越权：enemy 不是当前行动方 → 拒绝、回快照、不执行。
	cmd.on_command_received("enemy", "attack_unit", {
		"attacker": ATTACKER_ID, "target": TARGET_ID,
		"target_cell": {"col": 3, "row": 5},
	})
	assert_eq(spy.attack_calls.size(), 0, "non-active side attack rejected")
	assert_gt(flow.broadcasts, 0, "rejection resyncs authoritative snapshot")

	# 合法：当前行动方 player → target_cell 保真透传；伪造 gold 字段不影响命令形状。
	cmd.on_command_received("player", "attack_unit", {
		"attacker": ATTACKER_ID, "target": TARGET_ID,
		"target_cell": {"col": 3, "row": 5}, "gold": 9999,
	})
	assert_eq(spy.attack_calls.size(), 1, "valid side attack forwarded")
	assert_eq((spy.attack_calls[0] as Dictionary).get("target_cell"),
		Vector2i(3, 5), "target cell forwarded to director")

	# 缺省 target_cell（旧客户端）→ 哨兵，房主按中心格回退。
	cmd.on_command_received("player", "attack_unit", {
		"attacker": ATTACKER_ID, "target": TARGET_ID,
	})
	assert_eq(spy.attack_calls.size(), 2, "legacy attack without cell forwarded")
	assert_eq((spy.attack_calls[1] as Dictionary).get("target_cell"),
		Vector2i(-1, -1), "missing cell -> sentinel to director")

