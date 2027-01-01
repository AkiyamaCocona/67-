extends "res://tests/test_case.gd"

## 客机 胖子 / 奶茶妹（format 35）公开信息消费链路 + 命令解析 / 转发：
## - capture→validate→apply 镜像 turn_start_seq/turn_start_events（13 字段 self_damage_gold）、
##   heal_seq/heal_events（11 字段 heal_unit）、players[].temp_turn_gold 与
##   units[].free_ability_used（属性 + meta 双写）；
## - 真实核心链路：胖子回合开始自伤 + 临时金币（含自伤致死仍给金币、死亡移除）→
##   奶茶妹「续杯」1★ 治疗友方非英雄 +5；end_turn 清临时金币；2★/3★ 英雄治疗与各种拒绝码；
## - 旧 format 34 缺字段 → 0 / [] / 0 / 清空 清残留；同快照重复 apply 幂等；新局空快照清空；
## - 负向校验：成对缺失 / seq != size / 上限 4096 / 逐字段类型范围枚举 cell / 未知字段容忍 /
##   temp_turn_gold 严格 int 0..999 / free_ability_used 键与值 / 未来 36 与旧 33 拒收；
## - parse_ability 允许 target == caster（自治疗）与友方 target；request_use_ability →
##   房主转发 → 失败 resync；客机只发命令 / 应用快照、不本地执行规则 / 不预测 / 不回滚。

const SnapshotScript := preload("res://core/net/match_snapshot.gd")
const FormatScript := preload("res://core/net/match_snapshot_format.gd")
const DanchaFormat := preload("res://core/net/match_snapshot_format_dancha.gd")
const MatchStateScript := preload("res://core/model/match_state.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const TurnStartRulesScript := preload("res://core/rules/turn_start_rules.gd")
const HealUnitRulesScript := preload("res://core/rules/heal_unit_rules.gd")
const ParsersScript := preload("res://scripts/match/online_command_parsers.gd")
const HostCommandsScript := preload("res://scripts/match/online_turn_host_commands.gd")
const RequestsScript := preload("res://scripts/match/online_turn_requests.gd")
const SnapshotApplyScript := preload("res://scripts/match/online_turn_snapshot.gd")

const PIECE_PANG_ZI := "pang_zi"
const PIECE_NCM := "nai_cha_mei"
const PIECE_ALLY := "ink_blade"
const ABILITY_PANG_ZI := "pang_zi_jianfei"
const ABILITY_NCM := "nai_cha_mei_xubei"
const TURN_START_EVENT_FIELDS := [
	"type", "side", "unit_id", "ability_id", "star", "hp_cost", "hp_before",
	"hp_after", "gold_gain", "gold_after", "temp_gold_after", "cell", "died",
]
const HEAL_EVENT_FIELDS := [
	"type", "caster_id", "ability_id", "target_id", "target_cell", "star",
	"hp_before", "hp_after", "max_hp", "healed", "target_is_hero",
]


class FakeNet:
	var sent: Array = []

	func send_match_command(command: String, payload: Dictionary = {}) -> bool:
		sent.append({"command": command, "payload": payload.duplicate(true)})
		return true


class FakeHud:
	var enabled := true
	var status := ""

	func set_enabled(value: bool) -> void:
		enabled = value

	func set_status(text: String) -> void:
		status = text


## 联机请求层的最小 flow 替身：_get 把 COMMAND_* 映射成小写命令名。
class FakeFlow extends RefCounted:
	var _host := false
	var _pending := false
	var _local_side := "enemy"
	var director = null
	var hud = FakeHud.new()
	var _net = FakeNet.new()
	var broadcasts := 0

	func _get(property: StringName):
		var name := String(property)
		if name.begins_with("COMMAND_"):
			return name.substr(8).to_lower()
		return null

	func _can_request(_command: String, _arg := -1) -> bool:
		return true

	func _clear_selection() -> void:
		pass

	func _broadcast_snapshot() -> void:
		broadcasts += 1

	func _refresh() -> void:
		pass


class SpyDirector extends RefCounted:
	var state = null
	var ability_calls: Array = []
	var use_ability_result: Dictionary = {"ok": true, "error_code": ""}

	func use_ability(
		caster: String, ability: String, target: String, cell := Vector2i(-1, -1)
	) -> Dictionary:
		ability_calls.append({
			"caster": caster, "ability": ability, "target": target, "target_cell": cell,
		})
		return use_ability_result


class FakeHostFlow extends RefCounted:
	var _host := true
	var director = null
	var _net = RefCounted.new()
	var broadcasts := 0
	var resyncs := 0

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


## 真实 flow 是 Node（挂在主场景下）：M1 宿主命令成功后补调 owner._sync_all() 用此替身。
class FakeNodeHostFlow extends Node:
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


## 主场景替身：只统计 _sync_all() 调用次数（真实 main.gd 有同名方法）。
class FakeHostMain extends Node:
	var sync_calls := 0

	func _sync_all() -> void:
		sync_calls += 1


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
	signal thorns_visual_requested(event: Dictionary)
	signal attack_visual_requested(
		attacker_id: String, target_id: String, damage: int, ranged: bool,
		huoyan_bonus: int, attack_fx: String, true_damage: bool, target_cell: Vector2i
	)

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
		emitted.append("refresh")
		if director != null and director.state != null:
			var state = director.state
			var ncm = state.find_unit("player_ncm")
			main_ref.log.append({
				"turn_start_seq": int(state.turn_start_seq),
				"turn_start_events": (state.turn_start_events as Array).size(),
				"heal_seq": int(state.heal_seq),
				"heal_events": (state.heal_events as Array).size(),
				"temp_gold": int(state.get_player("player").temp_turn_gold),
				"ncm_used": bool(ncm.has_free_ability_used(ABILITY_NCM)) if ncm != null else false,
			})


class FakeClientDirector extends RefCounted:
	var state = null
	var treasures: Dictionary = {}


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


func _pang_zi_ability() -> Dictionary:
	return {
		"id": ABILITY_PANG_ZI, "type": "passive", "trigger": "on_turn_start",
		"effects": [{
			"type": "self_damage_temp_gold",
			"hp_cost_by_star": {"1": 3, "2": 4, "3": 5},
			"gold_by_star": {"1": 1, "2": 2, "3": 3},
		}],
	}


func _ncm_ability() -> Dictionary:
	return {
		"id": ABILITY_NCM, "type": "active", "gold_cost": 0, "action_cost": "none",
		"target": {"selector": "ally_board_any", "pattern": "any", "range": 0, "global": true},
		"effects": [{
			"type": "heal_unit", "once_per_turn": true,
			"heal_by_star": {"1": 5, "2": 12, "3": 0},
			"full_heal_by_star": {"1": false, "2": false, "3": true},
			"hero_heal_by_star": {"1": 0, "2": 2, "3": 5},
			"allow_hero_by_star": {"1": false, "2": true, "3": true},
		}],
	}


func _abilities() -> Dictionary:
	return {ABILITY_PANG_ZI: _pang_zi_ability(), ABILITY_NCM: _ncm_ability()}


func _unit_def(abilities: Array, hp := 10, atk := 2, rarity := 1) -> Dictionary:
	return {
		"rarity": rarity,
		"stats": {"hp": hp, "atk": atk, "mov": 2, "rng": 2},
		"abilities": abilities,
	}


func _add_unit(
	state, unit_id: String, piece_id: String, data: Dictionary, side: String,
	cell: Vector2i, star := 1
):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, piece_id, data, side, cell, star)
	unit.entry_seq = state.next_entry_seq()
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.has_acted_this_turn = false
	state.get_player(side).add_unit(unit)
	assert_true(state.board.place(unit_id, cell), "place %s" % unit_id)
	return unit


func _add_pang_zi(state, unit_id: String, side: String, cell: Vector2i, star := 1, hp := -1):
	var unit = _add_unit(
		state, unit_id, PIECE_PANG_ZI,
		_unit_def(["basic_attack", ABILITY_PANG_ZI], 6, 2), side, cell, star
	)
	if hp >= 0:
		unit.hp = hp
	return unit


func _add_ncm(state, unit_id: String, side: String, cell: Vector2i, star := 1):
	return _add_unit(
		state, unit_id, PIECE_NCM,
		_unit_def(["basic_attack", ABILITY_NCM], 5, 2), side, cell, star
	)


func _add_ally(state, unit_id: String, side: String, cell: Vector2i, hp := 20, atk := 4):
	var unit = _add_unit(
		state, unit_id, PIECE_ALLY,
		_unit_def(["basic_attack"], hp, atk), side, cell, 1
	)
	return unit


## 真实核心链路：玩家回合开始（胖子自伤 + 临时金币）→ 奶茶妹 1★ 续杯治疗友方非英雄 +5。
func _host_seed_state():
	var state = _state()
	state.get_player("player").gold = 100
	_add_pang_zi(state, "player_pz", "player", Vector2i(2, 6), 1, 6)
	_add_ncm(state, "player_ncm", "player", Vector2i(1, 6), 1)
	var ally = _add_ally(state, "player_ally", "player", Vector2i(4, 6), 20, 4)
	ally.hp = 12
	MatchFlowScript.start_match(state, {}, _abilities())
	# 真实核心：1★ 续杯治疗友方非英雄 +5（12 → 17）。
	var heal_result: Dictionary = HealUnitRulesScript.apply(
		state, "player_ncm", "player_ally", _ncm_ability()
	)
	assert_true(bool(heal_result.get("ok", false)), "core heal apply ok")
	return state


func _seed_snapshot(state) -> Dictionary:
	# 核心事件额外字段不进公开快照（白名单捕获）。
	(state.turn_start_events[0] as Dictionary)["secret_extra"] = "drop"
	(state.heal_events[0] as Dictionary)["secret_extra"] = "drop"
	var snapshot := SnapshotScript.capture(state, "enemy")
	assert_eq(int(snapshot.get("format", 0)), 37, "format 35 snapshot")
	assert_true(SnapshotScript.is_valid(snapshot), "format 35 snapshot valid")
	return snapshot


func _unit_entry(snapshot: Dictionary, unit_id: String) -> Dictionary:
	for raw in snapshot.get("units", []):
		if typeof(raw) == TYPE_DICTIONARY and str((raw as Dictionary).get("id", "")) == unit_id:
			return raw
	return {}


func _make_client_flow(mirror) -> Array:
	var main := FakeMain.new()
	var flow := ClientFlow.new()
	flow.main_ref = main
	var director := FakeClientDirector.new()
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


## 1) capture→validate→apply：13 / 11 字段白名单、公开视角一致、镜像属性 + meta 双写。
func test_format35_turn_start_and_heal_events_roundtrip_public_fields_and_mirror() -> void:
	assert_eq(FormatScript.FORMAT_VERSION, 37, "FORMAT_VERSION is 37")
	assert_eq(FormatScript.ACCEPTED_FORMATS, [36, 37], "ACCEPTED_FORMATS is [36, 37]")
	assert_eq(DanchaFormat.TURN_START_EVENT_FIELDS.size(), 13, "13 turn_start fields")
	assert_eq(DanchaFormat.HEAL_EVENT_FIELDS.size(), 11, "11 heal fields")

	var state = _host_seed_state()
	var snapshot := _seed_snapshot(state)

	# 回合开始被动事件：恰好 13 字段、白名单捕获。
	assert_eq(int(snapshot.get("turn_start_seq", -1)), 1, "turn_start_seq == events size")
	assert_eq(snapshot.get("turn_start_seq"),
		(snapshot.get("turn_start_events", []) as Array).size(), "seq == events.size()")
	var turn_events: Array = snapshot.get("turn_start_events", [])
	assert_eq(turn_events.size(), 1, "one self_damage_gold event captured")
	var t0: Dictionary = turn_events[0]
	assert_eq(t0.size(), 13, "turn_start event exactly 13 public fields")
	for field in TURN_START_EVENT_FIELDS:
		assert_true(t0.has(field), "turn_start field %s present" % field)
	assert_false(t0.has("secret_extra"), "core extra field not captured")
	assert_eq(str(t0.get("type", "")), "self_damage_gold", "turn_start type")
	assert_eq(str(t0.get("side", "")), "player", "turn_start side")
	assert_eq(str(t0.get("unit_id", "")), "player_pz", "turn_start unit_id")
	assert_eq(str(t0.get("ability_id", "")), ABILITY_PANG_ZI, "turn_start ability_id")
	assert_eq(t0.get("star"), 1, "turn_start star strict int")
	assert_eq(t0.get("hp_cost"), 3, "turn_start hp_cost")
	assert_eq(t0.get("hp_before"), 6, "turn_start hp_before")
	assert_eq(t0.get("hp_after"), 3, "turn_start hp_after")
	assert_eq(t0.get("gold_gain"), 1, "turn_start gold_gain")
	assert_eq(t0.get("gold_after"), 101, "turn_start gold_after (100 + 1)")
	assert_eq(t0.get("temp_gold_after"), 1, "turn_start temp_gold_after")
	assert_eq(t0.get("cell", {}), {"col": 2, "row": 6}, "turn_start cell {col,row}")
	assert_eq(typeof(t0.get("died")), TYPE_BOOL, "turn_start died bool")
	assert_false(bool(t0.get("died", true)), "turn_start died false")

	# 主动治疗事件：恰好 11 字段。
	assert_eq(int(snapshot.get("heal_seq", -1)), 1, "heal_seq == events size")
	var heal_events: Array = snapshot.get("heal_events", [])
	assert_eq(heal_events.size(), 1, "one heal_unit event captured")
	var h0: Dictionary = heal_events[0]
	assert_eq(h0.size(), 11, "heal event exactly 11 public fields")
	for field in HEAL_EVENT_FIELDS:
		assert_true(h0.has(field), "heal field %s present" % field)
	assert_false(h0.has("secret_extra"), "heal core extra field not captured")
	assert_eq(str(h0.get("type", "")), "heal_unit", "heal type")
	assert_eq(str(h0.get("caster_id", "")), "player_ncm", "heal caster_id")
	assert_eq(str(h0.get("ability_id", "")), ABILITY_NCM, "heal ability_id")
	assert_eq(str(h0.get("target_id", "")), "player_ally", "heal target_id")
	assert_eq(h0.get("target_cell", {}), {"col": 4, "row": 6}, "heal target_cell")
	assert_eq(h0.get("star"), 1, "heal star")
	assert_eq(h0.get("hp_before"), 12, "heal hp_before")
	assert_eq(h0.get("hp_after"), 17, "heal hp_after")
	assert_eq(h0.get("max_hp"), 20, "heal max_hp")
	assert_eq(h0.get("healed"), 5, "heal healed")
	assert_eq(typeof(h0.get("target_is_hero")), TYPE_BOOL, "heal target_is_hero bool")
	assert_false(bool(h0.get("target_is_hero", true)), "heal target not hero")

	# players[].temp_turn_gold 与 units[].free_ability_used 公开。
	var players: Dictionary = snapshot.get("players", {})
	assert_eq((players["player"] as Dictionary).get("temp_turn_gold"), 1,
		"players.player.temp_turn_gold public")
	assert_eq(int((players["player"] as Dictionary).get("gold", 0)), 101,
		"gold includes temp gold")
	assert_eq((players["enemy"] as Dictionary).get("temp_turn_gold"), 0,
		"players.enemy.temp_turn_gold public")
	var ncm_info: Dictionary = _unit_entry(snapshot, "player_ncm")
	assert_eq(ncm_info.get("free_ability_used", {}), {ABILITY_NCM: true},
		"free_ability_used public on caster")
	assert_false(_unit_entry(snapshot, "player_pz").has("free_ability_used"),
		"empty free_ability_used not captured")

	# 公开视角一致 / 无新隐藏信息：池余量仍私有。
	var public_full := SnapshotScript.capture(state)
	assert_eq(public_full.get("turn_start_events"), turn_events, "both viewers see same turn_start events")
	assert_eq(public_full.get("heal_events"), heal_events, "both viewers see same heal events")
	assert_false(snapshot.has("shop_pool_remaining"), "online snapshot hides pool counts")

	# apply → 镜像（属性 + meta 双写、accessor 一致）。
	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply format 35 snapshot")
	assert_eq(mirror.turn_start_seq, 1, "mirror turn_start_seq property")
	assert_eq((mirror.turn_start_events as Array).size(), 1, "mirror turn_start_events property")
	assert_eq(int(mirror.get_meta("turn_start_seq", -1)), 1, "mirror turn_start_seq meta")
	assert_eq((mirror.get_meta("turn_start_events", []) as Array).size(), 1, "mirror meta events")
	assert_eq(DanchaFormat.turn_start_seq_of(mirror), 1, "turn_start seq accessor")
	assert_eq(DanchaFormat.turn_start_events_of(mirror).size(), 1, "turn_start events accessor")
	var mirrored_t: Dictionary = mirror.turn_start_events[0]
	assert_eq(mirrored_t.get("cell", {}), {"col": 2, "row": 6}, "mirror turn_start cell {col,row}")
	assert_eq(mirrored_t.get("hp_after"), 3, "mirror turn_start hp_after")
	assert_eq(mirror.heal_seq, 1, "mirror heal_seq property")
	assert_eq((mirror.heal_events as Array).size(), 1, "mirror heal_events property")
	assert_eq(int(mirror.get_meta("heal_seq", -1)), 1, "mirror heal_seq meta")
	assert_eq(DanchaFormat.heal_seq_of(mirror), 1, "heal seq accessor")
	assert_eq(DanchaFormat.heal_events_of(mirror).size(), 1, "heal events accessor")
	var mirrored_h: Dictionary = mirror.heal_events[0]
	assert_eq(mirrored_h.get("target_cell", {}), {"col": 4, "row": 6}, "mirror heal target_cell")
	assert_eq(mirrored_h.get("healed"), 5, "mirror heal healed")
	var mirror_player = mirror.get_player("player")
	assert_eq(int(mirror_player.temp_turn_gold), 1, "mirror player temp_turn_gold property")
	assert_eq(DanchaFormat.temp_turn_gold_of(mirror_player), 1, "temp_turn_gold accessor")
	assert_eq(int(mirror_player.get_meta("temp_turn_gold", -1)), 1, "temp_turn_gold meta")
	assert_eq(DanchaFormat.temp_turn_gold_of(mirror.get_player("enemy")), 0,
		"mirror enemy temp_turn_gold 0")
	var mirror_ncm = mirror.find_unit("player_ncm")
	assert_true(mirror_ncm.has_free_ability_used(ABILITY_NCM), "mirror caster free ability used")
	assert_eq(DanchaFormat.free_ability_used_of(mirror_ncm), {ABILITY_NCM: true},
		"free_ability_used accessor")
	assert_true(not mirror.find_unit("player_pz").has_free_ability_used(ABILITY_NCM),
		"other unit free_ability_used cleared")
	assert_eq(int(mirror.find_unit("player_ally").hp), 17, "mirror healed target hp restored")

	# 同快照重复 apply 幂等。
	assert_true(SnapshotScript.apply(snapshot, mirror), "re-apply same snapshot")
	assert_eq(mirror.turn_start_seq, 1, "idempotent turn_start seq")
	assert_eq((mirror.turn_start_events as Array).size(), 1, "idempotent turn_start events")
	assert_eq(mirror.heal_seq, 1, "idempotent heal seq")
	assert_eq((mirror.heal_events as Array).size(), 1, "idempotent heal events")

	# 未知额外字段容忍（前向兼容）。
	var with_extras := snapshot.duplicate(true)
	((with_extras["turn_start_events"] as Array)[0] as Dictionary)["future_field"] = 1
	((with_extras["heal_events"] as Array)[0] as Dictionary)["future_field"] = true
	((with_extras["players"] as Dictionary)["player"] as Dictionary)["future_field"] = 1
	((with_extras["units"] as Array)[0] as Dictionary)["future_field"] = 1
	assert_true(SnapshotScript.is_valid(with_extras), "unknown extra fields tolerated")


## 2) 真实核心：胖子回合开始自伤致死仍发金币（死亡移除、金币与事件仍在、不打断回合开始）；
##    end_turn 后临时金币清零；多只各自独立触发。
func test_format35_core_self_damage_death_still_grants_gold_and_clears_on_end_turn() -> void:
	var state = _state()
	var player = state.get_player("player")
	player.gold = 100
	_add_pang_zi(state, "p_pz_weak", "player", Vector2i(2, 6), 1, 3)  # hp 3 - cost 3 = 0 → died
	_add_pang_zi(state, "p_pz_ok", "player", Vector2i(3, 6), 1, 6)
	MatchFlowScript.start_match(state, {}, _abilities())
	# 两只胖子各触发一次：先弱后强（entry_seq 顺序），weak 致死后被 resolve_deaths 移除。
	assert_true(state.find_unit("p_pz_weak") == null, "died pang_zi removed")
	assert_true(state.find_unit("p_pz_ok") != null, "surviving pang_zi kept")
	assert_eq(int(player.gold), 102, "gold still granted on death (+1 +1)")
	assert_eq(int(player.temp_turn_gold), 2, "temp_turn_gold accumulated 2")
	assert_eq(int(state.turn_start_seq), 2, "turn_start_seq 2")
	var events: Array = state.turn_start_events
	assert_eq(events.size(), 2, "two turn_start events")
	var first: Dictionary = events[0]
	assert_eq(str(first.get("unit_id", "")), "p_pz_weak", "entry order event 0")
	assert_true(bool(first.get("died", false)), "event 0 died true")
	assert_eq(int(first.get("hp_after", 1)), 0, "event 0 hp_after 0")
	assert_eq(int(first.get("gold_after", 0)), 101, "event 0 gold_after 101")
	assert_eq(int(first.get("temp_gold_after", 0)), 1, "event 0 temp_gold_after 1")
	var second: Dictionary = events[1]
	assert_eq(str(second.get("unit_id", "")), "p_pz_ok", "entry order event 1")
	assert_false(bool(second.get("died", true)), "event 1 died false")
	assert_eq(int(second.get("hp_after", 0)), 3, "event 1 hp_after 3")
	assert_eq(int(second.get("gold_after", 0)), 102, "event 1 gold_after 102")
	assert_eq(int(second.get("temp_gold_after", 0)), 2, "event 1 temp_gold_after 2")

	var snapshot := SnapshotScript.capture(state, "enemy")
	assert_eq(int(snapshot.get("format", 0)), 37, "format 35")
	assert_true(SnapshotScript.is_valid(snapshot), "death event snapshot valid (hp_after <=0 allowed)")
	assert_eq(_unit_entry(snapshot, "p_pz_weak"), {}, "dead unit absent from snapshot")
	assert_eq((snapshot["players"]["player"] as Dictionary).get("gold"), 102,
		"snapshot gold includes temp")
	assert_eq((snapshot["players"]["player"] as Dictionary).get("temp_turn_gold"), 2,
		"snapshot temp_turn_gold 2")

	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply death snapshot")
	assert_eq((mirror.turn_start_events as Array).size(), 2, "mirror two events")
	assert_true(bool((mirror.turn_start_events[0] as Dictionary).get("died", false)),
		"mirror died true")
	assert_eq(int(mirror.turn_start_events[0].get("hp_after", 1)), 0, "mirror hp_after 0")
	assert_eq(int(mirror.get_player("player").temp_turn_gold), 2, "mirror temp_turn_gold 2")

	# end_turn：临时金币清零（gold 102 - 2 = 100），临时金币字段回 0。
	MatchFlowScript.end_turn(state, "player", {}, {}, _abilities())
	assert_eq(int(player.gold), 100, "end_turn clears temp gold back to 100")
	assert_eq(int(player.temp_turn_gold), 0, "temp_turn_gold reset 0")
	var after_end := SnapshotScript.capture(state, "enemy")
	assert_true(SnapshotScript.is_valid(after_end), "snapshot after end_turn valid")
	assert_eq((after_end["players"]["player"] as Dictionary).get("temp_turn_gold"), 0,
		"snapshot temp_turn_gold 0 after end_turn")
	assert_eq(int((after_end["players"]["player"] as Dictionary).get("gold", 0)), 100,
		"snapshot gold 100 after end_turn")
	assert_true(SnapshotScript.apply(after_end, mirror), "apply after end_turn snapshot")
	assert_eq(int(mirror.get_player("player").temp_turn_gold), 0, "mirror temp_turn_gold cleared")


## 3) 旧 format 34 缺字段 → 合法 + 清残留；新局空快照清空；旧 33 / 未来 37 拒收。
func test_format35_legacy_format34_defaults_and_clears_residue() -> void:
	var state = _host_seed_state()
	var snapshot := _seed_snapshot(state)
	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "seed mirror with format 35 fields")
	assert_eq(mirror.turn_start_seq, 1, "seeded turn_start seq")
	assert_eq(mirror.heal_seq, 1, "seeded heal seq")
	assert_eq(int(mirror.get_player("player").temp_turn_gold), 1, "seeded temp_turn_gold")
	assert_true(mirror.find_unit("player_ncm").has_free_ability_used(ABILITY_NCM),
		"seeded free_ability_used")

	# 旧 format 34 快照（缺 format 35 全部新字段）→ 合法 + 清残留。
	var legacy := snapshot.duplicate(true)
	legacy["format"] = 36
	for key in ["turn_start_seq", "turn_start_events", "heal_seq", "heal_events"]:
		legacy.erase(key)
	for side in ["player", "enemy"]:
		((legacy["players"] as Dictionary)[side] as Dictionary).erase("temp_turn_gold")
	for raw in legacy.get("units", []):
		if typeof(raw) == TYPE_DICTIONARY:
			(raw as Dictionary).erase("free_ability_used")
	assert_true(SnapshotScript.is_valid(legacy), "legacy format 34 (missing new fields) valid")
	assert_true(SnapshotScript.apply(legacy, mirror), "apply legacy format 34 snapshot")
	assert_eq(mirror.turn_start_seq, 0, "legacy clears stale turn_start seq")
	assert_eq((mirror.turn_start_events as Array).size(), 0, "legacy clears stale turn_start events")
	assert_eq(DanchaFormat.turn_start_seq_of(mirror), 0, "legacy clears turn_start accessor")
	assert_eq(int(mirror.get_meta("turn_start_seq", -1)), 0, "legacy clears turn_start meta seq")
	assert_eq(mirror.heal_seq, 0, "legacy clears stale heal seq")
	assert_eq((mirror.heal_events as Array).size(), 0, "legacy clears stale heal events")
	assert_eq(DanchaFormat.heal_seq_of(mirror), 0, "legacy clears heal accessor")
	assert_eq(int(mirror.get_meta("heal_seq", -1)), 0, "legacy clears heal meta seq")
	assert_eq(int(mirror.get_player("player").temp_turn_gold), 0, "legacy clears stale temp_turn_gold")
	assert_eq(int(mirror.get_player("enemy").temp_turn_gold), 0, "legacy clears enemy temp_turn_gold")
	assert_false(mirror.find_unit("player_ncm").has_free_ability_used(ABILITY_NCM),
		"legacy clears stale free_ability_used")
	assert_true(DanchaFormat.free_ability_used_of(mirror.find_unit("player_ncm")).is_empty(),
		"legacy free_ability_used accessor empty")

	# 单位仍存活但快照缺 free_ability_used（旧 34 / 清空）→ 清镜像残留。
	assert_true(SnapshotScript.apply(snapshot, mirror), "re-seed mirror unit used")
	assert_true(mirror.find_unit("player_ncm").has_free_ability_used(ABILITY_NCM),
		"re-seeded unit free_ability_used")
	var stripped_unit := snapshot.duplicate(true)
	stripped_unit["format"] = 36
	for raw in stripped_unit.get("units", []):
		if typeof(raw) == TYPE_DICTIONARY:
			(raw as Dictionary).erase("free_ability_used")
	assert_true(SnapshotScript.apply(stripped_unit, mirror), "apply snapshot without free_ability_used")
	assert_false(mirror.find_unit("player_ncm").has_free_ability_used(ABILITY_NCM),
		"missing free_ability_used clears mirror residue")

	# 新局 seq 归 0 / 事件空 / 临时金币 0 → 客机清空旧局残留（新局快照无旧单位）。
	var fresh = _state()
	MatchFlowScript.start_match(fresh, {}, _abilities())
	var fresh_snap := SnapshotScript.capture(fresh, "enemy")
	assert_true(SnapshotScript.apply(snapshot, mirror), "re-seed mirror")
	assert_true(SnapshotScript.apply(fresh_snap, mirror), "apply new game empty snapshot")
	assert_eq(mirror.turn_start_seq, 0, "new game resets turn_start seq")
	assert_eq((mirror.turn_start_events as Array).size(), 0, "new game clears turn_start events")
	assert_eq(mirror.heal_seq, 0, "new game resets heal seq")
	assert_eq((mirror.heal_events as Array).size(), 0, "new game clears heal events")
	assert_eq(int(mirror.get_player("player").temp_turn_gold), 0, "new game temp_turn_gold 0")
	assert_true(mirror.find_unit("player_ncm") == null, "new game removes old units")

	# 拒收格式：34 / 33（过旧）与 37（未来）都拒绝；35 / 36 接受。
	for bad_format in [35, 38]:
		var bad := snapshot.duplicate(true)
		bad["format"] = bad_format
		assert_false(SnapshotScript.is_valid(bad),
			"format %d rejected by ACCEPTED [36,37]" % bad_format)


## 4) 负向校验：成对 / seq / 上限 / 逐字段类型范围枚举 cell / temp_turn_gold / free_ability_used。
func test_format35_negative_validation() -> void:
	var state = _host_seed_state()
	var snapshot := _seed_snapshot(state)

	# 成对 / seq == size / 上限（turn_start + heal）。
	for pair in [["turn_start_seq", "turn_start_events"], ["heal_seq", "heal_events"]]:
		var missing_events := snapshot.duplicate(true)
		missing_events.erase(pair[1])
		assert_false(SnapshotScript.is_valid(missing_events), "seq without events rejected: %s" % pair[0])
		var missing_seq := snapshot.duplicate(true)
		missing_seq.erase(pair[0])
		assert_false(SnapshotScript.is_valid(missing_seq), "events without seq rejected: %s" % pair[1])
		var mismatch := snapshot.duplicate(true)
		mismatch[pair[0]] = int(mismatch[pair[0]]) + 1
		assert_false(SnapshotScript.is_valid(mismatch), "seq != events size rejected: %s" % pair[0])
		for bad_seq in [-1, 1.5, "1", true, null]:
			var bad := snapshot.duplicate(true)
			bad[pair[0]] = bad_seq
			assert_false(SnapshotScript.is_valid(bad),
				"invalid %s rejected: %s" % [pair[0], str(bad_seq)])
		var bad_events := snapshot.duplicate(true)
		bad_events[pair[1]] = "not_array"
		assert_false(SnapshotScript.is_valid(bad_events), "non-array events rejected: %s" % pair[1])
		var bad_entry := snapshot.duplicate(true)
		bad_entry[pair[1]] = ["event"]
		assert_false(SnapshotScript.is_valid(bad_entry), "non-dict event rejected: %s" % pair[1])

	# 上限 4096：4097 条拒绝（两组）。
	var too_many_turn := snapshot.duplicate(true)
	var repeated_turn: Array = []
	var one_turn: Dictionary = ((too_many_turn["turn_start_events"] as Array)[0] as Dictionary).duplicate(true)
	for i in 4097:
		repeated_turn.append(one_turn)
	too_many_turn["turn_start_events"] = repeated_turn
	too_many_turn["turn_start_seq"] = 4097
	assert_false(SnapshotScript.is_valid(too_many_turn), "turn_start events above 4096 rejected")
	var too_many_heal := snapshot.duplicate(true)
	var repeated_heal: Array = []
	var one_heal: Dictionary = ((too_many_heal["heal_events"] as Array)[0] as Dictionary).duplicate(true)
	for i in 4097:
		repeated_heal.append(one_heal)
	too_many_heal["heal_events"] = repeated_heal
	too_many_heal["heal_seq"] = 4097
	assert_false(SnapshotScript.is_valid(too_many_heal), "heal events above 4096 rejected")

	# turn_start 必填 13 字段缺一拒绝。
	for field in TURN_START_EVENT_FIELDS:
		var missing := snapshot.duplicate(true)
		((missing["turn_start_events"] as Array)[0] as Dictionary).erase(field)
		assert_false(SnapshotScript.is_valid(missing), "missing turn_start field rejected: %s" % field)

	# turn_start 字段负例：类型 / 枚举 / 范围 / cell / bool。
	var turn_cases: Array = [
		["type", "self_damage"], ["type", ""], ["type", 7],
		["side", "draw"], ["side", ""], ["side", 1],
		["unit_id", ""], ["unit_id", 7], ["unit_id", "u".repeat(65)],
		["ability_id", ""], ["ability_id", 7], ["ability_id", "a".repeat(65)],
		["star", 0], ["star", 4], ["star", 1.0], ["star", "1"], ["star", true], ["star", null],
		["hp_cost", 0], ["hp_cost", 100], ["hp_cost", 0.0], ["hp_cost", "3"], ["hp_cost", null],
		["hp_before", 0], ["hp_before", 1000000], ["hp_before", -1], ["hp_before", 6.0],
		["hp_after", -10000], ["hp_after", 1000000], ["hp_after", 3.0], ["hp_after", "3"],
		["gold_gain", 0], ["gold_gain", 100], ["gold_gain", true],
		["gold_after", -1], ["gold_after", 1.0], ["gold_after", "1"], ["gold_after", true],
		["temp_gold_after", -1], ["temp_gold_after", 1000], ["temp_gold_after", 1.0],
		["cell", {"col": 8, "row": 0}], ["cell", {"col": 0, "row": 8}],
		["cell", {"col": -1, "row": 0}], ["cell", {"col": 1.0, "row": 0}],
		["cell", {"col": "1", "row": 0}], ["cell", {"col": 1}], ["cell", {}],
		["cell", "cell"], ["cell", Vector2i(1, 1)],
		["died", 1], ["died", "yes"], ["died", null],
	]
	for item in turn_cases:
		var bad := snapshot.duplicate(true)
		((bad["turn_start_events"] as Array)[0] as Dictionary)[item[0]] = item[1]
		assert_false(SnapshotScript.is_valid(bad),
			"invalid turn_start %s rejected: %s" % [str(item[0]), str(item[1])])

	# 合法边界：star 2/3、hp_after 0 与 -98（自伤致死实际值）、temp_gold_after 0/999；
	# gold_after 只有下界 0、无上限（与 players[].gold 同口径：9999 / 10000 / 超大值均合法）。
	for ok_patch in [
		{"star": 2}, {"star": 3}, {"hp_after": 0}, {"hp_after": -98},
		{"hp_cost": 99}, {"hp_before": 1, "hp_after": 0},
		{"gold_after": 0}, {"gold_after": 9999}, {"gold_after": 10000},
		{"gold_after": 1234567890}, {"gold_after": 987654321012},
		{"temp_gold_after": 0}, {"temp_gold_after": 999},
	]:
		var ok := snapshot.duplicate(true)
		for key in ok_patch:
			((ok["turn_start_events"] as Array)[0] as Dictionary)[key] = ok_patch[key]
		assert_true(SnapshotScript.is_valid(ok), "turn_start boundary valid: %s" % str(ok_patch))

	# heal 必填 11 字段缺一拒绝。
	for field in HEAL_EVENT_FIELDS:
		var missing := snapshot.duplicate(true)
		((missing["heal_events"] as Array)[0] as Dictionary).erase(field)
		assert_false(SnapshotScript.is_valid(missing), "missing heal field rejected: %s" % field)

	var heal_cases: Array = [
		["type", "heal"], ["type", ""], ["type", 7],
		["caster_id", ""], ["caster_id", 7], ["caster_id", "c".repeat(65)],
		["ability_id", ""], ["ability_id", 7],
		["target_id", ""], ["target_id", null], ["target_id", "t".repeat(65)],
		["star", 0], ["star", 4], ["star", 1.0], ["star", "1"], ["star", true],
		["hp_before", -1], ["hp_before", 1000000], ["hp_before", 5.0], ["hp_before", "5"],
		["hp_after", -1], ["hp_after", 1000000], ["hp_after", null],
		["max_hp", -1], ["max_hp", 1000000],
		["healed", -1], ["healed", 1000000], ["healed", false],
		["target_cell", {"col": 8, "row": 0}], ["target_cell", {"col": 0, "row": -1}],
		["target_cell", {"col": 1.0, "row": 0}], ["target_cell", {"col": "1", "row": 0}],
		["target_cell", {"row": 1}], ["target_cell", "x"], ["target_cell", Vector2i(1, 1)],
		["target_is_hero", 1], ["target_is_hero", "yes"], ["target_is_hero", null],
	]
	for item in heal_cases:
		var bad := snapshot.duplicate(true)
		((bad["heal_events"] as Array)[0] as Dictionary)[item[0]] = item[1]
		assert_false(SnapshotScript.is_valid(bad),
			"invalid heal %s rejected: %s" % [str(item[0]), str(item[1])])

	# 合法边界：英雄治疗事件（target_is_hero true）。
	var hero_heal := snapshot.duplicate(true)
	((hero_heal["heal_events"] as Array)[0] as Dictionary)["target_is_hero"] = true
	assert_true(SnapshotScript.is_valid(hero_heal), "target_is_hero true valid")

	# players[].temp_turn_gold：严格 int 0..999；缺失兼容。
	for value in [0, 1, 999]:
		var ok_player := snapshot.duplicate(true)
		((ok_player["players"] as Dictionary)["player"] as Dictionary)["temp_turn_gold"] = value
		assert_true(SnapshotScript.is_valid(ok_player), "temp_turn_gold %d valid" % value)
	for bad_value in [-1, 1000, 1.0, "3", true, null]:
		var bad_player := snapshot.duplicate(true)
		((bad_player["players"] as Dictionary)["player"] as Dictionary)["temp_turn_gold"] = bad_value
		assert_false(SnapshotScript.is_valid(bad_player),
			"invalid temp_turn_gold rejected: %s" % str(bad_value))
	var no_temp := snapshot.duplicate(true)
	for side in ["player", "enemy"]:
		((no_temp["players"] as Dictionary)[side] as Dictionary).erase("temp_turn_gold")
	assert_true(SnapshotScript.is_valid(no_temp), "missing temp_turn_gold tolerated")

	# units[].free_ability_used：可选字典、<=16 项、键非空 <=64、值必须 true。
	var unit_index := -1
	for i in (snapshot.get("units", []) as Array).size():
		var raw = (snapshot.get("units", []) as Array)[i]
		if typeof(raw) == TYPE_DICTIONARY and str((raw as Dictionary).get("id", "")) == "player_ncm":
			unit_index = i
			break
	assert_true(unit_index >= 0, "ncm unit entry found")
	for ok_used in [{}, {ABILITY_NCM: true}, {"a": true, "b": true}]:
		var ok_unit := snapshot.duplicate(true)
		((ok_unit["units"] as Array)[unit_index] as Dictionary)["free_ability_used"] = ok_used
		assert_true(SnapshotScript.is_valid(ok_unit), "free_ability_used valid: %s" % str(ok_used))
	var many_used: Dictionary = {}
	for i in 17:
		many_used["ability_%d" % i] = true
	var used_bad_values: Array = [
		"not_dict", [], {ABILITY_NCM: false}, {ABILITY_NCM: 1}, {ABILITY_NCM: "true"},
		{ABILITY_NCM: null}, {"": true}, {"a".repeat(65): true}, {7: true}, many_used,
	]
	for bad_used in used_bad_values:
		var bad_unit := snapshot.duplicate(true)
		((bad_unit["units"] as Array)[unit_index] as Dictionary)["free_ability_used"] = bad_used
		assert_false(SnapshotScript.is_valid(bad_unit),
			"invalid free_ability_used rejected: %s" % str(bad_used))
	var no_used := snapshot.duplicate(true)
	((no_used["units"] as Array)[unit_index] as Dictionary).erase("free_ability_used")
	assert_true(SnapshotScript.is_valid(no_used), "missing free_ability_used tolerated")


## 5) 解析器 / 请求层 / 房主转发：parse_ability 允许自治疗与友方 target；
##    request_use_ability 载荷；房主层转发与失败 resync。
func test_format35_parse_and_request_ability_self_and_friendly_target() -> void:
	var parsed_self: Dictionary = ParsersScript.parse_ability({
		"caster": "e_ncm", "ability": ABILITY_NCM, "target": "e_ncm",
	})
	assert_false(parsed_self.is_empty(), "self target parsed")
	assert_eq(str(parsed_self.get("caster", "")), "e_ncm", "caster kept")
	assert_eq(str(parsed_self.get("ability", "")), ABILITY_NCM, "ability kept")
	assert_eq(str(parsed_self.get("target", "")), "e_ncm", "self target kept verbatim")
	assert_eq(parsed_self.get("target_cell"), Vector2i(-1, -1), "target_cell sentinel")
	var parsed_ally: Dictionary = ParsersScript.parse_ability({
		"caster": "e_ncm", "ability": ABILITY_NCM, "target": "e_ally",
		"gold": 9999, "heal": 999,
	})
	assert_eq(str(parsed_ally.get("target", "")), "e_ally", "friendly target kept")
	assert_eq(parsed_ally.keys().size(), 4, "forged extra fields dropped")
	assert_false(parsed_ally.has("gold"), "forged gold dropped")
	var parsed_blank: Dictionary = ParsersScript.parse_ability({
		"caster": "e_ncm", "ability": ABILITY_NCM, "target": "",
	})
	assert_eq(str(parsed_blank.get("target", "x")), "", "empty target allowed")
	assert_true(ParsersScript.parse_ability({"caster": "", "ability": ABILITY_NCM}).is_empty(),
		"empty caster rejected")
	assert_true(ParsersScript.parse_ability({"caster": "e_ncm", "ability": ""}).is_empty(),
		"empty ability rejected")
	assert_true(ParsersScript.parse_ability({
		"caster": "e_ncm", "ability": ABILITY_NCM, "target": "e_ally",
		"target_cell": {"col": "x", "row": 0},
	}).is_empty(), "malformed target_cell rejected")

	# 客机请求层：use_ability 命令携带友方目标 / 自身目标（无 target_cell）。
	var client_flow := FakeFlow.new()
	client_flow._host = false
	client_flow._local_side = "enemy"
	var requests = RequestsScript.new()
	requests.setup(client_flow)
	assert_true(requests.request_use_ability("e_ncm", ABILITY_NCM, "e_ally"),
		"client heal request (ally) ok")
	assert_eq(client_flow._net.sent.size(), 1, "one command sent")
	var first: Dictionary = client_flow._net.sent[0]
	assert_eq(str(first.get("command", "")), "use_ability", "command name")
	var payload: Dictionary = first.get("payload", {})
	assert_eq(str(payload.get("caster", "")), "e_ncm", "caster in payload")
	assert_eq(str(payload.get("ability", "")), ABILITY_NCM, "ability in payload")
	assert_eq(str(payload.get("target", "")), "e_ally", "friendly target in payload")
	assert_false(payload.has("target_cell"), "no target_cell for heal")
	client_flow._pending = false
	assert_true(requests.request_use_ability("e_ncm", ABILITY_NCM, "e_ncm"),
		"client heal request (self) ok")
	assert_eq(str((client_flow._net.sent[1].get("payload", {}) as Dictionary).get("target", "")),
		"e_ncm", "self target in payload")
	assert_false(requests.request_use_ability("", ABILITY_NCM, "e_ally"), "empty caster rejected")
	assert_false(requests.request_use_ability("e_ncm", "", "e_ally"), "empty ability rejected")

	# 房主请求层：直接转发 director（含自目标）；失败不广播。
	var host_flow := FakeFlow.new()
	host_flow._host = true
	host_flow._local_side = "player"
	var spy := SpyDirector.new()
	host_flow.director = spy
	var host_requests = RequestsScript.new()
	host_requests.setup(host_flow)
	assert_true(host_requests.request_use_ability("p_ncm", ABILITY_NCM, "p_ally"),
		"host heal request ok")
	assert_eq(spy.ability_calls.size(), 1, "director.use_ability called once")
	var call: Dictionary = spy.ability_calls[0]
	assert_eq(str(call.get("target", "x")), "p_ally", "friendly target forwarded")
	assert_eq(call.get("target_cell"), Vector2i(-1, -1), "sentinel cell forwarded")
	assert_eq(host_flow.broadcasts, 1, "host broadcasts after success")
	assert_true(host_flow._net.sent.is_empty(), "host does not send command")
	assert_true(host_requests.request_use_ability("p_ncm", ABILITY_NCM, "p_ncm"),
		"host self-heal request ok")
	assert_eq(str((spy.ability_calls[1] as Dictionary).get("target", "")), "p_ncm",
		"self target forwarded")
	spy.use_ability_result = {"ok": false, "error_code": "ERR_ABILITY_USED_THIS_TURN"}
	assert_false(host_requests.request_use_ability("p_ncm", ABILITY_NCM, "p_ally"),
		"failed heal returns false")
	assert_eq(host_flow.broadcasts, 2, "failed heal does not broadcast")

	# 房主命令分发：越权 / 合法自治疗与友方治疗 / 形状非法 / director 拒绝 → resync。
	var cmd_state = _state()
	MatchFlowScript.start_match(cmd_state, {}, _abilities())
	var cmd_flow := FakeHostFlow.new()
	var cmd_spy := SpyDirector.new()
	cmd_spy.state = cmd_state
	cmd_flow.director = cmd_spy
	var commands = HostCommandsScript.new()
	commands.setup(cmd_flow)
	commands.on_command_received("enemy", "use_ability", {
		"caster": "e_ncm", "ability": ABILITY_NCM, "target": "e_ally",
	})
	assert_eq(cmd_spy.ability_calls.size(), 0, "non-active side command not forwarded")
	assert_gt(cmd_flow.broadcasts, 0, "non-active side resyncs snapshot")
	var base := cmd_flow.broadcasts
	commands.on_command_received("player", "use_ability", {
		"caster": "p_ncm", "ability": ABILITY_NCM, "target": "p_ncm", "gold": 9999,
	})
	assert_eq(cmd_spy.ability_calls.size(), 1, "self-heal command forwarded")
	assert_eq(str((cmd_spy.ability_calls[0] as Dictionary).get("target", "")), "p_ncm",
		"self target forwarded to director")
	assert_eq(cmd_flow.broadcasts, base + 1, "success broadcasts snapshot")
	commands.on_command_received("player", "use_ability", {
		"caster": "p_ncm", "ability": ABILITY_NCM, "target": "p_ally",
	})
	assert_eq(cmd_spy.ability_calls.size(), 2, "friendly-heal command forwarded")
	assert_eq(str((cmd_spy.ability_calls[1] as Dictionary).get("target", "")), "p_ally",
		"friendly target forwarded to director")
	assert_eq(cmd_flow.broadcasts, base + 2, "friendly heal broadcasts")
	# 形状非法（缺 ability / 非法 target_cell）→ 不调用 director、resync。
	var before_parse := cmd_flow.broadcasts
	commands.on_command_received("player", "use_ability", {
		"caster": "p_ncm", "ability": "", "target": "p_ally",
	})
	commands.on_command_received("player", "use_ability", {
		"caster": "p_ncm", "ability": ABILITY_NCM, "target": "p_ally",
		"target_cell": {"col": "x", "row": 0},
	})
	assert_eq(cmd_spy.ability_calls.size(), 2, "malformed commands not forwarded")
	assert_eq(cmd_flow.broadcasts, before_parse + 2, "malformed commands resync")
	# director 拒绝（非法目标 / 已用 / 1★ 英雄）→ resync，不广播成功快照。
	cmd_spy.use_ability_result = {"ok": false, "error_code": HealUnitRulesScript.ERR_HERO_NOT_ALLOWED}
	var before_fail := cmd_flow.broadcasts
	commands.on_command_received("player", "use_ability", {
		"caster": "p_ncm", "ability": ABILITY_NCM, "target": "player_hero",
	})
	assert_eq(cmd_spy.ability_calls.size(), 3, "core failure still forwarded to director")
	assert_eq(cmd_flow.broadcasts, before_fail + 1, "core failure resyncs snapshot")


## 6) 真实核心 HealUnitRules：1★ 续杯成功 / 重复使用拒绝 / 1★ 英雄拒绝 / 敌方目标拒绝 /
##    2★ 英雄 +2 / 3★ 满血治疗；下个己方回合 start 重置 free_ability_used。
func test_format35_core_heal_rules_validation_and_turn_reset() -> void:
	var state = _state()
	state.get_player("player").gold = 100
	_add_ncm(state, "p_ncm1", "player", Vector2i(1, 6), 1)
	_add_ncm(state, "p_ncm2", "player", Vector2i(2, 6), 2)
	_add_ncm(state, "p_ncm3", "player", Vector2i(3, 6), 3)
	var ally = _add_ally(state, "p_ally", "player", Vector2i(4, 6), 20, 4)
	ally.hp = 12
	var hero = state.get_hero("player")
	hero.hp = 26
	_add_ally(state, "e_ally", "enemy", Vector2i(4, 1), 20, 4)
	MatchFlowScript.start_match(state, {}, _abilities())
	state.get_player("player").gold = 100

	# 1★ 对英雄 → ERR_HERO_NOT_ALLOWED 零副作用（不记事件、不标记已用；先于治疗友方测，caster 未用）。
	var hero_before := int(hero.hp)
	var vs_hero: Dictionary = HealUnitRulesScript.apply(state, "p_ncm1", "player_hero", _ncm_ability())
	assert_false(bool(vs_hero.get("ok", true)), "1★ heal hero rejected")
	assert_eq(str(vs_hero.get("error_code", "")), HealUnitRulesScript.ERR_HERO_NOT_ALLOWED,
		"1★ hero error code")
	assert_eq(int(state.heal_seq), 0, "1★ hero rejection no event")
	assert_eq(int(hero.hp), hero_before, "1★ hero rejection no hp change")
	assert_false(state.find_unit("p_ncm1").has_free_ability_used(ABILITY_NCM),
		"1★ hero rejection does not mark used")

	# 1★ 治疗友方非英雄 +5。
	var ok1: Dictionary = HealUnitRulesScript.apply(state, "p_ncm1", "p_ally", _ncm_ability())
	assert_true(bool(ok1.get("ok", false)), "1★ heal ally ok")
	assert_eq(int(ally.hp), 17, "ally 12 -> 17")
	assert_eq(int(state.heal_seq), 1, "heal_seq 1")
	var ncm1 = state.find_unit("p_ncm1")
	assert_true(ncm1.has_free_ability_used(ABILITY_NCM), "1★ caster marked used")
	assert_false(ncm1.has_acted_this_turn, "free ability does not consume action")

	# 同回合重复使用 → ERR_ABILITY_USED_THIS_TURN 零副作用。
	var again: Dictionary = HealUnitRulesScript.apply(state, "p_ncm1", "p_ally", _ncm_ability())
	assert_false(bool(again.get("ok", true)), "repeat heal rejected")
	assert_eq(str(again.get("error_code", "")), HealUnitRulesScript.ERR_ABILITY_USED_THIS_TURN,
		"repeat heal error code")
	assert_eq(int(state.heal_seq), 1, "repeat heal no event")
	assert_eq(int(ally.hp), 17, "repeat heal no hp change")

	# 敌方目标 → ERR_INVALID_TARGET（ncm2 未用，不误标记已用）。
	var vs_enemy: Dictionary = HealUnitRulesScript.apply(state, "p_ncm2", "e_ally", _ncm_ability())
	assert_false(bool(vs_enemy.get("ok", true)), "enemy target rejected")
	assert_eq(str(vs_enemy.get("error_code", "")), HealUnitRulesScript.ERR_INVALID_TARGET,
		"enemy target error code")
	assert_eq(int(state.heal_seq), 1, "enemy target rejection no event")
	assert_false(state.find_unit("p_ncm2").has_free_ability_used(ABILITY_NCM),
		"rejected cast does not mark used")

	# 2★ 治疗英雄 +2（26 → 28）。
	var ok2: Dictionary = HealUnitRulesScript.apply(state, "p_ncm2", "player_hero", _ncm_ability())
	assert_true(bool(ok2.get("ok", false)), "2★ heal hero ok")
	assert_eq(int(hero.hp), 28, "hero 26 -> 28 (+2)")
	assert_eq(int(state.heal_seq), 2, "heal_seq 2")
	var h2: Dictionary = state.heal_events[1]
	assert_true(bool(h2.get("target_is_hero", false)), "hero heal event target_is_hero true")
	assert_eq(int(h2.get("star", 0)), 2, "hero heal event star 2")
	assert_eq(int(h2.get("healed", 0)), 2, "hero heal event healed 2")

	# 3★ 非英雄满血治疗（ally 17 → 20，healed 3）。
	var ok3: Dictionary = HealUnitRulesScript.apply(state, "p_ncm3", "p_ally", _ncm_ability())
	assert_true(bool(ok3.get("ok", false)), "3★ full heal ally ok")
	assert_eq(int(ally.hp), 20, "ally 17 -> 20 full heal")
	assert_eq(int(state.heal_events[2].get("healed", 0)), 3, "3★ full heal healed 3")

	# 捕获校验：3 条 heal 事件、public 字段、valid。
	var snapshot := SnapshotScript.capture(state, "enemy")
	assert_eq(int(snapshot.get("format", 0)), 37, "format 35")
	assert_true(SnapshotScript.is_valid(snapshot), "heal snapshot valid")
	assert_eq(int(snapshot.get("heal_seq", -1)), 3, "heal_seq 3")
	var heal_events: Array = snapshot.get("heal_events", [])
	assert_eq(heal_events.size(), 3, "three heal events")
	assert_true(bool((heal_events[1] as Dictionary).get("target_is_hero", false)),
		"snapshot hero heal target_is_hero true")
	var units: Array = snapshot.get("units", [])
	var used_ids: Dictionary = {}
	for raw in units:
		var info: Dictionary = raw
		if info.has("free_ability_used"):
			for key in (info["free_ability_used"] as Dictionary):
				used_ids[str(key) + ":" + str(info.get("id", ""))] = true
	assert_true(used_ids.has(ABILITY_NCM + ":p_ncm1"), "snapshot ncm1 used")
	assert_true(used_ids.has(ABILITY_NCM + ":p_ncm2"), "snapshot ncm2 used")
	assert_true(used_ids.has(ABILITY_NCM + ":p_ncm3"), "snapshot ncm3 used")

	# 下个己方回合开始：free_ability_used 清空（可再次施放）。
	MatchFlowScript.end_turn(state, "player", {}, {}, _abilities())
	assert_eq(str(state.active_side), "enemy", "enemy turn after end_turn")
	MatchFlowScript.end_turn(state, "enemy", {}, {}, _abilities())
	assert_eq(str(state.active_side), "player", "player turn 2 begins")
	assert_false(state.find_unit("p_ncm1").has_free_ability_used(ABILITY_NCM),
		"begin_turn resets free_ability_used")
	assert_false(state.find_unit("p_ncm2").has_free_ability_used(ABILITY_NCM),
		"begin_turn resets ncm2 free_ability_used")
	var cast_again: Dictionary = HealUnitRulesScript.apply(state, "p_ncm1", "p_ally", _ncm_ability())
	assert_true(bool(cast_again.get("ok", false)), "can cast again next own turn")


## 7) 客机状态驱动：真实 online_turn_snapshot 应用后 _refresh() 时字段可读、无新 signal；
##    客机发送命令后本地镜像不预先改变（不本地执行 / 不预测）。
func test_format35_client_state_driven_refresh_and_no_local_execution() -> void:
	var host = _host_seed_state()
	var snapshot := _seed_snapshot(host)

	var mirror = _state()
	var parts := _make_client_flow(mirror)
	var main: FakeMain = parts[0]
	var flow: ClientFlow = parts[1]
	var apply = parts[2]
	apply.on_snapshot_received(snapshot)
	assert_eq(flow.emitted, ["refresh"], "client only refreshes (state-driven); no new signal")
	assert_eq(main.log.size(), 1, "refresh called once")
	var seen: Dictionary = main.log[0]
	assert_eq(int(seen["turn_start_seq"]), 1, "turn_start_seq visible at refresh")
	assert_eq(int(seen["turn_start_events"]), 1, "turn_start_events visible at refresh")
	assert_eq(int(seen["heal_seq"]), 1, "heal_seq visible at refresh")
	assert_eq(int(seen["heal_events"]), 1, "heal_events visible at refresh")
	assert_eq(int(seen["temp_gold"]), 1, "temp_turn_gold visible at refresh")
	assert_true(bool(seen["ncm_used"]), "free_ability_used visible at refresh")

	# 客机不本地预测：apply 前镜像状态不变；发送命令后镜像也不预改。
	var mirrored_before = _state()
	var flow2 := FakeFlow.new()
	flow2._host = false
	flow2._local_side = "enemy"
	flow2.director = SpyDirector.new()
	flow2.director.state = mirrored_before
	var requests = RequestsScript.new()
	requests.setup(flow2)
	assert_true(requests.request_use_ability("e_ncm", ABILITY_NCM, "e_ally"),
		"client sends heal request")
	assert_eq(int(mirrored_before.heal_seq), 0, "client mirror not executed locally")
	assert_eq((mirrored_before.heal_events as Array).size(), 0, "client no local heal events")
	assert_eq(int(mirrored_before.get_player("enemy").temp_turn_gold), 0,
		"client no local temp gold")

	# 同一快照重复投递不重复事件。
	apply.on_snapshot_received(snapshot)
	assert_eq(mirror.turn_start_seq, 1, "same snapshot replay keeps turn_start seq")
	assert_eq((mirror.turn_start_events as Array).size(), 1, "same snapshot replay keeps events")
	assert_eq(mirror.heal_seq, 1, "same snapshot replay keeps heal seq")
	assert_eq(flow.emitted, ["refresh", "refresh"], "still no presentation signal emitted")

	# 重赛首帧抑制：仍镜像状态（apply 不跳过），只抑制表现信号。
	var rematch := snapshot.duplicate(true)
	rematch["turn_start_seq"] = 0
	rematch["turn_start_events"] = []
	rematch["heal_seq"] = 0
	rematch["heal_events"] = []
	((rematch["players"] as Dictionary)["player"] as Dictionary)["temp_turn_gold"] = 0
	for raw in rematch.get("units", []):
		if typeof(raw) == TYPE_DICTIONARY:
			(raw as Dictionary).erase("free_ability_used")
	flow._suppress_rematch_visual = true
	apply.on_snapshot_received(rematch)
	assert_eq(mirror.turn_start_seq, 0, "rematch snapshot mirrors reset turn_start seq")
	assert_eq((mirror.turn_start_events as Array).size(), 0, "rematch clears events")
	assert_eq(mirror.heal_seq, 0, "rematch clears heal seq")
	assert_false(mirror.find_unit("player_ncm").has_free_ability_used(ABILITY_NCM),
		"rematch clears free_ability_used")
	assert_false(flow._suppress_rematch_visual, "suppress flag consumed once")
	assert_eq(flow.emitted, ["refresh", "refresh", "refresh"],
		"rematch first frame still refreshes mirror state; emits no presentation signal")
	_cleanup(main)


## 8) M1：房主收到客机 use_ability 成功（续杯 heal）后补调 owner._sync_all()（房主本地
##    表现状态刷新：治疗光环 / 绿字 / HP 视图）；失败（已用 / 非法目标 / 形状非法）不调用
##    只 resync；非 Node flow 替身（RefCounted）安全跳过。
func test_format35_host_use_ability_success_triggers_owner_sync_all_and_failure_resyncs() -> void:
	var cmd_state = _state()
	MatchFlowScript.start_match(cmd_state, {}, _abilities())
	var main := FakeHostMain.new()
	var spy := SpyDirector.new()
	spy.state = cmd_state
	var flow := FakeNodeHostFlow.new()
	flow.director = spy
	main.add_child(flow)
	var commands = HostCommandsScript.new()
	commands.setup(flow)

	# 成功（友方 target）：director 调用 1 次 → 广播快照 + owner._sync_all() 1 次。
	commands.on_command_received("player", "use_ability", {
		"caster": "p_ncm", "ability": ABILITY_NCM, "target": "p_ally",
	})
	assert_eq(spy.ability_calls.size(), 1, "heal command forwarded")
	assert_eq(main.sync_calls, 1, "host success triggers owner _sync_all once")
	assert_eq(flow.broadcasts, 1, "host success broadcasts snapshot")

	# 成功（target == caster 自治疗）：同样触发 _sync_all()。
	commands.on_command_received("player", "use_ability", {
		"caster": "p_ncm", "ability": ABILITY_NCM, "target": "p_ncm",
	})
	assert_eq(spy.ability_calls.size(), 2, "self-heal command forwarded")
	assert_eq(main.sync_calls, 2, "self-heal success triggers owner _sync_all")
	assert_eq(flow.broadcasts, 2, "self-heal success broadcasts")

	# 失败（同回合已用 ERR_ABILITY_USED_THIS_TURN）：不触发 _sync_all()，只 resync。
	spy.use_ability_result = {"ok": false, "error_code": "ERR_ABILITY_USED_THIS_TURN"}
	commands.on_command_received("player", "use_ability", {
		"caster": "p_ncm", "ability": ABILITY_NCM, "target": "p_ally",
	})
	assert_eq(spy.ability_calls.size(), 3, "repeat cast forwarded to director")
	assert_eq(main.sync_calls, 2, "failed heal does not trigger owner _sync_all")
	assert_eq(flow.broadcasts, 3, "failed heal resyncs snapshot")

	# 失败（1★ 英雄 ERR_HERO_NOT_ALLOWED）：不触发 _sync_all()，只 resync。
	spy.use_ability_result = {"ok": false, "error_code": "ERR_HERO_NOT_ALLOWED"}
	commands.on_command_received("player", "use_ability", {
		"caster": "p_ncm", "ability": ABILITY_NCM, "target": "player_hero",
	})
	assert_eq(spy.ability_calls.size(), 4, "invalid target forwarded to director")
	assert_eq(main.sync_calls, 2, "invalid target does not trigger owner _sync_all")
	assert_eq(flow.broadcasts, 4, "invalid target resyncs snapshot")

	# 形状非法（parse 拒绝）：不调用 director、不触发 _sync_all()，只 resync。
	commands.on_command_received("player", "use_ability", {
		"caster": "p_ncm", "ability": "", "target": "p_ally",
	})
	assert_eq(spy.ability_calls.size(), 4, "malformed command not forwarded")
	assert_eq(main.sync_calls, 2, "malformed command does not trigger owner _sync_all")
	assert_eq(flow.broadcasts, 5, "malformed command resyncs snapshot")

	# 非 Node flow 替身（既有 RefCounted FakeHostFlow）：成功后安全跳过 owner 调用、不报错。
	var ref_flow := FakeHostFlow.new()
	var ref_spy := SpyDirector.new()
	ref_spy.state = cmd_state
	ref_flow.director = ref_spy
	var ref_commands = HostCommandsScript.new()
	ref_commands.setup(ref_flow)
	ref_commands.on_command_received("player", "use_ability", {
		"caster": "p_ncm", "ability": ABILITY_NCM, "target": "p_ally",
	})
	assert_eq(ref_spy.ability_calls.size(), 1, "non-Node flow still forwards command")
	assert_eq(ref_flow.broadcasts, 1, "non-Node flow still broadcasts snapshot")
	main.free()
