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
