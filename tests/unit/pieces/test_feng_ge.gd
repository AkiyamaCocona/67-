extends "res://tests/test_case.gd"

## 峰哥 `feng_ge` 棋子数据 / 属性成长 / 射程与移动 / 英雄伤害测试。

const ConfigScript := preload("res://autoload/config_db.gd")
const MatchStateScript := preload("res://core/model/match_state.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const StarRulesScript := preload("res://core/rules/star_rules.gd")
const MovementRulesScript := preload("res://core/rules/movement_rules.gd")
const KeywordRulesScript := preload("res://core/rules/keyword_rules.gd")
const AttackDamageRulesScript := preload("res://core/rules/attack_damage_rules.gd")
const TargetingRulesScript := preload("res://core/rules/targeting_rules.gd")

const STAR_SCALING := {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]}


func _data() -> Dictionary:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var piece: Dictionary = (db.pieces.get("feng_ge", {}) as Dictionary).duplicate(true)
	db.free()
	return piece


func _state():
	var state = MatchStateScript.new()
	assert_true(state.setup(
		{
			"first_side": "player",
			"max_rounds": 30,
			"heroes": {"player": "h_p", "enemy": "h_e"},
			"star_scaling": STAR_SCALING,
		},
		{
			"h_p": {"is_hero": true, "rarity": 0, "attack_pattern": "any",
				"move_pattern": "any", "stats": {"hp": 30, "atk": 10, "mov": 1, "rng": 1}},
			"h_e": {"is_hero": true, "rarity": 0, "attack_pattern": "any",
				"move_pattern": "any", "stats": {"hp": 30, "atk": 10, "mov": 1, "rng": 1}},
		},
		{
			"cols": 8,
			"rows": 8,
			"deployment": {"player": {"rows": [6, 7]}, "enemy": {"rows": [0, 1]}},
			"hero_start": {"player": {"col": 3, "row": 7}, "enemy": {"col": 4, "row": 0}},
		}
	), "state setup")
	MatchFlowScript.start_match(state)
	return state


func test_star_growth_uses_global_scaling() -> void:
	var piece := _data()
	for spec in [[1, 8, 16], [2, 16, 32], [3, 32, 64]]:
		var star := int(spec[0])
		var base: Dictionary = StarRulesScript.base_stats_for(piece, star, STAR_SCALING)
		assert_eq(int(base.get("hp", 0)), int(spec[1]), "%d★ hp" % star)
		assert_eq(int(base.get("atk", 0)), int(spec[2]), "%d★ atk" % star)
		var unit = BattleUnitScript.new()
		unit.setup_from_data("p_feng", "feng_ge", piece, "player", Vector2i(3, 6), star)
		StarRulesScript.apply_to_unit(unit, piece, STAR_SCALING)
		assert_eq(int(unit.hp), int(spec[1]), "%d★ unit hp" % star)
		assert_eq(int(unit.max_hp), int(spec[1]), "%d★ unit max_hp" % star)
		assert_eq(int(unit.atk), int(spec[2]), "%d★ unit atk" % star)
		assert_eq(int(unit.mov), 3, "%d★ mov unchanged" % star)
		assert_eq(int(unit.rng), 2, "%d★ rng unchanged" % star)
		assert_true(unit.abilities.has("feng_ge_yundun"), "%d★ has echo passive" % star)


func test_keywords_and_flags() -> void:
	var piece := _data()
	var flags: Dictionary = piece.get("flags", {})
	assert_false(bool(flags.get("unique", true)), "unique false")
	assert_true(bool(flags.get("copyable", false)), "copyable true")
	assert_true(bool(flags.get("shop_eligible", false)), "shop_eligible true")
	assert_true(bool(flags.get("sellable", false)), "sellable true")
	assert_true(bool(flags.get("benchable", false)), "benchable true")
	var innate := KeywordRulesScript.innate_keywords(piece, 1)
	assert_eq(int(innate.get("divine_shield", 0)), 1, "innate divine_shield 1 layer")
	assert_eq(str(piece.get("visual", {}).get("theme", "")), "earth", "earth theme")
	assert_false(piece.has("token_bg"), "no external art token_bg")


func test_range_2c_and_move_3m() -> void:
	var state = _state()
	var piece := _data()
	var unit = BattleUnitScript.new()
	unit.setup_from_data("p_feng", "feng_ge", piece, "player", Vector2i(3, 5), 1)
	unit.entry_seq = state.next_entry_seq()
	state.get_player("player").add_unit(unit)
	assert_true(state.board.place("p_feng", Vector2i(3, 5)), "place feng")
	# 2C 切比雪夫 24 格；中心格不可达。
	var attack_cells: Array = TargetingRulesScript.attack_cells(unit)
	assert_eq(attack_cells.size(), 24, "2C = 24 cells")
	assert_false(attack_cells.has(Vector2i(3, 5)), "center excluded")
	assert_true(attack_cells.has(Vector2i(1, 3)), "corner in range")
	assert_false(attack_cells.has(Vector2i(0, 2)), "distance 3 out of range")
	# 4 方向 BFS 3 步（仅查正交方向数量与对角线禁止）。
	assert_eq(str(unit.move_pattern), "orthogonal", "4-way movement pattern")
	var reachable: Dictionary = MovementRulesScript.reachable_cells(state.board, unit)
	assert_true(reachable.has(Vector2i(0, 5)), "3 steps left")
	assert_true(reachable.has(Vector2i(3, 2)), "3 steps up")
	assert_false(reachable.has(Vector2i(3, 1)), "4 steps up unreachable")


func test_rarity_three_damage_to_hero() -> void:
	var state = _state()
	var piece := _data()
	var unit = BattleUnitScript.new()
	unit.setup_from_data("p_feng", "feng_ge", piece, "player", Vector2i(3, 6), 1)
	unit.entry_seq = state.next_entry_seq()
	state.get_player("player").add_unit(unit)
	assert_true(state.board.place("p_feng", Vector2i(3, 6)), "place feng")
	var raw := AttackDamageRulesScript.attack_damage_for(state, unit, state.get_hero("enemy"), {})
	assert_eq(int(raw), 3, "rarity 3 points to hero")
