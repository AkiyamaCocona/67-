extends "res://tests/test_case.gd"

## 保安（`bao_an`，2026-12-28 用户下单，decisions/0045）数据与合成成长：
## - 1★ hp12/atk2/mov1/rng2；三合沿用全局 ×2/×4 → 2★ 24/4、3★ 48/8；rarity 恒 2。
## - 通用关键词反击 counterattack（无参数、不写 keyword_values / keyword_values_by_star）。
## - 进 standard_pool rarity 2（18 份）；cost 3；motif guard / theme ink；abilities 仅 basic_attack。
## - 三合保留 counterattack；本地化 4 行可翻译。

const MatchStateScript = preload("res://core/model/match_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const StarRulesScript = preload("res://core/rules/star_rules.gd")
const MergeRulesScript = preload("res://core/rules/merge_rules.gd")
const DeploymentRulesScript = preload("res://core/rules/deployment_rules.gd")
const KeywordRulesScript = preload("res://core/rules/keyword_rules.gd")
const ConfigScript := preload("res://autoload/config_db.gd")
const AbilityUnlockRulesScript := preload("res://core/rules/ability_unlock_rules.gd")

const STAR_SCALING := {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]}


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"attack_pattern": "any",
		"move_pattern": "any",
		"stats": {"hp": 30, "atk": 10, "mov": 1, "rng": 1},
	}


func _state():
	var state = MatchStateScript.new()
	var ok: bool = state.setup(
		{
			"first_side": "player",
			"max_rounds": 30,
			"heroes": {"player": "h_p", "enemy": "h_e"},
			"star_scaling": STAR_SCALING,
		},
		{"h_p": _hero_def(), "h_e": _hero_def()},
		{
			"cols": 8,
			"rows": 8,
			"deployment": {"player": {"rows": [6, 7]}, "enemy": {"rows": [0, 1]}},
			"hero_start": {"player": {"col": 3, "row": 7}, "enemy": {"col": 4, "row": 0}},
		}
	)
	assert_true(ok, "state setup")
	MatchFlowScript.start_match(state)
	return state


func test_bao_an_data_matches_spec() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var piece: Dictionary = db.get_piece("bao_an")
	assert_false(piece.is_empty(), "bao_an piece data exists")
	assert_eq(int(piece.get("rarity", 0)), 2, "rarity 2")
	assert_eq(int(piece.get("cost", 0)), 3, "cost 3")
	assert_eq(str(piece.get("faction", "")), "ink_court", "faction ink_court")
	assert_eq(str(piece.get("class", "")), "tank", "class tank")
	var stats: Dictionary = piece.get("stats", {})
	assert_eq(int(stats.get("hp", 0)), 12, "1★ hp 12")
	assert_eq(int(stats.get("atk", 0)), 2, "1★ atk 2")
	assert_eq(int(stats.get("mov", 0)), 1, "mov 1")
	assert_eq(int(stats.get("rng", 0)), 2, "rng 2")
	assert_true((piece.get("traits", []) as Array).has("counterattack"), "trait counterattack")
	var abilities: Array = piece.get("abilities", [])
	assert_eq(abilities, ["basic_attack"], "basic_attack only")
	var unlocks: Array = piece.get("ability_unlocks", [])
	assert_eq(unlocks.size(), 1, "one ability_unlocks entry")
	if unlocks.size() == 1:
		var unlock: Dictionary = unlocks[0]
		assert_eq(str(unlock.get("ability", "")), "bao_an_anjian", "unlock ability anjian")
		assert_eq(int(unlock.get("min_star", 0)), 2, "unlock at 2 star")
	assert_eq(
		AbilityUnlockRulesScript.abilities_for_star(piece, 1),
		["basic_attack"],
		"1★ effective abilities unchanged"
	)
	assert_eq(
		AbilityUnlockRulesScript.abilities_for_star(piece, 2),
		["basic_attack", "bao_an_anjian"],
		"2★ unlocks anjian"
	)
	assert_eq(
		AbilityUnlockRulesScript.abilities_for_star(piece, 3),
		["basic_attack", "bao_an_anjian"],
		"3★ keeps anjian"
	)
	assert_false(
		AbilityUnlockRulesScript.has_unlock_entry(piece, "bao_an_anjian", 1),
		"1★ no unlock entry yet"
	)
	assert_true(
		AbilityUnlockRulesScript.has_unlock_entry(piece, "bao_an_anjian", 2),
		"2★ unlock entry active"
	)
	assert_false(
		AbilityUnlockRulesScript.has_unlock_entry(piece, "basic_attack", 3),
		"base abilities are not unlock entries"
	)
	assert_eq(str(piece.get("attack_pattern", "")), "any", "attack_pattern any")
	var visual: Dictionary = piece.get("visual", {})
	assert_eq(str(visual.get("motif", "")), "guard", "motif guard")
	assert_eq(str(visual.get("theme", "")), "ink", "theme ink")
	assert_false(piece.has("keyword_values"), "no keyword_values")
	assert_false(piece.has("keyword_values_by_star"), "no keyword_values_by_star")
	assert_false(piece.has("stats_by_star"), "no stats_by_star")
	assert_eq(db.keywords.get("counterattack", {}).get("id", ""), "counterattack", "keyword defined")
	var anjian: Dictionary = db.get_ability("bao_an_anjian")
	assert_false(anjian.is_empty(), "bao_an_anjian ability data exists")
	assert_eq(str(anjian.get("type", "")), "active", "anjian is active ability")
	assert_eq(int(anjian.get("gold_cost", 0)), 1, "anjian costs 1 gold")
	assert_eq(str(anjian.get("action_cost", "")), "action", "anjian consumes action")
	var target: Dictionary = anjian.get("target", {})
	assert_eq(str(target.get("selector", "")), "empty_cell", "anjian targets empty cell")
	assert_eq(str(target.get("pattern", "")), "chebyshev", "anjian uses chebyshev")
	assert_eq(int(target.get("range", 0)), 4, "anjian range 4C")
	var effect: Dictionary = (anjian.get("effects", []) as Array)[0]
	assert_eq(str(effect.get("type", "")), "wall_placement", "anjian wall effect")
	assert_eq(int(effect.get("wall_cells", 0)), 3, "wall_cells 3")
	assert_eq(int(effect.get("hp_per_cell", 0)), 30, "hp_per_cell 30")
	assert_eq(int(effect.get("max_active_per_caster", 0)), 1, "max active 1")
	assert_eq(int(effect.get("wall_cells_by_star", {}).get("2", 0)), 3, "2★ wall_cells 3")
	assert_eq(int(effect.get("wall_cells_by_star", {}).get("3", 0)), 5, "3★ wall_cells 5")
	assert_eq(int(effect.get("hp_per_cell_by_star", {}).get("2", 0)), 30, "2★ hp_per_cell 30")
	assert_eq(int(effect.get("hp_per_cell_by_star", {}).get("3", 0)), 60, "3★ hp_per_cell 60")
	assert_eq(
		str(anjian.get("description_key_by_star", {}).get("3", "")),
		"ability.bao_an_anjian.desc_star3", "3★ description key"
	)
	assert_eq(db.errors.size(), 0, "no config errors")
	db.free()


func test_star_scaling_12_2_to_24_4_to_48_8_rarity_stays_two() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var piece: Dictionary = db.get_piece("bao_an")
	var state = _state()
	var cells := [Vector2i(1, 6), Vector2i(2, 6), Vector2i(3, 6)]
	var expected := [[12, 2], [24, 4], [48, 8]]
	for index in 3:
		var star: int = index + 1
		var unit = BattleUnitScript.new()
		unit.setup_from_data("p_bao_%d" % star, "bao_an", piece, "player", cells[index], star)
		StarRulesScript.apply_to_unit(unit, piece, STAR_SCALING)
		assert_eq(unit.hp, expected[index][0], "%d★ hp" % star)
		assert_eq(unit.max_hp, expected[index][0], "%d★ max hp" % star)
		assert_eq(unit.atk, expected[index][1], "%d★ atk" % star)
		assert_eq(unit.rarity, 2, "%d★ rarity stays 2" % star)
		assert_eq(unit.mov, 1, "mov stays 1")
		assert_eq(unit.rng, 2, "rng stays 2")
		assert_eq(unit.attack_pattern, "any", "attack_pattern stays any")
		assert_true(unit.has_trait("counterattack"), "%d★ keeps counterattack" % star)
		assert_eq(unit.keyword_value("counterattack"), 1, "counterattack is one stack")
		assert_true(KeywordRulesScript.has_counterattack(unit), "%d★ KeywordRules helper" % star)
		assert_true(unit.abilities.has("basic_attack"), "basic_attack kept")
		if star == 1:
			assert_false(unit.abilities.has("bao_an_anjian"), "1★ unit has no anjian")
		else:
			assert_true(unit.abilities.has("bao_an_anjian"), "%d★ unit unlocks anjian" % star)
	db.free()


func test_bao_an_in_standard_pool_with_eighteen_copies() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var pool: Dictionary = db.shop_pools.get("standard_pool", {})
	var found := false
	for entry in pool.get("entries", []):
		if str((entry as Dictionary).get("piece_id", "")) == "bao_an":
			found = true
	assert_true(found, "bao_an in standard_pool")
	assert_eq(
		int((pool.get("copies_by_rarity", {}) as Dictionary).get("2", 0)), 18,
		"rarity 2 => 18 copies"
	)
	assert_eq(int((pool.get("copies_by_rarity", {}) as Dictionary).get("1", 0)), 20, "rarity 1 unchanged")
	db.free()


func test_merge_preserves_counterattack_and_scales_to_three_star() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var pieces: Dictionary = db.pieces
	var state = _state()
	var player = state.get_player("player")
	player.ensure_bench()
	for index in 3:
		player.set_bench_piece(index, "bao_an", 1)
	var merged: Dictionary = MergeRulesScript.try_merge(state, "player", "bao_an", 1, pieces)
	assert_true(bool(merged.get("ok", false)), "1★ -> 2★ merge ok")
	var merges: Array = merged.get("merges", [])
	assert_eq(merges.size(), 1, "one merge")
	var bench_index := int((merges[0] as Dictionary).get("index", -1))
	assert_eq(player.bench_star(bench_index), 2, "merged 2★")
	assert_eq(
		int(player.bench_keywords(bench_index).get("counterattack", 0)), 1,
		"2★ bench keywords carry counterattack"
	)
	var deployed: Dictionary = DeploymentRulesScript.deploy_from_bench(
		state, "player", bench_index, Vector2i(0, 7), pieces
	)
	assert_true(bool(deployed.get("ok", false)), "deploy 2★ bao_an ok")
	var unit = state.find_unit(str(deployed.get("unit_id", "")))
	assert_true(unit != null, "2★ bao_an on board")
	if unit != null:
		assert_eq(unit.hp, 24, "2★ hp 24")
		assert_eq(unit.atk, 4, "2★ atk 4")
		assert_eq(unit.rarity, 2, "2★ rarity 2")
		assert_true(KeywordRulesScript.has_counterattack(unit), "2★ has counterattack")
		assert_true(unit.abilities.has("bao_an_anjian"), "2★ merged unit unlocks anjian")

	var three_state = _state()
	var three_player = three_state.get_player("player")
	three_player.ensure_bench()
	for index in 3:
		three_player.set_bench_piece(
			index, "bao_an", 2, {}, [], 0, {"counterattack": 1}
		)
	var merged_three: Dictionary = MergeRulesScript.try_merge(
			three_state, "player", "bao_an", 2, pieces
		)
	assert_true(bool(merged_three.get("ok", false)), "2★ -> 3★ merge ok")
	var three_index := int(((merged_three.get("merges", []) as Array)[0] as Dictionary).get("index", -1))
	assert_eq(three_player.bench_star(three_index), 3, "merged 3★")
	var three_deployed: Dictionary = DeploymentRulesScript.deploy_from_bench(
		three_state, "player", three_index, Vector2i(0, 7), pieces
	)
	assert_true(bool(three_deployed.get("ok", false)), "deploy 3★ bao_an ok")
	var three_unit = three_state.find_unit(str(three_deployed.get("unit_id", "")))
	assert_true(three_unit != null, "3★ bao_an on board")
	if three_unit != null:
		assert_eq(three_unit.hp, 48, "3★ hp 48")
		assert_eq(three_unit.atk, 8, "3★ atk 8")
		assert_eq(three_unit.rarity, 2, "3★ rarity 2")
		assert_eq(three_unit.keyword_value("counterattack"), 1, "counterattack still one stack")
		assert_true(three_unit.abilities.has("bao_an_anjian"), "3★ merged unit keeps anjian")
	db.free()


func test_localization_rows_and_runtime_translation() -> void:
	var file := FileAccess.open("res://data/localization/zh_CN.csv", FileAccess.READ)
	assert_true(file != null, "open localization csv")
	if file == null:
		return
	var text := file.get_as_text()
	file.close()
	for key in [
		"piece.bao_an.name", "piece.bao_an.desc", "keyword.counterattack.name",
		"keyword.counterattack.desc", "ability.bao_an_anjian.name", "ability.bao_an_anjian.desc",
		"ability.bao_an_anjian.desc_star3", "wall.anjian.name", "wall.anjian.desc",
		"wall.anjian.prompt", "wall.anjian.per_cell",
	]:
		assert_true(text.contains(key + ","), "csv has %s" % key)
	var previous_locale := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	assert_eq(str(TranslationServer.translate("piece.bao_an.name")), "保安", "bao_an name translated")
	assert_true(
		str(TranslationServer.translate("keyword.counterattack.desc")).contains("不再触发「反击」"),
		"counterattack desc translated verbatim"
	)
	assert_eq(str(TranslationServer.translate("ability.bao_an_anjian.name")), "安检", "anjian name")
	assert_eq(str(TranslationServer.translate("wall.anjian.name")), "安检墙", "wall name")
	assert_eq(str(TranslationServer.translate("wall.anjian.prompt")), "请选择一个空格", "wall prompt")
	var wall_desc := str(TranslationServer.translate("wall.anjian.desc"))
	assert_true(wall_desc.contains("只能被敌方普通攻击伤害"), "wall desc sentence 1")
	assert_true(wall_desc.contains("技能不能选墙"), "wall desc sentence 2")
	assert_true(wall_desc.contains("己方无法攻击"), "wall desc sentence 3")
	assert_true(wall_desc.contains("整面墙共用一个血池"), "wall desc keeps shared hp pool")
	assert_false(wall_desc.contains("每格 30"), "wall desc no longer hardcodes 30")
	var desc3 := str(TranslationServer.translate("ability.bao_an_anjian.desc_star3"))
	assert_true(desc3.contains("1×5") and desc3.contains("60"), "3★ desc contains 1×5/60")
	var per_cell := str(TranslationServer.translate("wall.anjian.per_cell"))
	assert_true(per_cell.contains("每格") and per_cell.contains("%d"), "per_cell key contains placeholder")
	TranslationServer.set_locale(previous_locale)
