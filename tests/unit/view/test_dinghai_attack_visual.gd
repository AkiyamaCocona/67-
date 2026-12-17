extends TestCase

## 客机攻击反推：持有定海神针的攻击者反推出公开 attack_fx=dinghai_strike，
## 即使射程 +1 后 ranged=true 也保留该表现 id；快照前记录可作兜底。

const MatchStateScript = preload("res://core/model/match_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const AttackRulesScript = preload("res://core/rules/attack_rules.gd")
const KeywordRulesScript = preload("res://core/rules/keyword_rules.gd")
const SnapshotScript := preload("res://scripts/match/online_turn_snapshot.gd")
const CombatVisualsScript := preload("res://scripts/main_combat_visuals.gd")

const TREASURE_ID := "dinghai_shenzhen"


class FakeDirector:
	var treasures: Dictionary = {}


class FakeFlow:
	var director = FakeDirector.new()


class FakeBoard:
	var holds: Array = []
	var attacks: Array = []

	func hold_unit(unit_id: String) -> void:
		holds.append(unit_id)

	func release_unit(_unit_id: String) -> void:
		pass

	func mark_hero_dying(_unit_id: String) -> bool:
		return false

	func unit_view(_unit_id: String):
		return null

	func play_attack(
		attacker_id: String,
		target_id: String,
		damage: int,
		ranged: bool,
		target_hp: int,
		bonus: int,
		true_damage: bool,
		attack_fx: String
	) -> float:
		attacks.append({
			"attacker": attacker_id,
			"target": target_id,
			"damage": damage,
			"ranged": ranged,
			"target_hp": target_hp,
			"bonus": bonus,
			"true_damage": true_damage,
			"attack_fx": attack_fx,
		})
		return 1.0


class FakeQueue:
	var entries: Array = []

	func enqueue(kind: String, play: Callable, estimate: float) -> void:
		entries.append({"kind": kind, "play": play, "estimate": estimate})

	func remaining_estimate() -> float:
		return 0.0


class FakeMain:
	var _board = FakeBoard.new()
	var _last_attack_duration := 0.0
	var canceled := 0
	var synced := 0

	func _cancel_result_wait() -> void:
		canceled += 1

	func _sync_all() -> void:
		synced += 1

	## 旧实现会从这里回查攻击者宝器；返回 null 证明 on_unit_attacked 不再回查。
	func _current_match_state():
		return null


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


func _visuals_for_test() -> Dictionary:
	var main = FakeMain.new()
	var visuals = CombatVisualsScript.new()
	visuals._m = main
	var queue = FakeQueue.new()
	visuals._queue = queue
	return {"main": main, "visuals": visuals, "queue": queue}


func test_attacker_killed_by_thorns_result_keeps_true_damage() -> void:
	var state = _state()
	var monkey = _add_unit(state, "player", "p_monkey", "monkey_king", _monkey_def(), Vector2i(3, 5))
	monkey.equip_treasure(TREASURE_ID)
	monkey.hp = 2
	var target = _add_unit(state, "enemy", "e_target", "ink_blade", _target_def(), Vector2i(3, 3))
	KeywordRulesScript.add_keyword(target, "thorns", 5)
	var result: Dictionary = AttackRulesScript.apply_attack(
		state, "p_monkey", "e_target", _treasures()
	)
	assert_true(bool(result.get("ok", false)), "attack ok")
	assert_true(bool(result.get("true_damage", false)), "true damage flag survives thorns death")
	assert_eq(int(result.get("damage_cut", -1)), 0, "no cut on true damage")
	assert_eq(int(result.get("damage", 0)), 3, "full ATK damage before attacker removal")
	assert_eq(state.find_unit("p_monkey"), null, "attacker removed by thorns death check")
	assert_eq(target.hp, 67, "target took full ATK 3")


func test_on_unit_attacked_uses_signal_payload_when_attacker_missing() -> void:
	var parts := _visuals_for_test()
	var main = parts["main"]
	var visuals = parts["visuals"]
	var queue = parts["queue"]
	visuals.on_unit_attacked(
		"gone_monkey", "e_target", 3, 6, true, 0, true, 0, "dinghai_strike"
	)
	assert_eq(queue.entries.size(), 1, "attack queued")
	assert_eq(main._board.holds, ["e_target"], "target held until hit frame")
	queue.entries[0]["play"].call()
	assert_eq(main._board.attacks.size(), 1, "queued play starts board attack")
	var attack: Dictionary = main._board.attacks[0]
	assert_true(bool(attack.get("true_damage", false)),
		"white true-damage flag comes from signal even if attacker left state")
	assert_eq(str(attack.get("attack_fx", "")), "dinghai_strike",
		"dinghai strike fx comes from signal even if attacker left state")
	assert_eq(int(attack.get("damage", 0)), 3, "damage forwarded")
	assert_eq(int(attack.get("target_hp", -1)), 6, "target hp forwarded")


func test_on_unit_attacked_without_treasure_keeps_plain_visual() -> void:
	var parts := _visuals_for_test()
	var main = parts["main"]
	var visuals = parts["visuals"]
	var queue = parts["queue"]
	visuals.on_unit_attacked("p_plain", "e_target", 1, 8, false, 0, false, 2, "")
	queue.entries[0]["play"].call()
	var attack: Dictionary = main._board.attacks[0]
	assert_false(bool(attack.get("true_damage", true)), "plain attack stays non-white")
	assert_eq(str(attack.get("attack_fx", "x")), "", "plain attack has no strike fx")


func test_on_client_attack_visual_keeps_fx_and_defaults_true_damage() -> void:
	var parts := _visuals_for_test()
	var main = parts["main"]
	var visuals = parts["visuals"]
	var queue = parts["queue"]
	visuals.on_client_attack_visual(
		"c_monkey", "e_target", 3, false, 0, "dinghai_strike"
	)
	queue.entries[0]["play"].call()
	var attack: Dictionary = main._board.attacks[0]
	assert_eq(str(attack.get("attack_fx", "")), "dinghai_strike",
		"client attack_fx argument is still forwarded")
	assert_false(bool(attack.get("true_damage", true)),
		"client true_damage fallback unchanged when state is unavailable")


func test_inferred_true_damage_flags_live_equipped_and_plain() -> void:
	assert_true(bool(_infer_with_treasure(true).get("true_damage", false)),
		"equipped dinghai infers true damage")
	var state = _state()
	var monkey = _add_unit(
		state, "player", "p_monkey", "monkey_king", _monkey_def(), Vector2i(3, 4)
	)
	var target = _add_unit(
		state, "enemy", "e_target", "ink_blade", _target_def(), Vector2i(3, 3)
	)
	monkey.has_acted_this_turn = true
	target.hp = 67
	var before := {
		"p_monkey": {
			"side": "player", "is_hero": false, "pos": Vector2i(3, 4), "hp": 3,
			"mark_target": "", "mark_turns": 0, "treasure_id": "",
			"attack_pattern": "forward_arc", "rng": 1, "transformed": false,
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
	assert_false(bool(inferred.get("true_damage", true)),
		"plain monkey attack is not true damage")


func test_inferred_true_damage_suspended_while_transformed() -> void:
	var state = _state()
	var monkey = _add_unit(
		state, "player", "p_monkey", "monkey_king", _monkey_def(), Vector2i(3, 5)
	)
	var target = _add_unit(
		state, "enemy", "e_target", "ink_blade", _target_def(), Vector2i(3, 4)
	)
	monkey.treasure_id = TREASURE_ID
	monkey.add_timed_effect("transform", "player", 2)
	monkey.has_acted_this_turn = true
	target.hp = 67
	var before := {
		"p_monkey": {
			"side": "player", "is_hero": false, "pos": Vector2i(3, 5), "hp": 3,
			"mark_target": "", "mark_turns": 0,
			"treasure_id": str(monkey.active_treasure_id()),
			"attack_pattern": "forward_arc", "rng": 1, "transformed": true,
		},
		"e_target": {
			"side": "enemy", "is_hero": false, "pos": Vector2i(3, 4), "hp": 70,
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
	assert_eq(str(inferred.get("attacker", "")), "p_monkey", "transformed attack inferred")
	assert_false(bool(inferred.get("true_damage", true)),
		"transform suspends true damage inference")
	assert_eq(str(inferred.get("attack_fx", "x")), "", "transform suspends strike fx")
	assert_false(snap._inferred_true_damage(monkey, "p_monkey", before, _treasures()),
		"transformed monkey is not true damage")


func test_removed_attacker_inference_uses_before_snapshot_for_true_damage() -> void:
	var state = _state()
	var target = _add_unit(
		state, "enemy", "e_target", "mu_nie", _target_def(), Vector2i(3, 3)
	)
	target.hp = 6
	var before := {
		"p_monkey": {
			"side": "player", "is_hero": false, "pos": Vector2i(3, 5), "hp": 1,
			"mark_target": "", "mark_turns": 0, "treasure_id": TREASURE_ID,
			"attack_pattern": "forward_arc", "rng": 1, "transformed": false,
		},
		"e_target": {
			"side": "enemy", "is_hero": false, "pos": Vector2i(3, 3), "hp": 9,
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
	assert_eq(str(inferred.get("attacker", "")), "p_monkey", "removed attacker inferred")
	assert_eq(int(inferred.get("damage", 0)), 3, "hp delta damage inferred")
	assert_true(bool(inferred.get("ranged", false)), "treasure range bonus applied")
	assert_eq(str(inferred.get("attack_fx", "")), "dinghai_strike",
		"removed attacker keeps strike fx")
	assert_true(bool(inferred.get("true_damage", false)),
		"removed attacker keeps true damage flag")


func test_inferred_true_damage_before_snapshot_fallback() -> void:
	var flow = FakeFlow.new()
	flow.director.treasures = _treasures()
	var snap = SnapshotScript.new()
	snap.setup(flow)
	assert_true(snap._inferred_true_damage(
		null, "p_monkey", {"p_monkey": {"treasure_id": TREASURE_ID}}, _treasures()
	), "before-state treasure still resolves true damage")
	assert_false(snap._inferred_true_damage(
		null, "p_monkey", {"p_monkey": {"treasure_id": ""}}, _treasures()
	), "no treasure anywhere -> not true damage")


func test_on_client_attack_visual_forwards_explicit_true_damage() -> void:
	var parts := _visuals_for_test()
	var main = parts["main"]
	var visuals = parts["visuals"]
	var queue = parts["queue"]
	visuals.on_client_attack_visual(
		"c_monkey", "e_target", 3, true, 0, "dinghai_strike", true
	)
	queue.entries[0]["play"].call()
	var attack: Dictionary = main._board.attacks[0]
	assert_true(bool(attack.get("true_damage", false)),
		"client true_damage signal payload is forwarded to the board")
	assert_eq(str(attack.get("attack_fx", "")), "dinghai_strike", "strike fx kept")


func _windfury_infer(
	attacks_before: int, attacks_after: int, acted_before: bool,
	target_before: int, target_after: int
) -> Dictionary:
	var state = _state()
	var monkey = _add_unit(
		state, "player", "p_monkey", "monkey_king", _monkey_def(), Vector2i(3, 5)
	)
	var target = _add_unit(
		state, "enemy", "e_target", "mu_nie", _target_def(), Vector2i(3, 3)
	)
	monkey.treasure_id = TREASURE_ID
	KeywordRulesScript.add_keyword(monkey, "windfury", 1)
	monkey.has_acted_this_turn = true
	monkey.attacks_made_this_turn = attacks_after
	target.hp = target_after
	var before := {
		"p_monkey": {
			"side": "player", "is_hero": false, "pos": Vector2i(3, 5), "hp": 3,
			"mark_target": "", "mark_turns": 0, "treasure_id": TREASURE_ID,
			"attack_pattern": "forward_arc", "rng": 1, "transformed": false,
			"attacks_made": attacks_before,
		},
		"e_target": {
			"side": "enemy", "is_hero": false, "pos": Vector2i(3, 3), "hp": target_before,
			"mark_target": "", "mark_turns": 0, "treasure_id": "",
			"attacks_made": 0,
		},
	}
	var flow = FakeFlow.new()
	flow.director.treasures = _treasures()
	var snap = SnapshotScript.new()
	snap.setup(flow)
	return snap._infer_attack_visual(
		state, before, {"p_monkey": acted_before, "e_target": false}
	)


func test_windfury_first_and_second_attacks_both_inferred() -> void:
	var first := _windfury_infer(0, 1, false, 9, 6)
	assert_eq(str(first.get("attacker", "")), "p_monkey", "first windfury attack inferred")
	assert_eq(int(first.get("damage", 0)), 3, "first attack damage from hp delta")
	assert_true(bool(first.get("true_damage", false)), "first attack infers true damage")
	assert_eq(str(first.get("attack_fx", "")), "dinghai_strike", "first attack keeps strike fx")
	var second := _windfury_infer(1, 2, true, 6, 3)
	assert_eq(str(second.get("attacker", "")), "p_monkey",
		"second windfury attack inferred even when acted_before is true")
	assert_eq(int(second.get("damage", 0)), 3, "second attack damage from hp delta")
	assert_true(bool(second.get("true_damage", false)), "second attack keeps true damage")
	assert_eq(str(second.get("attack_fx", "")), "dinghai_strike",
		"second attack keeps strike fx")


func test_no_new_attack_count_does_not_reinfer() -> void:
	var unchanged := _windfury_infer(1, 1, true, 9, 6)
	assert_true(unchanged.is_empty(),
		"attacks_made unchanged -> no duplicate attack visual")
	var moved := _windfury_infer(0, 0, false, 9, 6)
	assert_true(moved.is_empty(),
		"acted-only change with attacks_made unchanged is not an attack")


func test_removed_windfury_second_attacker_still_inferred() -> void:
	var state = _state()
	var target = _add_unit(
		state, "enemy", "e_target", "mu_nie", _target_def(), Vector2i(3, 3)
	)
	target.hp = 3
	var before := {
		"p_monkey": {
			"side": "player", "is_hero": false, "pos": Vector2i(3, 5), "hp": 1,
			"mark_target": "", "mark_turns": 0, "treasure_id": TREASURE_ID,
			"attack_pattern": "forward_arc", "rng": 1, "transformed": false,
			"attacks_made": 1,
		},
		"e_target": {
			"side": "enemy", "is_hero": false, "pos": Vector2i(3, 3), "hp": 6,
			"mark_target": "", "mark_turns": 0, "treasure_id": "",
			"attacks_made": 0,
		},
	}
	var flow = FakeFlow.new()
	flow.director.treasures = _treasures()
	var snap = SnapshotScript.new()
	snap.setup(flow)
	var inferred: Dictionary = snap._infer_attack_visual(
		state, before, {"p_monkey": true, "e_target": false}
	)
	assert_eq(str(inferred.get("attacker", "")), "p_monkey",
		"removed windfury second attacker inferred")
	assert_eq(int(inferred.get("damage", 0)), 3, "removed second attack hp delta")
	assert_true(bool(inferred.get("true_damage", false)),
		"removed second attacker keeps true damage")
	assert_eq(str(inferred.get("attack_fx", "")), "dinghai_strike",
		"removed second attacker keeps strike fx")
