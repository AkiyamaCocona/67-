extends "res://tests/test_case.gd"

## UnitDamage.apply 统一伤害入口：新增 applied（减半后结算值）与 halved（是否减半），
## 保留旧键 blocked / hp_lost / shield_broken / immune；hp_lost 语义不变。

const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const UnitDamageScript = preload("res://core/rules/unit_damage.gd")
const JINGANG := "monkey_enhance_jingang"


func _unit(hp := 20):
	var unit = BattleUnitScript.new()
	unit.setup_from_data("u", "ink_blade", {
		"rarity": 1,
		"stats": {"hp": hp, "atk": 3, "mov": 2, "rng": 1},
	}, "enemy", Vector2i(2, 2), 1)
	return unit


func test_result_shape_includes_new_keys_and_keeps_old() -> void:
	var unit = _unit()
	var hit: Dictionary = UnitDamageScript.apply(unit, 5)
	for key in ["blocked", "hp_lost", "shield_broken", "immune", "applied", "halved"]:
		assert_true(hit.has(key), "result has " + key)
	assert_eq(int(hit.applied), 5, "no jingang -> applied is raw")
	assert_false(bool(hit.halved), "no halving")
	assert_eq(int(hit.hp_lost), 5, "hp_lost unchanged")
	assert_eq(unit.hp, 15, "20 - 5")


func test_applied_is_halved_value_and_hp_lost_follows_it() -> void:
	var unit = _unit(20)
	unit.add_enhancement(JINGANG)
	var hit: Dictionary = UnitDamageScript.apply(unit, 5)
	assert_eq(int(hit.applied), 3, "ceil(5/2)=3")
	assert_true(bool(hit.halved), "halved true")
	assert_eq(int(hit.hp_lost), 3, "hp lost halved")
	assert_eq(unit.hp, 17, "20 - 3")


func test_zero_and_negative_amount_do_not_halve() -> void:
	var unit = _unit()
	unit.add_enhancement(JINGANG)
	var zero: Dictionary = UnitDamageScript.apply(unit, 0)
	assert_eq(int(zero.applied), 0, "zero applied")
	assert_false(bool(zero.halved), "zero not halved")
	var negative: Dictionary = UnitDamageScript.apply(unit, -3)
	assert_eq(int(negative.applied), 0, "negative applied")
	assert_eq(unit.hp, 20, "hp untouched")


func test_shield_block_keeps_applied_zero() -> void:
	var unit = _unit()
	unit.add_enhancement(JINGANG)
	unit.add_trait("divine_shield")
	unit.keyword_stacks["divine_shield"] = 1
	var hit: Dictionary = UnitDamageScript.apply(unit, 5)
	assert_true(bool(hit.blocked), "shield blocked")
	assert_eq(int(hit.applied), 0, "no damage applied")
	assert_false(bool(hit.halved), "halving not reached")
	assert_eq(unit.hp, 20, "hp unchanged")


func test_lethal_sets_pending_death_after_halving() -> void:
	var unit = _unit(2)
	unit.add_enhancement(JINGANG)
	var hit: Dictionary = UnitDamageScript.apply(unit, 4)
	assert_eq(int(hit.applied), 2, "4 halved to 2")
	assert_true(unit.pending_death, "fatal after halving")
	assert_eq(int(hit.hp_lost), 2, "hp lost 2")
	assert_eq(unit.hp, 0, "hp 0")
