extends "res://tests/test_case.gd"

## 胖子（`pang_zi`）数据 / 星级属性 / 技能 / 关键词 / 池 / 本地化：
## - rarity 1 / cost 3 / faction juan_wang / class all-around / motif chubby / theme earth；
## - stats_by_star：1★ 6/2/1/1、2★ 12/4/1/1、3★ 24/8/1/1（mov 1 / rng 1 三档不变）；
## - traits ["taunt"]；abilities ["basic_attack", "pang_zi_jianfei"]；
## - 被动「减肥」：on_turn_start、self_damage_temp_gold（1★3→1 / 2★4→2 / 3★5→3）+ hp_threshold_move（50% → 3）；
## - standard_pool 含 pang_zi（rarity 1 => 20 份）；本地化 name/desc 与按星描述键可取。

const MatchStateScript = preload("res://core/model/match_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const StarRulesScript = preload("res://core/rules/star_rules.gd")
const KeywordRulesScript = preload("res://core/rules/keyword_rules.gd")
const AttackRulesScript = preload("res://core/rules/attack_rules.gd")
const TurnStartRulesScript = preload("res://core/rules/turn_start_rules.gd")
const MoveThresholdRulesScript = preload("res://core/rules/move_threshold_rules.gd")
const ConfigScript := preload("res://autoload/config_db.gd")

const STAR_SCALING := {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]}
const ABILITY_ID := "pang_zi_jianfei"


func _hero_def() -> Dictionary:
	return {
		"is_hero": true, "rarity": 0,
		"attack_pattern": "any", "move_pattern": "any",
		"stats": {"hp": 30, "atk": 10, "mov": 1, "rng": 1},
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
			"hero_start": {"player": {"col": 0, "row": 7}, "enemy": {"col": 7, "row": 0}},
		}
	)
	assert_true(ok, "state setup")
	MatchFlowScript.start_match(state)
	return state


func _pool_has(pool: Dictionary, piece_id: String) -> bool:
	for entry in pool.get("entries", []):
		if str((entry as Dictionary).get("piece_id", "")) == piece_id:
			return true
	return false


func _add_unit(state, db, unit_id: String, piece_id: String, side: String,
		pos: Vector2i, star := 1):
	var piece: Dictionary = db.get_piece(piece_id)
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, piece_id, piece, side, pos, star)
	StarRulesScript.apply_to_unit(unit, piece, state.star_scaling)
	assert_true(state.board.place(unit_id, pos), "place %s" % unit_id)
	state.get_player(side).add_unit(unit)
	unit.entry_seq = state.next_entry_seq()
	return unit


func _add_probe_attacker(state, unit_id: String, side: String, pos: Vector2i, rng := 3):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, "probe", {
		"rarity": 1, "attack_pattern": "any", "move_pattern": "orthogonal",
		"stats": {"hp": 70, "atk": 5, "mov": 1, "rng": rng},
	}, side, pos)
	assert_true(state.board.place(unit_id, pos), "place probe")
	state.get_player(side).add_unit(unit)
	unit.entry_seq = state.next_entry_seq()
	return unit


func test_pang_zi_data_matches_spec() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	assert_eq(db.errors.size(), 0, "no config errors")
	var piece: Dictionary = db.get_piece("pang_zi")
	assert_false(piece.is_empty(), "pang_zi piece data exists")
	assert_eq(int(piece.get("schema_version", 0)), 3, "schema_version 3")
	assert_eq(str(piece.get("name_key", "")), "piece.pang_zi.name", "name key")
	assert_eq(str(piece.get("description_key", "")), "piece.pang_zi.desc", "desc key")
	assert_eq(str(piece.get("faction", "")), "juan_wang", "faction juan_wang")
	assert_eq(str(piece.get("class", "")), "all-around", "class all-around")
	assert_eq(int(piece.get("rarity", 0)), 1, "rarity 1")
	assert_eq(int(piece.get("cost", 0)), 3, "cost 3")
	var stats: Dictionary = piece.get("stats", {})
	assert_eq(int(stats.get("hp", 0)), 6, "1★ hp 6")
	assert_eq(int(stats.get("atk", 0)), 2, "1★ atk 2")
	assert_eq(int(stats.get("mov", 0)), 1, "1★ mov 1")
	assert_eq(int(stats.get("rng", 0)), 1, "1★ rng 1")
	var by_star: Dictionary = piece.get("stats_by_star", {})
	var expected := [
		{"hp": 6, "atk": 2, "mov": 1, "rng": 1},
		{"hp": 12, "atk": 4, "mov": 1, "rng": 1},
		{"hp": 24, "atk": 8, "mov": 1, "rng": 1},
	]
	for index in 3:
		var entry: Dictionary = by_star.get(str(index + 1), {})
		for key in ["hp", "atk", "mov", "rng"]:
			assert_eq(
				int(entry.get(key, -1)), expected[index][key],
				"%d★ %s" % [index + 1, key]
			)
	var tags: Array = piece.get("tags", [])
	assert_true(tags.has("melee") and tags.has("human") and tags.has("chubby"),
		"tags melee/human/chubby")
	var traits: Array = piece.get("traits", [])
	assert_eq(traits.size(), 1, "one trait")
	assert_true(traits.has("taunt"), "trait taunt")
	var abilities: Array = piece.get("abilities", [])
	assert_eq(abilities.size(), 2, "two abilities")
	assert_true(abilities.has("basic_attack"), "basic_attack")
	assert_true(abilities.has(ABILITY_ID), ABILITY_ID)
	assert_false(piece.has("ability_unlocks"), "no ability_unlocks")
	assert_false(piece.has("keyword_unlocks"), "no keyword_unlocks")
	assert_eq(str(piece.get("attack_pattern", "")), "any", "attack_pattern any")
	assert_eq(str(piece.get("move_pattern", "")), "orthogonal", "move_pattern orthogonal")
	assert_eq(str(piece.get("ai_role", "")), "frontline", "ai_role frontline")
	var visual: Dictionary = piece.get("visual", {})
	assert_eq(str(visual.get("motif", "")), "chubby", "motif chubby")
	assert_eq(str(visual.get("theme", "")), "earth", "theme earth")
	assert_false(visual.has("token_bg"), "no token_bg (vector fallback)")
	var flags: Dictionary = piece.get("flags", {})
	assert_false(bool(flags.get("unique", true)), "not unique")
	assert_true(bool(flags.get("copyable", false)), "copyable")
	assert_true(bool(flags.get("shop_eligible", false)), "shop eligible")
	assert_true(bool(flags.get("sellable", false)), "sellable")
	assert_true(bool(flags.get("benchable", false)), "benchable")
	assert_false(bool(flags.get("summon_only", false)), "not summon_only")

	var ability: Dictionary = db.get_ability(ABILITY_ID)
	assert_false(ability.is_empty(), "ability exists")
	assert_eq(str(ability.get("type", "")), "passive", "ability passive")
	assert_eq(str(ability.get("trigger", "")), "on_turn_start", "trigger on_turn_start")
	assert_eq(str(ability.get("name_key", "")), "ability.pang_zi_jianfei.name", "name key")
	assert_eq(str(ability.get("description_key", "")), "ability.pang_zi_jianfei.desc", "desc key")
	var desc_by_star: Dictionary = ability.get("description_key_by_star", {})
	assert_eq(
		str(desc_by_star.get("2", "")), "ability.pang_zi_jianfei.desc_star2", "2★ desc key"
	)
	assert_eq(
		str(desc_by_star.get("3", "")), "ability.pang_zi_jianfei.desc_star3", "3★ desc key"
	)
	var effects: Array = ability.get("effects", [])
	assert_eq(effects.size(), 2, "two effects")
	assert_true(TurnStartRulesScript.effect_for(ability) != {}, "self_damage_temp_gold present")
	assert_true(MoveThresholdRulesScript.effect_for(ability) != {}, "hp_threshold_move present")
	var temp_effect: Dictionary = TurnStartRulesScript.effect_for(ability)
	var hp_cost: Dictionary = temp_effect.get("hp_cost_by_star", {})
	var gold_gain: Dictionary = temp_effect.get("gold_by_star", {})
	for star in [1, 2, 3]:
		assert_eq(int(hp_cost.get(str(star), -1)), 2 + star, "%d★ hp cost" % star)
		assert_eq(int(gold_gain.get(str(star), -1)), star, "%d★ gold gain" % star)
	var move_effect: Dictionary = MoveThresholdRulesScript.effect_for(ability)
	assert_eq(int(move_effect.get("hp_percent", 0)), 50, "hp_percent 50")
	assert_eq(int(move_effect.get("mov", 0)), 3, "threshold mov 3")
	assert_eq(str(ability.get("visual", {}).get("skill", "")), "jianfei", "visual skill jianfei")
	db.free()


func test_pang_zi_star_scaling_taunt_and_localization() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var pool: Dictionary = db.shop_pools.get("standard_pool", {})
	assert_true(_pool_has(pool, "pang_zi"), "pang_zi in standard_pool")
	assert_eq(int(pool.get("copies_by_rarity", {}).get("1", 0)), 20, "rarity 1 => 20 copies")
	var piece: Dictionary = db.get_piece("pang_zi")
	var unit = BattleUnitScript.new()
	unit.setup_from_data("p_pz", "pang_zi", piece, "player", Vector2i(2, 6), 1)
	StarRulesScript.apply_to_unit(unit, piece, STAR_SCALING)
	assert_true(unit.has_trait("taunt"), "taunt trait loaded")
	assert_eq(unit.keyword_stacks.get("taunt", 0), 1, "keyword_stacks taunt 1")
	assert_true(KeywordRulesScript.taunt_active(unit), "taunt active helper")
	assert_eq(unit.mov, 1, "1★ mov 1")
	assert_eq(unit.rng, 1, "1★ rng 1")
	var unit2 = BattleUnitScript.new()
	unit2.setup_from_data("p_pz2", "pang_zi", piece, "player", Vector2i(2, 6), 2)
	StarRulesScript.apply_to_unit(unit2, piece, STAR_SCALING)
	assert_eq(unit2.max_hp, 12, "2★ hp 12")
	assert_eq(unit2.atk, 4, "2★ atk 4")
	var unit3 = BattleUnitScript.new()
	unit3.setup_from_data("p_pz3", "pang_zi", piece, "player", Vector2i(2, 6), 3)
	StarRulesScript.apply_to_unit(unit3, piece, STAR_SCALING)
	assert_eq(unit3.max_hp, 24, "3★ hp 24")
	assert_eq(unit3.atk, 8, "3★ atk 8")
	# 嘲讽生效：敌方射程内只有胖子时只能选胖子。
	var state = _state()
	_add_unit(state, db, "e_pz", "pang_zi", "enemy", Vector2i(4, 3))
	_add_unit(state, db, "e_ally", "nai_cha_mei", "enemy", Vector2i(3, 5))
	var attacker = _add_probe_attacker(state, "p_probe", "player", Vector2i(3, 3), 3)
	var targets: Dictionary = AttackRulesScript.attack_targets(state, attacker)
	assert_eq(targets.size(), 1, "taunt restricts attack targets to the taunt piece")
	assert_eq(str(targets.get(Vector2i(4, 3), "")), "e_pz", "taunt cell offered")
	assert_false(targets.has(Vector2i(3, 5)), "non-taunt ally shielded from targeting")
	# 本地化键。
	var file := FileAccess.open("res://data/localization/zh_CN.csv", FileAccess.READ)
	assert_true(file != null, "open localization csv")
	if file != null:
		var text := file.get_as_text()
		file.close()
		for key in [
			"piece.pang_zi.name", "piece.pang_zi.desc",
			"ability.pang_zi_jianfei.name", "ability.pang_zi_jianfei.desc",
			"ability.pang_zi_jianfei.desc_star2", "ability.pang_zi_jianfei.desc_star3",
		]:
			assert_true(text.contains(key + ","), "csv has %s" % key)
	var previous_locale := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	assert_eq(str(TranslationServer.translate("piece.pang_zi.name")), "胖子", "piece name")
	assert_eq(
		str(TranslationServer.translate("ability.pang_zi_jianfei.name")), "减肥", "ability name"
	)
	var desc := str(TranslationServer.translate("ability.pang_zi_jianfei.desc"))
	assert_true(
		desc.contains("扣 3 点生命值") and desc.contains("1 枚临时金币")
			and desc.contains("移动变为 3"),
		"1★ desc text"
	)
	var desc2 := str(TranslationServer.translate("ability.pang_zi_jianfei.desc_star2"))
	var desc3 := str(TranslationServer.translate("ability.pang_zi_jianfei.desc_star3"))
	assert_true(desc2.contains("扣 4 点生命值") and desc2.contains("2 枚临时金币"), "2★ desc")
	assert_true(desc3.contains("扣 5 点生命值") and desc3.contains("3 枚临时金币"), "3★ desc")
	TranslationServer.set_locale(previous_locale)
	db.free()
