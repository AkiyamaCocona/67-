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


func _treasures() -> Dictionary:
	return {
		"dinghai_shenzhen": {
			"id": "dinghai_shenzhen",
			"type": "treasure",
			"unique": true,
			"effects": [{
				"type": "attack_modifier",
				"range_bonus": 1,
				"ignore_taunt": true,
				"damage_type": "true",
			}],
		},
	}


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
		"stats": {"hp": hp, "atk": atk, "mov": 3, "rng": rng},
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


func test_treasure_range_bonus_allows_attack_at_distance_2() -> void:
	var state = _state()
	_add_unit(state, "player", "player_monkey", Vector2i(3, 4), 70, 12, 1, "forward_arc")
	_add_unit(state, "enemy", "enemy_far", Vector2i(3, 2), 70, 12)
	var monkey = state.find_unit("player_monkey")
	var target = state.find_unit("enemy_far")
	monkey.equip_treasure("dinghai_shenzhen")
	var treasures := _treasures()
	assert_false(AttackRulesScript.can_attack(state, monkey, target),
		"without treasures dict base rng 1 cannot reach row 2")
	assert_true(AttackRulesScript.can_attack(state, monkey, target, treasures),
		"range +1 reaches forward row 2")
	var result: Dictionary = AttackRulesScript.apply_attack(
		state, "player_monkey", "enemy_far", treasures
	)
	assert_true(bool(result.get("ok", false)), "attack at distance 2 succeeds")
	assert_true(bool(result.get("ranged", false)), "effective rng 2 is marked ranged")
	assert_true(bool(result.get("true_damage", false)), "treasure attack carries true-damage flag")
	assert_eq(int(result.get("damage_cut", -1)), 0, "true-damage attack has no damage cut")
	assert_eq(
		int((result.events[0] as Dictionary).get("damage_cut", -1)), 0,
		"attack event records zero cut"
	)
	assert_eq(int(result.get("damage", 0)), 12, "normal damage is ATK")
	assert_eq(int(target.hp), 58, "target loses ATK damage")


func test_treasure_attack_ignores_taunt() -> void:
	var state = _state()
	_add_unit(state, "player", "player_monkey", Vector2i(1, 4), 70, 12, 1, "forward_arc")
	_add_unit(state, "enemy", "enemy_taunt", Vector2i(1, 3), 70, 12)
	_add_unit(state, "enemy", "enemy_squishy", Vector2i(2, 3), 70, 12)
	var monkey = state.find_unit("player_monkey")
	var squishy = state.find_unit("enemy_squishy")
	monkey.equip_treasure("dinghai_shenzhen")
	state.find_unit("enemy_taunt").set_keyword("taunt", 1)
	var base_targets: Dictionary = AttackRulesScript.attack_targets(state, monkey)
	assert_eq(base_targets.size(), 1, "without treasure modifier taunt restricts")
	assert_true(base_targets.has(Vector2i(1, 3)), "only taunt target allowed")
	assert_true(AttackRulesScript.blocked_by_taunt(state, monkey, squishy), "taunt hint shown")
	var treasures := _treasures()
	var armed_targets: Dictionary = AttackRulesScript.attack_targets(state, monkey, treasures)
	assert_true(armed_targets.has(Vector2i(1, 3)), "armed can still attack taunt")
	assert_true(armed_targets.has(Vector2i(2, 3)), "armed ignores taunt restriction")
	assert_true(AttackRulesScript.taunt_targets(state, monkey, treasures).is_empty(),
		"no taunt flash targets")
	assert_false(AttackRulesScript.blocked_by_taunt(state, monkey, squishy, treasures),
		"no taunt hint when ignoring taunt")
	var result: Dictionary = AttackRulesScript.apply_attack(
		state, "player_monkey", "enemy_squishy", treasures
	)
	assert_true(bool(result.get("ok", false)), "armed attack bypasses taunt")
	assert_true(bool(result.get("true_damage", false)), "true-damage flag")
	assert_eq(int(result.get("damage_cut", -1)), 0, "true-damage attack has no cut")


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


# --- 敌方攻击法天象地：apply_attack 按悬停格判定 / 保真 / 非法不扣不耗 ---
# 法天象地目标中心 (4,1)，footprint = 列 3..5 × 行 0..2（9 格同 id）。
# 玩家攻击者 (1,1) rng=2 any：到中心切比雪夫 3（超程），最近 footprint 格 (3,1) 距离 2（在程内）。

func _fatian_enemy(state, center := Vector2i(4, 1), unit_id := "e_fatian"):
	var target = BattleUnitScript.new()
	target.setup_from_data(unit_id, "monkey_king", {
		"is_hero": false,
		"rarity": 3,
		"attack_pattern": "any",
		"stats": {"hp": 12, "atk": 3, "mov": 2, "rng": 1},
	}, "enemy", center, 3)
	target.entry_seq = state.next_entry_seq()
	target.fatian_active = true
	target.fatian_form = {
		"active": true, "center": center, "mult": 5,
		"base_atk": 3, "base_max_hp": 12, "base_hp": 12,
		"footprint_radius": 1, "attack_radius": 3,
	}
	state.get_player("enemy").add_unit(target)
	state.board.place(unit_id, center)
	var cells: Array[Vector2i] = []
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			cells.append(center + Vector2i(dx, dy))
	assert_true(state.board.place_footprint(unit_id, cells), "place fatian footprint")
	return target


func _ranged_attacker(state, pos := Vector2i(1, 1), unit_id := "p_attacker"):
	_add_unit(state, "player", unit_id, pos, 70, 12, 2, "any")
	return state.find_unit(unit_id)


func test_apply_attack_fatian_hovers_in_range_footprint_cell() -> void:
	var state = _state()
	var target = _fatian_enemy(state)
	var attacker = _ranged_attacker(state)
	assert_true(AttackRulesScript.can_attack(state, attacker, target, {}, Vector2i(3, 1)))
	assert_false(AttackRulesScript.can_attack(state, attacker, target, {}, Vector2i(4, 1)))
	var result: Dictionary = AttackRulesScript.apply_attack(
		state, "p_attacker", "e_fatian", {}, {}, null, Vector2i(3, 1)
	)
	assert_true(bool(result.get("ok", false)), "hovered in-range cell attacks: %s" % str(result.get("error_code", "")))
	assert_eq(int(result.get("damage", 0)), 12, "normal ATK damage")
	assert_eq(int(target.hp), 0, "fatian target loses ATK damage (12 hp -> 0)")
	assert_true(attacker.has_acted_this_turn, "attack consumes action")
	assert_eq(result.get("target_cell"), Vector2i(3, 1), "result keeps hovered cell")
	var event: Dictionary = result.events[0]
	assert_eq(event.get("target_cell"), Vector2i(3, 1), "event keeps hovered cell, not center")


func test_apply_attack_fatian_center_nonfootprint_and_out_of_range_rejected() -> void:
	for cell in [Vector2i(4, 1), Vector2i(2, 1), Vector2i(5, 1)]:
		var state = _state()
		var target = _fatian_enemy(state)
		var attacker = _ranged_attacker(state)
		var result: Dictionary = AttackRulesScript.apply_attack(
			state, "p_attacker", "e_fatian", {}, {}, null, cell
		)
		assert_false(bool(result.get("ok", false)), "illegal cell %s rejected" % str(cell))
		assert_eq(str(result.get("error_code", "")), AttackRulesScript.ERR_OUT_OF_RANGE)
		assert_eq(int(target.hp), 12, "no damage on illegal cell")
		assert_false(attacker.has_acted_this_turn, "illegal cell does not consume action")


func test_apply_attack_fatian_taunt_shield_stealth_not_regressed() -> void:
	# 嘲讽：射程内另一枚带嘲讽的敌方棋子拦截，绕过它打 footprint 格被拒。
	var state = _state()
	var target = _fatian_enemy(state)
	var attacker = _ranged_attacker(state)
	var taunter = BattleUnitScript.new()
	taunter.setup_from_data("e_taunt", "ink_blade", {
		"is_hero": false, "rarity": 1, "attack_pattern": "any",
		"stats": {"hp": 20, "atk": 4, "mov": 2, "rng": 1},
	}, "enemy", Vector2i(2, 2))
	taunter.set_keyword("taunt", 1)
	state.get_player("enemy").add_unit(taunter)
	state.board.place("e_taunt", taunter.pos)
	var taunt_result: Dictionary = AttackRulesScript.apply_attack(
		state, "p_attacker", "e_fatian", {}, {}, null, Vector2i(3, 1)
	)
	assert_false(bool(taunt_result.get("ok", false)), "taunt blocks non-taunt footprint attack")
	assert_eq(str(taunt_result.get("error_code", "")), AttackRulesScript.ERR_TAUNT)
	assert_eq(int(target.hp), 12, "taunt-blocked attack deals no damage")

	# 护罩：罩内单位不能被任何普攻直接选中。
	var shield_state = _state()
	var shield_target = _fatian_enemy(shield_state)
	_ranged_attacker(shield_state)
	shield_target.add_timed_effect(
		"protection_shield", "player", 5,
		{"caster_id": "p_caster", "cell": shield_target.pos}
	)
	var shield_result: Dictionary = AttackRulesScript.apply_attack(
		shield_state, "p_attacker", "e_fatian", {}, {}, null, Vector2i(3, 1)
	)
	assert_false(bool(shield_result.get("ok", false)), "shield blocks footprint attack")
	assert_eq(str(shield_result.get("error_code", "")), AttackRulesScript.ERR_INVALID_TARGET)

	# 隐身 / 火眼真视：无真视不能指向，有真视可指向悬停格。
	var stealth_state = _state()
	var stealth_target = _fatian_enemy(stealth_state)
	var stealth_attacker = _ranged_attacker(stealth_state)
	stealth_target.add_timed_effect("stealth", "enemy", 3)
	assert_false(
		AttackRulesScript.can_attack(stealth_state, stealth_attacker, stealth_target, {}, Vector2i(3, 1)),
		"stealth target not directly targetable"
	)
	stealth_attacker.add_trait("truesight")
	assert_true(
		AttackRulesScript.can_attack(stealth_state, stealth_attacker, stealth_target, {}, Vector2i(3, 1)),
		"huoyan truesight restores targetability on hovered cell"
	)


func test_apply_attack_fatian_hero_attacker_uses_hovered_cell() -> void:
	var state = _state()
	var target = _fatian_enemy(state)
	var hero = state.get_hero("player")
	state.board.move(hero.pos, Vector2i(2, 1))
	hero.pos = Vector2i(2, 1)
	var result: Dictionary = AttackRulesScript.apply_attack(
		state, "player_hero", "e_fatian", {}, {}, null, Vector2i(3, 1)
	)
	assert_true(bool(result.get("ok", false)), "hero attacks hovered footprint cell: %s" % str(result.get("error_code", "")))
	assert_eq(int(result.get("damage", 0)), 3, "hero damage = shop level (unchanged)")
	assert_eq(result.get("target_cell"), Vector2i(3, 1), "hero attack keeps hovered cell")


func test_attack_event_target_cell_for_plain_1x1_and_no_cell() -> void:
	var state = _state()
	_add_unit(state, "enemy", "e_blade", Vector2i(2, 3))
	var result: Dictionary = AttackRulesScript.apply_attack(
		state, "player_hero", "e_blade"
	)
	assert_true(bool(result.get("ok", false)), "1x1 attack without target_cell still succeeds")
	assert_eq(result.get("target_cell"), Vector2i(2, 3), "no-cell fallback records target center")
	var event: Dictionary = result.events[0]
	assert_eq(event.get("target_cell"), Vector2i(2, 3), "1x1 event records target center")
	assert_eq(int(state.get_meta("attack_seq", 0)), 1, "attack seq increments once")

	var attacker = state.find_unit("player_hero")
	attacker.begin_turn()
	var second: Dictionary = AttackRulesScript.apply_attack(
		state, "player_hero", "e_blade", {}, {}, null, Vector2i(2, 3)
	)
	assert_true(bool(second.get("ok", false)), "second attack command succeeds")
	assert_eq(int(state.get_meta("attack_seq", 0)), 2, "each attack command increments seq once")
	assert_eq(second.get("target_cell"), Vector2i(2, 3), "second event keeps its target cell")


func test_attack_range_cells_cover_board_only_and_ignore_occupants() -> void:
	var state = _state()
	_add_unit(state, "player", "player_corner", Vector2i(0, 0), 70, 12, 1, "any")
	var corner_cells: Array[Vector2i] = AttackRulesScript.attack_range_cells(
		state, state.find_unit("player_corner")
	)
	assert_eq(corner_cells.size(), 3, "corner rng=1 Chebyshev range clips to 3 board cells")
	assert_true(corner_cells.has(Vector2i(1, 0)), "right neighbour is in range")
	assert_true(corner_cells.has(Vector2i(0, 1)), "lower neighbour is in range")
	assert_true(corner_cells.has(Vector2i(1, 1)), "diagonal neighbour is in range")
	assert_false(corner_cells.has(Vector2i(-1, 0)), "off-board cells are not highlighted")

	_add_unit(state, "player", "player_monkey", Vector2i(3, 4), 70, 12, 1, "forward_arc")
	var monkey = state.find_unit("player_monkey")
	var arc_cells: Array[Vector2i] = AttackRulesScript.attack_range_cells(state, monkey)
	assert_eq(arc_cells.size(), 3, "forward_arc rng=1 covers the 3 cells ahead")
	assert_true(arc_cells.has(Vector2i(3, 3)), "occupied friendly hero cell stays in geometric range")
	assert_true(arc_cells.has(Vector2i(2, 3)), "left-forward cell is in range")

	monkey.equip_treasure("dinghai_shenzhen")
	var extended: Array[Vector2i] = AttackRulesScript.attack_range_cells(
		state, monkey, _treasures()
	)
	assert_eq(extended.size(), 6, "range +1 extends forward_arc to 2 rows x 3 columns")
	assert_true(extended.has(Vector2i(3, 2)), "second forward row is highlighted with treasure bonus")
