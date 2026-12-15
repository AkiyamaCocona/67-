extends "res://tests/test_case.gd"

## 五种战斗关键词（2026-12-14 用户确认）：
## 圣盾、嘲讽、风怒、吸血、反伤，以及它们的结算顺序
## 伤害 → 反伤 → 吸血 → 死亡检查。

const MatchStateScript = preload("res://core/model/match_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const AttackRulesScript = preload("res://core/rules/attack_rules.gd")
const KeywordRulesScript = preload("res://core/rules/keyword_rules.gd")
const ActionWindowScript = preload("res://core/rules/action_window.gd")
const UnitDamageScript = preload("res://core/rules/unit_damage.gd")


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"attack_pattern": "any",
		"stats": {"hp": 30, "atk": 10, "mov": 1, "rng": 1},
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
				"player": {"col": 3, "row": 7},
				"enemy": {"col": 4, "row": 0},
			},
		}
	)
	assert_true(ok, "state setup")
	MatchFlowScript.start_match(state)
	return state


func _add_unit(
	state,
	side: String,
	unit_id: String,
	pos: Vector2i,
	hp := 70,
	atk := 12,
	rng := 1,
	attack_pattern := "any",
	rarity := 1,
	traits: Array = [],
	keyword_values: Dictionary = {},
	move_then_attack := false
):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, "test_piece", {
		"is_hero": false,
		"rarity": rarity,
		"attack_pattern": attack_pattern,
		"move_then_attack": move_then_attack,
		"stats": {"hp": hp, "atk": atk, "mov": 3, "rng": rng},
		"traits": traits,
		"keyword_values": keyword_values,
	}, side, pos)
	state.get_player(side).add_unit(unit)
	state.board.place(unit_id, pos)
	return unit


func test_piece_data_keyword_values_load_into_unit() -> void:
	var state = _state()
	var unit = _add_unit(
		state, "player", "u1", Vector2i(2, 2), 70, 12, 1, "any", 1,
		["thorns", "taunt"], {"thorns": 3}
	)
	assert_true(unit.has_trait("thorns"), "thorns trait loaded")
	assert_eq(unit.keyword_value("thorns"), 3, "thorns value from data")
	assert_eq(unit.keyword_value("taunt"), 1, "plain keyword defaults to 1")


func test_divine_shield_blocks_one_hit_then_breaks() -> void:
	var state = _state()
	var attacker = _add_unit(state, "player", "a1", Vector2i(2, 2))
	var target = _add_unit(
		state, "enemy", "d1", Vector2i(2, 3), 70, 12, 1, "any", 1, ["divine_shield"]
	)
	var first: Dictionary = AttackRulesScript.apply_attack(state, "a1", "d1")
	assert_true(bool(first.ok), "first attack ok")
	assert_eq(target.hp, 70, "shield absorbs the whole hit")
	assert_false(target.has_trait("divine_shield"), "shield breaks")

	attacker.begin_turn()
	var second: Dictionary = AttackRulesScript.apply_attack(state, "a1", "d1")
	assert_true(bool(second.ok), "second attack ok")
	assert_eq(target.hp, 58, "second hit lands")

	KeywordRulesScript.add_keyword(target, "divine_shield")
	attacker.begin_turn()
	var third: Dictionary = AttackRulesScript.apply_attack(state, "a1", "d1")
	assert_true(bool(third.ok), "third attack ok")
	assert_eq(target.hp, 58, "re-granted shield refreshes and blocks again")


func test_divine_shield_blocks_direct_damage_instance() -> void:
	var state = _state()
	var target = _add_unit(
		state, "enemy", "d1", Vector2i(2, 3), 70, 12, 1, "any", 1, ["divine_shield"]
	)
	var hit: Dictionary = UnitDamageScript.apply(target, 9)
	assert_true(bool(hit.blocked), "divine shield blocks a raw damage instance")
	assert_eq(int(hit.hp_lost), 0, "no hp lost")
	assert_eq(target.hp, 70, "hp unchanged")


func test_shielded_defender_does_not_trigger_thorns() -> void:
	var state = _state()
	var attacker = _add_unit(state, "player", "a1", Vector2i(2, 2), 70, 5)
	_add_unit(
		state, "enemy", "d1", Vector2i(2, 3), 70, 12, 1, "any", 1,
		["divine_shield", "thorns"], {"thorns": 2}
	)
	var result: Dictionary = AttackRulesScript.apply_attack(state, "a1", "d1")
	assert_true(bool(result.ok), "attack ok")
	assert_eq(attacker.hp, 70, "no thorns when the hit is fully blocked")
	assert_eq(int(result.reflected), 0, "reflected damage is 0")


func test_attacker_shield_blocks_thorns() -> void:
	var state = _state()
	var attacker = _add_unit(
		state, "player", "a1", Vector2i(2, 2), 70, 5, 1, "any", 1, ["divine_shield"]
	)
	var target = _add_unit(
		state, "enemy", "d1", Vector2i(2, 3), 70, 12, 1, "any", 1,
		["thorns"], {"thorns": 2}
	)
	var result: Dictionary = AttackRulesScript.apply_attack(state, "a1", "d1")
	assert_true(bool(result.ok), "attack ok")
	assert_eq(target.hp, 65, "target takes the attack")
	assert_eq(attacker.hp, 70, "thorns is blocked by the attacker's shield")
	assert_false(attacker.has_trait("divine_shield"), "attacker shield breaks")


func test_thorns_reflects_value_and_can_kill_attacker() -> void:
	var state = _state()
	var attacker = _add_unit(state, "player", "a1", Vector2i(2, 2), 5, 12)
	_add_unit(
		state, "enemy", "d1", Vector2i(2, 3), 70, 12, 1, "any", 1,
		["thorns"], {"thorns": 10}
	)
	var result: Dictionary = AttackRulesScript.apply_attack(state, "a1", "d1")
	assert_true(bool(result.ok), "attack ok")
	assert_eq(int(result.reflected), 5, "reflect capped by attacker hp")
	assert_true(state.find_unit("a1") == null, "attacker dies from thorns and is removed")


func test_thorns_still_triggers_when_defender_dies() -> void:
	var state = _state()
	var attacker = _add_unit(state, "player", "a1", Vector2i(2, 2), 1, 12)
	_add_unit(
		state, "enemy", "d1", Vector2i(2, 3), 1, 12, 1, "any", 1,
		["thorns"], {"thorns": 2}
	)
	var result: Dictionary = AttackRulesScript.apply_attack(state, "a1", "d1")
	assert_true(bool(result.ok), "lethal attack ok")
	assert_eq(int(result.reflected), 1, "thorns still reflects when the defender dies")
	assert_true(state.find_unit("a1") == null, "attacker also dies")
	assert_true(state.find_unit("d1") == null, "defender dies")


func test_thorns_against_hero_uses_min_rarity_and_value() -> void:
	var state = _state()
	state.get_player("player").shop_level = 4
	var target = _add_unit(
		state, "enemy", "d1", Vector2i(4, 7), 70, 12, 1, "any", 3,
		["thorns"], {"thorns": 5}
	)
	var hero = state.get_hero("player")
	var result: Dictionary = AttackRulesScript.apply_attack(state, "player_hero", "d1")
	assert_true(bool(result.ok), "hero attack ok")
	assert_eq(target.hp, 66, "hero deals shop-level damage")
	assert_eq(int(result.reflected), 3, "hero takes min(rarity 3, thorns 5)")
	assert_eq(hero.hp, 27, "hero loses 3 points")


func test_lifesteal_heals_self_by_actual_hp_lost() -> void:
	var state = _state()
	var attacker = _add_unit(
		state, "player", "a1", Vector2i(2, 2), 10, 12, 1, "any", 1, ["lifesteal"]
	)
	attacker.hp = 5
	_add_unit(state, "enemy", "d1", Vector2i(2, 3), 2, 12)
	var result: Dictionary = AttackRulesScript.apply_attack(state, "a1", "d1")
	assert_true(bool(result.ok), "attack ok")
	assert_eq(int(result.hp_lost), 2, "actual hp lost is capped by target hp")
	assert_eq(attacker.hp, 7, "heals 2, not 12")


func test_lifesteal_heals_own_hero_when_attacking_hero() -> void:
	var state = _state()
	var attacker = _add_unit(
		state, "player", "a1", Vector2i(4, 6), 10, 12, 1, "any", 2, ["lifesteal"]
	)
	var own_hero = state.get_hero("player")
	var enemy_hero = state.get_hero("enemy")
	own_hero.hp = 20
	enemy_hero.hp = 30
	enemy_hero.pos = Vector2i(4, 5)
	state.board.clear()
	state.board.place("player_hero", Vector2i(3, 7))
	state.board.place("enemy_hero", Vector2i(4, 5))
	state.board.place("a1", Vector2i(4, 6))
	var result: Dictionary = AttackRulesScript.apply_attack(state, "a1", "enemy_hero")
	assert_true(bool(result.ok), "attack ok")
	assert_eq(enemy_hero.hp, 28, "enemy hero takes rarity damage")
	assert_eq(own_hero.hp, 22, "own hero is healed instead of the piece")
	assert_eq(attacker.hp, 10, "attacker does not heal itself")


func test_lifesteal_does_not_heal_when_blocked() -> void:
	var state = _state()
	var attacker = _add_unit(
		state, "player", "a1", Vector2i(2, 2), 10, 12, 1, "any", 1, ["lifesteal"]
	)
	attacker.hp = 5
	_add_unit(
		state, "enemy", "d1", Vector2i(2, 3), 70, 12, 1, "any", 1, ["divine_shield"]
	)
	AttackRulesScript.apply_attack(state, "a1", "d1")
	assert_eq(attacker.hp, 5, "no heal when no hp was lost")


func test_lifesteal_resolves_after_thorns_and_can_save() -> void:
	var state = _state()
	var attacker = _add_unit(
		state, "player", "a1", Vector2i(2, 2), 10, 5, 1, "any", 1, ["lifesteal"]
	)
	attacker.hp = 1
	_add_unit(
		state, "enemy", "d1", Vector2i(2, 3), 70, 12, 1, "any", 1,
		["thorns"], {"thorns": 3}
	)
	var result: Dictionary = AttackRulesScript.apply_attack(state, "a1", "d1")
	assert_true(bool(result.ok), "attack ok")
	assert_eq(int(result.reflected), 1, "thorns overkill is capped at the attacker's hp")
	assert_eq(int(result.healed), 5, "lifesteal after thorns")
	assert_eq(attacker.hp, 3, "-2 then +5")
	assert_true(attacker.is_alive(), "lifesteal saves the attacker")
	assert_true(state.find_unit("a1") != null, "attacker stays on board")


func test_taunt_restricts_attack_targets() -> void:
	var state = _state()
	var attacker = _add_unit(state, "player", "a1", Vector2i(3, 3), 70, 5, 3)
	_add_unit(state, "enemy", "taunt1", Vector2i(4, 3), 70, 5, 1, "any", 1, ["taunt"])
	_add_unit(state, "enemy", "squishy", Vector2i(3, 5), 70, 5)
	var targets: Dictionary = AttackRulesScript.attack_targets(state, attacker)
	assert_eq(targets.size(), 1, "only the taunt is offered")
	assert_eq(str(targets.get(Vector2i(4, 3), "")), "taunt1", "taunt cell")
	var blocked: Dictionary = AttackRulesScript.apply_attack(state, "a1", "squishy")
	assert_eq(str(blocked.error_code), AttackRulesScript.ERR_TAUNT, "cannot bypass taunt")
	attacker.begin_turn()
	var ok: Dictionary = AttackRulesScript.apply_attack(state, "a1", "taunt1")
	assert_true(bool(ok.ok), "can attack the taunt")


func test_taunt_ignored_when_stealthed_or_immune() -> void:
	var state = _state()
	var attacker = _add_unit(state, "player", "a1", Vector2i(3, 3), 70, 5, 3)
	var taunt = _add_unit(
		state, "enemy", "taunt1", Vector2i(4, 3), 70, 5, 1, "any", 1, ["taunt"]
	)
	_add_unit(state, "enemy", "squishy", Vector2i(3, 5), 70, 5)
	assert_eq(AttackRulesScript.attack_targets(state, attacker).size(), 1, "taunt active")
	taunt.begin_stealth(6)
	assert_eq(AttackRulesScript.attack_targets(state, attacker).size(), 2, "stealth disables taunt")
	var immune = _add_unit(
		state, "player", "immune", Vector2i(2, 2), 70, 5, 3, "any", 1, ["taunt_immune"]
	)
	assert_eq(AttackRulesScript.attack_targets(state, immune).size(), 2, "taunt_immune ignores taunt")


func test_hero_attacker_respects_taunt() -> void:
	var state = _state()
	_add_unit(state, "enemy", "taunt1", Vector2i(4, 7), 70, 5, 1, "any", 1, ["taunt"])
	_add_unit(state, "enemy", "squishy", Vector2i(2, 7), 70, 5)
	var hero = state.get_hero("player")
	var targets: Dictionary = AttackRulesScript.attack_targets(state, hero)
	assert_eq(targets.size(), 1, "hero is forced to attack the taunt")
	assert_true(targets.has(Vector2i(4, 7)), "taunt cell")


func test_taunt_block_hint_needs_an_in_range_active_taunt() -> void:
	var state = _state()
	var attacker = _add_unit(state, "player", "a1", Vector2i(3, 3), 70, 5, 3)
	var taunt = _add_unit(
		state, "enemy", "taunt1", Vector2i(4, 3), 70, 5, 1, "any", 1, ["taunt"]
	)
	var squishy = _add_unit(state, "enemy", "squishy", Vector2i(3, 5), 70, 5)
	var far = _add_unit(state, "enemy", "far", Vector2i(7, 7), 70, 5)

	assert_true(
		AttackRulesScript.blocked_by_taunt(state, attacker, squishy),
		"legal target is blocked only by taunt"
	)
	assert_true(
		AttackRulesScript.taunt_targets(state, attacker).has(Vector2i(4, 3)),
		"in-range taunt is reported for the flash hint"
	)
	assert_false(
		AttackRulesScript.blocked_by_taunt(state, attacker, far),
		"out-of-range target is not a taunt block"
	)
	assert_false(
		AttackRulesScript.blocked_by_taunt(state, attacker, taunt),
		"the taunt itself is attackable"
	)
	var immune = _add_unit(
		state, "player", "immune", Vector2i(2, 2), 70, 5, 3, "any", 1, ["taunt_immune"]
	)
	assert_false(
		AttackRulesScript.blocked_by_taunt(state, immune, squishy),
		"taunt_immune attacker gets no hint"
	)

	taunt.begin_stealth(6)
	assert_false(
		AttackRulesScript.blocked_by_taunt(state, attacker, squishy),
		"stealthed taunt does not block or hint"
	)

	var loner = _add_unit(state, "player", "a2", Vector2i(0, 2), 70, 5, 1)
	var near = _add_unit(state, "enemy", "near", Vector2i(0, 3), 70, 5)
	assert_false(
		AttackRulesScript.blocked_by_taunt(state, loner, near),
		"no taunt in range means no hint"
	)
	assert_true(
		AttackRulesScript.taunt_targets(state, loner).is_empty(),
		"no in-range taunt cells to flash"
	)


func test_windfury_allows_second_attack_only() -> void:
	var state = _state()
	var attacker = _add_unit(
		state, "player", "a1", Vector2i(3, 3), 70, 5, 2, "any", 1, ["windfury"]
	)
	var first_target = _add_unit(state, "enemy", "e1", Vector2i(3, 4), 70, 1)
	var second_target = _add_unit(state, "enemy", "e2", Vector2i(4, 3), 70, 1)

	var first: Dictionary = AttackRulesScript.apply_attack(state, "a1", "e1")
	assert_true(bool(first.ok), "first attack ok")
	assert_eq(first_target.hp, 65, "first hit")
	assert_false(ActionWindowScript.is_actionable(attacker, "player"), "normal action used")
	assert_true(AttackRulesScript.can_start_attack(state, "a1"), "windfury extra attack available")
	assert_eq(KeywordRulesScript.attacks_left(attacker), 1, "one attack left")

	var second: Dictionary = AttackRulesScript.apply_attack(state, "a1", "e2")
	assert_true(bool(second.ok), "second attack ok")
	assert_eq(second_target.hp, 65, "second hit")
	assert_eq(KeywordRulesScript.attacks_left(attacker), 0, "no attacks left")
	var third: Dictionary = AttackRulesScript.apply_attack(state, "a1", "e1")
	assert_eq(str(third.error_code), AttackRulesScript.ERR_CANNOT_ACT, "no third attack")


func test_windfury_after_move_requires_move_then_attack() -> void:
	var state = _state()
	var plain = _add_unit(
		state, "player", "a1", Vector2i(3, 3), 70, 5, 2, "any", 1, ["windfury"]
	)
	_add_unit(state, "enemy", "e1", Vector2i(3, 4), 70, 1)
	plain.mark_moved()
	assert_false(AttackRulesScript.can_start_attack(state, "a1"), "move consumes the turn")

	state.get_player("player").remove_unit("a1")
	state.board.remove_at(Vector2i(3, 3))
	var special = _add_unit(
		state, "player", "a2", Vector2i(3, 3), 70, 5, 2, "any", 1,
		["windfury"], {}, true
	)
	special.mark_moved()
	assert_true(AttackRulesScript.can_start_attack(state, "a2"), "move_then_attack keeps attacks")
	var hit: Dictionary = AttackRulesScript.apply_attack(state, "a2", "e1")
	assert_true(bool(hit.ok), "attack after move ok")
	assert_eq(KeywordRulesScript.attacks_left(special), 1, "still one windfury attack left")


func test_windfury_triggers_thorns_twice() -> void:
	var state = _state()
	var attacker = _add_unit(
		state, "player", "a1", Vector2i(2, 2), 100, 5, 1, "any", 1, ["windfury"]
	)
	_add_unit(
		state, "enemy", "d1", Vector2i(2, 3), 70, 1, 1, "any", 1,
		["thorns"], {"thorns": 2}
	)
	AttackRulesScript.apply_attack(state, "a1", "d1")
	AttackRulesScript.apply_attack(state, "a1", "d1")
	assert_eq(attacker.hp, 96, "thorns triggers on both windfury attacks")


func test_thorns_can_kill_both_heroes_for_a_draw() -> void:
	var state = _state()
	state.get_player("player").shop_level = 3
	var player_hero = state.get_hero("player")
	var enemy_hero = state.get_hero("enemy")
	player_hero.hp = 5
	enemy_hero.hp = 3
	enemy_hero.add_trait("thorns")
	enemy_hero.set_keyword("thorns", 10)
	player_hero.pos = Vector2i(3, 3)
	enemy_hero.pos = Vector2i(4, 3)
	state.board.clear()
	state.board.place("player_hero", Vector2i(3, 3))
	state.board.place("enemy_hero", Vector2i(4, 3))
	var result: Dictionary = AttackRulesScript.apply_attack(
		state, "player_hero", "enemy_hero"
	)
	assert_true(bool(result.ok), "hero attack ok")
	assert_eq(enemy_hero.hp, 0, "enemy hero takes 3 and dies")
	assert_eq(player_hero.hp, -5, "player hero takes 10 thorns and dies")
	assert_eq(str(result.winner), "draw", "both heroes dead in one batch => draw")


func test_add_keyword_stacking_and_cap() -> void:
	var state = _state()
	var unit = _add_unit(state, "player", "a1", Vector2i(2, 2))
	KeywordRulesScript.add_keyword(unit, "thorns", 1)
	KeywordRulesScript.add_keyword(unit, "thorns", 2)
	assert_eq(unit.keyword_value("thorns"), 3, "thorns stacks")
	KeywordRulesScript.add_keyword(unit, "thorns", 999)
	assert_eq(unit.keyword_value("thorns"), KeywordRulesScript.MAX_THORNS, "thorns caps at 99")
	KeywordRulesScript.add_keyword(unit, "taunt", 1)
	KeywordRulesScript.add_keyword(unit, "taunt", 1)
	assert_eq(unit.keyword_value("taunt"), 1, "taunt does not stack")
