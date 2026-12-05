extends "res://tests/test_case.gd"

const MatchStateScript = preload("res://core/model/match_state.gd")
const ConfigDBScript = preload("res://autoload/config_db.gd")


func test_setup_match_with_heroes() -> void:
	var db = ConfigDBScript.new()
	assert_true(db.load_all())

	var match_data: Dictionary = db.matches["standard_match"]
	var board_data: Dictionary = db.boards["standard_8x8"]
	var match_state = MatchStateScript.new()
	assert_true(match_state.setup(match_data, db.heroes, board_data))

	assert_true(match_state.players.has("player"))
	assert_true(match_state.players.has("enemy"))
	assert_eq(match_state.round, 1)
	assert_eq(match_state.active_side, "player")

	var player_hero = match_state.get_hero("player")
	var enemy_hero = match_state.get_hero("enemy")
	assert_true(player_hero != null)
	assert_true(enemy_hero != null)
	assert_eq(player_hero.max_hp, 30)
	assert_eq(enemy_hero.max_hp, 30)
	assert_eq(player_hero.pos, Vector2i(3, 7))
	assert_eq(enemy_hero.pos, Vector2i(4, 0))
	assert_eq(match_state.board.unit_at(Vector2i(3, 7)), "player_hero")
	assert_eq(match_state.board.unit_at(Vector2i(4, 0)), "enemy_hero")
	db.free()


func test_hero_winner() -> void:
	var db = ConfigDBScript.new()
	db.load_all()
	var match_state = MatchStateScript.new()
	match_state.setup(db.matches["standard_match"], db.heroes, db.boards["standard_8x8"])

	assert_eq(match_state.check_hero_winner(), "")
	match_state.set_hero_dead("player")
	assert_eq(match_state.check_hero_winner(), "enemy")
	match_state.set_hero_dead("enemy")
	assert_eq(match_state.check_hero_winner(), "draw")
	assert_false(match_state.both_heroes_alive())
	db.free()
