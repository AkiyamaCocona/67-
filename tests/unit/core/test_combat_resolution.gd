extends "res://tests/test_case.gd"

## CombatResolution.resolve_basic_attack：reported_damage 取 UnitDamage.apply.applied
## （圣盾挡下为 0），反伤事件携带减半后 damage / jingang_halved / hp_lost。

const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const CombatResolutionScript = preload("res://core/rules/combat_resolution.gd")
const KeywordRulesScript = preload("res://core/rules/keyword_rules.gd")
const JINGANG := "monkey_enhance_jingang"


func _unit(id: String, side: String, hp := 40, atk := 5):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(id, "ink_blade", {
		"rarity": 1, "attack_pattern": "any",
		"abilities": ["basic_attack"],
		"stats": {"hp": hp, "atk": atk, "mov": 2, "rng": 1},
	}, side, Vector2i(2, 2), 1)
	return unit


func _thorns_event(result: Dictionary) -> Dictionary:
	for raw in result.get("events", []):
		if typeof(raw) == TYPE_DICTIONARY \
			and str((raw as Dictionary).get("type", "")) == "thorns_triggered":
			return raw
	return {}


func test_reported_damage_uses_applied_after_halving() -> void:
	var attacker = _unit("a", "player")
	var target = _unit("e", "enemy")
	target.add_enhancement(JINGANG)
	var result: Dictionary = CombatResolutionScript.resolve_basic_attack(
		null, attacker, target, 5
	)
	assert_eq(int(result.reported_damage), 3, "ceil(5/2)=3")
	assert_eq(int(result.damage), 3, "hp lost 3")
	assert_eq(target.hp, 37, "40 - 3")


func test_reported_damage_zero_when_blocked() -> void:
	var attacker = _unit("a", "player")
	var target = _unit("e", "enemy")
	target.add_enhancement(JINGANG)
	KeywordRulesScript.add_keyword(target, "divine_shield")
	var result: Dictionary = CombatResolutionScript.resolve_basic_attack(
		null, attacker, target, 5
	)
	assert_true(bool(result.blocked), "blocked")
	assert_eq(int(result.reported_damage), 0, "blocked reports 0")
	assert_eq(target.hp, 40, "hp unchanged")


func test_thorns_event_carries_halved_values() -> void:
	var attacker = _unit("a", "player", 40, 5)
	attacker.add_enhancement(JINGANG)
	var target = _unit("e", "enemy")
	KeywordRulesScript.add_keyword(target, "thorns", 6)
	var result: Dictionary = CombatResolutionScript.resolve_basic_attack(
		null, attacker, target, 3
	)
	var event := _thorns_event(result)
	assert_eq(int(event.get("value", -1)), 6, "raw thorns 6")
	assert_eq(int(event.get("damage", -1)), 3, "ceil(6/2)=3")
	assert_true(bool(event.get("jingang_halved", false)), "halved flag")
	assert_eq(int(event.get("hp_lost", -1)), 3, "hp lost 3")
	assert_eq(attacker.hp, 37, "40 - 3")
