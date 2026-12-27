extends "res://tests/test_case.gd"

## 卵神（`luan_shen`，2026-12-22 用户定稿，decisions/0044）数据与核心规则：
## - 1★ hp6/atk6、2★ 12/12、3★ 24/24（×2/×4），抛硬币倍率不随星级增强。
## - 被动1 以石击卵？（out）：敌方普通棋子 rarity>=self 或 star>=self → heads ×3 / tails ⌈raw/3⌉。
## - 被动2 以卵击石？（in）：敌方普通棋子 rarity<=self 且 star<=self → heads ⌈x/3⌉ / tails ×3。
## - 不对英雄触发；OR / AND 语义与含等于；三合与进池。

const MatchStateScript = preload("res://core/model/match_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const AttackRulesScript = preload("res://core/rules/attack_rules.gd")
const StarRulesScript = preload("res://core/rules/star_rules.gd")
const MergeRulesScript = preload("res://core/rules/merge_rules.gd")
const DeploymentRulesScript = preload("res://core/rules/deployment_rules.gd")
const CoinFlipRulesScript = preload("res://core/rules/coin_flip_rules.gd")
const ConfigScript = preload("res://autoload/config_db.gd")

const STAR_SCALING := {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]}
const OUT_ID := "luan_shen_yishi_jiluan"
const IN_ID := "luan_shen_yiluan_jishi"


class FixedRNG extends RefCounted:
	var roll: int = 1
	func _init(value: int = 1) -> void:
		roll = value
	func randi_range(from: int, to: int) -> int:
		return clampi(roll, from, to)


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"attack_pattern": "any",
		"move_pattern": "any",
		"stats": {"hp": 30, "atk": 10, "mov": 1, "rng": 1},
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
			"deployment": {"player": {"rows": [6, 7]}, "enemy": {"rows": [0, 1]}},
			"hero_start": {"player": {"col": 3, "row": 7}, "enemy": {"col": 4, "row": 0}},
		}
	)
	assert_true(ok, "state setup")
	MatchFlowScript.start_match(state)
	return state


func _piece_def() -> Dictionary:
	return {
		"id": "luan_shen",
		"rarity": 3,
		"attack_pattern": "any",
		"move_pattern": "orthogonal",
		"abilities": ["basic_attack", OUT_ID, IN_ID],
		"stats": {"hp": 6, "atk": 6, "mov": 2, "rng": 1},
	}


func _abilities() -> Dictionary:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var result: Dictionary = {}
	for id in [OUT_ID, IN_ID]:
		result[id] = (db.abilities.get(id, {}) as Dictionary).duplicate(true)
	db.free()
	return result


func _add_luan(state, side: String, id: String, cell: Vector2i, star := 1):
	var piece := _piece_def()
	var unit = BattleUnitScript.new()
	unit.setup_from_data(id, "luan_shen", piece, side, cell, star)
	StarRulesScript.apply_to_unit(unit, piece, STAR_SCALING)
	unit.entry_seq = state.next_entry_seq()
	state.get_player(side).add_unit(unit)
	assert_true(state.board.place(id, cell), "place " + id)
	return unit


func _add_unit(
	state, side: String, id: String, cell: Vector2i,
	hp := 60, atk := 6, rarity := 1, star := 1, traits: Array = []
):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(id, "test_piece", {
		"is_hero": false,
		"rarity": rarity,
		"attack_pattern": "any",
		"move_pattern": "orthogonal",
		"abilities": ["basic_attack"],
		"traits": traits,
		"stats": {"hp": hp, "atk": atk, "mov": 2, "rng": 1},
	}, side, cell, star)
	unit.entry_seq = state.next_entry_seq()
	state.get_player(side).add_unit(unit)
	assert_true(state.board.place(id, cell), "place " + id)
	return unit


func _attack(state, attacker_id: String, target_id: String, abilities: Dictionary, rng):
	return AttackRulesScript.apply_attack(
		state, attacker_id, target_id, {}, abilities, null, Vector2i(-1, -1), rng
	)


func _flip_events(state) -> Array:
	return CoinFlipRulesScript.recorded_events(state)


func test_luan_shen_data_and_star_scaling() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var piece: Dictionary = db.get_piece("luan_shen")
	var state = _state()
	var cells := [Vector2i(1, 6), Vector2i(2, 6), Vector2i(3, 6)]
	var multipliers := [1, 2, 4]
	for index in 3:
		var star: int = index + 1
		var unit = BattleUnitScript.new()
		unit.setup_from_data("p_luan_%d" % star, "luan_shen", piece, "player", cells[index], star)
		StarRulesScript.apply_to_unit(unit, piece, STAR_SCALING)
		assert_eq(unit.hp, 6 * multipliers[index], "%d★ hp" % star)
		assert_eq(unit.atk, 6 * multipliers[index], "%d★ atk" % star)
		assert_eq(unit.max_hp, 6 * multipliers[index], "%d★ max hp" % star)
		assert_eq(unit.rarity, 3, "rarity stays 3")
		assert_eq(unit.mov, 2, "mov 2")
		assert_eq(unit.rng, 1, "rng 1")
		assert_eq(unit.attack_pattern, "any", "attack pattern any")
		assert_true(unit.has_trait("first_strike") == false, "no innate traits")
		assert_true(unit.abilities.has(OUT_ID), "has out passive")
		assert_true(unit.abilities.has(IN_ID), "has in passive")
	db.free()


func test_luan_shen_merge_preserves_abilities_and_stats() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var pieces: Dictionary = db.pieces
	var state = _state()
	var player = state.get_player("player")
	player.ensure_bench()
	for index in 3:
		player.set_bench_piece(index, "luan_shen", 1)
	var merged: Dictionary = MergeRulesScript.try_merge(state, "player", "luan_shen", 1, pieces)
	assert_true(bool(merged.get("ok", false)), "1★ -> 2★ merge ok")
	var merges: Array = merged.get("merges", [])
	var bench_index := int((merges[0] as Dictionary).get("index", -1))
	assert_eq(player.bench_star(bench_index), 2, "merged 2★")
	var deployed: Dictionary = DeploymentRulesScript.deploy_from_bench(
		state, "player", bench_index, Vector2i(0, 7), pieces
	)
	assert_true(bool(deployed.get("ok", false)), "deploy 2★ ok")
	var unit = state.find_unit(str(deployed.get("unit_id", "")))
	assert_true(unit != null, "2★ on board")
	if unit != null:
		assert_eq(unit.hp, 12, "2★ hp 12")
		assert_eq(unit.atk, 12, "2★ atk 12")
		assert_true(unit.abilities.has(OUT_ID), "2★ keeps out passive")
		assert_true(unit.abilities.has(IN_ID), "2★ keeps in passive")
	db.free()


func test_luan_shen_enters_standard_pool_with_sixteen_copies() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var pool: Dictionary = db.shop_pools.get("standard_pool", {})
	var found := false
	for entry in pool.get("entries", []):
		if str((entry as Dictionary).get("piece_id", "")) == "luan_shen":
			found = true
	assert_true(found, "luan_shen in pool")
	assert_eq(int((pool.get("copies_by_rarity", {}) as Dictionary).get("3", 0)), 16, "16 copies")
	assert_eq(int(db.get_piece("luan_shen").get("cost", 0)), 3, "cost 3")
	db.free()


func test_outgoing_heads_times_three_and_tails_ceil_third() -> void:
	var abilities := _abilities()
	var heads_state = _state()
	var heads_attacker = _add_luan(heads_state, "player", "p_luan", Vector2i(2, 2))
	var heads_target = _add_unit(heads_state, "enemy", "e_target", Vector2i(2, 3), 200, 1, 3, 1)
	var heads: Dictionary = _attack(heads_state, "p_luan", "e_target", abilities, FixedRNG.new(1))
	assert_true(bool(heads.get("ok", false)), "heads attack ok")
	assert_eq(int(heads.get("damage", 0)), 18, "atk 6 × 3 = 18")
	assert_eq(heads_target.hp, 182, "target 200 -> 182")
	var head_events := _flip_events(heads_state)
	assert_eq(head_events.size(), 1, "one coin flip event")
	var head_event: Dictionary = head_events[0]
	assert_eq(str(head_event.get("type", "")), "coin_flip_out", "out event type")
	assert_eq(str(head_event.get("result", "")), "heads", "heads")
	assert_eq(int(head_event.get("multiplier_num", 0)), 3, "num 3")
	assert_eq(int(head_event.get("multiplier_den", 0)), 1, "den 1")
	assert_eq(int(head_event.get("damage_before", 0)), 6, "before 6")
	assert_eq(int(head_event.get("damage_after", 0)), 18, "after 18")

	var tails_state = _state()
	_add_luan(tails_state, "player", "p_luan", Vector2i(2, 2))
	var tails_target = _add_unit(tails_state, "enemy", "e_target", Vector2i(2, 3), 200, 1, 3, 1)
	var tails: Dictionary = _attack(tails_state, "p_luan", "e_target", abilities, FixedRNG.new(2))
	assert_true(bool(tails.get("ok", false)), "tails attack ok")
	assert_eq(int(tails.get("damage", 0)), 2, "ceil(6/3) = 2")
	assert_eq(tails_target.hp, 198, "target 200 -> 198")
	var tail_event: Dictionary = _flip_events(tails_state)[0]
	assert_eq(str(tail_event.get("result", "")), "tails", "tails")
	assert_eq(int(tail_event.get("multiplier_num", 0)), 1, "num 1")
	assert_eq(int(tail_event.get("multiplier_den", 0)), 3, "den 3")


func test_outgoing_condition_or_and_inclusive_equality() -> void:
	var abilities := _abilities()
	# 同稀有度同星级（含等于）→ 触发。
	var equal_state = _state()
	_add_luan(equal_state, "player", "p_luan", Vector2i(2, 2), 2)
	_add_unit(equal_state, "enemy", "e_equal", Vector2i(2, 3), 100, 1, 3, 2)
	var equal: Dictionary = _attack(equal_state, "p_luan", "e_equal", abilities, FixedRNG.new(1))
	assert_true(bool(equal.get("ok", false)), "equal attack ok")
	assert_eq(_flip_events(equal_state).size(), 1, "equal rarity and star triggers")
	# OR：稀有度更高但星级更低 → 触发。
	var or_state = _state()
	_add_luan(or_state, "player", "p_luan", Vector2i(2, 2), 2)
	_add_unit(or_state, "enemy", "e_rarity", Vector2i(2, 3), 100, 1, 5, 1)
	var rarity_hit: Dictionary = _attack(or_state, "p_luan", "e_rarity", abilities, FixedRNG.new(1))
	assert_true(bool(rarity_hit.get("ok", false)), "higher rarity attack ok")
	assert_eq(_flip_events(or_state).size(), 1, "higher rarity alone triggers (OR)")
	# OR：星级更高但稀有度更低 → 触发。
	var star_state = _state()
	_add_luan(star_state, "player", "p_luan", Vector2i(2, 2), 2)
	_add_unit(star_state, "enemy", "e_star", Vector2i(2, 3), 100, 1, 1, 3)
	var star_hit: Dictionary = _attack(star_state, "p_luan", "e_star", abilities, FixedRNG.new(1))
	assert_true(bool(star_hit.get("ok", false)), "higher star attack ok")
	assert_eq(_flip_events(star_state).size(), 1, "higher star alone triggers (OR)")
	# 两项都更低 → 不触发。
	var none_state = _state()
	var none_attacker = _add_luan(none_state, "player", "p_luan", Vector2i(2, 2), 2)
	_add_unit(none_state, "enemy", "e_low", Vector2i(2, 3), 100, 1, 1, 1)
	var none: Dictionary = _attack(none_state, "p_luan", "e_low", abilities, FixedRNG.new(1))
	assert_true(bool(none.get("ok", false)), "low target attack ok")
	assert_eq(_flip_events(none_state).size(), 0, "both lower does not trigger")
	assert_eq(int(none.get("damage", 0)), none_attacker.atk, "plain ATK damage")


func test_outgoing_does_not_trigger_on_hero() -> void:
	var abilities := _abilities()
	var state = _state()
	_add_luan(state, "player", "p_luan", Vector2i(4, 1))
	var hero = state.get_hero("enemy")
	var result: Dictionary = _attack(state, "p_luan", "enemy_hero", abilities, FixedRNG.new(1))
	assert_true(bool(result.get("ok", false)), "attack hero ok")
	assert_eq(int(result.get("damage", 0)), 3, "rarity 3 points, no coin flip")
	assert_eq(hero.hp, 27, "hero 30 -> 27")
	assert_eq(_flip_events(state).size(), 0, "no coin flip event vs hero")


func test_incoming_heads_ceil_third_and_tails_times_three() -> void:
	var abilities := _abilities()
	var heads_state = _state()
	var heads_target = _add_luan(heads_state, "enemy", "e_luan", Vector2i(2, 3))
	_add_unit(heads_state, "player", "p_attacker", Vector2i(2, 2), 60, 6, 1, 1)
	var heads: Dictionary = _attack(heads_state, "p_attacker", "e_luan", abilities, FixedRNG.new(1))
	assert_true(bool(heads.get("ok", false)), "incoming heads attack ok")
	assert_eq(int(heads.get("damage", 0)), 2, "ceil(6/3) = 2")
	assert_eq(heads_target.hp, 4, "luan 6 -> 4")
	var heads_event: Dictionary = _flip_events(heads_state)[0]
	assert_eq(str(heads_event.get("type", "")), "coin_flip_in", "in event type")
	assert_eq(str(heads_event.get("result", "")), "heads", "heads")
	assert_eq(int(heads_event.get("multiplier_num", 0)), 1, "num 1")
	assert_eq(int(heads_event.get("multiplier_den", 0)), 3, "den 3")

	var tails_state = _state()
	var tails_target = _add_luan(tails_state, "enemy", "e_luan", Vector2i(2, 3))
	_add_unit(tails_state, "player", "p_attacker", Vector2i(2, 2), 60, 6, 1, 1)
	var tails: Dictionary = _attack(tails_state, "p_attacker", "e_luan", abilities, FixedRNG.new(2))
	assert_true(bool(tails.get("ok", false)), "incoming tails attack ok")
	assert_eq(int(tails.get("damage", 0)), 18, "6 × 3 = 18")
	assert_eq(int(tails.get("target_hp", -1)), 0, "reported target hp 0")
	assert_true(tails_target.hp <= 0, "luan 6 - 18 is lethal")
	var tails_event: Dictionary = _flip_events(tails_state)[0]
	assert_eq(str(tails_event.get("result", "")), "tails", "tails")
	assert_eq(int(tails_event.get("damage_before", 0)), 6, "before 6")
	assert_eq(int(tails_event.get("damage_after", 0)), 18, "after 18")


func test_incoming_condition_and_and_hero_attacker_excluded() -> void:
	var abilities := _abilities()
	# AND：稀有度更低但星级更高 → 不触发。
	var star_state = _state()
	_add_luan(star_state, "enemy", "e_luan", Vector2i(2, 3), 1)
	_add_unit(star_state, "player", "p_attacker", Vector2i(2, 2), 60, 6, 1, 2)
	var star_hit: Dictionary = _attack(star_state, "p_attacker", "e_luan", abilities, FixedRNG.new(1))
	assert_true(bool(star_hit.get("ok", false)), "attack ok")
	assert_eq(_flip_events(star_state).size(), 0, "higher attacker star blocks AND condition")
	assert_eq(int(star_hit.get("damage", 0)), 6, "plain ATK 6")
	# AND：两项都小于等于 → 触发（含等于）。
	var both_state = _state()
	_add_luan(both_state, "enemy", "e_luan", Vector2i(2, 3), 2)
	_add_unit(both_state, "player", "p_attacker", Vector2i(2, 2), 60, 6, 2, 1)
	var both: Dictionary = _attack(both_state, "p_attacker", "e_luan", abilities, FixedRNG.new(1))
	assert_true(bool(both.get("ok", false)), "attack ok")
	assert_eq(_flip_events(both_state).size(), 1, "both <= triggers")
	# 英雄普攻不触发（即使数值更小）。
	var hero_state = _state()
	var target = _add_luan(hero_state, "enemy", "e_luan", Vector2i(3, 6))
	hero_state.get_player("player").shop_level = 5
	var hero_hit: Dictionary = _attack(
		hero_state, "player_hero", "e_luan", abilities, FixedRNG.new(2)
	)
	assert_true(bool(hero_hit.get("ok", false)), "hero attack ok")
	assert_eq(_flip_events(hero_state).size(), 0, "hero basic attack does not trigger")
	assert_eq(target.hp, 1, "30 - 1... hero damage 5 - coin not applied; hp 6-5=1")
