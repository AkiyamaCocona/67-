extends "res://tests/test_case.gd"

## 哲宇·炎之男 `zhe_yu` 数据与配置单测（decisions/0055 §1–§3）：
## 棋子字段 / 星级成长 / 技能解锁 / 商店池 / 本地化文本 / ConfigDB 校验。

const ConfigScript := preload("res://autoload/config_db.gd")
const StarRulesScript := preload("res://core/rules/star_rules.gd")
const ZheyuValidationScript := preload("res://core/validation/zheyu_validation.gd")
const ThreePointRulesScript := preload("res://core/rules/three_point_rules.gd")
const MatchStateScript := preload("res://core/model/match_state.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")


func _db():
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	return db


func test_piece_fields_and_star_growth() -> void:
	var db = _db()
	var piece: Dictionary = db.get_piece("zhe_yu")
	assert_false(piece.is_empty(), "zhe_yu data exists")
	assert_eq(str(piece.get("faction", "")), "juan_wang", "faction")
	assert_eq(str(piece.get("class", "")), "all-around", "class")
	assert_eq(int(piece.get("rarity", 0)), 2, "rarity 2")
	assert_eq(int(piece.get("cost", 0)), 3, "cost 3")
	assert_eq(str(piece.get("attack_pattern", "")), "any", "attack_pattern any")
	assert_eq(str(piece.get("move_pattern", "")), "orthogonal", "move_pattern orthogonal")
	assert_eq(str(piece.get("ai_role", "")), "backline", "ai_role")
	assert_eq(str(piece.get("visual", {}).get("motif", "")), "basketball", "motif basketball")
	assert_eq(str(piece.get("visual", {}).get("theme", "")), "earth", "theme earth")
	assert_false(piece.has("stats_by_star"), "no stats_by_star (global x2/x4)")
	var stats: Dictionary = piece.get("stats", {})
	assert_eq(int(stats.get("hp", 0)), 8, "1★ hp 8")
	assert_eq(int(stats.get("atk", 0)), 4, "1★ atk 4")
	assert_eq(int(stats.get("mov", 0)), 3, "1★ mov 3")
	assert_eq(int(stats.get("rng", 0)), 3, "1★ rng 3 (3C Chebyshev)")
	assert_eq(str(piece.get("tags", "")), "[\"ranged\", \"human\", \"basketball\"]", "tags")
	assert_eq(int((piece.get("traits", []) as Array).size()), 0, "no innate traits")
	assert_eq(str(piece.get("abilities", "")), "[\"basic_attack\"]", "base abilities")
	var unlocks: Array = piece.get("ability_unlocks", [])
	assert_eq(unlocks.size(), 3, "three ability unlocks")
	for i in 3:
		var entry: Dictionary = unlocks[i]
		assert_eq(int(entry.get("min_star", 0)), i + 1, "unlock min_star %d" % (i + 1))
	assert_eq(int(StarRulesScript.base_stats_for(piece, 1).get("hp", 0)), 8, "1★ hp")
	assert_eq(int(StarRulesScript.base_stats_for(piece, 2).get("hp", 0)), 16, "2★ hp 16")
	assert_eq(int(StarRulesScript.base_stats_for(piece, 3).get("hp", 0)), 32, "3★ hp 32")
	assert_eq(int(StarRulesScript.base_stats_for(piece, 2).get("atk", 0)), 8, "2★ atk 8")
	assert_eq(int(StarRulesScript.base_stats_for(piece, 3).get("atk", 0)), 16, "3★ atk 16")
	db.free()


func test_star_ability_unlocks_on_unit() -> void:
	var db = _db()
	var piece: Dictionary = db.get_piece("zhe_yu")
	var unit = BattleUnitScript.new()
	for star in [1, 2, 3]:
		unit.setup_from_data("p_zy", "zhe_yu", piece, "player", Vector2i(3, 6), star)
		assert_true(unit.abilities.has("zheyu_sanfen"), "sanfen at %d★" % star)
		assert_eq(unit.abilities.has("zheyu_zhuifen"), star >= 2, "zhuifen at %d★" % star)
		assert_eq(
			unit.abilities.has("zheyu_yanzhisanfen"), star >= 3, "yanzhisanfen at %d★" % star
		)
		assert_eq(unit.mov, 3, "mov 3 at %d★" % star)
		assert_eq(unit.rng, 3, "rng 3 (3C) at %d★" % star)
		assert_eq(unit.rarity, 2, "rarity 2 at %d★" % star)
	db.free()


func test_shop_pool_and_localization() -> void:
	var db = _db()
	var pool: Dictionary = db.shop_pools.get("standard_pool", {})
	var ids: Array = []
	for entry in pool.get("entries", []):
		ids.append(str(entry.get("piece_id", "")))
	assert_eq(ids.size(), 17, "17 shop pieces after zhe_yu")
	assert_true(ids.has("zhe_yu"), "zhe_yu in standard_pool")
	assert_eq(int(pool.get("copies_by_rarity", {}).get("2", 0)), 18, "rarity 2 18 copies")
	assert_true(db.pieces.has("zhe_yu"), "piece loaded")
	for ability_id in ["zheyu_sanfen", "zheyu_zhuifen", "zheyu_yanzhisanfen"]:
		assert_true(db.abilities.has(ability_id), "ability %s loaded" % ability_id)
	# CSV 文本逐字一致（3★ 描述必须含「本回合的下一次普攻」）。
	var csv: String = FileAccess.get_file_as_string("res://data/localization/zh_CN.csv")
	assert_true(csv.contains("piece.zhe_yu.name,哲宇·炎之男"), "piece name")
	assert_true(csv.contains("ability.zheyu_sanfen.name,三分出手"), "sanfen name")
	assert_true(csv.contains("ability.zheyu_zhuifen.name,落后追分"), "zhuifen name")
	assert_true(csv.contains("ability.zheyu_yanzhisanfen.name,炎之三分"), "yanzhisanfen name")
	var lines: Array = csv.split("\n")
	var found_desc := ""
	for line in lines:
		if str(line).begins_with("ability.zheyu_yanzhisanfen.desc,"):
			found_desc = str(line)
	assert_true(found_desc.contains("本回合的下一次普攻"), "3★ desc mentions next basic attack this turn")
	db.free()


func test_freeze_status_and_validation() -> void:
	var db = _db()
	var freeze_status: Dictionary = db.get_status("freeze")
	assert_eq(str(freeze_status.get("tick_timing", "")), "owner_turn_end", "freeze status owner turn end")
	assert_eq(int(freeze_status.get("duration_ticks", 0)), 1, "freeze default 1 turn")
	assert_eq(int(freeze_status.get("max_stacks", 0)), 1, "freeze non-stacking")
	var active: Dictionary = db.get_ability("zheyu_yanzhisanfen")
	assert_true(ThreePointRulesScript.is_active_ability(active), "active three-point ability shape")
	assert_eq(ThreePointRulesScript.can_cast(null, null, active), "ERR_NO_MATCH", "cast requires state")
	assert_true(
		ZheyuValidationScript.validate_yanzhisanfen_effects(active, "test").is_empty(),
		"yanzhisanfen passes validation"
	)
	assert_eq(
		ZheyuValidationScript.validate_yanzhisanfen_effects(
			{
				"type": "active", "gold_cost": 3, "action_cost": "none",
				"effects": [{"type": "next_shot_buff"}],
			},
			"bad"
		).size(),
		1,
		"incomplete three-point effects rejected"
	)
	assert_eq(db.errors.size(), 0, "no ConfigDB errors")
	db.free()
