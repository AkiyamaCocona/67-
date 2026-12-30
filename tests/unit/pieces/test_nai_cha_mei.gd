extends "res://tests/test_case.gd"

## 奶茶妹（`nai_cha_mei`）数据 / 星级属性 / 技能 / 几何 / 池 / 本地化：
## - rarity 1 / cost 3 / faction juan_wang / class all-around / motif milk_tea / theme earth；
## - stats_by_star：1★ 5/2/1/2、2★ 10/4/1/2、3★ 20/8/1/2（mov 1 / rng 2 三档不变）；
## - move_pattern any（1C）+ attack_pattern any（2C = 24 格）；
## - 主动技能 nai_cha_mei_xubei：0 金 + 不占行动、ally_board_any、heal_unit 按星；
## - standard_pool 含 nai_cha_mei（rarity 1 => 20 份）；本地化 name/desc 与按星描述键可取。

const MatchStateScript = preload("res://core/model/match_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const BoardStateScript = preload("res://core/model/board_state.gd")
const StarRulesScript = preload("res://core/rules/star_rules.gd")
const TargetingRulesScript = preload("res://core/rules/targeting_rules.gd")
const MovementRulesScript = preload("res://core/rules/movement_rules.gd")
const HealUnitRulesScript = preload("res://core/rules/heal_unit_rules.gd")
const AbilityRulesScript = preload("res://core/rules/ability_rules.gd")
const ConfigScript := preload("res://autoload/config_db.gd")

const STAR_SCALING := {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]}
const ABILITY_ID := "nai_cha_mei_xubei"


func _pool_has(pool: Dictionary, piece_id: String) -> bool:
	for entry in pool.get("entries", []):
		if str((entry as Dictionary).get("piece_id", "")) == piece_id:
			return true
	return false


func test_nai_cha_mei_data_matches_spec() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	assert_eq(db.errors.size(), 0, "no config errors")
	var piece: Dictionary = db.get_piece("nai_cha_mei")
	assert_false(piece.is_empty(), "nai_cha_mei piece data exists")
	assert_eq(int(piece.get("schema_version", 0)), 3, "schema_version 3")
	assert_eq(str(piece.get("name_key", "")), "piece.nai_cha_mei.name", "name key")
	assert_eq(str(piece.get("description_key", "")), "piece.nai_cha_mei.desc", "desc key")
	assert_eq(str(piece.get("faction", "")), "juan_wang", "faction juan_wang")
	assert_eq(str(piece.get("class", "")), "all-around", "class all-around")
	assert_eq(int(piece.get("rarity", 0)), 1, "rarity 1")
	assert_eq(int(piece.get("cost", 0)), 3, "cost 3")
	var stats: Dictionary = piece.get("stats", {})
	assert_eq(int(stats.get("hp", 0)), 5, "1★ hp 5")
	assert_eq(int(stats.get("atk", 0)), 2, "1★ atk 2")
	assert_eq(int(stats.get("mov", 0)), 1, "1★ mov 1")
	assert_eq(int(stats.get("rng", 0)), 2, "1★ rng 2")
	var by_star: Dictionary = piece.get("stats_by_star", {})
	var expected := [
		{"hp": 5, "atk": 2, "mov": 1, "rng": 2},
		{"hp": 10, "atk": 4, "mov": 1, "rng": 2},
		{"hp": 20, "atk": 8, "mov": 1, "rng": 2},
	]
	for index in 3:
		var entry: Dictionary = by_star.get(str(index + 1), {})
		for key in ["hp", "atk", "mov", "rng"]:
			assert_eq(
				int(entry.get(key, -1)), expected[index][key],
				"%d★ %s" % [index + 1, key]
			)
	var tags: Array = piece.get("tags", [])
	assert_true(tags.has("ranged") and tags.has("human") and tags.has("milktea"),
		"tags ranged/human/milktea")
	assert_eq((piece.get("traits", []) as Array).size(), 0, "no traits")
	var abilities: Array = piece.get("abilities", [])
	assert_eq(abilities.size(), 2, "two abilities")
	assert_true(abilities.has("basic_attack"), "basic_attack")
	assert_true(abilities.has(ABILITY_ID), ABILITY_ID)
	assert_false(piece.has("ability_unlocks"), "no ability_unlocks")
	assert_false(piece.has("keyword_unlocks"), "no keyword_unlocks")
	assert_eq(str(piece.get("attack_pattern", "")), "any", "attack_pattern any")
	assert_eq(str(piece.get("move_pattern", "")), "any", "move_pattern any")
	assert_eq(str(piece.get("ai_role", "")), "backline", "ai_role backline")
	var visual: Dictionary = piece.get("visual", {})
	assert_eq(str(visual.get("motif", "")), "milk_tea", "motif milk_tea")
	assert_eq(str(visual.get("theme", "")), "earth", "theme earth")
	assert_false(visual.has("token_bg"), "no token_bg (vector fallback)")
	var flags: Dictionary = piece.get("flags", {})
	assert_false(bool(flags.get("unique", true)), "not unique")
	assert_true(bool(flags.get("copyable", false)), "copyable")
	assert_true(bool(flags.get("shop_eligible", false)), "shop eligible")
	assert_true(bool(flags.get("sellable", false)), "sellable")
	assert_true(bool(flags.get("benchable", false)), "benchable")

	var ability: Dictionary = db.get_ability(ABILITY_ID)
	assert_false(ability.is_empty(), "ability exists")
	assert_eq(str(ability.get("type", "")), "active", "ability active")
	assert_eq(int(ability.get("gold_cost", -1)), 0, "gold_cost 0")
	assert_eq(str(ability.get("action_cost", "")), "none", "action_cost none")
	var target: Dictionary = ability.get("target", {})
	assert_eq(str(target.get("selector", "")), "ally_board_any", "target ally_board_any")
	assert_true(bool(target.get("global", false)), "target global")
	assert_eq(str(ability.get("name_key", "")), "ability.nai_cha_mei_xubei.name", "name key")
	assert_eq(
		str(ability.get("description_key", "")), "ability.nai_cha_mei_xubei.desc", "desc key"
	)
	var desc_by_star: Dictionary = ability.get("description_key_by_star", {})
	assert_eq(
		str(desc_by_star.get("2", "")), "ability.nai_cha_mei_xubei.desc_star2", "2★ desc key"
	)
	assert_eq(
		str(desc_by_star.get("3", "")), "ability.nai_cha_mei_xubei.desc_star3", "3★ desc key"
	)
	assert_true(HealUnitRulesScript.is_heal_ability(ability), "heal_unit effect recognized")
	assert_false(AbilityRulesScript.is_free_action({}), "empty not free")
	assert_true(AbilityRulesScript.is_free_action(ability), "free action helper")
	var effect: Dictionary = HealUnitRulesScript.effect_for(ability)
	assert_true(bool(effect.get("once_per_turn", false)), "once_per_turn true")
	for star in [1, 2, 3]:
		assert_eq(
			int(effect.get("heal_by_star", {}).get(str(star), -1)),
			[5, 12, 0][star - 1], "%d★ heal_by_star" % star
		)
		assert_eq(
			bool(effect.get("full_heal_by_star", {}).get(str(star), false)),
			star == 3, "%d★ full_heal_by_star" % star
		)
		assert_eq(
			int(effect.get("hero_heal_by_star", {}).get(str(star), -1)),
			[0, 2, 5][star - 1], "%d★ hero_heal_by_star" % star
		)
		assert_eq(
			bool(effect.get("allow_hero_by_star", {}).get(str(star), false)),
			star >= 2, "%d★ allow_hero_by_star" % star
		)
	assert_eq(str(ability.get("visual", {}).get("skill", "")), "xubei", "visual skill xubei")
	db.free()


func test_nai_cha_mei_star_stats_geometry_pool_and_localization() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var pool: Dictionary = db.shop_pools.get("standard_pool", {})
	assert_true(_pool_has(pool, "nai_cha_mei"), "nai_cha_mei in standard_pool")
	assert_eq(int(pool.get("copies_by_rarity", {}).get("1", 0)), 20, "rarity 1 => 20 copies")
	var piece: Dictionary = db.get_piece("nai_cha_mei")
	var expected := [[5, 2, 1, 2], [10, 4, 1, 2], [20, 8, 1, 2]]
	for index in 3:
		var star: int = index + 1
		var base: Dictionary = StarRulesScript.base_stats_for(piece, star, STAR_SCALING)
		assert_eq(int(base.get("hp", 0)), expected[index][0], "%d★ base hp" % star)
		assert_eq(int(base.get("atk", 0)), expected[index][1], "%d★ base atk" % star)
		assert_eq(int(base.get("mov", -1)), expected[index][2], "%d★ base mov" % star)
		assert_eq(int(base.get("rng", -1)), expected[index][3], "%d★ base rng" % star)
		var unit = BattleUnitScript.new()
		unit.setup_from_data("u_ncm_%d" % star, "nai_cha_mei", piece, "player",
			Vector2i(3, 3), star)
		StarRulesScript.apply_to_unit(unit, piece, STAR_SCALING)
		assert_eq(unit.max_hp, expected[index][0], "%d★ hp" % star)
		assert_eq(unit.atk, expected[index][1], "%d★ atk" % star)
		assert_eq(unit.mov, 1, "%d★ mov stays 1" % star)
		assert_eq(unit.rng, 2, "%d★ rng stays 2" % star)
		# 攻击范围 2C 切比雪夫 = 5×5−1 = 24 格。
		var cells: Array = TargetingRulesScript.attack_cells(unit)
		assert_eq(cells.size(), 24, "%d★ attack range 2C = 24 cells" % star)
		assert_true(cells.has(Vector2i(5, 5)), "2C includes diagonal (dx=2,dy=2)")
		assert_false(cells.has(Vector2i(6, 3)), "2C excludes distance 3")
		# 移动 1C（any + mov 1）= 8 邻格。
		var board = BoardStateScript.new()
		board.setup(8, 8)
		board.place(unit.battle_unit_id, Vector2i(3, 3))
		var reachable: Dictionary = MovementRulesScript.reachable_cells(board, unit)
		assert_eq(reachable.size(), 8, "%d★ move 1C = 8 neighbors" % star)
		assert_true(reachable.has(Vector2i(4, 4)), "1C includes diagonal")
		assert_false(reachable.has(Vector2i(5, 3)), "1C excludes distance 2")
	# 本地化键。
	var file := FileAccess.open("res://data/localization/zh_CN.csv", FileAccess.READ)
	assert_true(file != null, "open localization csv")
	if file != null:
		var text := file.get_as_text()
		file.close()
		for key in [
			"piece.nai_cha_mei.name", "piece.nai_cha_mei.desc",
			"ability.nai_cha_mei_xubei.name", "ability.nai_cha_mei_xubei.desc",
			"ability.nai_cha_mei_xubei.desc_star2", "ability.nai_cha_mei_xubei.desc_star3",
		]:
			assert_true(text.contains(key + ","), "csv has %s" % key)
	var previous_locale := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	assert_eq(str(TranslationServer.translate("piece.nai_cha_mei.name")), "奶茶妹", "piece name")
	assert_eq(
		str(TranslationServer.translate("ability.nai_cha_mei_xubei.name")), "续杯", "ability name"
	)
	var desc := str(TranslationServer.translate("ability.nai_cha_mei_xubei.desc"))
	assert_true(desc.contains("5 点生命") and desc.contains("0 金"), "1★ desc")
	var desc2 := str(TranslationServer.translate("ability.nai_cha_mei_xubei.desc_star2"))
	assert_true(desc2.contains("12 点生命") and desc2.contains("英雄恢复 2 点"), "2★ desc")
	var desc3 := str(TranslationServer.translate("ability.nai_cha_mei_xubei.desc_star3"))
	assert_true(desc3.contains("回满") and desc3.contains("英雄恢复 5 点"), "3★ desc")
	TranslationServer.set_locale(previous_locale)
	db.free()
