extends "res://tests/test_case.gd"

const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const DamagePipelineScript = preload("res://core/rules/damage_pipeline.gd")


func _unit(id: String, side: String, hp: int, atk: int):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(id, id, {
		"stats": {"hp": hp, "atk": atk, "mov": 2, "rng": 1},
		"rarity": 1,
	}, side, Vector2i.ZERO)
	return unit


func test_physical_damage_has_no_defense_term() -> void:
	var source = _unit("s", "player", 70, 20)
	var target = _unit("t", "enemy", 70, 0)
	target.damage_reduction = 0.0
	assert_eq(DamagePipelineScript.compute_damage(source, target, 1.0, 0, "physical"), 20)


func test_generic_damage_reduction() -> void:
	var source = _unit("s", "player", 70, 20)
	var target = _unit("t", "enemy", 70, 0)
	target.damage_reduction = 0.25
	assert_eq(DamagePipelineScript.compute_damage(source, target, 1.0, 0, "physical"), 15)
	assert_eq(DamagePipelineScript.compute_damage(source, target, 1.0, 0, "true"), 20)


func test_crit() -> void:
	var source = _unit("s", "player", 70, 20)
	var target = _unit("t", "enemy", 70, 0)
	assert_eq(
		DamagePipelineScript.compute_damage(source, target, 1.0, 0, "physical", true, 1.0, 1.5, 0.0),
		30
	)


func test_true_damage() -> void:
	var source = _unit("s", "player", 70, 20)
	var target = _unit("t", "enemy", 70, 0)
	target.damage_reduction = 0.5
	assert_eq(DamagePipelineScript.compute_damage(source, target, 1.0, 0, "true"), 20)


func test_true_damage_ignores_generic_reduction_but_keeps_vulnerability() -> void:
	var source = _unit("s", "player", 70, 20)
	var target = _unit("t", "enemy", 70, 0)
	target.damage_reduction = 0.5
	target.damage_taken_multiplier = 1.5
	assert_eq(DamagePipelineScript.compute_damage(source, target, 1.0, 0, "physical"), 15)
	assert_eq(DamagePipelineScript.compute_damage(source, target, 1.0, 0, "true"), 30)


func test_minimum_one() -> void:
	var source = _unit("s", "player", 70, 1)
	var target = _unit("t", "enemy", 70, 0)
	target.damage_reduction = 0.9
	assert_eq(DamagePipelineScript.compute_damage(source, target, 1.0, 0, "physical"), 1)


func test_apply_damage() -> void:
	var source = _unit("s", "player", 70, 20)
	var target = _unit("t", "enemy", 70, 0)
	assert_eq(DamagePipelineScript.apply_damage(source, target, 1.0), 20)
	assert_eq(target.hp, 50)


func test_hero_damage_is_guarded() -> void:
	var source = _unit("s", "player", 70, 20)
	var target = _unit("t", "enemy", 30, 10)
	target.is_hero = true
	assert_eq(DamagePipelineScript.compute_damage(source, target, 1.0), 0)
