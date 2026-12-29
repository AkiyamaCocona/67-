extends TestCase

## 星级基础属性：默认值按数据属性 × 星级倍率，
## 棋子可用可选字段 stats_by_star 覆盖某星级的默认 hp/atk。

const StarRulesScript = preload("res://core/rules/star_rules.gd")


func test_base_stats_follow_star_scaling() -> void:
	var piece := {"stats": {"hp": 70, "atk": 12}}
	var scaling := {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]}
	assert_eq(int(StarRulesScript.base_stats_for(piece, 1, scaling)["hp"]), 70)
	assert_eq(int(StarRulesScript.base_stats_for(piece, 2, scaling)["hp"]), 140)
	assert_eq(int(StarRulesScript.base_stats_for(piece, 3, scaling)["atk"]), 48)


func test_stats_by_star_overrides_default_values() -> void:
	var piece := {
		"stats": {"hp": 70, "atk": 12},
		"stats_by_star": {
			"2": {"hp": 137, "atk": 21},
			"3": {"hp": 300, "atk": 40},
		},
	}
	var scaling := {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]}
	var star_two := StarRulesScript.base_stats_for(piece, 2, scaling)
	assert_eq(int(star_two["hp"]), 137, "overridden hp wins over scaling")
	assert_eq(int(star_two["atk"]), 21, "overridden atk wins over scaling")
	var star_three := StarRulesScript.base_stats_for(piece, 3, scaling)
	assert_eq(int(star_three["hp"]), 300)
	assert_eq(int(star_three["atk"]), 40)


func test_stats_by_star_missing_star_falls_back_to_scaling() -> void:
	var piece := {
		"stats": {"hp": 70, "atk": 12},
		"stats_by_star": {"3": {"hp": 300, "atk": 40}},
	}
	var star_one := StarRulesScript.base_stats_for(piece, 1, {})
	assert_eq(int(star_one["hp"]), 70, "missing override falls back to stats")
	assert_eq(int(star_one["atk"]), 12)
	var star_two := StarRulesScript.base_stats_for(
		piece, 2, {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]}
	)
	assert_eq(int(star_two["hp"]), 140)


func test_stats_by_star_optional_mov_rng_override() -> void:
	var piece := {
		"stats": {"hp": 16, "atk": 12, "mov": 2, "rng": 2},
		"stats_by_star": {
			"1": {"hp": 16, "atk": 12, "mov": 2, "rng": 2},
			"2": {"hp": 32, "atk": 24, "mov": 3, "rng": 2},
			"3": {"hp": 64, "atk": 48, "mov": 3, "rng": 3},
		},
	}
	var scaling := {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]}
	var s2 := StarRulesScript.base_stats_for(piece, 2, scaling)
	assert_eq(int(s2.get("mov", -1)), 3, "2★ mov override returned")
	assert_eq(int(s2.get("rng", -1)), 2, "2★ rng override returned")
	var s3 := StarRulesScript.base_stats_for(piece, 3, scaling)
	assert_eq(int(s3.get("mov", -1)), 3, "3★ mov override")
	assert_eq(int(s3.get("rng", -1)), 3, "3★ rng override")
	# 覆盖缺 mov/rng 时不返回该键（旧棋子行为不变）。
	var legacy := {"stats": {"hp": 10, "atk": 3, "mov": 1, "rng": 1},
		"stats_by_star": {"2": {"hp": 20, "atk": 6}}}
	var old2 := StarRulesScript.base_stats_for(legacy, 2, scaling)
	assert_false(old2.has("mov"), "no mov key when override omits it")
	assert_false(old2.has("rng"), "no rng key when override omits it")
	# apply_to_unit 写入 mov/rng 覆盖，且不触碰旧棋子字段。
	var BattleUnitScript := preload("res://core/model/battle_unit.gd")
	var unit = BattleUnitScript.new()
	unit.setup_from_data("u1", "xiaoxue", piece, "player", Vector2i(0, 0), 2)
	assert_eq(unit.mov, 3, "setup_from_data applies star mov override")
	assert_eq(unit.rng, 2, "setup_from_data applies star rng override")
	StarRulesScript.apply_to_unit(unit, piece, scaling)
	assert_eq(unit.max_hp, 32, "2★ hp")
	assert_eq(unit.atk, 24, "2★ atk")
	assert_eq(unit.mov, 3, "apply_to_unit writes mov")
	var old_unit = BattleUnitScript.new()
	old_unit.setup_from_data("u2", "legacy", legacy, "player", Vector2i(0, 0), 2)
	old_unit.mov = 7
	StarRulesScript.apply_to_unit(old_unit, legacy, scaling)
	assert_eq(old_unit.mov, 7, "legacy piece mov untouched without override key")


func test_bonuses_still_add_on_top_of_override() -> void:
	var piece := {
		"stats": {"hp": 70, "atk": 12},
		"stats_by_star": {"2": {"hp": 137, "atk": 21}},
	}
	var stats := StarRulesScript.stats_for(
		piece, 2, {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]},
		{"hp": 10, "atk": 3}
	)
	assert_eq(int(stats["hp"]), 147, "permanent bonuses add to overridden base")
	assert_eq(int(stats["atk"]), 24)
