extends "res://tests/test_case.gd"

## 目涅（mu_nie）与通用关键词「减伤 damage_cut」（2026-12-17 用户确认）：
## - 1★ 减 2 / 2★ 减 4 / 3★ 减 6；只减普通攻击伤害，最低到 1。
## - 只对普通棋子自身生效：受到英雄普攻也减；普通棋子打英雄不给英雄减伤。
## - 圣盾优先全额挡掉并破盾，不触发减伤。
## - 反伤不被减伤减；吸血按减伤后的实际掉血；死亡检查沿用批次顺序。
## - 技能、百分比伤害不走减伤；三合按新星级改写减伤数值。

const MatchStateScript = preload("res://core/model/match_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const AttackRulesScript = preload("res://core/rules/attack_rules.gd")
const AbilityRulesScript = preload("res://core/rules/ability_rules.gd")
const KeywordRulesScript = preload("res://core/rules/keyword_rules.gd")
const StarRulesScript = preload("res://core/rules/star_rules.gd")
const MergeRulesScript = preload("res://core/rules/merge_rules.gd")
const DeploymentRulesScript = preload("res://core/rules/deployment_rules.gd")
const SandboxRulesScript = preload("res://core/rules/sandbox_rules.gd")
const SnapshotScript = preload("res://core/net/match_snapshot.gd")
const ConfigScript = preload("res://autoload/config_db.gd")

const STAR_SCALING := {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]}


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"attack_pattern": "any",
		"stats": {"hp": 30, "atk": 10, "mov": 1, "rng": 1},
	}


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


func _state():
	var state = MatchStateScript.new()
	var ok: bool = state.setup(
		{
			"first_side": "player",
			"max_rounds": 30,
			"heroes": {"player": "h_p", "enemy": "h_e"},
			"star_scaling": STAR_SCALING,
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


func _mu_nie_piece() -> Dictionary:
	return {
		"id": "mu_nie",
		"rarity": 2,
		"attack_pattern": "any",
		"move_pattern": "orthogonal",
		"stats": {"hp": 9, "atk": 3, "mov": 3, "rng": 1},
		"traits": ["damage_cut"],
		"keyword_values": {"damage_cut": 2},
		"keyword_values_by_star": {
			"1": {"damage_cut": 2},
			"2": {"damage_cut": 4},
			"3": {"damage_cut": 6},
		},
	}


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
	keyword_values: Dictionary = {}
):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, "test_piece", {
		"is_hero": false,
		"rarity": rarity,
		"attack_pattern": attack_pattern,
		"stats": {"hp": hp, "atk": atk, "mov": 3, "rng": rng},
		"traits": traits,
		"keyword_values": keyword_values,
	}, side, pos)
	state.get_player(side).add_unit(unit)
	state.board.place(unit_id, pos)
	return unit


func _add_mu_nie(state, side: String, unit_id: String, pos: Vector2i, star := 1, piece := {}):
	var data: Dictionary = piece if not piece.is_empty() else _mu_nie_piece()
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, "mu_nie", data, side, pos, star)
	StarRulesScript.apply_to_unit(unit, data, STAR_SCALING)
	state.get_player(side).add_unit(unit)
	state.board.place(unit_id, pos)
	return unit


func _hero_damage_on_mu_nie(star: int, shop_level: int) -> Dictionary:
	var state = _state()
	state.get_player("player").shop_level = shop_level
	var target = _add_mu_nie(state, "enemy", "e_munie", Vector2i(3, 6), star)
	var result: Dictionary = AttackRulesScript.apply_attack(
		state, "player_hero", "e_munie"
	)
	return {
		"ok": bool(result.get("ok", false)),
		"result": result,
		"target_hp": int(target.hp),
	}


func _skill_on_mu_nie(effects: Array) -> Dictionary:
	var state = _state()
	state.get_player("player").gold = 10
	var target = _add_mu_nie(state, "enemy", "e_munie", Vector2i(3, 6), 1)
	var ability := {
		"id": "test_skill",
		"type": "active",
		"gold_cost": 2,
		"target": {
			"selector": "enemy_non_hero",
			"pattern": "chebyshev",
			"range": 1,
			"max_targets": 1,
		},
		"effects": effects,
	}
	var result: Dictionary = AbilityRulesScript.apply_ability(
		state, "player_hero", "e_munie", ability
	)
	return {
		"ok": bool(result.get("ok", false)),
		"result": result,
		"target_hp": int(target.hp),
	}


func test_mu_nie_piece_data_loads_star_keyword_values() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var piece: Dictionary = db.get_piece("mu_nie")
	var state = _state()
	var cells := [Vector2i(1, 6), Vector2i(2, 6), Vector2i(3, 6)]
	var multipliers := [1, 2, 4]
	for index in 3:
		var star: int = index + 1
		var unit = _add_mu_nie(
			state, "player", "p_munie_%d" % star, cells[index], star, piece
		)
		assert_true(unit.has_trait("damage_cut"), "%d★ has damage_cut trait" % star)
		assert_eq(
			unit.keyword_value("damage_cut"), 2 * star,
			"%d★ damage_cut value" % star
		)
		assert_eq(unit.hp, 9 * multipliers[index], "%d★ hp" % star)
		assert_eq(unit.atk, 3 * multipliers[index], "%d★ atk" % star)
		assert_eq(unit.rarity, 2, "rarity does not change with star")
		assert_eq(unit.attack_pattern, "any", "8-direction attack pattern")
		assert_eq(unit.mov, 3, "mov is 3")
		assert_eq(unit.rng, 1, "rng is 1")
	db.free()


func test_damage_cut_helper_and_hero_target_exclusion() -> void:
	var state = _state()
	var one = _add_mu_nie(state, "player", "p1", Vector2i(1, 6), 1)
	var two = _add_mu_nie(state, "player", "p2", Vector2i(2, 6), 2)
	var three = _add_mu_nie(state, "player", "p3", Vector2i(3, 6), 3)
	assert_eq(KeywordRulesScript.damage_cut_value(one), 2, "1★ cut 2")
	assert_eq(KeywordRulesScript.damage_cut_value(two), 4, "2★ cut 4")
	assert_eq(KeywordRulesScript.damage_cut_value(three), 6, "3★ cut 6")
	assert_eq(KeywordRulesScript.reduce_basic_attack_damage(one, 12), 10, "12-2")
	assert_eq(KeywordRulesScript.reduce_basic_attack_damage(two, 12), 8, "12-4")
	assert_eq(KeywordRulesScript.reduce_basic_attack_damage(three, 12), 6, "12-6")
	assert_eq(KeywordRulesScript.reduce_basic_attack_damage(one, 2), 1, "min 1")
	assert_eq(KeywordRulesScript.reduce_basic_attack_damage(one, 1), 1, "min 1 on small hit")
	assert_eq(KeywordRulesScript.reduce_basic_attack_damage(one, 0), 0, "0 stays 0")
	var plain = _add_unit(state, "player", "plain", Vector2i(4, 6), 70, 5)
	assert_eq(
		KeywordRulesScript.reduce_basic_attack_damage(plain, 12), 12,
		"no keyword = full damage"
	)
	var hero = state.get_hero("enemy")
	hero.set_keyword("damage_cut", 99)
	assert_eq(KeywordRulesScript.damage_cut_value(hero), 0, "heroes never get cut")
	assert_eq(
		KeywordRulesScript.reduce_basic_attack_damage(hero, 12), 12,
		"hero target is not reduced"
	)


func test_normal_basic_attack_is_reduced_by_star() -> void:
	var one_state = _state()
	var one = _add_mu_nie(one_state, "enemy", "e1", Vector2i(2, 3), 1)
	_add_unit(one_state, "player", "a1", Vector2i(2, 2), 70, 5)
	var one_hit: Dictionary = AttackRulesScript.apply_attack(one_state, "a1", "e1")
	assert_true(bool(one_hit.ok), "1★ attack ok")
	assert_eq(int(one_hit.damage), 3, "1★: 5 - 2 = 3")
	assert_eq(int(one_hit.damage_cut), 2, "1★ cut recorded")
	assert_eq(int(one_hit.hp_lost), 3, "1★ hp lost")
	assert_eq(one.hp, 6, "1★ hp 9 -> 6")
	assert_eq(int((one_hit.events[0] as Dictionary).get("damage", -1)), 3, "event damage reduced")

	var two_state = _state()
	var two = _add_mu_nie(two_state, "enemy", "e2", Vector2i(2, 3), 2)
	_add_unit(two_state, "player", "a1", Vector2i(2, 2), 70, 5)
	var two_hit: Dictionary = AttackRulesScript.apply_attack(two_state, "a1", "e2")
	assert_true(bool(two_hit.ok), "2★ attack ok")
	assert_eq(int(two_hit.damage), 1, "2★: max(1, 5 - 4) = 1")
	assert_eq(int(two_hit.damage_cut), 4, "2★ cut recorded")
	assert_eq(two.hp, 17, "2★ hp 18 -> 17")

	var three_state = _state()
	var three = _add_mu_nie(three_state, "enemy", "e3", Vector2i(2, 3), 3)
	_add_unit(three_state, "player", "a1", Vector2i(2, 2), 70, 8)
	var three_hit: Dictionary = AttackRulesScript.apply_attack(three_state, "a1", "e3")
	assert_true(bool(three_hit.ok), "3★ attack ok")
	assert_eq(int(three_hit.damage), 2, "3★: 8 - 6 = 2")
	assert_eq(int(three_hit.damage_cut), 6, "3★ cut recorded")
	assert_eq(three.hp, 34, "3★ hp 36 -> 34")


func test_damage_cut_floor_is_one_and_never_zero() -> void:
	var state = _state()
	var target = _add_mu_nie(state, "enemy", "e1", Vector2i(2, 3), 1)
	_add_unit(state, "player", "a1", Vector2i(2, 2), 70, 2)
	var exact: Dictionary = AttackRulesScript.apply_attack(state, "a1", "e1")
	assert_true(bool(exact.ok), "attack ok")
	assert_eq(int(exact.damage), 1, "2 - 2 floors at 1")
	assert_eq(int(exact.hp_lost), 1, "actual hp lost 1")
	assert_eq(target.hp, 8, "hp 9 -> 8")
	assert_eq(int(exact.damage_cut), 1, "only 1 point actually cut")

	state.find_unit("a1").begin_turn()
	var tiny: Dictionary = AttackRulesScript.apply_attack(state, "a1", "e1")
	assert_true(bool(tiny.ok), "second attack ok")
	assert_eq(int(tiny.damage), 1, "raw 2 vs cut 2 still deals 1")
	assert_eq(target.hp, 7, "hp 8 -> 7")


func test_dinghai_true_damage_ignores_damage_cut() -> void:
	var state = _state()
	var target = _add_mu_nie(state, "enemy", "e1", Vector2i(2, 3), 2)
	var attacker = _add_unit(state, "player", "a1", Vector2i(2, 2), 70, 5)
	attacker.equip_treasure("dinghai_shenzhen")
	var result: Dictionary = AttackRulesScript.apply_attack(
		state, "a1", "e1", _treasures()
	)
	assert_true(bool(result.ok), "treasure attack ok")
	assert_true(bool(result.true_damage), "true damage flagged")
	assert_eq(int(result.damage), 5, "true damage is full ATK, 2★ cut ignored")
	assert_eq(int(result.damage_cut), 0, "no damage_cut applied")
	assert_eq(int(result.hp_lost), 5, "hp lost is full ATK")
	assert_eq(target.hp, 13, "2★ hp 18 -> 13")

	var control = _state()
	var control_target = _add_mu_nie(control, "enemy", "e2", Vector2i(2, 3), 2)
	_add_unit(control, "player", "a1", Vector2i(2, 2), 70, 5)
	var plain: Dictionary = AttackRulesScript.apply_attack(control, "a1", "e2")
	assert_true(bool(plain.ok), "control attack ok")
	assert_eq(int(plain.damage), 1, "without treasure: max(1, 5 - 4) = 1")
	assert_eq(int(plain.damage_cut), 4, "control still cut 4")
	assert_eq(control_target.hp, 17, "control hp 18 -> 17")


func test_no_damage_cut_control() -> void:
	var state = _state()
	var target = _add_unit(state, "enemy", "plain", Vector2i(2, 3), 70, 1)
	_add_unit(state, "player", "a1", Vector2i(2, 2), 70, 5)
	var result: Dictionary = AttackRulesScript.apply_attack(state, "a1", "plain")
	assert_true(bool(result.ok), "attack ok")
	assert_eq(int(result.damage), 5, "no keyword = full 5")
	assert_eq(int(result.damage_cut), 0, "no cut")
	assert_eq(target.hp, 65, "hp 70 -> 65")


func test_hero_basic_attack_is_reduced_on_mu_nie() -> void:
	var one: Dictionary = _hero_damage_on_mu_nie(1, 5)
	assert_true(bool(one.ok), "hero attack ok")
	assert_eq(int((one.result as Dictionary).damage), 3, "hero 5 - cut 2 = 3")
	assert_eq(int((one.result as Dictionary).damage_cut), 2, "cut recorded")
	assert_eq(int(one.target_hp), 6, "1★ hp 9 -> 6")

	var floor_hit: Dictionary = _hero_damage_on_mu_nie(1, 2)
	assert_true(bool(floor_hit.ok), "hero attack ok")
	assert_eq(int((floor_hit.result as Dictionary).damage), 1, "hero 2 - 2 floors at 1")
	assert_eq(int(floor_hit.target_hp), 8, "1★ hp 9 -> 8")

	var two: Dictionary = _hero_damage_on_mu_nie(2, 5)
	assert_true(bool(two.ok), "hero attack ok")
	assert_eq(int((two.result as Dictionary).damage), 1, "hero 5 - cut 4 = 1")
	assert_eq(int(two.target_hp), 17, "2★ hp 18 -> 17")

	var three: Dictionary = _hero_damage_on_mu_nie(3, 5)
	assert_true(bool(three.ok), "hero attack ok")
	assert_eq(int((three.result as Dictionary).damage), 1, "5 - 6 floors at 1")
	assert_eq(int(three.target_hp), 35, "3★ hp 36 -> 35")


func test_normal_piece_attacking_hero_is_not_reduced() -> void:
	var state = _state()
	_add_mu_nie(state, "player", "p_munie", Vector2i(4, 1), 2)
	var enemy_hero = state.get_hero("enemy")
	var result: Dictionary = AttackRulesScript.apply_attack(
		state, "p_munie", "enemy_hero"
	)
	assert_true(bool(result.ok), "mu_nie can attack enemy hero")
	assert_eq(int(result.damage), 2, "hero takes rarity 2, no reduction")
	assert_eq(int(result.hp_lost), 2, "hero hp lost 2")
	assert_eq(int(result.damage_cut), 0, "hero target receives no damage cut")
	assert_eq(enemy_hero.hp, 28, "enemy hero 30 -> 28")


func test_divine_shield_takes_priority_over_damage_cut() -> void:
	var state = _state()
	var target = _add_mu_nie(state, "enemy", "e1", Vector2i(2, 3), 1)
	KeywordRulesScript.add_keyword(target, "divine_shield")
	_add_unit(state, "player", "a1", Vector2i(2, 2), 70, 5)
	var shielded: Dictionary = AttackRulesScript.apply_attack(state, "a1", "e1")
	assert_true(bool(shielded.ok), "shielded attack ok")
	assert_true(bool(shielded.blocked), "shield blocks")
	assert_eq(int(shielded.damage), 0, "shielded hit reports 0")
	assert_eq(int(shielded.hp_lost), 0, "no hp lost")
	assert_eq(int(shielded.damage_cut), 0, "shield blocks before cut")
	assert_eq(target.hp, 9, "hp unchanged")
	assert_false(target.has_trait("divine_shield"), "shield breaks")
	assert_eq(
		int((shielded.events[0] as Dictionary).get("damage", -1)), 0,
		"attack event damage is 0 when blocked"
	)

	state.find_unit("a1").begin_turn()
	var second: Dictionary = AttackRulesScript.apply_attack(state, "a1", "e1")
	assert_true(bool(second.ok), "second attack ok")
	assert_eq(int(second.damage), 3, "no shield now: 5 - 2 = 3")
	assert_eq(int(second.damage_cut), 2, "cut applies after shield broke")
	assert_eq(target.hp, 6, "9 -> 6")


func test_skill_and_percent_damage_ignore_damage_cut() -> void:
	var percent_hit := _skill_on_mu_nie([{
		"type": "damage_max_hp_percent",
		"percent": 0.5,
		"rounding": "ceil",
	}])
	assert_true(bool(percent_hit.ok), "percent skill ok")
	assert_eq(int((percent_hit.result as Dictionary).damage), 5, "ceil(9 * 0.5) = 5")
	assert_eq(int(percent_hit.target_hp), 4, "9 - 5 = 4 (not reduced)")

	var flat_hit := _skill_on_mu_nie([{
		"type": "damage",
		"flat": 3,
		"power": 0.0,
		"damage_type": "magic",
	}])
	assert_true(bool(flat_hit.ok), "flat skill ok")
	assert_eq(int((flat_hit.result as Dictionary).damage), 3, "flat 3 not reduced")
	assert_eq(int(flat_hit.target_hp), 6, "9 - 3 = 6 (not reduced)")


func test_thorns_reflect_is_not_reduced_by_damage_cut() -> void:
	var state = _state()
	var attacker = _add_mu_nie(state, "player", "p_munie", Vector2i(2, 2), 1)
	var target = _add_unit(
		state, "enemy", "d1", Vector2i(2, 3), 70, 12, 1, "any", 1,
		["thorns"], {"thorns": 4}
	)
	var result: Dictionary = AttackRulesScript.apply_attack(state, "p_munie", "d1")
	assert_true(bool(result.ok), "mu_nie attack ok")
	assert_eq(target.hp, 67, "target takes mu_nie atk 3")
	var thorns_value := 0
	for event in result.get("events", []):
		if str((event as Dictionary).get("type", "")) == "thorns_triggered":
			thorns_value = int((event as Dictionary).get("value", 0))
	assert_eq(thorns_value, 4, "thorns value 4")
	assert_eq(int(result.reflected), 4, "thorns is not reduced by attacker's damage_cut")
	assert_eq(attacker.hp, 5, "1★ hp 9 - 4 = 5")


func test_lifesteal_heals_by_reduced_hp_lost() -> void:
	var state = _state()
	var attacker = _add_unit(
		state, "player", "a1", Vector2i(2, 2), 20, 5, 1, "any", 1, ["lifesteal"]
	)
	attacker.hp = 5
	var target = _add_mu_nie(state, "enemy", "e1", Vector2i(2, 3), 1)
	var result: Dictionary = AttackRulesScript.apply_attack(state, "a1", "e1")
	assert_true(bool(result.ok), "attack ok")
	assert_eq(int(result.damage), 3, "5 - 2 = 3 after cut")
	assert_eq(int(result.hp_lost), 3, "actual hp lost 3")
	assert_eq(int(result.healed), 3, "lifesteal heals reduced hp lost, not 5")
	assert_eq(attacker.hp, 8, "5 + 3 = 8")
	assert_eq(target.hp, 6, "mu_nie 9 - 3 = 6")


func test_reduced_lethal_hit_still_kills_and_removes_target() -> void:
	var state = _state()
	var target = _add_mu_nie(state, "enemy", "e1", Vector2i(2, 3), 1)
	target.hp = 1
	_add_unit(state, "player", "a1", Vector2i(2, 2), 70, 5)
	var result: Dictionary = AttackRulesScript.apply_attack(state, "a1", "e1")
	assert_true(bool(result.ok), "lethal attack ok")
	assert_eq(int(result.damage), 3, "reported damage is reduced 3")
	assert_eq(int(result.hp_lost), 1, "hp_lost capped at 1")
	assert_eq(int(result.target_hp), 0, "target hp 0")
	assert_true(state.find_unit("e1") == null, "target removed after death check")


func test_merge_updates_damage_cut_value_by_new_star() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var pieces: Dictionary = db.pieces
	var state = _state()
	var player = state.get_player("player")
	player.ensure_bench()
	for index in 3:
		player.set_bench_piece(index, "mu_nie", 1)
	var merged: Dictionary = MergeRulesScript.try_merge(state, "player", "mu_nie", 1, pieces)
	assert_true(bool(merged.get("ok", false)), "1★ -> 2★ merge ok")
	var merges: Array = merged.get("merges", [])
	assert_eq(merges.size(), 1, "one merge")
	var bench_index := int((merges[0] as Dictionary).get("index", -1))
	assert_eq(player.bench_star(bench_index), 2, "merged piece is 2★")
	assert_eq(
		int(player.bench_keywords(bench_index).get("damage_cut", 0)), 4,
		"2★ bench keywords carry damage_cut 4"
	)
	var deployed: Dictionary = DeploymentRulesScript.deploy_from_bench(
		state, "player", bench_index, Vector2i(0, 7), pieces
	)
	assert_true(bool(deployed.get("ok", false)), "deploy 2★ mu_nie ok")
	var unit = state.find_unit(str(deployed.get("unit_id", "")))
	assert_true(unit != null, "2★ mu_nie on board")
	if unit != null:
		assert_eq(unit.keyword_value("damage_cut"), 4, "2★ board unit cut 4")
		assert_eq(unit.hp, 18, "2★ hp 18")
		assert_eq(unit.atk, 6, "2★ atk 6")

	var three_state = _state()
	var three_player = three_state.get_player("player")
	three_player.ensure_bench()
	for index in 3:
		three_player.set_bench_piece(
			index, "mu_nie", 2, {}, [], 0, {"damage_cut": 4}
		)
	var merged_three: Dictionary = MergeRulesScript.try_merge(
		three_state, "player", "mu_nie", 2, pieces
	)
	assert_true(bool(merged_three.get("ok", false)), "2★ -> 3★ merge ok")
	var three_merges: Array = merged_three.get("merges", [])
	assert_eq(three_merges.size(), 1, "one merge")
	var three_index := int((three_merges[0] as Dictionary).get("index", -1))
	assert_eq(three_player.bench_star(three_index), 3, "merged piece is 3★")
	assert_eq(
		int(three_player.bench_keywords(three_index).get("damage_cut", 0)), 6,
		"3★ bench keywords carry damage_cut 6"
	)
	var three_deployed: Dictionary = DeploymentRulesScript.deploy_from_bench(
		three_state, "player", three_index, Vector2i(0, 7), pieces
	)
	assert_true(bool(three_deployed.get("ok", false)), "deploy 3★ mu_nie ok")
	var three_unit = three_state.find_unit(str(three_deployed.get("unit_id", "")))
	assert_true(three_unit != null, "3★ mu_nie on board")
	if three_unit != null:
		assert_eq(three_unit.keyword_value("damage_cut"), 6, "3★ board unit cut 6")
		assert_eq(three_unit.hp, 36, "3★ hp 36")
		assert_eq(three_unit.atk, 12, "3★ atk 12")
	db.free()


func test_sandbox_spawn_uses_star_damage_cut() -> void:
	var state = _state()
	state.match_mode = "sandbox"
	var piece_def := _mu_nie_piece()
	var result1: Dictionary = SandboxRulesScript.spawn_piece(
		state, "player", Vector2i(0, 0), "mu_nie", 2, {"mu_nie": piece_def}
	)
	assert_true(bool(result1.get("ok", false)), "sandbox spawn 2★ ok")
	var unit1 = state.find_unit(str(result1.get("unit_id", "")))
	assert_eq(unit1.keyword_value("damage_cut"), 4, "sandbox 2★ cut 4")
	assert_eq(unit1.hp, 18, "sandbox 2★ hp 18")
	var result3: Dictionary = SandboxRulesScript.spawn_piece(
		state, "player", Vector2i(1, 0), "mu_nie", 3, {"mu_nie": piece_def}
	)
	assert_true(bool(result3.get("ok", false)), "sandbox spawn 3★ ok")
	var unit3 = state.find_unit(str(result3.get("unit_id", "")))
	assert_eq(unit3.keyword_value("damage_cut"), 6, "sandbox 3★ cut 6")
	assert_eq(unit3.hp, 36, "sandbox 3★ hp 36")


func test_snapshot_roundtrip_carries_damage_cut() -> void:
	var state = _state()
	var unit = _add_mu_nie(state, "player", "p_munie", Vector2i(2, 6), 2)
	state.get_player("player").set_bench_piece(
		0, "mu_nie", 2, {}, [], 0, {"damage_cut": 4}
	)
	var snapshot: Dictionary = SnapshotScript.capture(state, "player")
	assert_true(SnapshotScript.is_valid(snapshot), "snapshot with damage_cut is valid")
	var mirror = _state()
	assert_true(SnapshotScript.apply(snapshot, mirror), "apply snapshot")
	var copied = mirror.find_unit("p_munie")
	assert_true(copied != null, "unit copied")
	if copied != null:
		assert_eq(copied.keyword_value("damage_cut"), 4, "unit keyword_stacks copied")
		assert_true(copied.has_trait("damage_cut"), "trait copied")
	var bench_keywords: Dictionary = mirror.get_player("player").bench_keywords(0)
	assert_eq(
		int(bench_keywords.get("damage_cut", 0)), 4,
		"bench keywords copied"
	)
	assert_ne(unit.keyword_value("damage_cut"), 0, "source unit still has cut")


func test_damage_cut_precedes_jingang_halving() -> void:
	# 目涅（减伤 2）同时带金刚不坏：ATK 5 → 减 to 3 → ceil(3/2)=2。
	var state = _state()
	var attacker = _add_unit(state, "player", "a", Vector2i(2, 2), 70, 5)
	var target = _add_mu_nie(state, "enemy", "e", Vector2i(2, 3), 1)
	target.add_enhancement("monkey_enhance_jingang")
	var result: Dictionary = AttackRulesScript.apply_attack(state, "a", "e")
	assert_true(bool(result.ok), "attack ok")
	assert_eq(int(result.get("damage_cut", -1)), 2, "damage_cut first (2)")
	assert_eq(int(result.damage), 2, "then halved 3 -> 2")
	assert_eq(target.hp, 7, "9 - 2")
	# 真伤跳过 damage_cut，但仍吃金刚不坏：ATK 5 → 5 → ceil(5/2)=3。
	var state2 = _state()
	var true_attacker = _add_unit(state2, "player", "a", Vector2i(2, 2), 70, 5)
	true_attacker.equip_treasure("dinghai_shenzhen")
	var true_target = _add_mu_nie(state2, "enemy", "e", Vector2i(2, 3), 1)
	true_target.add_enhancement("monkey_enhance_jingang")
	var true_result: Dictionary = AttackRulesScript.apply_attack(
		state2, "a", "e", _treasures()
	)
	assert_true(bool(true_result.ok), "true attack ok")
	assert_eq(int(true_result.get("damage_cut", -1)), 0, "true damage skips damage_cut")
	assert_eq(int(true_result.damage), 3, "true damage still halved 5 -> 3")
	assert_eq(true_target.hp, 6, "9 - 3")
