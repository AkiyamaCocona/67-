extends "res://tests/test_case.gd"

## 技能金币费用叶子 AbilityCostRules：
## - gold_cost_by_star 按星级优先（键 "1"/"2"/"3"，兼容 int 键，允许子集）；
## - 缺省 / 非法回退 base gold_cost；返回值恒 0..99；
## - JSON 整数为 float（3.0）按整数接受；非整数 float / string / bool / 负数 / 超界非法。

const AbilityCostRulesScript := preload("res://core/rules/ability_cost_rules.gd")


func test_gold_cost_by_star_resolution() -> void:
	var ability := {
		"gold_cost": 3,
		"gold_cost_by_star": {"1": 3, "2": 2, "3": 1},
	}
	assert_eq(AbilityCostRulesScript.gold_cost_for(ability, 1), 3, "1★ 3 gold")
	assert_eq(AbilityCostRulesScript.gold_cost_for(ability, 2), 2, "2★ 2 gold")
	assert_eq(AbilityCostRulesScript.gold_cost_for(ability, 3), 1, "3★ 1 gold")
	assert_eq(AbilityCostRulesScript.gold_cost_for(ability, 0), 3, "star clamps to 1")
	assert_eq(AbilityCostRulesScript.gold_cost_for(ability, 9), 1, "star clamps to 3")
	assert_eq(AbilityCostRulesScript.gold_cost_for(ability), 3, "default star = 1")
	# 允许子集：缺失星级回退 base gold_cost。
	var subset := {"gold_cost": 4, "gold_cost_by_star": {"2": 2}}
	assert_eq(AbilityCostRulesScript.gold_cost_for(subset, 1), 4, "missing star 1 -> base 4")
	assert_eq(AbilityCostRulesScript.gold_cost_for(subset, 2), 2, "present star 2 -> 2")
	assert_eq(AbilityCostRulesScript.gold_cost_for(subset, 3), 4, "missing star 3 -> base 4")
	# 兼容 int 键。
	var int_keys := {"gold_cost": 4, "gold_cost_by_star": {2: 5}}
	assert_eq(AbilityCostRulesScript.gold_cost_for(int_keys, 2), 5, "int key star 2")
	assert_eq(AbilityCostRulesScript.gold_cost_for(int_keys, 1), 4, "int key missing star 1")
	# JSON 整数解析为 float（整值）也接受。
	var json_like := {"gold_cost": 3.0, "gold_cost_by_star": {"1": 3.0, "2": 2.0, "3": 1.0}}
	assert_eq(AbilityCostRulesScript.gold_cost_for(json_like, 1), 3, "float 3.0 -> 3")
	assert_eq(AbilityCostRulesScript.gold_cost_for(json_like, 2), 2, "float 2.0 -> 2")
	assert_eq(AbilityCostRulesScript.gold_cost_for(json_like, 3), 1, "float 1.0 -> 1")
	# 0 金合法。
	var free := {"gold_cost": 2, "gold_cost_by_star": {"1": 0}}
	assert_eq(AbilityCostRulesScript.gold_cost_for(free, 1), 0, "zero cost allowed")
	# 缺省 / 空表 / 非表回退 base；无 gbase 时默认 0。
	assert_eq(AbilityCostRulesScript.gold_cost_for({"gold_cost": 6}, 2), 6, "no table -> base")
	assert_eq(
		AbilityCostRulesScript.gold_cost_for({"gold_cost": 6, "gold_cost_by_star": {}}, 2),
		6, "empty table -> base"
	)
	assert_eq(
		AbilityCostRulesScript.gold_cost_for(
			{"gold_cost": 6, "gold_cost_by_star": "bad"}, 2
		), 6, "non-dict table -> base"
	)
	assert_eq(AbilityCostRulesScript.gold_cost_for({}, 2), 0, "missing gold_cost -> 0")
	# 非法值 / 越界回退 base（不返回 -1 / >99）。
	for bad in ["2", 2.5, true, null, -1, 100]:
		var ab := {"gold_cost": 3, "gold_cost_by_star": {"2": bad}}
		assert_eq(
			AbilityCostRulesScript.gold_cost_for(ab, 2), 3,
			"invalid table value %s falls back to base" % str(bad)
		)
	assert_eq(
		AbilityCostRulesScript.gold_cost_for({"gold_cost": 150}, 1), 0,
		"invalid base falls back to 0"
	)
	assert_eq(
		AbilityCostRulesScript.gold_cost_for({"gold_cost": -3}, 1), 0,
		"negative base falls back to 0"
	)
