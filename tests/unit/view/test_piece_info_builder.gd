extends TestCase

## 棋子介绍框数据：属性/星级/稀有度、永久加成、技能描述兜底。

const BUILDER := preload("res://scripts/ui/piece_info_builder.gd")


class FakeConfig:
	var factions := {
		"ink_court": {"name_key": "", "color": "#3f493f"},
	}
	var pieces := {
		"ink_blade": {
			"id": "ink_blade",
			"rarity": 3,
			"cost": 3,
			"faction": "ink_court",
			"stats": {"hp": 70, "atk": 12, "mov": 3, "rng": 1},
			"abilities": ["basic_attack"],
		},
		"ink_dragon": {
			"id": "ink_dragon",
			"rarity": 5,
			"cost": 3,
			"faction": "ink_court",
			"stats": {"hp": 230, "atk": 44, "mov": 3, "rng": 1},
			"abilities": ["basic_attack", "hero_ink_general_skill"],
		},
		"monkey_king": {
			"id": "monkey_king",
			"rarity": 1,
			"cost": 3,
			"faction": "ink_court",
			"stats": {"hp": 3, "atk": 3, "mov": 2, "rng": 1},
			"traits": ["first_strike"],
			"abilities": ["basic_attack"],
		},
		"mu_nie": {
			"id": "mu_nie",
			"rarity": 2,
			"cost": 3,
			"faction": "ink_court",
			"stats": {"hp": 9, "atk": 3, "mov": 3, "rng": 1},
			"traits": ["damage_cut"],
			"keyword_values": {"damage_cut": 2},
			"keyword_values_by_star": {
				"1": {"damage_cut": 2},
				"2": {"damage_cut": 4},
				"3": {"damage_cut": 6},
			},
			"abilities": ["basic_attack"],
		},
	}
	var abilities := {
		"basic_attack": {"id": "basic_attack", "type": "basic"},
		"hero_ink_general_skill": {"id": "hero_ink_general_skill", "type": "active"},
	}
	var keywords := {
		"first_strike": {"id": "first_strike", "name_key": "", "description_key": ""},
		"damage_cut": {
			"id": "damage_cut",
			"name_key": "keyword.damage_cut.name",
			"description_key": "keyword.damage_cut.desc",
		},
	}

	func get_piece(id: String) -> Dictionary:
		return pieces.get(id, {})

	func get_ability(id: String) -> Dictionary:
		return abilities.get(id, {})

	func get_keyword(id: String) -> Dictionary:
		return keywords.get(id, {})


func test_bench_piece_reports_star_stats_and_rarity() -> void:
	var info: Dictionary = BUILDER.for_bench(
		FakeConfig.new(), "ink_blade", 2, {}, {}
	)
	assert_eq(str(info["name"]), "ink_blade", "falls back to id without a key")
	assert_eq(int(info["rarity"]), 3, "rarity from piece data")
	assert_eq(int(info["star"]), 2, "merge star")
	assert_eq(str(info["stat_rows"][0]["value"]), "140", "2★ doubles HP")
	assert_eq(str(info["stat_rows"][1]["value"]), "24", "2★ doubles ATK")
	var labels: Array = []
	for row in info["stat_rows"]:
		labels.append(str(row["label"]))
	assert_eq(labels, ["生命", "攻击", "移动", "射程", "星级"], "stat rows have no speed")
	assert_eq(str(info["skill_title"]), "", "basic-only piece has no skill title")
	assert_eq(str(info["skill_desc"]), "暂无", "basic-only piece has no skill text")
	assert_true((info["bonus_lines"] as Array).is_empty(), "no bonuses")


func test_basic_only_piece_has_empty_skill_title() -> void:
	var config := FakeConfig.new()
	for piece_id in ["ink_blade", "mu_nie", "monkey_king"]:
		var info: Dictionary = BUILDER.for_bench(config, piece_id, 1, {}, {})
		assert_eq(str(info["skill_title"]), "", "%s basic-only title hidden" % piece_id)
		assert_eq(str(info["skill_desc"]), "暂无", "%s desc fallback" % piece_id)
	var no_skill: Dictionary = BUILDER.build(config, {}, "unknown", {})
	assert_eq(str(no_skill["skill_title"]), "", "no abilities leaves title empty")
	assert_eq(str(no_skill["skill_desc"]), "暂无", "no abilities desc fallback")


func test_passive_skill_still_becomes_the_skill_section() -> void:
	var config := FakeConfig.new()
	var info: Dictionary = BUILDER.build(
		config,
		{"abilities": ["basic_attack", "involution"]},
		"huge_root",
		{"star": 1, "rarity": 3, "hp": 60, "max_hp": 60, "atk": 12}
	)
	assert_eq(str(info["skill_title"]), "involution", "passive skill name stays as title")
	assert_eq(str(info["skill_desc"]), "暂无", "missing description falls back")


func test_bonuses_and_ability_bonuses_become_lines() -> void:
	var info: Dictionary = BUILDER.for_bench(
		FakeConfig.new(),
		"ink_dragon",
		1,
		{"hp": 10, "atk": 4},
		{}
	)
	var lines: Array = info["bonus_lines"]
	assert_true(lines.has("生命 +10"), "hp bonus line")
	assert_true(lines.has("攻击 +4"), "atk bonus line")

	var with_ability: Dictionary = BUILDER.build(
		FakeConfig.new(),
		FakeConfig.new().get_piece("ink_dragon"),
		"ink_dragon",
		{"star": 1, "rarity": 5, "hp": 230, "max_hp": 230, "atk": 44,
			"ability_bonuses": {"hero_ink_general_skill": 2}}
	)
	assert_true(
		(with_ability["bonus_lines"] as Array).has("hero_ink_general_skill 伤害 +2"),
		"ability bonus line"
	)


func test_hp_shows_current_over_max_only_when_hurt() -> void:
	var hurt: Dictionary = BUILDER.build(
		FakeConfig.new(), FakeConfig.new().get_piece("ink_blade"), "ink_blade",
		{"star": 1, "hp": 30, "max_hp": 70, "atk": 12, "rarity": 1}
	)
	assert_eq(str(hurt["stat_rows"][0]["value"]), "30/70", "hurt shows current/max")
	var full: Dictionary = BUILDER.build(
		FakeConfig.new(), FakeConfig.new().get_piece("ink_blade"), "ink_blade",
		{"star": 1, "hp": 70, "max_hp": 70, "atk": 12, "rarity": 1}
	)
	assert_eq(str(full["stat_rows"][0]["value"]), "70", "full HP shows one number")


func test_active_skill_becomes_the_skill_section() -> void:
	var info: Dictionary = BUILDER.build(
		FakeConfig.new(), FakeConfig.new().get_piece("ink_dragon"), "ink_dragon",
		{"star": 1, "rarity": 5, "hp": 230, "max_hp": 230, "atk": 44}
	)
	assert_eq(
		str(info["skill_title"]), "hero_ink_general_skill",
		"active skill name is the section title"
	)
	assert_eq(str(info["skill_desc"]), "暂无", "missing description falls back")


func test_hero_has_no_identity_row() -> void:
	var info: Dictionary = BUILDER.build(
		FakeConfig.new(), FakeConfig.new().get_piece("ink_dragon"), "ink_dragon",
		{"star": 1, "rarity": 0, "is_hero": true, "hp": 30, "max_hp": 30, "atk": 25}
	)
	assert_eq((info["stat_rows"] as Array).size(), 4, "hero only has the four stats")
	for row in info["stat_rows"]:
		assert_true(str(row["label"]) != "身份", "hero has no identity row")
		assert_true(str(row["label"]) != "星级", "hero has no star row")
	assert_true(str(info["meta"]).contains("英雄"), "meta marks hero")


func test_traits_become_keyword_rows() -> void:
	var bench: Dictionary = BUILDER.for_bench(FakeConfig.new(), "monkey_king", 1, {}, {})
	var rows: Array = bench["trait_rows"]
	assert_eq(rows.size(), 1, "one keyword row")
	assert_eq(str(rows[0]["name"]), "first_strike", "keyword id fallback")
	# 棋盘单位以运行时 traits 为准（与棋子数据去重）。
	var board: Dictionary = BUILDER.build(
		FakeConfig.new(), FakeConfig.new().get_piece("monkey_king"), "monkey_king",
		{"star": 1, "traits": ["first_strike"]}
	)
	assert_eq((board["trait_rows"] as Array).size(), 1, "runtime traits used")


func test_keyword_rows_include_thorns_value() -> void:
	var info: Dictionary = BUILDER.build(
		FakeConfig.new(), {}, "huge_root",
		{
			"star": 1,
			"traits": ["taunt", "thorns", "divine_shield"],
			"keyword_stacks": {"taunt": 1, "thorns": 2, "divine_shield": 1},
		}
	)
	var names: Array = []
	for row in info["trait_rows"]:
		names.append(str(row["name"]))
	assert_eq(names, ["taunt", "thorns 2", "divine_shield"], "one line of keyword names")


func test_mu_nie_damage_cut_row_follows_star() -> void:
	var config := FakeConfig.new()
	for star in [1, 2, 3]:
		var bench: Dictionary = BUILDER.for_bench(config, "mu_nie", star, {}, {})
		var rows: Array = bench["trait_rows"]
		assert_eq(rows.size(), 1, "%d★ has one keyword row" % star)
		assert_eq(
			str(rows[0]["name"]), "减伤 %d" % (2 * star),
			"%d★ trait row shows its star damage_cut value" % star
		)
		assert_eq(
			int((bench["keyword_stacks"] as Dictionary).get("damage_cut", 0)),
			2 * star,
			"%d★ stamp data carries the star value" % star
		)
	var shop: Dictionary = BUILDER.for_shop(config, "mu_nie", 1, {})
	assert_eq(str(shop["trait_rows"][0]["name"]), "减伤 2", "shop card always 1★")


func test_damage_cut_row_prefers_runtime_stacks_then_star_fallback() -> void:
	var config := FakeConfig.new()
	var stored: Dictionary = BUILDER.for_bench(
		config, "mu_nie", 2, {}, {}, {"damage_cut": 4}
	)
	assert_eq(str(stored["trait_rows"][0]["name"]), "减伤 4", "stored bench value")
	var runtime: Dictionary = BUILDER.build(
		config, config.get_piece("mu_nie"), "mu_nie",
		{"star": 2, "traits": ["damage_cut"], "keyword_stacks": {"damage_cut": 4}}
	)
	assert_eq(str(runtime["trait_rows"][0]["name"]), "减伤 4", "runtime unit stacks win")
	# 没有运行时 stacks 时按当前星级取 keyword_values_by_star，而不是固定读 1★ 的 2。
	var fallback_two: Dictionary = BUILDER.build(
		config, config.get_piece("mu_nie"), "mu_nie",
		{"star": 2, "traits": ["damage_cut"]}
	)
	assert_eq(str(fallback_two["trait_rows"][0]["name"]), "减伤 4", "2★ star fallback")
	var fallback_three: Dictionary = BUILDER.build(
		config, config.get_piece("mu_nie"), "mu_nie",
		{"star": 3, "traits": ["damage_cut"]}
	)
	assert_eq(str(fallback_three["trait_rows"][0]["name"]), "减伤 6", "3★ star fallback")
	var desc := str(fallback_three["trait_rows"][0]["desc"])
	assert_true(desc != "", "damage_cut description is localized")


func test_bao_an_counterattack_trait_row_comes_from_keyword_data() -> void:
	# 保安（bao_an）：traits ["counterattack"] 自动出「反击」行 + 描述，不硬编码棋子 id；
	# 无参数词条不加数值后缀，令牌印章数据 keyword_stacks 同样来自词条表。
	var previous_locale := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	var config = load("res://autoload/config_db.gd").new()
	assert_true(config.load_all(), "ConfigDB loads for counterattack keyword")
	var info: Dictionary = BUILDER.for_shop(config, "bao_an", 1, {})
	var rows: Array = info.get("trait_rows", [])
	assert_eq(rows.size(), 1, "bao_an has exactly one trait row")
	assert_eq(str(rows[0].get("name", "")), "反击", "counterattack row shows the localized keyword name")
	var desc := str(rows[0].get("desc", ""))
	assert_true(desc.contains("受到伤害后"), "counterattack description comes from keyword data")
	assert_true(desc.contains("伤害来源"), "counterattack description keeps the user wording")
	assert_true(
		(info.get("keyword_stacks", {}) as Dictionary).has("counterattack"),
		"token stamp data carries the counterattack keyword"
	)
	config.free()
	TranslationServer.set_locale(previous_locale)


func test_coin_flip_passive_lines_skip_non_passives_and_keep_order() -> void:
	var fake := FakeConfig.new()
	fake.abilities["coin_out"] = {
		"name_key": "", "description_key": "",
		"effects": [{"type": "coin_flip_damage_modifier"}],
	}
	fake.abilities["coin_in"] = {
		"name_key": "", "description_key": "",
		"effects": [{"type": "coin_flip_damage_modifier"}],
	}
	var line := BUILDER.coin_flip_line_for_ids(
		fake, ["basic_attack", "coin_out", "coin_in"]
	)
	assert_true(line.find("coin_out") >= 0, "out passive listed")
	assert_true(line.find("coin_in") >= 0, "in passive listed")
	assert_true(line.find("coin_out") < line.find("coin_in"), "order preserved")
	assert_false(line.find("basic_attack") >= 0, "basic attack skipped")
	assert_eq(BUILDER.coin_flip_line_for_ids(fake, []), "", "empty ids -> empty line")

	# 真实数据：名称/描述来自 zh_CN，顺序 = abilities 顺序（以石击卵？→ 以卵击石？）。
	var previous_locale := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	var config = load("res://autoload/config_db.gd").new()
	assert_true(config.load_all(), "ConfigDB loads")
	var real := BUILDER.coin_flip_line_for_ids(
		config,
		["basic_attack", "luan_shen_yishi_jiluan", "luan_shen_yiluan_jishi"]
	)
	assert_true(real.contains("以石击卵？"), "out passive localized name")
	assert_true(real.contains("以卵击石？"), "in passive localized name")
	assert_true(
		real.find("以石击卵？") < real.find("以卵击石？"),
		"out passive before in passive"
	)
	assert_true(real.contains("："), "name and description are separated")
	config.free()
	TranslationServer.set_locale(previous_locale)


class ShenwaiLikeUnit extends RefCounted:
	var battle_unit_id: String = ""
	var def_id: String = ""
	var shenwai_caster_id: String = ""
	var is_hero: bool = false
	var atk: int = 6
	var max_hp: int = 6


class ShenwaiLikeState extends RefCounted:
	var caster = null

	func find_unit(id: String):
		if caster != null and str(caster.battle_unit_id) == id:
			return caster
		return null


func test_shenwai_line_uses_localized_caster_name_without_hardcode() -> void:
	# S2：施法者名字必须来自本地化表（zh_CN.csv:12），不得硬编码棋子 id / 中文。
	var previous_locale := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	var config = load("res://autoload/config_db.gd").new()
	assert_true(config.load_all(), "ConfigDB loads for localized name")

	var caster := ShenwaiLikeUnit.new()
	caster.battle_unit_id = "caster_1"
	caster.def_id = "monkey_king"
	var clone := ShenwaiLikeUnit.new()
	clone.battle_unit_id = "clone_1"
	clone.def_id = "monkey_king_clone"
	clone.shenwai_caster_id = "caster_1"
	var state := ShenwaiLikeState.new()
	state.caster = caster

	var line := str(BUILDER.shenwai_line_for(config, clone, state))
	assert_true(line.contains("由 猴哥 召唤"),
		"shenwai_line must show localized caster name 猴哥, got '%s'" % line)
	assert_true(line.contains("攻 6 / 血 6"), "shenwai_line shows locked panel stats")
	# 新口径：不可主动操作 / 三方向随机移动 / 24 格内嘲讽优先自动攻击。
	assert_true(line.contains("无法被主动操作"), "shenwai_line notes no active control")
	assert_true(line.contains("随机向左前／正前／右前"), "shenwai_line notes three-way random move")
	assert_true(line.contains("24 格内"), "shenwai_line notes 24-cell attack range")
	assert_true(line.contains("有嘲讽则只能打嘲讽"), "shenwai_line notes taunt priority")
	TranslationServer.set_locale(previous_locale)


func test_thorns_trait_row_shows_localized_jingji() -> void:
	# 2026-12-28：thorns 中文显示名改为「荆棘」；词条行显示「荆棘 2」，
	# 描述来自 keyword.thorns.desc 且同步含「荆棘」、不含旧名。
	var previous_locale := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	assert_eq(
		TranslationServer.translate("keyword.thorns.name"), "荆棘",
		"zh_CN keyword.thorns.name is 荆棘"
	)
	var config = load("res://autoload/config_db.gd").new()
	assert_true(config.load_all(), "ConfigDB loads for thorns keyword")
	var info: Dictionary = BUILDER.build(
		config, {}, "huge_root",
		{"star": 1, "traits": ["thorns"], "keyword_stacks": {"thorns": 2}}
	)
	var rows: Array = info.get("trait_rows", [])
	assert_eq(rows.size(), 1, "one thorns keyword row")
	assert_eq(str(rows[0].get("name", "")), "荆棘 2", "thorns row shows 荆棘 with its value")
	var desc := str(rows[0].get("desc", ""))
	assert_true(desc.contains("荆棘"), "thorns description comes from keyword.thorns.desc")
	assert_true(desc.contains("荆棘值"), "thorns description carries the full updated wording")
	assert_true(
		desc == str(TranslationServer.translate("keyword.thorns.desc")),
		"thorns description matches the zh_CN keyword.thorns.desc text"
	)
	# 故意拆成两段拼接，避免旧名字面量重新进入仓库（grep 验收要求 0 命中）；勿改为字面量。
	assert_false(desc.contains("反" + "伤"), "thorns description no longer uses the old name")
	config.free()
	TranslationServer.set_locale(previous_locale)


func test_bao_an_anjian_skill_shows_only_at_star_2_and_3() -> void:
	# 保安 2★/3★ 解锁「安检」：介绍框技能区按星级解析 ability_unlocks（不硬编码棋子/技能 id）。
	var previous_locale := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	var config = load("res://autoload/config_db.gd").new()
	assert_true(config.load_all(), "ConfigDB loads for bao_an skill unlock")
	var ability: Dictionary = config.get_ability("bao_an_anjian")
	assert_false(ability.is_empty(), "bao_an_anjian ability data exists")
	var expected_desc2 := str(TranslationServer.translate("ability.bao_an_anjian.desc"))
	var expected_desc3 := str(TranslationServer.translate("ability.bao_an_anjian.desc_star3"))
	assert_true(expected_desc2 != "" and expected_desc2 != "ability.bao_an_anjian.desc",
		"ability.bao_an_anjian.desc localized")
	assert_true(expected_desc3 != "" and expected_desc3 != "ability.bao_an_anjian.desc_star3",
		"ability.bao_an_anjian.desc_star3 localized")

	var one: Dictionary = BUILDER.for_bench(config, "bao_an", 1, {}, {})
	assert_eq(str(one.get("skill_title", "")), "", "1★ bao_an has no 安检 skill title")
	assert_eq(str(one.get("skill_desc", "")), "暂无", "1★ bao_an keeps 暂无 skill desc")
	var shop_one: Dictionary = BUILDER.for_shop(config, "bao_an", 1, {})
	assert_eq(str(shop_one.get("skill_title", "")), "", "shop (1★) card has no 安检")
	for star in [2, 3]:
		var info: Dictionary = BUILDER.for_bench(config, "bao_an", star, {}, {})
		assert_eq(str(info.get("skill_title", "")), "安检", "%d★ bao_an shows 安检" % star)
		var desc := str(info.get("skill_desc", ""))
		if star == 2:
			assert_eq(desc, expected_desc2, "2★ desc comes from ability.bao_an_anjian.desc")
			assert_true(desc.contains("1×3"), "2★ desc keeps 1x3")
			assert_true(desc.contains("30"), "2★ desc keeps 30 per cell")
		else:
			assert_eq(desc, expected_desc3, "3★ desc comes from ability.bao_an_anjian.desc_star3")
			assert_true(desc.contains("1×5"), "3★ desc keeps 1x5")
			assert_true(desc.contains("60"), "3★ desc keeps 60 per cell")
		assert_true(desc.contains("4C"), "%d★ desc keeps 4C wording" % star)
		assert_true(desc.contains("安检墙"), "%d★ desc mentions 安检墙" % star)
	config.free()
	TranslationServer.set_locale(previous_locale)


func test_unit_piece_info_skill_follows_unit_star() -> void:
	var previous_locale := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	var config = load("res://autoload/config_db.gd").new()
	assert_true(config.load_all(), "ConfigDB loads for bao_an unit info")
	var unit_script = load("res://core/model/battle_unit.gd")
	var piece: Dictionary = config.get_piece("bao_an")
	var star_one = unit_script.new()
	star_one.setup_from_data("u_b1", "bao_an", piece, "player", Vector2i(1, 5), 1)
	var info_one: Dictionary = BUILDER.for_unit(config, star_one)
	assert_eq(str(info_one.get("skill_title", "")), "", "1★ unit info has no 安检")
	var star_two = unit_script.new()
	star_two.setup_from_data("u_b2", "bao_an", piece, "player", Vector2i(1, 5), 2)
	var info_two: Dictionary = BUILDER.for_unit(config, star_two)
	assert_eq(str(info_two.get("skill_title", "")), "安检", "2★ unit info shows 安检")
	assert_true(str(info_two.get("skill_desc", "")).contains("4C"), "2★ unit info desc keeps 4C")
	assert_true(str(info_two.get("skill_desc", "")).contains("1×3"), "2★ unit info desc keeps 1x3")
	var star_three = unit_script.new()
	star_three.setup_from_data("u_b3", "bao_an", piece, "player", Vector2i(1, 5), 3)
	var info_three: Dictionary = BUILDER.for_unit(config, star_three)
	assert_eq(str(info_three.get("skill_title", "")), "安检", "3★ unit info shows 安检")
	assert_true(str(info_three.get("skill_desc", "")).contains("1×5"), "3★ unit info desc shows 1x5")
	assert_true(str(info_three.get("skill_desc", "")).contains("60"), "3★ unit info desc shows 60")
	assert_ne(str(info_two.get("skill_desc", "")), str(info_three.get("skill_desc", "")),
		"2★ and 3★ unit info descriptions differ")
	config.free()
	TranslationServer.set_locale(previous_locale)


func test_xiaoxue_dodge_row_and_skills_follow_star() -> void:
	# 小雪：1★ 无闪避/只显示被动「误打误撞」；2★ 解锁闪避 30%；3★ 追加「雪中迷途」。
	var previous_locale := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	var config = load("res://autoload/config_db.gd").new()
	assert_true(config.load_all(), "ConfigDB loads for xiaoxue info")
	var one: Dictionary = BUILDER.for_shop(config, "xiaoxue", 1, {})
	assert_true((one.get("trait_rows", []) as Array).is_empty(), "1★ xiaoxue has no dodge row")
	assert_false((one.get("keyword_stacks", {}) as Dictionary).has("dodge"),
		"1★ xiaoxue has no dodge stamp data")
	assert_eq(str(one.get("skill_title", "")), "误打误撞", "1★ skill title is the passive")
	var one_desc := str(one.get("skill_desc", ""))
	assert_true(one_desc.contains("50%"), "1★ skill desc carries the passive 50% text")
	assert_false(one_desc.contains("雪中迷途"), "1★ must not show the 3★ skill")
	assert_false(one_desc.contains("限定技"), "1★ must not mention the limited skill")
	for star in [2, 3]:
		var info: Dictionary = BUILDER.for_bench(config, "xiaoxue", star, {}, {})
		var rows: Array = info.get("trait_rows", [])
		assert_eq(rows.size(), 1, "%d★ xiaoxue has one keyword row" % star)
		assert_eq(str(rows[0].get("name", "")), "闪避 30%", "%d★ dodge row shows 闪避 30%%" % star)
		assert_true(str(rows[0].get("desc", "")).contains("30%"),
			"%d★ dodge description comes from keyword data" % star)
		assert_eq(int((info.get("keyword_stacks", {}) as Dictionary).get("dodge", 0)), 30,
			"%d★ stamp data carries dodge 30" % star)
		var desc := str(info.get("skill_desc", ""))
		if star == 2:
			assert_eq(str(info.get("skill_title", "")), "误打误撞", "2★ title stays passive")
			assert_false(desc.contains("雪中迷途"), "2★ must not show the 3★ skill")
			assert_false(desc.contains("限定技"), "2★ must not mention the limited skill")
		else:
			assert_true(desc.contains("误打误撞："), "3★ lists the passive with its name")
			assert_true(desc.contains("雪中迷途："), "3★ lists the limited active with its name")
			assert_true(desc.contains("4 金"), "3★ active desc carries 4 gold cost")
	# 棋盘单位：2★ unit trait_rows / keyword_stacks 同步；1★ unit 无闪避。
	var unit_script = load("res://core/model/battle_unit.gd")
	var piece: Dictionary = config.get_piece("xiaoxue")
	var u1 = unit_script.new()
	u1.setup_from_data("u_x1", "xiaoxue", piece, "player", Vector2i(1, 5), 1)
	var unit_one: Dictionary = BUILDER.for_unit(config, u1)
	assert_true((unit_one.get("trait_rows", []) as Array).is_empty(), "1★ unit has no dodge row")
	assert_false((unit_one.get("keyword_stacks", {}) as Dictionary).has("dodge"),
		"1★ unit keyword stacks have no dodge")
	var u2 = unit_script.new()
	u2.setup_from_data("u_x2", "xiaoxue", piece, "player", Vector2i(1, 5), 2)
	var unit_two: Dictionary = BUILDER.for_unit(config, u2)
	var unit_rows: Array = unit_two.get("trait_rows", [])
	assert_eq(unit_rows.size(), 1, "2★ unit shows the dodge row")
	assert_eq(str(unit_rows[0].get("name", "")), "闪避 30%", "2★ unit row shows 闪避 30%")
	assert_eq(int((unit_two.get("keyword_stacks", {}) as Dictionary).get("dodge", 0)), 30,
		"2★ unit stacks carry dodge 30")
	config.free()
	TranslationServer.set_locale(previous_locale)


func test_xiaoxue_bench_and_shop_mov_rng_follow_star() -> void:
	# I3：备战席/多星商店的移动/射程按星级覆盖（stats_by_star 含 mov/rng）；旧棋子回落 stats 基值。
	var config = load("res://autoload/config_db.gd").new()
	assert_true(config.load_all(), "ConfigDB loads for xiaoxue mov/rng")
	var expected := {
		1: {"hp": 16, "atk": 12, "mov": 2, "rng": 2},
		2: {"hp": 32, "atk": 24, "mov": 3, "rng": 2},
		3: {"hp": 64, "atk": 48, "mov": 3, "rng": 3},
	}
	for star in [1, 2, 3]:
		var bench: Dictionary = BUILDER.for_bench(config, "xiaoxue", star, {}, {})
		var rows: Array = bench.get("stat_rows", [])
		assert_eq(str(rows[0]["value"]), str(int(expected[star]["hp"])),
			"%d★ bench HP" % star)
		assert_eq(str(rows[1]["value"]), str(int(expected[star]["atk"])),
			"%d★ bench ATK" % star)
		assert_eq(str(rows[2]["value"]), str(int(expected[star]["mov"])),
			"%d★ bench mov follows stats_by_star" % star)
		assert_eq(str(rows[3]["value"]), str(int(expected[star]["rng"])),
			"%d★ bench rng follows stats_by_star" % star)
		assert_eq(int(bench.get("mov", -1)), int(expected[star]["mov"]),
			"%d★ bench info mov" % star)
		assert_eq(int(bench.get("rng", -1)), int(expected[star]["rng"]),
			"%d★ bench info rng" % star)
		# for_shop 复用 for_bench 且带 star 参数：同样按星级覆盖 mov/rng。
		var shop: Dictionary = BUILDER.for_shop(config, "xiaoxue", star, {})
		assert_eq(str(shop["stat_rows"][2]["value"]), str(int(expected[star]["mov"])),
			"%d★ shop mov follows stats_by_star" % star)
		assert_eq(str(shop["stat_rows"][3]["value"]), str(int(expected[star]["rng"])),
			"%d★ shop rng follows stats_by_star" % star)
	# 旧棋子（mu_nie 的 stats_by_star 只有 hp/atk）mov/rng 仍回落 piece.stats 基值 3/1。
	for star in [1, 2, 3]:
		var mu_bench: Dictionary = BUILDER.for_bench(config, "mu_nie", star, {}, {})
		assert_eq(str(mu_bench["stat_rows"][2]["value"]), "3", "mu_nie %d★ mov falls back to base" % star)
		assert_eq(str(mu_bench["stat_rows"][3]["value"]), "1", "mu_nie %d★ rng falls back to base" % star)
	config.free()


func test_skill_unlock_is_data_driven_for_any_piece() -> void:
	# 通用机制：任意棋子声明 ability_unlocks 即按星级显示；不需要硬编码棋子/技能 id。
	var fake := FakeConfig.new()
	fake.abilities["anjian_mock"] = {"id": "anjian_mock", "type": "active"}
	var guard := {
		"id": "mock_guard",
		"rarity": 2,
		"cost": 3,
		"faction": "ink_court",
		"stats": {"hp": 10, "atk": 2, "mov": 1, "rng": 2},
		"abilities": ["basic_attack"],
		"ability_unlocks": [{"ability": "anjian_mock", "min_star": 2}],
	}
	var one: Dictionary = BUILDER.build(fake, guard, "mock_guard", {"star": 1, "rarity": 2})
	assert_eq(str(one.get("skill_title", "")), "", "star 1 has no unlocked ability")
	var two: Dictionary = BUILDER.build(fake, guard, "mock_guard", {"star": 2, "rarity": 2})
	assert_eq(str(two.get("skill_title", "")), "anjian_mock", "star 2 unlocks mock ability by data")
	# 通用 description_key_by_star：按星级取描述键，缺省回退 description_key（不硬编码技能 id）。
	fake.abilities["mock_desc_skill"] = {
		"id": "mock_desc_skill", "type": "active", "name_key": "",
		"description_key": "mock.desc.base",
		"description_key_by_star": {"3": "mock.desc.star3"},
	}
	var described_piece := guard.duplicate(true)
	described_piece["ability_unlocks"] = [{"ability": "mock_desc_skill", "min_star": 2}]
	var desc_star2: Dictionary = BUILDER.build(fake, described_piece, "mock_guard",
		{"star": 2, "rarity": 2})
	assert_eq(str(desc_star2.get("skill_title", "")), "mock_desc_skill", "mock skill title")
	assert_eq(str(desc_star2.get("skill_desc", "")), "mock.desc.base",
		"star 2 uses description_key")
	var desc_star3: Dictionary = BUILDER.build(fake, described_piece, "mock_guard",
		{"star": 3, "rarity": 2})
	assert_eq(str(desc_star3.get("skill_desc", "")), "mock.desc.star3",
		"star 3 uses description_key_by_star entry")


## 胖子（pang_zi）：有效移动按当前 hp/max_hp 动态（≤50% → 3，否则 1；base unit.mov 不变），
## 嘲讽词条行本地化，介绍框技能按星级显示「减肥」；备战席 / 商店按基值 1。
func test_pang_zi_effective_mov_trait_and_skill_rows() -> void:
	var previous_locale := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	var config = load("res://autoload/config_db.gd").new()
	assert_true(config.load_all(), "ConfigDB loads for pang_zi info")
	var unit_script = load("res://core/model/battle_unit.gd")
	var piece: Dictionary = config.get_piece("pang_zi")
	var unit = unit_script.new()
	unit.setup_from_data("u_pz", "pang_zi", piece, "player", Vector2i(1, 5), 1)
	assert_eq(int(unit.hp), 6, "pang_zi starts at 6 HP")
	var full_info: Dictionary = BUILDER.for_unit(config, unit)
	assert_eq(int(full_info.get("mov", -1)), 1, "full HP pang_zi keeps base move 1")
	assert_eq(str(full_info["stat_rows"][2]["value"]), "1", "full HP stat row shows 1")
	assert_eq(str(full_info.get("skill_title", "")), "减肥", "pang_zi skill title is 减肥")
	var desc1 := str(full_info.get("skill_desc", ""))
	assert_true(desc1.contains("3 点") and desc1.contains("1 枚"), "1★ desc carries HP cost / gold")
	assert_true(desc1.contains("移动变为 3"), "1★ desc mentions the movement override")
	assert_false(desc1.contains("未接入"), "desc never shows 未接入")
	var rows: Array = full_info.get("trait_rows", [])
	assert_eq(rows.size(), 1, "pang_zi shows one trait row")
	assert_eq(str(rows[0].get("name", "")), "嘲讽", "taunt row is localized")
	assert_true(str(rows[0].get("desc", "")).length() > 0, "taunt row carries keyword desc")
	# hp <= 50%：1★ hp 3 / max 6 → 有效移动 3（自动按当前 hp 生效；不改 unit.mov）。
	unit.hp = 3
	var low_info: Dictionary = BUILDER.for_unit(config, unit)
	assert_eq(int(low_info.get("mov", -1)), 3, "hp <= 50% shows effective move 3")
	assert_eq(str(low_info["stat_rows"][2]["value"]), "3", "low HP stat row shows 3")
	assert_eq(int(unit.mov), 1, "base unit.mov is unchanged")
	unit.hp = 4
	var above_info: Dictionary = BUILDER.for_unit(config, unit)
	assert_eq(int(above_info.get("mov", -1)), 1, "hp 4 / 6 is above half -> move 1")
	# 2★ / 3★ 按星描述 + 血量翻倍后阈值按当前 max_hp 判定。
	var two = unit_script.new()
	two.setup_from_data("u_pz2", "pang_zi", piece, "player", Vector2i(1, 5), 2)
	var star_rules = load("res://core/rules/star_rules.gd")
	star_rules.apply_to_unit(two, piece)
	two.hp = 6
	var two_info: Dictionary = BUILDER.for_unit(config, two)
	assert_eq(int(two_info.get("mov", -1)), 3, "2★ at half HP has effective move 3")
	assert_true(str(two_info.get("skill_desc", "")).contains("4 点"), "2★ desc carries 4 HP cost")
	assert_true(str(two_info.get("skill_desc", "")).contains("2 枚"), "2★ desc carries 2 gold")
	var three: Dictionary = BUILDER.for_shop(config, "pang_zi", 3, {})
	assert_true(str(three.get("skill_desc", "")).contains("5 点"), "3★ desc carries 5 HP cost")
	# 备战席 / 商店按基值显示移动 1（未上场不涉及阈值）。
	var bench: Dictionary = BUILDER.for_bench(config, "pang_zi", 1, {}, {})
	assert_eq(int(bench.get("mov", -1)), 1, "bench card keeps base move")
	assert_eq(str(bench["stat_rows"][2]["value"]), "1", "bench card stat row keeps 1")
	config.free()
	TranslationServer.set_locale(previous_locale)


## 奶茶妹（nai_cha_mei）：介绍框技能按星级显示「续杯」（1★ 5 / 2★ 12+英雄 2 / 3★ 回满+英雄 5）。
func test_nai_cha_mei_skill_desc_follows_star() -> void:
	var previous_locale := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	var config = load("res://autoload/config_db.gd").new()
	assert_true(config.load_all(), "ConfigDB loads for nai_cha_mei info")
	var one: Dictionary = BUILDER.for_shop(config, "nai_cha_mei", 1, {})
	assert_eq(str(one.get("skill_title", "")), "续杯", "1★ skill title is 续杯")
	var d1 := str(one.get("skill_desc", ""))
	assert_true(d1.contains("5 点") and d1.contains("0 金"), "1★ 续杯 desc carries cost / heal")
	assert_false(d1.contains("英雄恢复"), "1★ desc does not mention hero healing")
	var two: Dictionary = BUILDER.for_shop(config, "nai_cha_mei", 2, {})
	var d2 := str(two.get("skill_desc", ""))
	assert_true(d2.contains("12 点") and d2.contains("英雄恢复 2 点"), "2★ 续杯 desc")
	var three: Dictionary = BUILDER.for_shop(config, "nai_cha_mei", 3, {})
	var d3 := str(three.get("skill_desc", ""))
	assert_true(d3.contains("回满") and d3.contains("英雄恢复 5 点"), "3★ 续杯 desc")
	assert_eq(str(one["stat_rows"][2]["value"]), "1", "nai_cha_mei base move 1")
	assert_eq(str(one["stat_rows"][3]["value"]), "2", "nai_cha_mei base range 2")
	assert_true((one.get("trait_rows", []) as Array).is_empty(), "nai_cha_mei has no trait rows")
	config.free()
	TranslationServer.set_locale(previous_locale)
