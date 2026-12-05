extends "res://tests/test_case.gd"

## 数据层冒烟测试：ConfigDB 能加载并校验 data/。


func _new_db():
	return load("res://autoload/config_db.gd").new()


func test_config_db_loads() -> void:
	var db = _new_db()
	var ok: bool = db.load_all()
	if not ok:
		for message in db.errors:
			fail(str(message))
	assert_true(ok, "ConfigDB.load_all() should succeed")
	assert_true(db.loaded, "ConfigDB.loaded should be true")
	db.free()


func test_required_data_exists() -> void:
	var db = _new_db()
	db.load_all()
	assert_true(db.pieces.has("ink_blade"), "ink_blade missing")
	assert_true(db.pieces.has("jade_spirit"), "jade_spirit missing")
	assert_true(db.heroes.has("hero_ink_general"), "hero_ink_general missing")
	assert_true(db.heroes.has("hero_jade_sovereign"), "hero_jade_sovereign missing")
	assert_true(db.economies.has("test_economy"), "test_economy missing")
	assert_true(db.economies.has("standard_economy"), "standard_economy missing")
	assert_true(db.boards.has("standard_8x8"), "standard_8x8 missing")
	assert_true(db.matches.has("standard_match"), "standard_match missing")
	db.free()


func test_hero_points_and_economy() -> void:
	var db = _new_db()
	db.load_all()
	var hero: Dictionary = db.heroes.get("hero_ink_general", {})
	assert_eq(int(hero.get("stats", {}).get("hp", -1)), 30, "hero hp should be 30 points")
	assert_eq(bool(hero.get("is_hero", false)), true, "hero flag should be true")
	assert_eq(int(hero.get("cost", -1)), 0, "hero cost should be 0")

	var economy: Dictionary = db.economies.get("test_economy", {})
	assert_eq(int(economy.get("grant_per_turn", -1)), 100, "test economy should grant 100")
	assert_eq(int(economy.get("max_turns_per_side", -1)), 30, "max turns should be 30")
	db.free()


func test_shop_excludes_heroes() -> void:
	var db = _new_db()
	db.load_all()
	var pool: Dictionary = db.shop_pools.get("standard_pool", {})
	var entries: Array = pool.get("entries", [])
	for entry in entries:
		var piece_id := str(entry.get("piece_id", ""))
		assert_false(db.heroes.has(piece_id), "shop must not contain hero '%s'" % piece_id)
	db.free()


func test_match_references() -> void:
	var db = _new_db()
	db.load_all()
	var match_data: Dictionary = db.matches.get("standard_match", {})
	var heroes: Dictionary = match_data.get("heroes", {})
	assert_true(db.heroes.has(str(heroes.get("player", ""))), "player hero reference broken")
	assert_true(db.heroes.has(str(heroes.get("enemy", ""))), "enemy hero reference broken")
	assert_true(db.boards.has(str(match_data.get("board_id", ""))), "board reference broken")
	assert_true(db.economies.has(str(match_data.get("economy_id", ""))), "economy reference broken")
	assert_true(db.shop_pools.has(str(match_data.get("shop_pool_id", ""))), "shop pool reference broken")
	db.free()
