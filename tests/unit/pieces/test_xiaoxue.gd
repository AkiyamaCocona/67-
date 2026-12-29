extends "res://tests/test_case.gd"

## 小雪（`xiaoxue`，按 spec 推荐默认）数据 / 星级属性 / 解锁 / 池 / 本地化：
## - rarity 4 / cost 3 / faction zoo / class all-around / motif penguin / theme snow；
## - stats_by_star：1★ 16/12/2/2、2★ 32/24/3/2、3★ 64/48/3/3（mov/rng 可选覆盖）；
## - keyword_unlocks：2★ 起 dodge 30（1★ 无）；3★ 解锁主动技能 xiaoxue_xuezhongmitu；
## - 1★ 起拥有被动误打误撞 xiaoxue_wudawuzhuang；standard_pool rarity 4（14 份）；
## - 普通棋子→英雄伤害 = rarity 4；本地化 key 可取。

const MatchStateScript = preload("res://core/model/match_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const StarRulesScript = preload("res://core/rules/star_rules.gd")
const MergeRulesScript = preload("res://core/rules/merge_rules.gd")
const DeploymentRulesScript = preload("res://core/rules/deployment_rules.gd")
const KeywordRulesScript = preload("res://core/rules/keyword_rules.gd")
const KeywordUnlockRulesScript = preload("res://core/rules/keyword_unlock_rules.gd")
const AttackRulesScript = preload("res://core/rules/attack_rules.gd")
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


func test_xiaoxue_data_matches_spec() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var piece: Dictionary = db.get_piece("xiaoxue")
	assert_false(piece.is_empty(), "xiaoxue piece data exists")
	assert_eq(int(piece.get("rarity", 0)), 4, "rarity 4")
	assert_eq(int(piece.get("cost", 0)), 3, "cost 3")
	assert_eq(str(piece.get("faction", "")), "zoo", "faction zoo")
	assert_eq(str(piece.get("class", "")), "all-around", "class all-around")
	var stats: Dictionary = piece.get("stats", {})
	assert_eq(int(stats.get("hp", 0)), 16, "1★ hp 16")
	assert_eq(int(stats.get("atk", 0)), 12, "1★ atk 12")
	assert_eq(int(stats.get("mov", 0)), 2, "1★ mov 2")
	assert_eq(int(stats.get("rng", 0)), 2, "1★ rng 2")
	var by_star: Dictionary = piece.get("stats_by_star", {})
	assert_eq(int(by_star.get("2", {}).get("hp", 0)), 32, "2★ hp 32")
	assert_eq(int(by_star.get("2", {}).get("mov", 0)), 3, "2★ mov 3")
	assert_eq(int(by_star.get("3", {}).get("rng", 0)), 3, "3★ rng 3")
	assert_eq(str(piece.get("attack_pattern", "")), "any", "attack_pattern any")
	assert_eq(str(piece.get("move_pattern", "")), "orthogonal", "move_pattern orthogonal")
	assert_eq(str(piece.get("ai_role", "")), "backline", "ai_role backline")
	var tags: Array = piece.get("tags", [])
	assert_true(tags.has("animal") and tags.has("penguin") and tags.has("ranged"), "tags")
	assert_eq((piece.get("traits", []) as Array).size(), 0, "no base traits")
	var unlocks: Array = piece.get("keyword_unlocks", [])
	assert_eq(unlocks.size(), 1, "one keyword_unlock")
	assert_eq(str((unlocks[0] as Dictionary).get("keyword", "")), "dodge", "unlock dodge")
	assert_eq(int((unlocks[0] as Dictionary).get("min_star", 0)), 2, "dodge at 2★")
	assert_eq(int(piece.get("keyword_values", {}).get("dodge", 0)), 30, "dodge value 30")
	assert_eq(
		KeywordUnlockRulesScript.unlocked_keyword_ids(piece, 1), [], "1★ no unlocked keywords"
	)
	assert_eq(
		KeywordUnlockRulesScript.unlocked_keyword_ids(piece, 2), ["dodge"], "2★ unlocks dodge"
	)
	assert_eq(
		KeywordUnlockRulesScript.unlocked_keyword_ids(piece, 3), ["dodge"], "3★ keeps dodge"
	)
	var abilities: Array = piece.get("abilities", [])
	assert_true(abilities.has("basic_attack"), "basic_attack")
	assert_true(abilities.has("xiaoxue_wudawuzhuang"), "passive misdirect ability")
	var ability_unlocks: Array = piece.get("ability_unlocks", [])
	assert_eq(ability_unlocks.size(), 1, "one ability_unlock")
	assert_eq(
		str((ability_unlocks[0] as Dictionary).get("ability", "")),
		"xiaoxue_xuezhongmitu", "3★ skill unlock id"
	)
	assert_eq(int((ability_unlocks[0] as Dictionary).get("min_star", 0)), 3, "3★ skill min_star")
	var visual: Dictionary = piece.get("visual", {})
	assert_eq(str(visual.get("motif", "")), "penguin", "motif penguin")
	assert_eq(str(visual.get("theme", "")), "snow", "theme snow")
	assert_eq(db.keywords.get("dodge", {}).get("id", ""), "dodge", "dodge keyword defined")
	var misdirect: Dictionary = db.get_ability("xiaoxue_wudawuzhuang")
	assert_eq(str(misdirect.get("type", "")), "passive", "misdirect passive")
	assert_eq(str(misdirect.get("trigger", "")), "on_basic_attack", "misdirect trigger")
	assert_eq(
		float((misdirect.get("effects", []) as Array)[0].get("chance", 0.0)),
		0.5, "misdirect chance 0.5"
	)
	var skill: Dictionary = db.get_ability("xiaoxue_xuezhongmitu")
	assert_eq(str(skill.get("type", "")), "active", "xuezhongmitu active")
	assert_eq(int(skill.get("gold_cost", 0)), 4, "xuezhongmitu gold 4")
	assert_eq(str(skill.get("action_cost", "")), "action", "xuezhongmitu consumes action")
	assert_false(skill.has("target"), "xuezhongmitu self cast without target")
	var skill_effect: Dictionary = (skill.get("effects", []) as Array)[0]
	assert_eq(str(skill_effect.get("type", "")), "target_confusion", "effect target_confusion")
	assert_almost_eq(float(skill_effect.get("chance", 0.0)), 0.5, 0.0001, "confusion chance 0.5")
	assert_eq(int(skill_effect.get("duration_turns", 0)), 1, "1 full turn")
	assert_true(bool(skill_effect.get("once_per_game", false)), "once per game")
	assert_eq(db.errors.size(), 0, "no config errors")
	db.free()


func test_star_stats_table_and_unit_setup() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var piece: Dictionary = db.get_piece("xiaoxue")
	var expected := [[16, 12, 2, 2], [32, 24, 3, 2], [64, 48, 3, 3]]
	for index in 3:
		var star: int = index + 1
		var base: Dictionary = StarRulesScript.base_stats_for(piece, star, STAR_SCALING)
		assert_eq(int(base.get("hp", 0)), expected[index][0], "%d★ base hp" % star)
		assert_eq(int(base.get("atk", 0)), expected[index][1], "%d★ base atk" % star)
		assert_eq(int(base.get("mov", -1)), expected[index][2], "%d★ base mov" % star)
		assert_eq(int(base.get("rng", -1)), expected[index][3], "%d★ base rng" % star)
		var unit = BattleUnitScript.new()
		unit.setup_from_data("u_%d" % star, "xiaoxue", piece, "player", Vector2i(1, 6), star)
		assert_eq(unit.mov, expected[index][2], "%d★ setup mov" % star)
		assert_eq(unit.rng, expected[index][3], "%d★ setup rng" % star)
		StarRulesScript.apply_to_unit(unit, piece, STAR_SCALING)
		assert_eq(unit.max_hp, expected[index][0], "%d★ hp" % star)
		assert_eq(unit.atk, expected[index][1], "%d★ atk" % star)
		assert_eq(unit.mov, expected[index][2], "%d★ mov" % star)
		assert_eq(unit.rng, expected[index][3], "%d★ rng" % star)
		if star == 1:
			assert_false(unit.has_trait("dodge"), "1★ has no dodge")
			assert_eq(KeywordRulesScript.dodge_chance(unit), 0, "1★ dodge chance 0")
			assert_false(unit.abilities.has("xiaoxue_xuezhongmitu"), "1★ no 3★ skill")
		else:
			assert_true(unit.has_trait("dodge"), "%d★ has dodge trait" % star)
			assert_eq(KeywordRulesScript.dodge_chance(unit), 30, "%d★ dodge 30" % star)
		if star == 3:
			assert_true(unit.abilities.has("xiaoxue_xuezhongmitu"), "3★ unlocks skill")
		else:
			assert_false(unit.abilities.has("xiaoxue_xuezhongmitu"), "%d★ no 3★ skill" % star)
		assert_true(unit.abilities.has("xiaoxue_wudawuzhuang"), "keeps passive")
	db.free()


func test_merge_and_deploy_keep_mov_rng_and_dodge() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var pieces: Dictionary = db.pieces
	var state = _state()
	var player = state.get_player("player")
	player.ensure_bench()
	for index in 3:
		player.set_bench_piece(index, "xiaoxue", 1)
	var merged: Dictionary = MergeRulesScript.try_merge(state, "player", "xiaoxue", 1, pieces)
	assert_true(bool(merged.get("ok", false)), "1★ -> 2★ merge ok")
	var bench_index := int(((merged.get("merges", []) as Array)[0] as Dictionary).get("index", -1))
	assert_eq(player.bench_star(bench_index), 2, "merged 2★ on bench")
	assert_eq(int(player.bench_keywords(bench_index).get("dodge", 0)), 30, "2★ bench dodge 30")
	var deployed: Dictionary = DeploymentRulesScript.deploy_from_bench(
		state, "player", bench_index, Vector2i(1, 6), pieces
	)
	assert_true(bool(deployed.get("ok", false)), "deploy 2★ ok")
	var unit = state.find_unit(str(deployed.get("unit_id", "")))
	assert_true(unit != null, "2★ xiaoxue on board")
	if unit != null:
		assert_eq(unit.max_hp, 32, "2★ hp 32")
		assert_eq(unit.atk, 24, "2★ atk 24")
		assert_eq(unit.mov, 3, "2★ mov 3")
		assert_eq(unit.rng, 2, "2★ rng 2")
		assert_eq(KeywordRulesScript.dodge_chance(unit), 30, "2★ dodge 30")
		assert_false(unit.abilities.has("xiaoxue_xuezhongmitu"), "2★ no 3★ skill")
	# 2★ → 3★：三星保留 dodge 30、mov 3 / rng 3、解锁 3★ 技能。
	var three_state = _state()
	var three_player = three_state.get_player("player")
	three_player.ensure_bench()
	for index in 3:
		three_player.set_bench_piece(
			index, "xiaoxue", 2, {}, [], 0, {"dodge": 30}
		)
	var merged_three: Dictionary = MergeRulesScript.try_merge(
		three_state, "player", "xiaoxue", 2, pieces
	)
	assert_true(bool(merged_three.get("ok", false)), "2★ -> 3★ merge ok")
	var three_index := int(
		((merged_three.get("merges", []) as Array)[0] as Dictionary).get("index", -1)
	)
	assert_eq(three_player.bench_star(three_index), 3, "merged 3★ on bench")
	assert_eq(int(three_player.bench_keywords(three_index).get("dodge", 0)), 30, "3★ bench dodge 30")
	var three_deployed: Dictionary = DeploymentRulesScript.deploy_from_bench(
		three_state, "player", three_index, Vector2i(1, 6), pieces
	)
	assert_true(bool(three_deployed.get("ok", false)), "deploy 3★ ok")
	var three_unit = three_state.find_unit(str(three_deployed.get("unit_id", "")))
	assert_true(three_unit != null, "3★ xiaoxue on board")
	if three_unit != null:
		assert_eq(three_unit.max_hp, 64, "3★ hp 64")
		assert_eq(three_unit.atk, 48, "3★ atk 48")
		assert_eq(three_unit.mov, 3, "3★ mov 3")
		assert_eq(three_unit.rng, 3, "3★ rng 3")
		assert_eq(KeywordRulesScript.dodge_chance(three_unit), 30, "3★ dodge stays 30")
		assert_true(three_unit.abilities.has("xiaoxue_xuezhongmitu"), "3★ unlocks skill")
	db.free()


func test_pool_rarity_four_and_hero_damage() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var pool: Dictionary = db.shop_pools.get("standard_pool", {})
	var found := false
	for entry in pool.get("entries", []):
		if str((entry as Dictionary).get("piece_id", "")) == "xiaoxue":
			found = true
	assert_true(found, "xiaoxue in standard_pool")
	assert_eq(int(pool.get("copies_by_rarity", {}).get("4", 0)), 14, "rarity 4 => 14 copies")
	var state = _state()
	var piece: Dictionary = db.get_piece("xiaoxue")
	var unit = BattleUnitScript.new()
	unit.setup_from_data("p_xiaoxue", "xiaoxue", piece, "player", Vector2i(4, 1), 1)
	StarRulesScript.apply_to_unit(unit, piece, STAR_SCALING)
	unit.entry_seq = state.next_entry_seq()
	state.get_player("player").add_unit(unit)
	assert_true(state.board.place("p_xiaoxue", Vector2i(4, 1)), "place xiaoxue")
	assert_eq(
		AttackRulesScript.damage_for(state, unit, state.get_hero("enemy")),
		4, "piece -> hero damage equals rarity 4"
	)
	var enemy_hero = state.get_hero("enemy")
	var hp_before: int = enemy_hero.hp
	var result: Dictionary = AttackRulesScript.apply_attack(state, "p_xiaoxue", "enemy_hero")
	assert_true(bool(result.get("ok", false)), "attack enemy hero via hero unit id")
	assert_eq(hp_before - enemy_hero.hp, 4, "hero loses 4 hp")
	# 内卷随机池仍五词条（闪避不入池）。
	var involution: Dictionary = db.get_ability("involution")
	var keyword_pool: Array = (
		(involution.get("star_effects", {}).get("2", []) as Array)[0] as Dictionary
	).get("keyword_pool", [])
	assert_eq(keyword_pool.size(), 5, "involution pool remains five keywords")
	for entry in keyword_pool:
		assert_ne(str((entry as Dictionary).get("keyword", "")), "dodge", "dodge not in involution")
	db.free()


func test_localization_rows_and_runtime_translation() -> void:
	var file := FileAccess.open("res://data/localization/zh_CN.csv", FileAccess.READ)
	assert_true(file != null, "open localization csv")
	if file == null:
		return
	var text := file.get_as_text()
	file.close()
	for key in [
		"piece.xiaoxue.name", "piece.xiaoxue.desc", "keyword.dodge.name",
		"keyword.dodge.desc", "ability.xiaoxue_wudawuzhuang.name",
		"ability.xiaoxue_wudawuzhuang.desc", "ability.xiaoxue_xuezhongmitu.name",
		"ability.xiaoxue_xuezhongmitu.desc",
	]:
		assert_true(text.contains(key + ","), "csv has %s" % key)
	var previous_locale := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	assert_eq(str(TranslationServer.translate("piece.xiaoxue.name")), "小雪", "piece name")
	assert_eq(str(TranslationServer.translate("keyword.dodge.name")), "闪避", "keyword name")
	assert_true(
		str(TranslationServer.translate("keyword.dodge.desc")).contains("30%"),
		"dodge desc mentions 30%"
	)
	assert_eq(
		str(TranslationServer.translate("ability.xiaoxue_wudawuzhuang.name")),
		"误打误撞", "misdirect name"
	)
	assert_eq(
		str(TranslationServer.translate("ability.xiaoxue_xuezhongmitu.name")),
		"雪中迷途", "confusion skill name"
	)
	assert_true(
		str(TranslationServer.translate("ability.xiaoxue_xuezhongmitu.desc")).contains("4 金"),
		"confusion desc mentions 4 gold"
	)
	TranslationServer.set_locale(previous_locale)
