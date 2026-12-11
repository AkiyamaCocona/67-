extends "res://tests/test_case.gd"

## 墨锋（2026-12-11 用户确认）：
## - 2 金币 + 本回合行动；每回合一次。
## - 1C 内 1 个敌方非英雄棋子。
## - 伤害 = ceil(目标最大生命 × 50%)，直接扣 HP，不套 ATK/暴击/减伤。

const MatchStateScript = preload("res://core/model/match_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const AbilityRulesScript = preload("res://core/rules/ability_rules.gd")


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"attack_pattern": "any",
		"stats": {"hp": 30, "atk": 10, "mov": 1, "rng": 1},
	}


func _ability() -> Dictionary:
	return {
		"id": "test_skill",
		"type": "active",
		"gold_cost": 2,
		"target": {
			"selector": "enemy_non_hero",
			"pattern": "chebyshev",
			"range": 1,
			"max_targets": 1,
		},
		"effects": [{
			"type": "damage_max_hp_percent",
			"percent": 0.5,
			"rounding": "ceil",
		}],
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
			"deployment": {
				"player": {"rows": [6, 7]},
				"enemy": {"rows": [0, 1]},
			},
			"hero_start": {
				"player": {"col": 3, "row": 3},
				"enemy": {"col": 5, "row": 5},
			},
		}
	)
	assert_true(ok, "state setup")
	MatchFlowScript.start_match(state)
	state.get_player("player").gold = 10
	return state


func _add_unit(
	state,
	side: String,
	unit_id: String,
	pos: Vector2i,
	hp := 70
) -> void:
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, "test_piece", {
		"is_hero": false,
		"rarity": 1,
		"attack_pattern": "any",
		"stats": {"hp": hp, "atk": 12, "mov": 3, "rng": 1},
	}, side, pos)
	state.get_player(side).add_unit(unit)
	state.board.place(unit_id, pos)


func test_targets_only_enemy_non_hero_in_1c() -> void:
	var state = _state()
	_add_unit(state, "enemy", "enemy_normal", Vector2i(4, 3))
	_add_unit(state, "enemy", "enemy_far", Vector2i(5, 6))
	_add_unit(state, "player", "friendly", Vector2i(3, 2))
	var hero = state.get_hero("player")

	var targets: Dictionary = AbilityRulesScript.targets(state, hero, _ability())
	assert_true(targets.has(Vector2i(4, 3)), "1C enemy non-hero is targetable")
	assert_false(targets.has(Vector2i(5, 5)), "enemy hero must be excluded")
	assert_false(targets.has(Vector2i(5, 6)), "distance 2 must be excluded")
	assert_false(targets.has(Vector2i(3, 2)), "friendly must be excluded")


func test_damage_is_half_target_max_hp_rounded_up() -> void:
	var state = _state()
	_add_unit(state, "enemy", "enemy_normal", Vector2i(4, 3), 71)
	var hero = state.get_hero("player")
	var result: Dictionary = AbilityRulesScript.apply_ability(
		state, hero.battle_unit_id, "enemy_normal", _ability()
	)
	assert_true(bool(result.get("ok", false)), "ability should succeed")
	assert_eq(int(result.get("damage", 0)), 36, "ceil(71 * 0.5) = 36")
	assert_eq(state.find_unit("enemy_normal").hp, 35, "71 - 36 = 35")


func test_costs_two_gold_and_the_turn_action() -> void:
	var state = _state()
	_add_unit(state, "enemy", "enemy_normal", Vector2i(4, 3))
	var hero = state.get_hero("player")
	var result: Dictionary = AbilityRulesScript.apply_ability(
		state, hero.battle_unit_id, "enemy_normal", _ability()
	)
	assert_true(bool(result.get("ok", false)), "ability should succeed")
	assert_eq(state.get_player("player").gold, 8, "2 gold spent")
	assert_true(hero.has_acted_this_turn, "skill consumes the action")

	var again: Dictionary = AbilityRulesScript.apply_ability(
		state, hero.battle_unit_id, "enemy_normal", _ability()
	)
	assert_false(bool(again.get("ok", false)), "second use in the same turn is rejected")
	assert_eq(str(again.get("error_code", "")), AbilityRulesScript.ERR_CANNOT_ACT, "acted error")


func test_rejects_when_gold_is_short() -> void:
	var state = _state()
	state.get_player("player").gold = 1
	_add_unit(state, "enemy", "enemy_normal", Vector2i(4, 3))
	var hero = state.get_hero("player")
	var result: Dictionary = AbilityRulesScript.apply_ability(
		state, hero.battle_unit_id, "enemy_normal", _ability()
	)
	assert_false(bool(result.get("ok", false)), "1 gold is not enough")
	assert_eq(str(result.get("error_code", "")), AbilityRulesScript.ERR_NOT_ENOUGH_GOLD, "gold error")
	assert_eq(state.find_unit("enemy_normal").hp, 70, "no damage on failure")
	assert_false(hero.has_acted_this_turn, "no action spent on failure")


func test_rejects_hero_and_out_of_range_targets() -> void:
	var state = _state()
	_add_unit(state, "enemy", "enemy_far", Vector2i(5, 6))
	var hero = state.get_hero("player")
	var hero_target: Dictionary = AbilityRulesScript.apply_ability(
		state, hero.battle_unit_id, "enemy_hero", _ability()
	)
	assert_false(bool(hero_target.get("ok", false)), "heroes are not valid targets")
	var far_target: Dictionary = AbilityRulesScript.apply_ability(
		state, hero.battle_unit_id, "enemy_far", _ability()
	)
	assert_false(bool(far_target.get("ok", false)), "distance 2 is out of range")
	assert_eq(state.get_player("player").gold, 10, "no gold spent on rejected targets")


func test_records_public_event_for_snapshot() -> void:
	var state = _state()
	_add_unit(state, "enemy", "enemy_normal", Vector2i(4, 3), 70)
	var hero = state.get_hero("player")
	AbilityRulesScript.apply_ability(state, hero.battle_unit_id, "enemy_normal", _ability())
	assert_eq(int(state.ability_seq), 1, "ability seq increments")
	assert_eq(state.ability_events.size(), 1, "one ability event recorded")
	var event: Dictionary = state.ability_events[0]
	assert_eq(str(event.get("caster_id", "")), hero.battle_unit_id, "event caster")
	assert_eq(str(event.get("target_id", "")), "enemy_normal", "event target")
	assert_eq(int(event.get("damage", 0)), 35, "event damage")
	assert_eq(event.get("target_cell", Vector2i(-1, -1)), Vector2i(4, 3), "event target cell")


func test_kill_removes_normal_piece() -> void:
	var state = _state()
	_add_unit(state, "enemy", "enemy_normal", Vector2i(4, 3), 10)
	# 最大生命 10 → 伤害 5；先把 HP 压到 4，验证击杀。
	state.find_unit("enemy_normal").hp = 4
	var hero = state.get_hero("player")
	var result: Dictionary = AbilityRulesScript.apply_ability(
		state, hero.battle_unit_id, "enemy_normal", _ability()
	)
	assert_true(bool(result.get("ok", false)), "ability should succeed")
	assert_eq(int(result.get("damage", 0)), 5, "ceil(10 * 0.5) = 5")
	assert_eq(int(result.get("target_hp", -1)), 0, "target hp floors at 0")
	assert_true(state.find_unit("enemy_normal") == null, "dead normal piece is removed")
	assert_false(state.is_match_over(), "killing a normal piece does not end the match")


## 玉鸣（2026-12-11 用户确认）：
## - 3 金币 + 本回合行动；3C 切比雪夫，不需要视线。
## - 敌方非英雄；固定 3 点伤害（普通伤害管线，可吃已有加成）。
## - 伤害后 HP 恰好为 0 → 该技能永久 +1（整局累积、无上限、重赛重置）。
func _jade_ability() -> Dictionary:
	return {
		"id": "hero_jade_sovereign_skill",
		"type": "active",
		"gold_cost": 3,
		"target": {
			"selector": "enemy_non_hero",
			"pattern": "chebyshev",
			"range": 3,
			"max_targets": 1,
		},
		"effects": [
			{"type": "damage", "damage_type": "magic", "power": 0.0, "flat": 3},
			{"type": "ability_damage_bonus", "condition": "honorable_kill", "amount": 1},
		],
	}


func test_jade_targets_chebyshev_three_and_rejects_heroes() -> void:
	var state = _state()
	_add_unit(state, "enemy", "corner", Vector2i(6, 6))
	_add_unit(state, "enemy", "far", Vector2i(7, 3))
	var hero = state.get_hero("player")
	var targets: Dictionary = AbilityRulesScript.targets(state, hero, _jade_ability())
	assert_true(targets.has(Vector2i(6, 6)), "Chebyshev 3 includes the diagonal corner")
	assert_false(targets.has(Vector2i(5, 5)), "enemy hero is excluded")
	assert_false(targets.has(Vector2i(7, 3)), "Chebyshev 4 is out of range")
	assert_false(targets.has(Vector2i(3, 2)), "empty cell has no target")


func test_jade_costs_three_gold_and_the_turn_action() -> void:
	var state = _state()
	_add_unit(state, "enemy", "target", Vector2i(5, 3), 20)
	var hero = state.get_hero("player")
	var result: Dictionary = AbilityRulesScript.apply_ability(
		state, hero.battle_unit_id, "target", _jade_ability()
	)
	assert_true(bool(result.get("ok", false)), "玉鸣 should succeed")
	assert_eq(state.get_player("player").gold, 7, "3 gold spent")
	assert_true(hero.has_acted_this_turn, "玉鸣 consumes the hero action")
	var again: Dictionary = AbilityRulesScript.apply_ability(
		state, hero.battle_unit_id, "target", _jade_ability()
	)
	assert_false(bool(again.get("ok", false)), "second use in the same turn is rejected")
	assert_eq(str(again.get("error_code", "")), AbilityRulesScript.ERR_CANNOT_ACT, "acted error")


func test_jade_exact_kill_permanently_increases_damage() -> void:
	var state = _state()
	_add_unit(state, "enemy", "exact", Vector2i(5, 3), 3)
	var hero = state.get_hero("player")
	var first: Dictionary = AbilityRulesScript.apply_ability(
		state, hero.battle_unit_id, "exact", _jade_ability()
	)
	assert_true(bool(first.get("ok", false)), "first cast succeeds")
	assert_eq(int(first.get("damage", 0)), 3, "base damage is 3")
	assert_true(bool(first.get("honorable", false)), "exact kill is honorable")
	assert_eq(int(first.get("damage_bonus_after", 0)), 1, "bonus becomes 1")
	assert_eq(int(first.get("damage_bonus_delta", 0)), 1, "this cast added 1")
	assert_eq(hero.ability_bonus("hero_jade_sovereign_skill"), 1, "stored on the hero")
	assert_eq(hero.ability_bonus("hero_ink_general_skill"), 0, "bonus is per skill")
	assert_eq(state.get_player("player").gold, 7, "3 gold spent")

	# 下个自己的回合：+1 已生效，4 点伤害恰好击杀 4 HP。
	hero.begin_turn()
	_add_unit(state, "enemy", "exact_again", Vector2i(4, 3), 4)
	var second: Dictionary = AbilityRulesScript.apply_ability(
		state, hero.battle_unit_id, "exact_again", _jade_ability()
	)
	assert_true(bool(second.get("ok", false)), "second cast succeeds")
	assert_eq(int(second.get("damage", 0)), 4, "permanent +1 applies to the next cast")
	assert_true(bool(second.get("honorable", false)), "4 damage on 4 HP is exact")
	assert_eq(int(second.get("damage_bonus_after", 0)), 2, "total bonus is 2")
	assert_eq(int(second.get("damage_bonus_delta", 0)), 1, "this cast still adds 1")
	assert_eq(hero.ability_bonus("hero_jade_sovereign_skill"), 2, "bonus stacks")


func test_jade_overkill_and_survivor_do_not_increase_damage() -> void:
	var state = _state()
	_add_unit(state, "enemy", "overkill", Vector2i(5, 3), 2)
	var hero = state.get_hero("player")
	var over: Dictionary = AbilityRulesScript.apply_ability(
		state, hero.battle_unit_id, "overkill", _jade_ability()
	)
	assert_true(bool(over.get("ok", false)), "overkill cast still resolves")
	assert_false(bool(over.get("honorable", false)), "overkill (HP < 0) is not honorable")
	assert_eq(hero.ability_bonus("hero_jade_sovereign_skill"), 0, "no bonus on overkill")

	hero.begin_turn()
	_add_unit(state, "enemy", "survivor", Vector2i(4, 3), 10)
	var hit: Dictionary = AbilityRulesScript.apply_ability(
		state, hero.battle_unit_id, "survivor", _jade_ability()
	)
	assert_true(bool(hit.get("ok", false)), "survivor cast resolves")
	assert_false(bool(hit.get("honorable", false)), "survivor is not a kill")
	assert_eq(state.find_unit("survivor").hp, 7, "10 - 3 = 7")
	assert_eq(hero.ability_bonus("hero_jade_sovereign_skill"), 0, "no bonus on survivor")


func test_jade_damage_uses_pipeline_modifiers() -> void:
	var state = _state()
	_add_unit(state, "enemy", "vulnerable", Vector2i(5, 3), 6)
	state.find_unit("vulnerable").damage_taken_multiplier = 2.0
	var hero = state.get_hero("player")
	var result: Dictionary = AbilityRulesScript.apply_ability(
		state, hero.battle_unit_id, "vulnerable", _jade_ability()
	)
	assert_true(bool(result.get("ok", false)), "vulnerable cast resolves")
	assert_eq(int(result.get("damage", 0)), 6, "3 × 2 vulnerability")
	assert_true(bool(result.get("honorable", false)), "6 on 6 HP is exact")
	assert_eq(hero.ability_bonus("hero_jade_sovereign_skill"), 1, "honorable after modifiers")


func test_jade_records_honorable_event() -> void:
	var state = _state()
	_add_unit(state, "enemy", "exact", Vector2i(5, 3), 3)
	var hero = state.get_hero("player")
	AbilityRulesScript.apply_ability(state, hero.battle_unit_id, "exact", _jade_ability())
	assert_eq(int(state.ability_seq), 1, "ability seq increments")
	var event: Dictionary = state.ability_events[0]
	assert_eq(str(event.get("ability_id", "")), "hero_jade_sovereign_skill", "event ability")
	assert_true(bool(event.get("honorable", false)), "event marks honorable")
	assert_eq(int(event.get("damage_bonus_after", 0)), 1, "event carries the new bonus")
	assert_eq(int(event.get("damage_bonus_delta", 0)), 1, "event carries the increment")
