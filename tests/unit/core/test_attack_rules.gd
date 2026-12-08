extends "res://tests/test_case.gd"

## 全单位攻击规则（2026-12-08 用户确认）：
## - 英雄→英雄：左上角星级伤害。
## - 英雄→普通棋子：左上角星级伤害。
## - 普通棋子→普通棋子：ATK 为基础的普通伤害。
## - 普通棋子→英雄：按普通棋子 rarity 点数直接扣英雄 HP。
## - 攻击消耗行动；英雄死亡立即结束；普通棋子死亡永久移除。

const MatchStateScript = preload("res://core/model/match_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const AttackRulesScript = preload("res://core/rules/attack_rules.gd")


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"attack_pattern": "any",
		"stats": {"hp": 30, "atk": 10, "spd": 1, "mov": 1, "rng": 1},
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
				"enemy": {"col": 4, "row": 4},
			},
		}
	)
	assert_true(ok, "state setup")
	MatchFlowScript.start_match(state)
	state.get_player("player").shop_level = 3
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
	rarity := 1
) -> void:
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, "test_piece", {
		"is_hero": false,
		"rarity": rarity,
		"attack_pattern": attack_pattern,
		"stats": {"hp": hp, "atk": atk, "spd": 6, "mov": 3, "rng": rng},
	}, side, pos)
	state.get_player(side).add_unit(unit)
	state.board.place(unit_id, pos)


func test_hero_can_target_enemy_hero_and_normal_piece() -> void:
	var state = _state()
	_add_unit(state, "enemy", "enemy_blade", Vector2i(2, 2))
	var hero = state.get_hero("player")
	var targets: Dictionary = AttackRulesScript.attack_targets(state, hero)
	assert_true(targets.has(Vector2i(4, 4)), "hero should target enemy hero")
	assert_true(targets.has(Vector2i(2, 2)), "hero should target enemy normal piece")


func test_normal_piece_targets_enemy_hero_and_normal_pieces() -> void:
	var state = _state()
	_add_unit(state, "player", "player_blade", Vector2i(3, 4))
	_add_unit(state, "enemy", "enemy_blade", Vector2i(2, 3))
	var player_blade = state.find_unit("player_blade")
	var targets: Dictionary = AttackRulesScript.attack_targets(state, player_blade)
	assert_true(targets.has(Vector2i(2, 3)), "normal piece should target adjacent enemy normal piece")
	assert_true(targets.has(Vector2i(4, 4)), "normal piece should target enemy hero")
	assert_true(AttackRulesScript.can_attack(state, player_blade, state.get_hero("enemy")), "normal→hero is allowed")


func test_normal_attack_uses_atk_and_consumes_action() -> void:
	var state = _state()
	_add_unit(state, "player", "player_blade", Vector2i(2, 2), 70, 12)
	_add_unit(state, "enemy", "enemy_blade", Vector2i(2, 3), 70, 12)
	var result: Dictionary = AttackRulesScript.apply_attack(state, "player_blade", "enemy_blade")
	assert_true(bool(result.ok), "normal attack should succeed: %s" % str(result.get("error_code", "")))
	assert_eq(int(result.damage), 12, "normal damage should be ATK")
	assert_eq(state.find_unit("enemy_blade").hp, 58, "target loses ATK damage")
	assert_true(state.find_unit("player_blade").has_acted_this_turn, "attack consumes action")
	assert_eq(str(result.winner), "", "normal piece death/attack does not end match")
	assert_false(bool(result.ranged), "rng=1 is a melee attack")


func test_normal_piece_attacks_hero_by_rarity() -> void:
	var state = _state()
	_add_unit(state, "player", "player_blade", Vector2i(3, 4), 70, 12, 1, "any", 1)
	var result: Dictionary = AttackRulesScript.apply_attack(state, "player_blade", "enemy_hero")
	assert_true(bool(result.ok), "normal→hero should be allowed")
	assert_eq(int(result.damage), 1, "rarity 1 deals 1 point to hero")
	assert_eq(state.get_hero("enemy").hp, 29, "hero loses rarity points")
	assert_true(state.find_unit("player_blade").has_acted_this_turn, "attack consumes action")


func test_high_rarity_normal_piece_deals_more_to_hero() -> void:
	var state = _state()
	_add_unit(state, "player", "player_warden", Vector2i(3, 4), 170, 32, 1, "any", 4)
	var result: Dictionary = AttackRulesScript.apply_attack(state, "player_warden", "enemy_hero")
	assert_true(bool(result.ok), "high rarity normal→hero should be allowed")
	assert_eq(int(result.damage), 4, "rarity 4 deals 4 points to hero")
	assert_eq(state.get_hero("enemy").hp, 26, "hero loses 4 points")


func test_hero_attack_normal_piece_uses_hero_level_damage() -> void:
	var state = _state()
	_add_unit(state, "enemy", "enemy_blade", Vector2i(2, 2), 70, 12)
	var result: Dictionary = AttackRulesScript.apply_attack(state, "player_hero", "enemy_blade")
	assert_true(bool(result.ok), "hero→normal should succeed")
	assert_eq(int(result.damage), 3, "hero damage equals shop level")
	assert_eq(state.find_unit("enemy_blade").hp, 67, "hero damage is direct points")
	assert_true(state.get_hero("player").has_acted_this_turn, "hero attack consumes action")


func test_normal_attack_can_kill_and_remove_normal_piece() -> void:
	var state = _state()
	_add_unit(state, "player", "player_blade", Vector2i(2, 2), 70, 12)
	_add_unit(state, "enemy", "enemy_blade", Vector2i(2, 3), 5, 12)
	var result: Dictionary = AttackRulesScript.apply_attack(state, "player_blade", "enemy_blade")
	assert_true(bool(result.ok), "lethal normal attack should succeed")
	assert_true(state.find_unit("enemy_blade") == null, "dead normal piece is removed")
	assert_eq(state.board.unit_at(Vector2i(2, 3)), "", "dead normal piece leaves the board")
	assert_true(state.find_unit("player_blade").has_acted_this_turn, "attacker still acted")
	assert_eq(str(result.winner), "", "normal death does not end match")


func test_hero_attack_can_kill_normal_piece_without_match_end() -> void:
	var state = _state()
	_add_unit(state, "enemy", "enemy_blade", Vector2i(2, 2), 2, 12)
	var result: Dictionary = AttackRulesScript.apply_attack(state, "player_hero", "enemy_blade")
	assert_true(bool(result.ok), "lethal hero→normal attack should succeed")
	assert_true(state.find_unit("enemy_blade") == null, "dead normal piece is removed")
	assert_false(state.is_match_over(), "normal death must not end the match")


func test_hero_attack_hero_still_uses_hero_level_damage() -> void:
	var state = _state()
	var enemy_hero = state.get_hero("enemy")
	var result: Dictionary = AttackRulesScript.apply_attack(state, "player_hero", "enemy_hero")
	assert_true(bool(result.ok), "hero→hero should still work")
	assert_eq(int(result.damage), 3, "hero→hero damage equals shop level")
	assert_eq(enemy_hero.hp, 27, "enemy hero loses points")


func test_ranged_piece_targets_at_range_and_marks_ranged() -> void:
	var state = _state()
	_add_unit(state, "player", "player_scribe", Vector2i(0, 0), 110, 24, 3, "any")
	_add_unit(state, "enemy", "enemy_blade", Vector2i(2, 2), 70, 12)
	var targets: Dictionary = AttackRulesScript.attack_targets(state, state.find_unit("player_scribe"))
	assert_true(targets.has(Vector2i(2, 2)), "rng=3 piece should target at 2C")
	var result: Dictionary = AttackRulesScript.apply_attack(state, "player_scribe", "enemy_blade")
	assert_true(bool(result.ok), "ranged attack should succeed")
	assert_true(bool(result.ranged), "rng > 1 should be marked ranged")
	assert_eq(int(result.damage), 24, "ranged normal damage is ATK")


func test_out_of_range_and_off_turn_and_acted_are_rejected() -> void:
	var state = _state()
	_add_unit(state, "player", "player_blade", Vector2i(0, 0), 70, 12, 1, "any")
	_add_unit(state, "enemy", "enemy_blade", Vector2i(4, 4), 70, 12)
	var result: Dictionary = AttackRulesScript.apply_attack(state, "player_blade", "enemy_blade")
	assert_false(bool(result.ok), "out of range attack must fail")
	assert_eq(str(result.error_code), AttackRulesScript.ERR_OUT_OF_RANGE)

	state.active_side = "enemy"
	var off_turn: Dictionary = AttackRulesScript.apply_attack(state, "player_blade", "enemy_blade")
	assert_eq(str(off_turn.error_code), AttackRulesScript.ERR_NOT_YOUR_TURN)

	state.active_side = "player"
	state.find_unit("player_blade").mark_acted()
	var acted: Dictionary = AttackRulesScript.apply_attack(state, "player_blade", "enemy_blade")
	assert_eq(str(acted.error_code), AttackRulesScript.ERR_CANNOT_ACT)


func test_hero_death_still_ends_match_immediately() -> void:
	var state = _state()
	var enemy_hero = state.get_hero("enemy")
	enemy_hero.hp = 2
	var result: Dictionary = AttackRulesScript.apply_attack(state, "player_hero", "enemy_hero")
	assert_true(bool(result.ok), "lethal hero attack should succeed")
	assert_eq(str(result.winner), "player", "attacker wins immediately")
	assert_true(state.is_match_over(), "match ends without ending turn")
	assert_eq(str(state.phase), MatchFlowScript.PHASE_MATCH_END)
