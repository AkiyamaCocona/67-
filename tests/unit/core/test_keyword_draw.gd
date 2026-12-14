extends "res://tests/test_case.gd"

## 关键词抽取（2026-12-14 用户确认）：
## 有效份数即时计算、不可重复项过滤、反伤可叠加上限 99、
## 破盾的圣盾算失去、隐身中的嘲讽仍算拥有、全部满层时不抽。

const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const KeywordRulesScript = preload("res://core/rules/keyword_rules.gd")
const KeywordDrawRulesScript = preload("res://core/rules/keyword_draw_rules.gd")


class SeqRNG:
	var queue: Array = []
	var calls := 0

	func randi_range(from: int, to: int) -> int:
		calls += 1
		var value: int = int(queue.pop_front()) if not queue.is_empty() else from
		return clampi(value, from, to)


func _unit(traits: Array = [], values: Dictionary = {}):
	var unit = BattleUnitScript.new()
	unit.setup_from_data("u1", "huge_root", {
		"rarity": 1,
		"stats": {"hp": 2, "atk": 2, "mov": 1, "rng": 1},
		"traits": traits,
		"keyword_values": values,
	}, "player", Vector2i(0, 0))
	return unit


func _pool() -> Array:
	return [
		{"keyword": "divine_shield", "shares": 1, "max_stacks": 1},
		{"keyword": "taunt", "shares": 1, "max_stacks": 1},
		{"keyword": "windfury", "shares": 1, "max_stacks": 1},
		{"keyword": "lifesteal", "shares": 1, "max_stacks": 1},
		{"keyword": "thorns", "shares": 1, "max_stacks": 99},
	]


func _option(chance := 20) -> Dictionary:
	return {"keyword_chance": chance, "keyword_pool": _pool()}


func test_equal_shares_hit_each_keyword_in_order() -> void:
	var expected := ["divine_shield", "taunt", "windfury", "lifesteal", "thorns"]
	for i in expected.size():
		var unit = _unit()
		var rng := SeqRNG.new()
		rng.queue = [20, i + 1]
		var result: Dictionary = KeywordDrawRulesScript.draw_from_option(
			unit, _option(), rng
		)
		assert_eq(str(result.get("keyword", "")), expected[i], "draw %d" % i)
		assert_true(unit.has_trait(expected[i]), "keyword applied")


func test_chance_failure_costs_one_roll_and_gives_nothing() -> void:
	var unit = _unit()
	var rng := SeqRNG.new()
	rng.queue = [21]
	var result: Dictionary = KeywordDrawRulesScript.draw_from_option(
		unit, _option(), rng
	)
	assert_eq(str(result.get("keyword", "")), "", "no keyword on failed chance")
	assert_eq(rng.calls, 1, "only the chance roll")
	assert_eq(unit.traits.size(), 0, "nothing applied")


func test_owned_non_stackable_is_filtered_out() -> void:
	var unit = _unit(["taunt"])
	var rng := SeqRNG.new()
	rng.queue = [20, 1]
	var result: Dictionary = KeywordDrawRulesScript.draw_from_option(
		unit, _option(), rng
	)
	assert_eq(str(result.get("keyword", "")), "divine_shield", "first eligible")
	assert_eq(rng.calls, 2, "chance + draw")

	var second = _unit(["taunt"])
	var rng2 := SeqRNG.new()
	rng2.queue = [20, 4]
	KeywordDrawRulesScript.draw_from_option(second, _option(), rng2)
	assert_eq(second.keyword_value("thorns"), 1, "last of four eligible is thorns")
	assert_eq(second.keyword_value("taunt"), 1, "taunt never duplicated")


func test_thorns_stacks_and_caps() -> void:
	var unit = _unit()
	for i in range(3):
		var rng := SeqRNG.new()
		rng.queue = [20, 5]
		KeywordDrawRulesScript.draw_from_option(unit, _option(), rng)
	assert_eq(unit.keyword_value("thorns"), 3, "thorns stacks per draw")

	unit.set_keyword("thorns", 99)
	var rng2 := SeqRNG.new()
	rng2.queue = [20, 1]
	var result: Dictionary = KeywordDrawRulesScript.draw_from_option(
		unit, _option(), rng2
	)
	assert_ne(str(result.get("keyword", "")), "thorns", "capped thorns is not eligible")


func test_broken_shield_becomes_eligible_again() -> void:
	var unit = _unit(["divine_shield"])
	assert_eq(
		KeywordDrawRulesScript.eligible_entries(unit, _pool()).size(), 4,
		"active shield is owned"
	)
	KeywordRulesScript.break_divine_shield(unit)
	assert_eq(
		KeywordDrawRulesScript.eligible_entries(unit, _pool()).size(), 5,
		"broken shield counts as lost"
	)


func test_stealthed_taunt_still_counts_as_owned() -> void:
	var unit = _unit(["taunt"])
	unit.begin_stealth(6)
	assert_eq(
		KeywordDrawRulesScript.eligible_entries(unit, _pool()).size(), 4,
		"stealth only suppresses taunt, does not lose it"
	)


func test_all_owned_and_thorns_capped_does_not_roll() -> void:
	var unit = _unit(
		["divine_shield", "taunt", "windfury", "lifesteal", "thorns"],
		{"thorns": 99}
	)
	var rng := SeqRNG.new()
	var result: Dictionary = KeywordDrawRulesScript.draw_from_option(
		unit, _option(), rng
	)
	assert_true(result.is_empty(), "no eligible keyword")
	assert_eq(rng.calls, 0, "no random roll at all")


func test_no_rng_does_not_draw() -> void:
	var unit = _unit()
	var result: Dictionary = KeywordDrawRulesScript.draw_from_option(
		unit, _option(), null
	)
	assert_true(result.is_empty(), "no rng, no draw")
	assert_eq(unit.traits.size(), 0, "nothing applied")
