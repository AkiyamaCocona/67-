extends "res://tests/test_case.gd"

## 火眼金睛：被动 true sight、主动标记、显形、+2/消耗、3 回合到期、
## 重复标记、英雄不加伤、多猴独立、召唤失调可用。

const MatchStateScript = preload("res://core/model/match_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const HuoyanRulesScript = preload("res://core/rules/huoyan_rules.gd")
const EnhancementRulesScript = preload("res://core/rules/enhancement_rules.gd")
const AttackRulesScript = preload("res://core/rules/attack_rules.gd")
const AbilityRulesScript = preload("res://core/rules/ability_rules.gd")

const HUOYAN_ID := "monkey_enhance_huoyan"


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"attack_pattern": "any",
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


func _unit_def() -> Dictionary:
	return {
		"is_hero": false,
		"rarity": 1,
		"attack_pattern": "any",
		"move_pattern": "orthogonal",
		"stats": {"hp": 10, "atk": 3, "mov": 2, "rng": 1},
	}


func _ability() -> Dictionary:
	return {
		"id": HUOYAN_ID,
		"type": "enhancement",
		"gold_cost": 1,
		"action_cost": "none",
		"effects": [
			{"type": "truesight"},
			{
				"type": "mark",
				"bonus_damage": 2,
				"duration_turns": 3,
				"reveal_stealth": true,
				"bonus_excludes_hero": true,
			},
		],
	}


func _state():
	var state = MatchStateScript.new()
	var ok: bool = state.setup(
		{
			"first_side": "player",
			"max_rounds": 30,
			"heroes": {"player": "h_p", "enemy": "h_e"},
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
	state.get_player("player").gold = 100
	return state


func _add_unit(state, side: String, unit_id: String, pos: Vector2i, stealth := 0):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, "test_piece", _unit_def(), side, pos)
	if stealth > 0:
		unit.begin_stealth(stealth)
	state.get_player(side).add_unit(unit)
	state.board.place(unit_id, pos)
	return unit


func _add_truesight(unit) -> void:
	unit.set_enhancements([HUOYAN_ID])
	EnhancementRulesScript.apply_traits(unit, [HUOYAN_ID], {HUOYAN_ID: _ability()})


func test_mark_data_and_truesight_trait() -> void:
	var ability := _ability()
	assert_true(HuoyanRulesScript.is_mark_ability(ability), "mark ability detected")
	assert_eq(HuoyanRulesScript.turns_for(ability), 3, "3 full turns")
	assert_eq(HuoyanRulesScript.bonus_damage_for(ability), 2, "bonus +2")
	var unit = BattleUnitScript.new()
	unit.setup_from_data("u1", "test_piece", _unit_def(), "player", Vector2i(0, 0))
	EnhancementRulesScript.apply_traits(unit, [HUOYAN_ID], {HUOYAN_ID: ability})
	assert_true(unit.has_trait(EnhancementRulesScript.TRUESIGHT), "trait applied")


func test_truesight_allows_direct_targeting_of_stealth() -> void:
	var state = _state()
	var monkey = _add_unit(state, "player", "p_monkey", Vector2i(3, 5))
	var enemy = _add_unit(state, "enemy", "e_stealth", Vector2i(3, 4), 6)
	assert_false(AttackRulesScript.can_attack(state, monkey, enemy), "no truesight = blocked")
	_add_truesight(monkey)
	assert_true(AttackRulesScript.can_attack(state, monkey, enemy), "truesight = attack allowed")
	assert_true(
		AttackRulesScript.attack_targets(state, monkey).values().has("e_stealth"),
		"stealthed enemy appears in attack targets"
	)
	var ability := {
		"id": "enemy_skill",
		"type": "active",
		"target": {"selector": "enemy_non_hero", "range": 3},
		"effects": [{"type": "damage", "flat": 1}],
	}
	assert_true(
		AbilityRulesScript.can_target(state, monkey, enemy, ability),
		"truesight allows direct skill targeting"
	)
	assert_true(enemy.is_stealthed(), "passive does not remove stealth")


func test_cast_mark_costs_gold_once_and_clears_stealth() -> void:
	var state = _state()
	var monkey = _add_unit(state, "player", "p_monkey", Vector2i(3, 5))
	_add_truesight(monkey)
	var enemy = _add_unit(state, "enemy", "e_stealth", Vector2i(3, 4), 6)
	var ability := _ability()
	var gold_before: int = state.get_player("player").gold

	state.get_player("player").gold = 0
	assert_eq(
		HuoyanRulesScript.check_caster(state, monkey, ability),
		HuoyanRulesScript.ERR_NOT_ENOUGH_GOLD,
		"needs 1 gold"
	)
	state.get_player("player").gold = gold_before

	monkey.entered_board_this_turn = true
	assert_eq(
		HuoyanRulesScript.check_caster(state, monkey, ability), "",
		"summoning sickness does not block free skill"
	)
	monkey.entered_board_this_turn = false

	var result: Dictionary = HuoyanRulesScript.apply(
		state, "p_monkey", "e_stealth", ability
	)
	assert_true(bool(result.get("ok", false)), "mark applied")
	assert_eq(int(state.get_player("player").gold), gold_before - 1, "1 gold spent")
	assert_false(monkey.has_acted_this_turn, "mark does not consume action")
	assert_true(monkey.huoyan_used_this_turn, "once-per-turn flag")
	assert_eq(monkey.mark_target_id(), "e_stealth", "mark target")
	assert_eq(monkey.mark_remaining_turns(), 3, "3 full turns")
	assert_false(enemy.is_stealthed(), "stealth cleared by reveal")
	assert_eq(int(state.huoyan_seq), 1, "event seq")
	assert_true(bool(state.huoyan_events[0].get("revealed", false)), "event revealed")

	assert_eq(
		HuoyanRulesScript.check(state, monkey, ability, "e_stealth"),
		HuoyanRulesScript.ERR_ALREADY_USED,
		"only once per turn"
	)


func test_next_basic_attack_gets_plus_two_and_consumes_mark() -> void:
	var state = _state()
	var monkey = _add_unit(state, "player", "p_monkey", Vector2i(3, 5))
	_add_truesight(monkey)
	var enemy = _add_unit(state, "enemy", "e_target", Vector2i(3, 4))
	var other = _add_unit(state, "enemy", "e_other", Vector2i(4, 4))
	assert_true(
		bool(HuoyanRulesScript.apply(state, "p_monkey", "e_target", _ability()).get("ok", false)),
		"mark applied"
	)
	# 打别的目标不消耗标记，也不加伤害。
	var other_before: int = other.hp
	assert_true(
		bool(AttackRulesScript.apply_attack(state, "p_monkey", "e_other").get("ok", false)),
		"attack other"
	)
	assert_eq(other.hp, other_before - 3, "other target has no bonus")
	assert_eq(monkey.mark_target_id(), "e_target", "mark kept after other target")
	monkey.has_acted_this_turn = false

	var enemy_before: int = enemy.hp
	var result: Dictionary = AttackRulesScript.apply_attack(state, "p_monkey", "e_target")
	assert_true(bool(result.get("ok", false)), "attack marked target")
	assert_eq(int(result.get("huoyan_bonus", 0)), 2, "bonus recorded")
	assert_eq(enemy.hp, enemy_before - 5, "ATK 3 + 2")
	assert_eq(monkey.mark_target_id(), "", "mark consumed")


func test_mark_hero_has_no_bonus_but_is_consumed() -> void:
	var state = _state()
	var monkey = _add_unit(state, "player", "p_monkey", Vector2i(6, 1))
	_add_truesight(monkey)
	var hero = state.get_hero("enemy")
	assert_true(
		bool(HuoyanRulesScript.apply(state, "p_monkey", hero.battle_unit_id, _ability()).get("ok", false)),
		"hero can be marked"
	)
	var hp_before: int = hero.hp
	var result: Dictionary = AttackRulesScript.apply_attack(
		state, "p_monkey", hero.battle_unit_id
	)
	assert_true(bool(result.get("ok", false)), "attack hero")
	assert_eq(int(result.get("huoyan_bonus", 0)), 0, "no +2 against hero")
	assert_eq(hero.hp, hp_before - 1, "normal→hero rarity damage")
	assert_eq(monkey.mark_target_id(), "", "hero mark still consumed")


func test_mark_expires_after_three_full_turns() -> void:
	var state = _state()
	var monkey = _add_unit(state, "player", "p_monkey", Vector2i(3, 5))
	_add_truesight(monkey)
	_add_unit(state, "enemy", "e_target", Vector2i(3, 4))
	HuoyanRulesScript.apply(state, "p_monkey", "e_target", _ability())
	assert_eq(monkey.mark_remaining_turns(), 3, "start")
	# 拥有者相对：只在自己的对手回合结束时扣 1。
	MatchFlowScript.end_turn(state, "player")
	assert_eq(monkey.mark_remaining_turns(), 3, "own turn end does not tick")
	for i in 3:
		MatchFlowScript.end_turn(state, "enemy")
		MatchFlowScript.end_turn(state, "player")
	assert_eq(monkey.mark_target_id(), "", "mark expired")
	assert_eq(monkey.mark_remaining_turns(), 0, "turns zeroed")


func test_repeat_mark_refreshes_and_reveals_again() -> void:
	var state = _state()
	var monkey = _add_unit(state, "player", "p_monkey", Vector2i(3, 5))
	_add_truesight(monkey)
	var enemy = _add_unit(state, "enemy", "e_target", Vector2i(3, 4), 6)
	HuoyanRulesScript.apply(state, "p_monkey", "e_target", _ability())
	monkey.begin_mark("e_target", 1)
	enemy.begin_stealth(4)
	monkey.huoyan_used_this_turn = false
	state.get_player("player").gold = 100
	assert_true(
		bool(HuoyanRulesScript.apply(state, "p_monkey", "e_target", _ability()).get("ok", false)),
		"repeat mark allowed"
	)
	assert_eq(monkey.mark_remaining_turns(), 3, "duration refreshed")
	assert_false(enemy.is_stealthed(), "repeat mark reveals again")


func test_mark_clears_when_target_removed() -> void:
	var state = _state()
	var monkey = _add_unit(state, "player", "p_monkey", Vector2i(3, 5))
	_add_truesight(monkey)
	var enemy = _add_unit(state, "enemy", "e_target", Vector2i(3, 4))
	HuoyanRulesScript.apply(state, "p_monkey", "e_target", _ability())
	enemy.take_damage(999)
	MatchFlowScript.resolve_deaths(state)
	assert_eq(monkey.mark_target_id(), "", "dead target clears mark")


func test_multiple_monkeys_mark_independently() -> void:
	var state = _state()
	var a = _add_unit(state, "player", "p_monkey_a", Vector2i(2, 5))
	var b = _add_unit(state, "player", "p_monkey_b", Vector2i(4, 5))
	_add_truesight(a)
	_add_truesight(b)
	var ea = _add_unit(state, "enemy", "e_a", Vector2i(2, 4))
	var eb = _add_unit(state, "enemy", "e_b", Vector2i(4, 4))
	assert_true(bool(HuoyanRulesScript.apply(state, "p_monkey_a", "e_a", _ability()).get("ok", false)), "a mark")
	assert_true(bool(HuoyanRulesScript.apply(state, "p_monkey_b", "e_b", _ability()).get("ok", false)), "b mark")
	assert_eq(a.mark_target_id(), "e_a", "a target")
	assert_eq(b.mark_target_id(), "e_b", "b target")
	var ra: Dictionary = AttackRulesScript.apply_attack(state, "p_monkey_a", "e_a")
	assert_eq(int(ra.get("huoyan_bonus", 0)), 2, "a gets +2")
	assert_eq(b.mark_target_id(), "e_b", "b mark independent")
