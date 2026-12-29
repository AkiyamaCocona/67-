extends "res://tests/test_case.gd"

## 通用词条：先攻免除上场当回合的召唤失调，但不增加本回合行动次数。

const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const KeywordRulesScript = preload("res://core/rules/keyword_rules.gd")


func _unit(traits: Array = []):
	var unit = BattleUnitScript.new()
	unit.setup_from_data("u1", "monkey_king", {
		"rarity": 1,
		"stats": {"hp": 3, "atk": 3, "mov": 2, "rng": 1},
		"traits": traits,
	}, "player", Vector2i(0, 0))
	return unit


func test_dodge_helpers_innate_unlock_and_add_keyword() -> void:
	var piece := {
		"traits": [],
		"keyword_unlocks": [{"keyword": "dodge", "min_star": 2}],
		"keyword_values": {"dodge": 30},
	}
	var unlock_leaf := preload("res://core/rules/keyword_unlock_rules.gd")
	assert_true(unlock_leaf.is_valid_unlock({"keyword": "dodge", "min_star": 2}), "valid unlock")
	assert_false(unlock_leaf.is_valid_unlock({"keyword": "", "min_star": 2}), "empty keyword invalid")
	assert_false(unlock_leaf.is_valid_unlock({"keyword": "dodge", "min_star": 4}), "min_star > 3 invalid")
	assert_eq(unlock_leaf.unlocked_keyword_ids(piece, 1), [], "1★ no unlock")
	assert_eq(unlock_leaf.unlocked_keyword_ids(piece, 2), ["dodge"], "2★ unlock")
	assert_true(unlock_leaf.has_unlock_entry(piece, "dodge", 3), "3★ has unlock entry")
	assert_false(unlock_leaf.has_unlock_entry(piece, "dodge", 1), "1★ no unlock entry")
	var innate1 := KeywordRulesScript.innate_keywords(piece, 1)
	assert_false(innate1.has("dodge"), "innate_keywords 1★ excludes dodge")
	var innate2 := KeywordRulesScript.innate_keywords(piece, 2)
	assert_eq(int(innate2.get("dodge", 0)), 30, "innate_keywords 2★ includes dodge 30")
	var unit = BattleUnitScript.new()
	unit.setup_from_data("u2", "xiaoxue", piece, "player", Vector2i(0, 0), 2)
	assert_true(unit.has_trait("dodge"), "setup includes unlocked keyword trait")
	assert_eq(KeywordRulesScript.dodge_chance(unit), 30, "granted dodge 30")
	assert_true(KeywordRulesScript.has_dodge(unit), "has_dodge true")
	assert_eq(KeywordRulesScript.DODGE_DEFAULT_CHANCE, 30, "default chance constant")
	# add_keyword 对 dodge 取 max，不把 30 压成 1。
	var added: Dictionary = KeywordRulesScript.add_keyword(unit, "dodge", 45)
	assert_eq(int(added.get("stacks", 0)), 45, "dodge max takes larger value")
	assert_eq(KeywordRulesScript.dodge_chance(unit), 45, "stacks updated to 45")
	var lower: Dictionary = KeywordRulesScript.add_keyword(unit, "dodge", 10)
	assert_eq(int(lower.get("stacks", 0)), 45, "lower value does not reduce dodge")
	assert_eq(KeywordRulesScript.add_keyword(unit, "dodge", 1).get("stacks", 0), 45, "1 does not overwrite 45")
	# apply_innate_star_values 只为解锁且缺失的补写（不复活已消耗的 base traits）。
	var piece2 := {
		"traits": ["divine_shield"],
		"keyword_unlocks": [{"keyword": "dodge", "min_star": 2}],
		"keyword_values": {"dodge": 30},
	}
	var unit2 = BattleUnitScript.new()
	unit2.setup_from_data("u3", "mixed", piece2, "player", Vector2i(0, 0), 2)
	assert_true(unit2.has_trait("dodge"), "dodge from innate")
	KeywordRulesScript.remove_keyword(unit2, "divine_shield")
	KeywordRulesScript.remove_keyword(unit2, "dodge")
	KeywordRulesScript.apply_innate_star_values(unit2, piece2)
	assert_false(unit2.has_trait("divine_shield"), "consumed base trait not resurrected")
	assert_true(unit2.has_trait("dodge"), "missing unlocked keyword restored at star")
	assert_eq(KeywordRulesScript.dodge_chance(unit2), 30, "restored dodge value 30")
	# apply_star_keyword_values（三合）补入解锁关键词。
	var merged := KeywordRulesScript.apply_star_keyword_values({}, piece, 2)
	assert_eq(int(merged.get("dodge", 0)), 30, "merge helper adds unlocked dodge 30")
	var merged1 := KeywordRulesScript.apply_star_keyword_values({}, piece, 1)
	assert_false(merged1.has("dodge"), "1★ merge does not add dodge")


func test_piece_data_traits_load_into_unit() -> void:
	var unit = _unit(["first_strike"])
	assert_true(unit.has_trait("first_strike"), "trait loaded from piece data")
	assert_true(KeywordRulesScript.has_first_strike(unit), "first strike helper")


func test_first_strike_skips_summoning_sickness() -> void:
	var unit = _unit(["first_strike"])
	KeywordRulesScript.mark_summoned(unit)
	assert_true(unit.summoned_this_turn, "still recorded as summoned")
	assert_false(unit.entered_board_this_turn, "first strike is not summoning sick")


func test_normal_unit_stays_sick() -> void:
	var unit = _unit()
	KeywordRulesScript.mark_summoned(unit)
	assert_true(unit.summoned_this_turn, "summoned")
	assert_true(unit.entered_board_this_turn, "without the keyword the unit is sick")


func test_mark_summoned_keeps_used_action() -> void:
	var unit = _unit(["first_strike"])
	unit.has_acted_this_turn = true
	KeywordRulesScript.mark_summoned(unit)
	assert_true(unit.has_acted_this_turn, "redeploying does not refill the action")
