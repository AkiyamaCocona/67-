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


func test_limit_used_field_snapshot_and_setup() -> void:
	var unit = BattleUnitScript.new()
	unit.setup_from_data("u1", "xiaoxue", {
		"stats": {"hp": 16, "atk": 12, "mov": 2, "rng": 2},
		"rarity": 4,
	}, "player", Vector2i.ZERO)
	assert_eq(unit.limited_used, [], "limited_used defaults empty")
	unit.limited_used.append("xiaoxue_xuezhongmitu")
	var snap: Dictionary = unit.snapshot_form()
	assert_eq(snap.get("limited_used", []), ["xiaoxue_xuezhongmitu"], "snapshot carries limited_used")
	var copied = BattleUnitScript.new()
	copied.setup_from_data("u2", "monkey_king", {
		"stats": {"hp": 3, "atk": 3, "mov": 2, "rng": 1}, "rarity": 1,
	}, "player", Vector2i.ONE)
	copied.apply_form_snapshot(snap)
	assert_eq(copied.limited_used, ["xiaoxue_xuezhongmitu"], "apply_form_snapshot restores limited_used")
	copied.setup_from_data("u2b", "monkey_king", {
		"stats": {"hp": 3, "atk": 3, "mov": 2, "rng": 1}, "rarity": 1,
	}, "player", Vector2i.ONE)
	assert_eq(copied.limited_used, [], "setup_from_data resets limited_used")


func test_setup_from_data_applies_stats_by_star_mov_rng_and_unlocks() -> void:
	var piece := {
		"stats": {"hp": 16, "atk": 12, "mov": 2, "rng": 2},
		"stats_by_star": {
			"2": {"hp": 32, "atk": 24, "mov": 3, "rng": 2},
			"3": {"hp": 64, "atk": 48, "mov": 3, "rng": 3},
		},
		"traits": [],
		"keyword_unlocks": [{"keyword": "dodge", "min_star": 2}],
		"keyword_values": {"dodge": 30},
	}
	var u1 = BattleUnitScript.new()
	u1.setup_from_data("a1", "xiaoxue", piece, "player", Vector2i.ZERO, 1)
	assert_eq(u1.mov, 2, "1★ mov from stats")
	assert_eq(u1.rng, 2, "1★ rng from stats")
	assert_false(u1.has_trait("dodge"), "1★ no unlocked keyword")
	var u2 = BattleUnitScript.new()
	u2.setup_from_data("a2", "xiaoxue", piece, "player", Vector2i.ZERO, 2)
	assert_eq(u2.mov, 3, "2★ mov override")
	assert_eq(u2.rng, 2, "2★ rng override")
	assert_true(u2.has_trait("dodge"), "2★ unlocked trait added at setup")
	assert_eq(u2.keyword_value("dodge"), 30, "2★ unlocked keyword value")
	var u3 = BattleUnitScript.new()
	u3.setup_from_data("a3", "xiaoxue", piece, "player", Vector2i.ZERO, 3)
	assert_eq(u3.mov, 3, "3★ mov override")
	assert_eq(u3.rng, 3, "3★ rng override")
	assert_eq(u3.keyword_value("dodge"), 30, "3★ keeps 30")
