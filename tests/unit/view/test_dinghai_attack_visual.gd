extends TestCase

## 客机攻击反推：持有定海神针的攻击者反推出公开 attack_fx=dinghai_strike，
## 即使射程 +1 后 ranged=true 也保留该表现 id；快照前记录可作兜底。

const MatchStateScript = preload("res://core/model/match_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const SnapshotScript := preload("res://scripts/match/online_turn_snapshot.gd")

const TREASURE_ID := "dinghai_shenzhen"


class FakeDirector:
	var treasures: Dictionary = {}


class FakeFlow:
	var director = FakeDirector.new()


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


func _monkey_def() -> Dictionary:
	return {
		"id": "monkey_king",
		"is_hero": false,
		"rarity": 1,
		"cost": 3,
		"attack_pattern": "forward_arc",
		"move_pattern": "airwalk",
		"abilities": ["basic_attack", "monkey_somersault_cloud"],
		"stats": {"hp": 3, "atk": 3, "mov": 2, "rng": 1},
	}


func _target_def() -> Dictionary:
	return {
		"id": "ink_blade",
		"is_hero": false,
		"rarity": 1,
		"cost": 3,
		"attack_pattern": "orthogonal",
		"move_pattern": "ground",
		"abilities": ["basic_attack"],
		"stats": {"hp": 70, "atk": 12, "mov": 1, "rng": 1},
	}


func _treasures() -> Dictionary:
	return {
		TREASURE_ID: {
			"id": TREASURE_ID,
			"type": "treasure",
			"name_key": "treasure.dinghai_shenzhen.name",
			"description_key": "treasure.dinghai_shenzhen.desc",
			"unique": true,
			"effects": [{
				"type": "attack_modifier",
				"range_bonus": 1,
				"ignore_taunt": true,
				"damage_type": "true",
			}],
			"visual": {"motif": "staff", "attack_fx": "dinghai_strike"},
		},
	}


func _state() -> Variant:
	var state = MatchStateScript.new()
	var ok: bool = state.setup(
		{
			"first_side": "player",
			"max_rounds": 30,
			"heroes": {"player": "h_p", "enemy": "h_e"},
			"star_scaling": {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]},
		},
		{"h_p": _hero_def(), "h_e": _hero_def()},
		{
			"cols": 8,
			"rows": 8,
			"deployment": {
				"player": {"rows": [6, 7]},
				"enemy": {"rows": [0, 1]},
			},
			"hero_start": {
				"player": {"col": 0, "row": 7},
				"enemy": {"col": 7, "row": 0},
			},
		}
	)
	assert_true(ok, "state setup")
	MatchFlowScript.start_match(state)
	return state


func _add_unit(state, side: String, unit_id: String, def_id: String, def_data: Dictionary, pos: Vector2i):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, def_id, def_data, side, pos, 1)
	assert_true(state.board.place(unit_id, pos), "place " + unit_id)
	state.get_player(side).add_unit(unit)
	return unit


func _infer_with_treasure(equipped: bool) -> Dictionary:
	var state = _state()
	var monkey = _add_unit(state, "player", "p_monkey", "monkey_king", _monkey_def(), Vector2i(3, 5))
	var target = _add_unit(state, "enemy", "e_target", "ink_blade", _target_def(), Vector2i(3, 3))
	if equipped:
		monkey.treasure_id = TREASURE_ID
	monkey.has_acted_this_turn = true
	target.hp = 67
	var before := {
		"p_monkey": {
			"side": "player", "is_hero": false, "pos": Vector2i(3, 5), "hp": 3,
			"mark_target": "", "mark_turns": 0,
			"treasure_id": TREASURE_ID if equipped else "",
		},
		"e_target": {
			"side": "enemy", "is_hero": false, "pos": Vector2i(3, 3), "hp": 70,
			"mark_target": "", "mark_turns": 0, "treasure_id": "",
		},
	}
	var acted_before := {"p_monkey": false, "e_target": false}
	var flow = FakeFlow.new()
	flow.director.treasures = _treasures()
	var snap = SnapshotScript.new()
	snap.setup(flow)
	return snap._infer_attack_visual(state, before, acted_before)


func test_inferred_treasure_attack_keeps_dinghai_strike_fx_and_ranged_flag() -> void:
	var inferred := _infer_with_treasure(true)
	assert_eq(str(inferred.get("attacker", "")), "p_monkey", "attacker inferred")
	assert_eq(str(inferred.get("target", "")), "e_target", "target inferred")
	assert_eq(int(inferred.get("damage", 0)), 3, "damage inferred from hp delta")
	assert_true(bool(inferred.get("ranged", false)), "range bonus makes attack ranged")
	assert_eq(str(inferred.get("attack_fx", "")), "dinghai_strike",
		"client infers dinghai strike visual from public treasure state")


func test_inferred_plain_attack_has_no_strike_fx() -> void:
	var state = _state()
	var monkey = _add_unit(state, "player", "p_monkey", "monkey_king", _monkey_def(), Vector2i(3, 4))
	var target = _add_unit(state, "enemy", "e_target", "ink_blade", _target_def(), Vector2i(3, 3))
	monkey.has_acted_this_turn = true
	target.hp = 67
	var before := {
		"p_monkey": {
			"side": "player", "is_hero": false, "pos": Vector2i(3, 4), "hp": 3,
			"mark_target": "", "mark_turns": 0, "treasure_id": "",
		},
		"e_target": {
			"side": "enemy", "is_hero": false, "pos": Vector2i(3, 3), "hp": 70,
			"mark_target": "", "mark_turns": 0, "treasure_id": "",
		},
	}
	var flow = FakeFlow.new()
	flow.director.treasures = _treasures()
	var snap = SnapshotScript.new()
	snap.setup(flow)
	var inferred: Dictionary = snap._infer_attack_visual(
		state, before, {"p_monkey": false, "e_target": false}
	)
	assert_eq(str(inferred.get("attacker", "")), "p_monkey", "plain attack inferred")
	assert_false(bool(inferred.get("ranged", true)), "plain monkey rng 1 is melee")
	assert_eq(str(inferred.get("attack_fx", "x")), "", "no treasure -> no strike fx")


func test_attack_fx_falls_back_to_before_snapshot_treasure() -> void:
	var flow = FakeFlow.new()
	flow.director.treasures = _treasures()
	var snap = SnapshotScript.new()
	snap.setup(flow)
	var before := {"p_monkey": {"treasure_id": TREASURE_ID}}
	assert_eq(snap._inferred_attack_fx(null, "p_monkey", before, _treasures()),
		"dinghai_strike", "before-state treasure still resolves fx")
	assert_eq(snap._inferred_attack_fx(null, "p_monkey", {"p_monkey": {"treasure_id": ""}}, _treasures()),
		"", "no treasure anywhere -> no fx")
