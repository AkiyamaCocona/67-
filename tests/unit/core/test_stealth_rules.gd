extends "res://tests/test_case.gd"

## 隐身法：施放条件（回合/行动/金币/不可续放）、6 个半回合倒计与到期时点、
## 挡敌方指向不挡己方、普攻/筋斗云破隐、移动不破、三合保留剩余回合。

const MatchStateScript = preload("res://core/model/match_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const StealthRulesScript = preload("res://core/rules/stealth_rules.gd")
const AttackRulesScript = preload("res://core/rules/attack_rules.gd")
const AbilityRulesScript = preload("res://core/rules/ability_rules.gd")
const CloudRulesScript = preload("res://core/rules/cloud_rules.gd")
const MovementRulesScript = preload("res://core/rules/movement_rules.gd")
const MergeRulesScript = preload("res://core/rules/merge_rules.gd")

const STEALTH_ID := "monkey_enhance_yinshen"
const CLOUD_ID := "monkey_somersault_cloud"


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
		"abilities": ["basic_attack", CLOUD_ID],
		"stats": {"hp": 3, "atk": 3, "mov": 2, "rng": 1},
	}


func _stealth_ability() -> Dictionary:
	return {
		"id": STEALTH_ID,
		"type": "enhancement",
		"gold_cost": 1,
		"action_cost": "action",
		"effects": [{"type": "stealth", "duration_turns": 3}],
	}


func _enemy_ability() -> Dictionary:
	return {
		"id": "enemy_skill",
		"type": "active",
		"gold_cost": 0,
		"target": {"selector": "enemy_non_hero", "range": 3},
		"effects": [{"type": "damage", "flat": 1}],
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
	var player = state.get_player("player")
	player.gold = 100
	player.ensure_bench()
	return state


func _add_monkey(state, pos: Vector2i, star := 1, side := "player"):
	var player = state.get_player(side)
	player.ensure_bench()
	var unit = BattleUnitScript.new()
	unit.setup_from_data(
		"%s_monkey_king_%d" % [side, player.unit_serial + 1],
		"monkey_king",
		_monkey_def(),
		side,
		pos,
		star
	)
	player.unit_serial += 1
	assert_true(state.board.place(unit.battle_unit_id, pos), "place monkey")
	player.add_unit(unit)
	return unit


func test_cast_requires_turn_action_gold_and_no_recast() -> void:
	var state = _state()
	var monkey = _add_monkey(state, Vector2i(3, 5))
	var ability := _stealth_ability()
	assert_true(StealthRulesScript.can_cast(state, monkey, ability), "baseline castable")

	state.get_player("player").gold = 0
	assert_eq(StealthRulesScript.check(state, monkey, ability),
		StealthRulesScript.ERR_NOT_ENOUGH_GOLD, "needs 1 gold")
	state.get_player("player").gold = 100

	monkey.entered_board_this_turn = true
	assert_eq(StealthRulesScript.check(state, monkey, ability),
		StealthRulesScript.ERR_CANNOT_ACT, "summoning sick")
	monkey.entered_board_this_turn = false

	var result: Dictionary = StealthRulesScript.apply(state, monkey.battle_unit_id, ability)
	assert_true(bool(result.get("ok", false)), "apply ok")
	assert_eq(int(state.get_player("player").gold), 99, "1 gold spent")
	assert_true(monkey.has_acted_this_turn, "cast consumes the action")
	assert_true(monkey.is_stealthed(), "stealthed")
	assert_eq(monkey.active_stealth_turns(), 3, "3 full turns")
	assert_eq(monkey.stealth_remaining_turns(), 3, "shows 3 rounds")
	assert_eq(StealthRulesScript.check(state, monkey, ability),
		StealthRulesScript.ERR_ALREADY_STEALTHED, "no recast while stealthed")


func test_three_full_turns_expire_at_next_own_turn() -> void:
	var state = _state()
	var monkey = _add_monkey(state, Vector2i(3, 5))
	StealthRulesScript.apply(state, monkey.battle_unit_id, _stealth_ability())
	assert_eq(monkey.active_stealth_turns(), 3, "start")
	# 拥有者相对：只在自己的对手回合结束时扣 1。
	# 己方①结束(不扣) → 敌方①结束(2) → 己方②结束(不扣) → 敌方②结束(1)
	# → 己方③结束(不扣) → 敌方③结束(0，己方④开始前解除)。
	var expected := [3, 2, 2, 1, 1]
	for i in expected.size():
		MatchFlowScript.end_turn(state, str(state.active_side))
		assert_true(monkey.is_stealthed(), "still stealthed after end %d" % (i + 1))
		assert_eq(monkey.active_stealth_turns(), int(expected[i]), "countdown %d" % (i + 1))
	MatchFlowScript.end_turn(state, str(state.active_side))
	assert_false(monkey.is_stealthed(), "expired at the next own turn start")
	assert_eq(str(state.active_side), "player", "own turn started")


func test_blocks_enemy_targeting_but_not_own() -> void:
	var state = _state()
	var monkey = _add_monkey(state, Vector2i(3, 5))
	var enemy = _add_monkey(state, Vector2i(3, 4), 1, "enemy")
	StealthRulesScript.apply(state, monkey.battle_unit_id, _stealth_ability())

	assert_true(StealthRulesScript.blocks_targeting("enemy", monkey), "enemy blocked")
	assert_false(StealthRulesScript.blocks_targeting("player", monkey), "own side allowed")
	assert_false(StealthRulesScript.blocks_targeting("enemy", enemy), "unstealthed not blocked")

	assert_false(AttackRulesScript.can_attack(state, enemy, monkey), "enemy cannot attack")
	var targets: Dictionary = AttackRulesScript.attack_targets(state, enemy)
	assert_false(targets.values().has(monkey.battle_unit_id), "not in attack targets")

	# 敌方回合，英雄技能不能指向隐身猴哥。
	MatchFlowScript.end_turn(state, "player")
	assert_eq(str(state.active_side), "enemy", "enemy turn")
	var enemy_hero = state.get_hero("enemy")
	assert_false(
		AbilityRulesScript.can_target(state, enemy_hero, monkey, _enemy_ability()),
		"enemy ability cannot target stealthed monkey"
	)


func test_attack_breaks_stealth() -> void:
	var state = _state()
	var monkey = _add_monkey(state, Vector2i(3, 3))
	var enemy = _add_monkey(state, Vector2i(3, 2), 1, "enemy")
	StealthRulesScript.apply(state, monkey.battle_unit_id, _stealth_ability())
	# 施放已消耗行动；为单独验证破隐，先重置行动标记。
	monkey.has_acted_this_turn = false
	var result: Dictionary = AttackRulesScript.apply_attack(
		state, monkey.battle_unit_id, enemy.battle_unit_id
	)
	assert_true(bool(result.get("ok", false)), "attack ok despite stealth")
	assert_false(monkey.is_stealthed(), "attack breaks stealth")


func test_cloud_breaks_stealth_and_move_does_not() -> void:
	var state = _state()
	var monkey = _add_monkey(state, Vector2i(3, 5))
	StealthRulesScript.apply(state, monkey.battle_unit_id, _stealth_ability())
	monkey.has_acted_this_turn = false

	assert_true(
		MovementRulesScript.move_unit(state.board, monkey, Vector2i(3, 4)),
		"move ok"
	)
	monkey.pos = Vector2i(3, 4)
	assert_true(monkey.is_stealthed(), "moving does not break stealth")

	monkey.pos = Vector2i(3, 0)
	state.board.move(Vector2i(3, 4), Vector2i(3, 0))
	var cloud := {
		"id": CLOUD_ID,
		"type": "active",
		"action_cost": "none",
		"gold_cost": 0,
		"effects": [{"type": "cloud_move", "grant_enhancement": false}],
	}
	var result: Dictionary = CloudRulesScript.apply(
		state, monkey.battle_unit_id, Vector2i(3, 7), cloud
	)
	assert_true(bool(result.get("ok", false)), "cloud ok despite stealth")
	assert_false(monkey.is_stealthed(), "cloud breaks stealth")


func _deploy_stealth_ability() -> Dictionary:
	return {
		"id": "ink_veil",
		"type": "passive",
		"trigger": "on_deploy",
		"effects": [{"type": "stealth", "duration_turns": 1}],
	}


func test_on_deploy_stealth_lasts_one_own_and_one_enemy_turn() -> void:
	var state = _state()
	var monkey = _add_monkey(state, Vector2i(3, 5))
	monkey.abilities.append("ink_veil")
	var applied: Dictionary = StealthRulesScript.apply_on_deploy(
		monkey, {"ink_veil": _deploy_stealth_ability()}
	)
	assert_true(bool(applied.get("triggered", false)), "on deploy triggered")
	assert_eq(int(applied.get("stealth_turns", 0)), 1, "1 full turn")
	assert_eq(monkey.active_stealth_turns(), 1, "1 full turn active")
	MatchFlowScript.end_turn(state, "player")
	assert_eq(monkey.active_stealth_turns(), 1, "own turn end does not tick")
	MatchFlowScript.end_turn(state, "enemy")
	assert_false(monkey.is_stealthed(), "expired at next own turn")


func test_on_deploy_does_not_shorten_longer_stealth() -> void:
	var state = _state()
	var monkey = _add_monkey(state, Vector2i(3, 5))
	monkey.abilities.append("ink_veil")
	monkey.begin_stealth(5)
	StealthRulesScript.apply_on_deploy(monkey, {"ink_veil": _deploy_stealth_ability()})
	assert_eq(monkey.active_stealth_turns(), 5, "longer stealth kept")


func test_merge_keeps_max_remaining() -> void:
	var state = _state()
	var pieces := {"monkey_king": _monkey_def()}
	var a = _add_monkey(state, Vector2i(3, 4))
	var b = _add_monkey(state, Vector2i(4, 4))
	var c = _add_monkey(state, Vector2i(5, 4))
	a.begin_stealth(5)
	b.begin_stealth(3)
	var result: Dictionary = MergeRulesScript.try_merge(state, "player", "monkey_king", 1, pieces)
	assert_true(bool(result.get("ok", false)), "merge ok")
	var merges: Array = result.get("merges", [])
	assert_eq(merges.size(), 1, "one merge")
	assert_eq(int((merges[0] as Dictionary).get("stealth", 0)), 5, "max remaining kept")
	var bench_index := int((merges[0] as Dictionary).get("index", -1))
	assert_eq(state.get_player("player").bench_stealth(bench_index), 5, "stored on bench")
	assert_false(c.is_stealthed(), "third copy had none")
