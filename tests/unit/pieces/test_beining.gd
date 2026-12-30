extends "res://tests/test_case.gd"

## 贝宁（`beining`）数据 / 星级属性 / 技能 / 几何 / 池 / 本地化：
## - rarity 1 / cost 3 / faction juan_wang / class all-around / motif shell / theme earth；
## - stats_by_star：1★ 3/3/1/2、2★ 6/6/1/2、3★ 12/12/1/2（mov 1 / rng 2 三档不变）；
## - attack_pattern orthogonal + rng 2 = 2D 曼哈顿 12 格；move_pattern any + mov 1 = 1C 8 邻格；
## - 主动技能 beining_huanxi：3 金 + 行动、无 target、summon_unit xiyu 1★ adjacent_right；
## - standard_pool 含 beining、不含 xiyu；稀有度 1 打英雄 1 点；本地化 4 行可取。

const MatchStateScript = preload("res://core/model/match_state.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const BoardStateScript = preload("res://core/model/board_state.gd")
const StarRulesScript = preload("res://core/rules/star_rules.gd")
const TargetingRulesScript = preload("res://core/rules/targeting_rules.gd")
const MovementRulesScript = preload("res://core/rules/movement_rules.gd")
const AttackRulesScript = preload("res://core/rules/attack_rules.gd")
const SummonUnitRulesScript = preload("res://core/rules/summon_unit_rules.gd")
const AbilityCostRulesScript = preload("res://core/rules/ability_cost_rules.gd")
const ConfigScript := preload("res://autoload/config_db.gd")

const STAR_SCALING := {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]}


func _hero_def() -> Dictionary:
	return {
		"is_hero": true, "rarity": 0,
		"attack_pattern": "any", "move_pattern": "any",
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


func _state():
	var state = MatchStateScript.new()
	var ok: bool = state.setup(
		{
			"first_side": "player", "max_rounds": 30,
			"heroes": {"player": "h_p", "enemy": "h_e"},
			"star_scaling": STAR_SCALING,
		},
		{"h_p": _hero_def(), "h_e": _hero_def()},
		{
			"cols": 8, "rows": 8,
			"deployment": {"player": {"rows": [6, 7]}, "enemy": {"rows": [0, 1]}},
			"hero_start": {"player": {"col": 3, "row": 7}, "enemy": {"col": 4, "row": 0}},
		}
	)
	assert_true(ok, "state setup")
	return state


func _pool_has(pool: Dictionary, piece_id: String) -> bool:
	for entry in pool.get("entries", []):
		if str((entry as Dictionary).get("piece_id", "")) == piece_id:
			return true
	return false


func test_beining_data_matches_spec() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var piece: Dictionary = db.get_piece("beining")
	assert_false(piece.is_empty(), "beining piece data exists")
	assert_eq(int(piece.get("schema_version", 0)), 3, "schema_version 3")
	assert_eq(str(piece.get("name_key", "")), "piece.beining.name", "name key")
	assert_eq(str(piece.get("description_key", "")), "piece.beining.desc", "desc key")
	assert_eq(str(piece.get("faction", "")), "juan_wang", "faction")
	assert_eq(str(piece.get("class", "")), "all-around", "class")
	assert_eq(int(piece.get("rarity", 0)), 1, "rarity 1")
	assert_eq(int(piece.get("cost", 0)), 3, "cost 3")
	var stats: Dictionary = piece.get("stats", {})
	assert_eq(int(stats.get("hp", 0)), 3, "1★ hp 3")
	assert_eq(int(stats.get("atk", 0)), 3, "1★ atk 3")
	assert_eq(int(stats.get("mov", 0)), 1, "1★ mov 1")
	assert_eq(int(stats.get("rng", 0)), 2, "1★ rng 2")
	var by_star: Dictionary = piece.get("stats_by_star", {})
	var expected := [
		{"hp": 3, "atk": 3, "mov": 1, "rng": 2},
		{"hp": 6, "atk": 6, "mov": 1, "rng": 2},
		{"hp": 12, "atk": 12, "mov": 1, "rng": 2},
	]
	for index in 3:
		var entry: Dictionary = by_star.get(str(index + 1), {})
		for key in ["hp", "atk", "mov", "rng"]:
			assert_eq(
				int(entry.get(key, -1)), expected[index][key],
				"%d★ %s" % [index + 1, key]
			)
	var tags: Array = piece.get("tags", [])
	assert_true(tags.has("melee") and tags.has("summoner") and tags.has("shell"),
		"tags melee/summoner/shell")
	assert_eq((piece.get("traits", []) as Array).size(), 0, "no traits")
	var abilities: Array = piece.get("abilities", [])
	assert_eq(abilities.size(), 2, "exactly two abilities")
	assert_true(abilities.has("basic_attack"), "basic_attack")
	assert_true(abilities.has("beining_huanxi"), "beining_huanxi")
	assert_false(piece.has("ability_unlocks"), "no ability_unlocks")
	assert_false(piece.has("keyword_unlocks"), "no keyword_unlocks")
	assert_eq(str(piece.get("attack_pattern", "")), "orthogonal", "attack_pattern orthogonal")
	assert_eq(str(piece.get("move_pattern", "")), "any", "move_pattern any")
	assert_eq(str(piece.get("ai_role", "")), "backline", "ai_role backline")
	var visual: Dictionary = piece.get("visual", {})
	assert_eq(str(visual.get("motif", "")), "shell", "motif shell")
	assert_eq(str(visual.get("theme", "")), "earth", "theme earth")
	var flags: Dictionary = piece.get("flags", {})
	assert_false(bool(flags.get("unique", true)), "not unique")
	assert_true(bool(flags.get("copyable", false)), "copyable")
	assert_true(bool(flags.get("shop_eligible", false)), "shop eligible")
	assert_true(bool(flags.get("sellable", false)), "sellable")
	assert_true(bool(flags.get("benchable", false)), "benchable")
	assert_false(bool(flags.get("summon_only", false)), "not summon_only")
	var ability: Dictionary = db.get_ability("beining_huanxi")
	assert_eq(str(ability.get("type", "")), "active", "ability active")
	assert_eq(int(ability.get("gold_cost", -1)), 3, "base gold cost 3")
	var cost_by_star: Dictionary = ability.get("gold_cost_by_star", {})
	assert_eq(cost_by_star.size(), 3, "gold_cost_by_star has three entries")
	for star in [1, 2, 3]:
		assert_eq(
			int(cost_by_star.get(str(star), -1)), 4 - star,
			"%d★ gold_cost_by_star = %d" % [star, 4 - star]
		)
		assert_eq(
			AbilityCostRulesScript.gold_cost_for(ability, star), 4 - star,
			"%d★ resolved gold cost" % star
		)
	assert_eq(str(ability.get("action_cost", "")), "action", "action cost")
	assert_false(ability.has("target"), "no target (self cast)")
	assert_true(SummonUnitRulesScript.is_summon_ability(ability), "summon_unit effect")
	var effect: Dictionary = SummonUnitRulesScript.effect_for(ability)
	assert_eq(str(effect.get("piece_id", "")), "xiyu", "summons xiyu")
	assert_eq(int(effect.get("star", 0)), 1, "summons 1★")
	assert_eq(int(effect.get("count", 0)), 1, "count 1")
	assert_eq(str(effect.get("placement", "")), "adjacent_right", "placement adjacent_right")
	assert_true(bool(effect.get("require_friendly_zone", false)), "require friendly zone")
	assert_eq(str(ability.get("visual", {}).get("skill", "")), "huanxi", "visual skill huanxi")
	assert_eq(db.errors.size(), 0, "no config errors")
	db.free()


func test_beining_star_stats_and_geometry_1c_2d() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var piece: Dictionary = db.get_piece("beining")
	var expected := [[3, 3, 1, 2], [6, 6, 1, 2], [12, 12, 1, 2]]
	for index in 3:
		var star: int = index + 1
		var base: Dictionary = StarRulesScript.base_stats_for(piece, star, STAR_SCALING)
		assert_eq(int(base.get("hp", 0)), expected[index][0], "%d★ base hp" % star)
		assert_eq(int(base.get("atk", 0)), expected[index][1], "%d★ base atk" % star)
		assert_eq(int(base.get("mov", -1)), expected[index][2], "%d★ base mov" % star)
		assert_eq(int(base.get("rng", -1)), expected[index][3], "%d★ base rng" % star)
		var unit = BattleUnitScript.new()
		unit.setup_from_data("u_beining_%d" % star, "beining", piece, "player", Vector2i(3, 3), star)
		StarRulesScript.apply_to_unit(unit, piece, STAR_SCALING)
		assert_eq(unit.max_hp, expected[index][0], "%d★ hp" % star)
		assert_eq(unit.atk, expected[index][1], "%d★ atk" % star)
		assert_eq(unit.mov, expected[index][2], "%d★ mov unchanged" % star)
		assert_eq(unit.rng, expected[index][3], "%d★ rng unchanged" % star)
		# 攻击范围 2D 曼哈顿 = 12 格；(2,2) 与 (3,0) 不在程内。
		var cells: Array = TargetingRulesScript.attack_cells(unit)
		assert_eq(cells.size(), 12, "%d★ attack range 2D = 12 cells" % star)
		assert_true(cells.has(Vector2i(5, 3)), "2D includes (dx=2,dy=0)")
		assert_true(cells.has(Vector2i(4, 4)), "2D includes (dx=1,dy=1)")
		assert_false(cells.has(Vector2i(5, 5)), "2D excludes (dx=2,dy=2)")
		assert_false(cells.has(Vector2i(6, 3)), "2D excludes (dx=3,dy=0)")
		# 移动 1C（any + mov 1）= 8 邻格。
		var board = BoardStateScript.new()
		board.setup(8, 8)
		board.place(unit.battle_unit_id, Vector2i(3, 3))
		var reachable: Dictionary = MovementRulesScript.reachable_cells(board, unit)
		assert_eq(reachable.size(), 8, "%d★ move 1C = 8 neighbors" % star)
		assert_true(reachable.has(Vector2i(4, 4)), "1C includes diagonal")
		assert_false(reachable.has(Vector2i(5, 3)), "1C excludes distance 2")
	db.free()


func test_beining_pool_hero_damage_and_localization() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var pool: Dictionary = db.shop_pools.get("standard_pool", {})
	assert_true(_pool_has(pool, "beining"), "beining in standard_pool")
	assert_false(_pool_has(pool, "xiyu"), "xiyu NOT in standard_pool")
	assert_eq(int(pool.get("copies_by_rarity", {}).get("1", 0)), 20, "rarity 1 => 20 copies")
	var state = _state()
	var piece: Dictionary = db.get_piece("beining")
	var unit = BattleUnitScript.new()
	unit.setup_from_data("p_beining", "beining", piece, "player", Vector2i(4, 1), 1)
	StarRulesScript.apply_to_unit(unit, piece, STAR_SCALING)
	unit.entry_seq = state.next_entry_seq()
	state.get_player("player").add_unit(unit)
	assert_true(state.board.place("p_beining", Vector2i(4, 1)), "place beining")
	assert_eq(
		AttackRulesScript.damage_for(state, unit, state.get_hero("enemy")),
		1, "piece -> hero damage equals rarity 1"
	)
	var file := FileAccess.open("res://data/localization/zh_CN.csv", FileAccess.READ)
	assert_true(file != null, "open localization csv")
	if file != null:
		var text := file.get_as_text()
		file.close()
		for key in [
			"piece.beining.name", "piece.beining.desc",
			"ability.beining_huanxi.name", "ability.beining_huanxi.desc",
		]:
			assert_true(text.contains(key + ","), "csv has %s" % key)
	var previous_locale := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	assert_eq(str(TranslationServer.translate("piece.beining.name")), "贝宁", "piece name")
	assert_eq(
		str(TranslationServer.translate("ability.beining_huanxi.name")), "唤犀",
		"ability name"
	)
	var desc := str(TranslationServer.translate("ability.beining_huanxi.desc"))
	assert_true(
		desc.contains("1★ 3 金") and desc.contains("2★ 2 金") and desc.contains("3★ 1 金"),
		"desc lists per-star gold costs"
	)
	assert_true(desc.contains("1★ 犀玉"), "desc mentions summoned xiyu")
	TranslationServer.set_locale(previous_locale)
	db.free()
