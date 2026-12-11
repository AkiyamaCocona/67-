extends "res://tests/test_case.gd"

const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const ConfigDBScript = preload("res://autoload/config_db.gd")


func test_piece_and_hero_fields() -> void:
	var db = ConfigDBScript.new()
	db.load_all()

	var piece = BattleUnitScript.new()
	piece.setup_from_data("u1", "ink_blade", db.pieces["ink_blade"], "player", Vector2i(0, 0))
	assert_eq(piece.max_hp, 70)
	assert_eq(piece.rarity, 1)
	assert_false(piece.is_hero)
	assert_true(piece.is_alive())

	var hero = BattleUnitScript.new()
	hero.setup_from_data("h1", "hero_ink_general", db.heroes["hero_ink_general"], "player", Vector2i(3, 7))
	assert_eq(hero.max_hp, 30)
	assert_eq(hero.hp, 30)
	assert_true(hero.is_hero)
	assert_eq(hero.rarity, 0)
	db.free()


func test_turn_flags() -> void:
	var unit = BattleUnitScript.new()
	unit.setup_from_data("u1", "ink_blade", {
		"stats": {"hp": 10, "atk": 1, "mov": 1, "rng": 1},
		"rarity": 1,
	}, "player", Vector2i.ZERO)

	unit.entered_board_this_turn = true
	unit.cloud_used_this_turn = true
	unit.mark_acted()
	assert_true(unit.has_acted_this_turn)
	assert_true(unit.cloud_used_this_turn)
	unit.begin_turn()
	assert_false(unit.has_acted_this_turn)
	assert_false(unit.entered_board_this_turn)
	assert_false(unit.cloud_used_this_turn)
	assert_true(unit.add_enhancement("e1"), "first enhancement added")
	assert_false(unit.add_enhancement("e1"), "duplicate enhancement ignored")
	assert_true(unit.has_enhancement("e1"))
	unit.set_enhancements(["e2", "e1", "e2"])
	assert_eq(unit.enhancements, ["e2", "e1"], "bulk restore dedupes in order")
	unit.begin_turn()
	assert_eq(unit.enhancements, ["e2", "e1"], "enhancements persist across turns")
