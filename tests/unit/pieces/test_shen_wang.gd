extends "res://tests/test_case.gd"

## 肾王（`shen_wang`，2026-12-29 用户下单）数据 / 星级属性 / 技能 / 池 / 本地化：
## - rarity 2 / cost 3 / faction juan_wang / class all-around / motif kidney / theme earth / token_bg #f5f1e6；
## - stats_by_star：1★ 6/1/3/2、2★ 12/2/3/2、3★ 24/4/3/2（mov 3 / rng 2 三档不变）；
## - 1★ 起拥有被动 shen_wang_gold_cap（无 ability_unlocks）；
## - standard_pool 含 shen_wang（rarity 2 => 18 份）；普通棋子→英雄伤害 = rarity 2；
## - 本地化 4 行可取。

const MatchStateScript = preload("res://core/model/match_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const StarRulesScript = preload("res://core/rules/star_rules.gd")
const MergeRulesScript = preload("res://core/rules/merge_rules.gd")
const DeploymentRulesScript = preload("res://core/rules/deployment_rules.gd")
const AttackRulesScript = preload("res://core/rules/attack_rules.gd")
const GoldCapBonusRulesScript = preload("res://core/rules/gold_cap_bonus_rules.gd")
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
	MatchFlowScript.start_match(state)
	state.get_player("player").gold = 100
	return state


func test_shen_wang_data_matches_spec() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var piece: Dictionary = db.get_piece("shen_wang")
	assert_false(piece.is_empty(), "shen_wang piece data exists")
	assert_eq(int(piece.get("schema_version", 0)), 3, "schema_version 3")
	assert_eq(str(piece.get("name_key", "")), "piece.shen_wang.name", "name key")
	assert_eq(str(piece.get("description_key", "")), "piece.shen_wang.desc", "desc key")
	assert_eq(int(piece.get("rarity", 0)), 2, "rarity 2")
	assert_eq(int(piece.get("cost", 0)), 3, "cost 3")
	assert_eq(str(piece.get("faction", "")), "juan_wang", "faction juan_wang")
	assert_eq(str(piece.get("class", "")), "all-around", "class all-around")
	var stats: Dictionary = piece.get("stats", {})
	assert_eq(int(stats.get("hp", 0)), 6, "1★ hp 6")
	assert_eq(int(stats.get("atk", 0)), 1, "1★ atk 1")
	assert_eq(int(stats.get("mov", 0)), 3, "1★ mov 3")
	assert_eq(int(stats.get("rng", 0)), 2, "1★ rng 2")
	var by_star: Dictionary = piece.get("stats_by_star", {})
	var expected := [
		{"hp": 6, "atk": 1, "mov": 3, "rng": 2},
		{"hp": 12, "atk": 2, "mov": 3, "rng": 2},
		{"hp": 24, "atk": 4, "mov": 3, "rng": 2},
	]
	for index in 3:
		var entry: Dictionary = by_star.get(str(index + 1), {})
		for key in ["hp", "atk", "mov", "rng"]:
			assert_eq(
				int(entry.get(key, -1)), expected[index][key],
				"%d★ %s" % [index + 1, key]
			)
	var tags: Array = piece.get("tags", [])
	assert_true(tags.has("melee") and tags.has("kidney"), "tags melee/kidney")
	assert_eq((piece.get("traits", []) as Array).size(), 0, "no traits")
	var abilities: Array = piece.get("abilities", [])
	assert_true(abilities.has("basic_attack"), "basic_attack")
	assert_true(abilities.has("shen_wang_gold_cap"), "passive shen_wang_gold_cap")
	assert_false(piece.has("ability_unlocks"), "no ability_unlocks (passive at all stars)")
	assert_eq(str(piece.get("attack_pattern", "")), "any", "attack_pattern any")
	assert_eq(str(piece.get("move_pattern", "")), "orthogonal", "move_pattern orthogonal")
	assert_eq(str(piece.get("ai_role", "")), "backline", "ai_role backline")
	var visual: Dictionary = piece.get("visual", {})
	assert_eq(str(visual.get("motif", "")), "kidney", "motif kidney")
	assert_eq(str(visual.get("theme", "")), "earth", "theme earth")
	assert_eq(str(visual.get("token_bg", "")), "#f5f1e6", "token_bg warm paper")
	var flags: Dictionary = piece.get("flags", {})
	assert_false(bool(flags.get("unique", true)), "not unique")
	assert_true(bool(flags.get("copyable", false)), "copyable")
	assert_true(bool(flags.get("shop_eligible", false)), "shop eligible")
	assert_true(bool(flags.get("sellable", false)), "sellable")
	assert_true(bool(flags.get("benchable", false)), "benchable")
	var ability: Dictionary = db.get_ability("shen_wang_gold_cap")
	assert_eq(str(ability.get("type", "")), "passive", "ability passive")
	assert_eq(str(ability.get("trigger", "")), "on_turn_end", "ability trigger on_turn_end")
	assert_true(GoldCapBonusRulesScript.is_gold_cap_bonus_passive(ability), "generic passive")
	var effect: Dictionary = GoldCapBonusRulesScript.effect_for(ability)
	var min_atk_table: Dictionary = effect.get("min_atk_by_star", {})
	var bonus_table: Dictionary = effect.get("bonus_by_star", {})
	for star in [1, 2, 3]:
		assert_eq(
			int(min_atk_table.get(str(star), 0)), 6 * star,
			"threshold table %d★" % star
		)
		assert_eq(
			int(bonus_table.get(str(star), 0)), star,
			"bonus table %d★" % star
		)
	for star in [1, 2, 3]:
		assert_eq(
			GoldCapBonusRulesScript.min_atk_for(effect, star), 6 * star,
			"%d★ min atk" % star
		)
		assert_eq(
			GoldCapBonusRulesScript.bonus_for(effect, star), star,
			"%d★ bonus" % star
		)
	assert_eq(db.errors.size(), 0, "no config errors")
	db.free()


func test_shen_wang_star_stats_and_unit_setup() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var piece: Dictionary = db.get_piece("shen_wang")
	var expected := [[6, 1, 3, 2], [12, 2, 3, 2], [24, 4, 3, 2]]
	for index in 3:
		var star: int = index + 1
		var base: Dictionary = StarRulesScript.base_stats_for(piece, star, STAR_SCALING)
		assert_eq(int(base.get("hp", 0)), expected[index][0], "%d★ base hp" % star)
		assert_eq(int(base.get("atk", 0)), expected[index][1], "%d★ base atk" % star)
		assert_eq(int(base.get("mov", -1)), expected[index][2], "%d★ base mov" % star)
		assert_eq(int(base.get("rng", -1)), expected[index][3], "%d★ base rng" % star)
		var unit = BattleUnitScript.new()
		unit.setup_from_data("u_%d" % star, "shen_wang", piece, "player", Vector2i(1, 6), star)
		StarRulesScript.apply_to_unit(unit, piece, STAR_SCALING)
		assert_eq(unit.max_hp, expected[index][0], "%d★ hp" % star)
		assert_eq(unit.atk, expected[index][1], "%d★ atk" % star)
		assert_eq(unit.mov, expected[index][2], "%d★ mov" % star)
		assert_eq(unit.rng, expected[index][3], "%d★ rng" % star)
		assert_true(unit.abilities.has("shen_wang_gold_cap"), "%d★ keeps passive" % star)
		assert_true(unit.abilities.has("basic_attack"), "%d★ basic attack" % star)
	db.free()


func test_shen_wang_merge_and_deploy_keep_stats_and_passive() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var pieces: Dictionary = db.pieces
	var state = _state()
	var player = state.get_player("player")
	player.ensure_bench()
	for index in 3:
		player.set_bench_piece(index, "shen_wang", 1)
	var merged: Dictionary = MergeRulesScript.try_merge(state, "player", "shen_wang", 1, pieces)
	assert_true(bool(merged.get("ok", false)), "1★ -> 2★ merge ok")
	var bench_index := int(((merged.get("merges", []) as Array)[0] as Dictionary).get("index", -1))
	assert_eq(player.bench_star(bench_index), 2, "merged 2★ on bench")
	var deployed: Dictionary = DeploymentRulesScript.deploy_from_bench(
		state, "player", bench_index, Vector2i(1, 6), pieces
	)
	assert_true(bool(deployed.get("ok", false)), "deploy 2★ ok")
	var unit = state.find_unit(str(deployed.get("unit_id", "")))
	assert_true(unit != null, "2★ shen_wang on board")
	if unit != null:
		assert_eq(unit.max_hp, 12, "2★ hp 12")
		assert_eq(unit.atk, 2, "2★ atk 2")
		assert_eq(unit.mov, 3, "2★ mov stays 3")
		assert_eq(unit.rng, 2, "2★ rng stays 2")
		assert_true(unit.abilities.has("shen_wang_gold_cap"), "2★ keeps passive")
	# 2★ -> 3★：3★ 24/4/3/2。
	var three_state = _state()
	var three_player = three_state.get_player("player")
	three_player.ensure_bench()
	for index in 3:
		three_player.set_bench_piece(index, "shen_wang", 2)
	var merged_three: Dictionary = MergeRulesScript.try_merge(
		three_state, "player", "shen_wang", 2, pieces
	)
	assert_true(bool(merged_three.get("ok", false)), "2★ -> 3★ merge ok")
	var three_index := int(
		((merged_three.get("merges", []) as Array)[0] as Dictionary).get("index", -1)
	)
	assert_eq(three_player.bench_star(three_index), 3, "merged 3★ on bench")
	var three_deployed: Dictionary = DeploymentRulesScript.deploy_from_bench(
		three_state, "player", three_index, Vector2i(1, 6), pieces
	)
	assert_true(bool(three_deployed.get("ok", false)), "deploy 3★ ok")
	var three_unit = three_state.find_unit(str(three_deployed.get("unit_id", "")))
	assert_true(three_unit != null, "3★ shen_wang on board")
	if three_unit != null:
		assert_eq(three_unit.max_hp, 24, "3★ hp 24")
		assert_eq(three_unit.atk, 4, "3★ atk 4")
		assert_eq(three_unit.mov, 3, "3★ mov stays 3")
		assert_eq(three_unit.rng, 2, "3★ rng stays 2")
		assert_true(three_unit.abilities.has("shen_wang_gold_cap"), "3★ keeps passive")
	db.free()


func test_shen_wang_pool_hero_damage_and_localization() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var pool: Dictionary = db.shop_pools.get("standard_pool", {})
	var found := false
	for entry in pool.get("entries", []):
		if str((entry as Dictionary).get("piece_id", "")) == "shen_wang":
			found = true
	assert_true(found, "shen_wang in standard_pool")
	assert_eq(int(pool.get("copies_by_rarity", {}).get("2", 0)), 18, "rarity 2 => 18 copies")
	var state = _state()
	var piece: Dictionary = db.get_piece("shen_wang")
	var unit = BattleUnitScript.new()
	unit.setup_from_data("p_shen_wang", "shen_wang", piece, "player", Vector2i(4, 1), 1)
	StarRulesScript.apply_to_unit(unit, piece, STAR_SCALING)
	unit.entry_seq = state.next_entry_seq()
	state.get_player("player").add_unit(unit)
	assert_true(state.board.place("p_shen_wang", Vector2i(4, 1)), "place shen_wang")
	assert_eq(
		AttackRulesScript.damage_for(state, unit, state.get_hero("enemy")),
		2, "piece -> hero damage equals rarity 2"
	)
	var file := FileAccess.open("res://data/localization/zh_CN.csv", FileAccess.READ)
	assert_true(file != null, "open localization csv")
	if file != null:
		var text := file.get_as_text()
		file.close()
		for key in [
			"piece.shen_wang.name", "piece.shen_wang.desc",
			"ability.shen_wang_gold_cap.name", "ability.shen_wang_gold_cap.desc",
		]:
			assert_true(text.contains(key + ","), "csv has %s" % key)
	var previous_locale := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	assert_eq(str(TranslationServer.translate("piece.shen_wang.name")), "肾王", "piece name")
	assert_eq(
		str(TranslationServer.translate("ability.shen_wang_gold_cap.name")),
		"补肾", "ability name"
	)
	assert_true(
		str(TranslationServer.translate("ability.shen_wang_gold_cap.desc")).contains("18"),
		"ability desc mentions threshold 18"
	)
	TranslationServer.set_locale(previous_locale)
	# 内卷随机池仍五词条（本次不新增关键词）。
	var involution: Dictionary = db.get_ability("involution")
	var keyword_pool: Array = (
		(involution.get("star_effects", {}).get("2", []) as Array)[0] as Dictionary
	).get("keyword_pool", [])
	assert_eq(keyword_pool.size(), 5, "involution pool remains five keywords")
	db.free()
