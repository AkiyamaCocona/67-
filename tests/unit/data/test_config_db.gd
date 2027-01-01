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
	assert_true(db.pieces.has("ink_scribe"), "ink_scribe missing")
	assert_true(db.pieces.has("jade_warden"), "jade_warden missing")
	assert_true(db.pieces.has("ink_dragon"), "ink_dragon missing")
	assert_true(db.pieces.has("monkey_king"), "monkey_king missing")
	assert_true(db.pieces.has("huge_root"), "huge_root missing")
	assert_true(db.pieces.has("mu_nie"), "mu_nie missing")
	assert_true(db.factions.has("juan_wang"), "juan_wang faction missing")
	assert_true(db.abilities.has("involution"), "involution ability missing")
	assert_true(db.abilities.has("ink_veil"), "ink_veil ability missing")
	assert_true(db.abilities.has("monkey_enhance_huadi"), "monkey_enhance_huadi missing")
	var huadi: Dictionary = db.abilities.get("monkey_enhance_huadi", {})
	var huadi_effects: Array = huadi.get("effects", [])
	assert_true(
		not huadi_effects.is_empty()
			and str((huadi_effects[0] as Dictionary).get("type", "")) == "protection_shield",
		"huadi declares generic protection_shield effect"
	)
	var cloud_pool2: Array = db.abilities.get("monkey_somersault_cloud", {}) \
		.get("enhancement_pools", {}).get("2", [])
	assert_eq(cloud_pool2.size(), 3, "2-star enhancement pool has three entries")
	assert_true(cloud_pool2.has("monkey_enhance_huadi"), "huadi listed in 2-star pool")
	assert_true(
		(db.pieces.get("ink_blade", {}).get("abilities", []) as Array).has("ink_veil"),
		"ink_blade should have ink_veil"
	)
	assert_true(db.heroes.has("hero_ink_general"), "hero_ink_general missing")
	assert_true(db.heroes.has("hero_jade_sovereign"), "hero_jade_sovereign missing")
	assert_true(db.economies.has("test_economy"), "test_economy missing")
	assert_true(db.economies.has("standard_economy"), "standard_economy missing")
	assert_true(db.economies.has("battlegrounds_economy"), "battlegrounds_economy missing")
	assert_true(db.boards.has("standard_8x8"), "standard_8x8 missing")
	assert_true(db.matches.has("standard_match"), "standard_match missing")
	assert_true(db.keywords.has("first_strike"), "first_strike keyword missing")
	for keyword_id in ["divine_shield", "taunt", "windfury", "lifesteal", "thorns"]:
		assert_true(db.keywords.has(keyword_id), "%s keyword missing" % keyword_id)
	assert_true(db.keywords.has("damage_cut"), "damage_cut keyword missing")
	assert_true(db.keywords.has("counterattack"), "counterattack keyword missing")
	assert_true(db.keywords.has("dodge"), "dodge keyword missing")
	assert_true(
		(db.pieces.get("monkey_king", {}).get("traits", []) as Array).has("first_strike"),
		"monkey_king should have first_strike"
	)
	db.free()


func test_huge_root_data() -> void:
	var db = _new_db()
	db.load_all()
	var root: Dictionary = db.pieces.get("huge_root", {})
	assert_eq(str(root.get("faction", "")), "juan_wang", "huge_root faction")
	assert_eq(str(root.get("class", "")), "all-around", "huge_root class")
	assert_eq(int(root.get("rarity", 0)), 1, "huge_root rarity")
	var stats: Dictionary = root.get("stats", {})
	assert_eq(int(stats.get("hp", 0)), 2, "huge_root hp")
	assert_eq(int(stats.get("atk", 0)), 2, "huge_root atk")
	assert_eq(int(stats.get("mov", 0)), 1, "huge_root mov")
	assert_eq(int(stats.get("rng", 0)), 1, "huge_root rng")
	assert_eq(str(root.get("move_pattern", "")), "orthogonal", "4-way movement")
	assert_eq(str(root.get("attack_pattern", "")), "any", "8-way attack")
	var abilities: Array = root.get("abilities", [])
	assert_true(abilities.has("basic_attack"), "huge_root basic attack")
	assert_true(abilities.has("involution"), "huge_root involution")
	var involution: Dictionary = db.get_ability("involution")
	var two_star: Array = involution.get("star_effects", {}).get("2", [])
	var two_star_option: Dictionary = two_star[0] if not two_star.is_empty() else {}
	assert_eq(int(two_star_option.get("keyword_chance", 0)), 20, "2★ keyword chance")
	var keyword_pool_entries: Array = two_star_option.get("keyword_pool", [])
	assert_eq(keyword_pool_entries.size(), 5, "2★ pool has five keywords")
	for entry in keyword_pool_entries:
		assert_true(
			db.keywords.has(str(entry.get("keyword", ""))),
			"pool keyword should exist: %s" % str(entry.get("keyword", ""))
		)
	var pool: Dictionary = db.shop_pools.get("standard_pool", {})
	var in_pool := false
	for entry in pool.get("entries", []):
		if str(entry.get("piece_id", "")) == "huge_root":
			in_pool = true
	assert_true(in_pool, "huge_root should be in standard_pool")
	db.free()


func test_ink_blade_deploy_stealth_data() -> void:
	var db = _new_db()
	db.load_all()
	var ability: Dictionary = db.abilities.get("ink_veil", {})
	assert_eq(str(ability.get("type", "")), "passive", "ink_veil is passive")
	assert_eq(str(ability.get("trigger", "")), "on_deploy", "ink_veil triggers on deploy")
	var effects: Array = ability.get("effects", [])
	assert_eq(effects.size(), 1, "ink_veil has one effect")
	var effect: Dictionary = effects[0]
	assert_eq(str(effect.get("type", "")), "stealth", "ink_veil effect is stealth")
	assert_eq(int(effect.get("duration_turns", 0)), 1, "1 full turn")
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


func test_hero_skill_menu_data() -> void:
	var db = _new_db()
	db.load_all()
	for hero_id in ["hero_ink_general", "hero_jade_sovereign"]:
		var hero: Dictionary = db.heroes.get(hero_id, {})
		var skills = hero.get("skills", [])
		assert_true(typeof(skills) == TYPE_ARRAY and not (skills as Array).is_empty(),
			"%s should expose at least one skill for the right-click menu" % hero_id)
		for skill_id in skills:
			var ability: Dictionary = db.abilities.get(str(skill_id), {})
			assert_true(not ability.is_empty(), "unknown skill '%s' on %s" % [str(skill_id), hero_id])
			assert_eq(str(ability.get("type", "")), "active", "%s should be an active skill" % str(skill_id))
			if str(skill_id) == "hero_ink_general_skill":
				# 墨锋已实装：2 金、1C、只打非英雄、按目标最大生命 50% 向上取整。
				assert_false(bool(ability.get("placeholder", false)), "墨锋 is implemented")
				assert_eq(int(ability.get("gold_cost", -1)), 2, "墨锋 costs 2 gold")
				var target: Dictionary = ability.get("target", {})
				assert_eq(str(target.get("selector", "")), "enemy_non_hero", "墨锋 target selector")
				assert_eq(int(target.get("range", -1)), 1, "墨锋 range is 1C")
				var effects = ability.get("effects", [])
				assert_eq((effects as Array).size(), 1, "墨锋 has one effect")
				var effect: Dictionary = (effects as Array)[0]
				assert_eq(str(effect.get("type", "")), "damage_max_hp_percent", "墨锋 effect type")
				assert_almost_eq(float(effect.get("percent", 0.0)), 0.5, 0.0001, "墨锋 percent")
				assert_eq(str(effect.get("rounding", "")), "ceil", "墨锋 rounds up")
			elif str(skill_id) == "hero_jade_sovereign_skill":
				# 玉鸣已实装：3 金、3C、只打非英雄、固定 3 点伤害、恰好击杀永久 +1。
				assert_false(bool(ability.get("placeholder", false)), "玉鸣 is implemented")
				assert_eq(int(ability.get("gold_cost", -1)), 3, "玉鸣 costs 3 gold")
				var target: Dictionary = ability.get("target", {})
				assert_eq(str(target.get("selector", "")), "enemy_non_hero", "玉鸣 target selector")
				assert_eq(str(target.get("pattern", "")), "chebyshev", "玉鸣 uses Chebyshev")
				assert_eq(int(target.get("range", -1)), 3, "玉鸣 range is 3C")
				var effects = ability.get("effects", [])
				assert_true((effects as Array).size() >= 2, "玉鸣 has damage + bonus effects")
				assert_eq(str((effects as Array)[0].get("type", "")), "damage", "玉鸣 damage effect")
				assert_eq(int((effects as Array)[0].get("flat", 0)), 3, "玉鸣 deals 3")
				assert_eq(str((effects as Array)[1].get("type", "")), "ability_damage_bonus", "玉鸣 bonus effect")
				assert_eq(str((effects as Array)[1].get("condition", "")), "honorable_kill", "玉鸣 bonus condition")
	db.free()


func test_hero_attack_range_is_1c() -> void:
	var db = _new_db()
	db.load_all()
	for hero_id in ["hero_ink_general", "hero_jade_sovereign"]:
		var hero: Dictionary = db.heroes.get(hero_id, {})
		assert_eq(int(hero.get("stats", {}).get("rng", -1)), 1, "%s hero rng should be 1" % hero_id)
		assert_eq(str(hero.get("attack_pattern", "")), "any", "%s hero attack pattern should be any" % hero_id)
	db.free()


func test_chest_reward_data() -> void:
	var db = _new_db()
	db.load_all()
	var reward: Dictionary = db.get_reward("chest_reward")
	assert_eq(int(reward.get("rarity_offset", -1)), 1, "chest rarity offset")
	assert_eq(int(reward.get("max_rarity", -1)), 5, "chest max rarity")
	assert_eq(int(reward.get("choice_count", -1)), 3, "chest choice count")
	assert_eq(int(reward.get("reward_star", -1)), 1, "chest reward star")
	assert_true(bool(reward.get("consume_pool", false)), "chest consumes pool")
	assert_eq(str(db.get_match("standard_match").get("chest_reward_id", "")), "chest_reward", "match reward id")
	db.free()


func test_shop_excludes_heroes() -> void:
	var db = _new_db()
	db.load_all()
	var pool: Dictionary = db.shop_pools.get("standard_pool", {})
	var entries: Array = pool.get("entries", [])
	for entry in entries:
		var piece_id := str(entry.get("piece_id", ""))
		assert_false(db.heroes.has(piece_id), "shop must not contain hero '%s'" % piece_id)
		var piece: Dictionary = db.pieces.get(piece_id, {})
		var flags: Dictionary = piece.get("flags", {})
		assert_true(bool(flags.get("shop_eligible", false)), "shop piece '%s' must be shop_eligible" % piece_id)
	db.free()


func test_shop_pool_copies_by_rarity() -> void:
	var db = _new_db()
	db.load_all()
	var pool: Dictionary = db.shop_pools.get("standard_pool", {})
	assert_eq(str(pool.get("draw_mode", "")), "flat_copies", "default draw mode")
	assert_true(bool(pool.get("allow_duplicates", false)), "duplicates allowed")
	var copies: Dictionary = pool.get("copies_by_rarity", {})
	assert_eq(int(copies.get("1", 0)), 20, "rarity 1 copies per piece")
	assert_eq(int(copies.get("2", 0)), 18, "rarity 2 copies per piece")
	assert_eq(int(copies.get("3", 0)), 16, "rarity 3 copies per piece")
	assert_eq(int(copies.get("4", 0)), 14, "rarity 4 copies per piece")
	assert_eq(int(copies.get("5", 0)), 12, "rarity 5 copies per piece")
	db.free()


func test_all_shop_pieces_cost_three_and_have_motifs() -> void:
	var db = _new_db()
	db.load_all()
	var pool: Dictionary = db.shop_pools.get("standard_pool", {})
	var ids: Array = []
	for entry in pool.get("entries", []):
		ids.append(str(entry.get("piece_id", "")))
	assert_eq(ids.size(), 17, "seventeen shop pieces after pang_zi, nai_cha_mei, feng_ge and zhe_yu")
	for piece_id in ids:
		var piece: Dictionary = db.pieces.get(piece_id, {})
		assert_eq(int(piece.get("cost", -1)), 3, "every shop piece costs 3 gold: %s" % piece_id)
		assert_true(
			str(piece.get("visual", {}).get("motif", "")) != "",
			"every shop piece has a vector motif: %s" % piece_id
		)
	db.free()


func test_luan_shen_data() -> void:
	var db = _new_db()
	assert_true(db.load_all(), "ConfigDB loads")
	var piece: Dictionary = db.get_piece("luan_shen")
	assert_false(piece.is_empty(), "luan_shen piece data exists")
	assert_eq(int(piece.get("schema_version", 0)), 3, "schema_version 3")
	assert_eq(str(piece.get("name_key", "")), "piece.luan_shen.name", "name key")
	assert_eq(str(piece.get("description_key", "")), "piece.luan_shen.desc", "desc key")
	assert_eq(str(piece.get("faction", "")), "juan_wang", "faction")
	assert_eq(str(piece.get("class", "")), "all-around", "class")
	assert_eq(int(piece.get("rarity", 0)), 3, "rarity 3")
	assert_eq(int(piece.get("cost", 0)), 3, "cost 3")
	var stats: Dictionary = piece.get("stats", {})
	assert_eq(int(stats.get("hp", 0)), 6, "1★ hp 6")
	assert_eq(int(stats.get("atk", 0)), 6, "1★ atk 6")
	assert_eq(int(stats.get("mov", 0)), 2, "mov 2")
	assert_eq(int(stats.get("rng", 0)), 1, "rng 1")
	assert_eq(str(piece.get("attack_pattern", "")), "any", "attack_pattern any")
	assert_eq(str(piece.get("move_pattern", "")), "orthogonal", "move_pattern orthogonal")
	assert_eq(str(piece.get("ai_role", "")), "frontline", "ai_role frontline")
	assert_eq((piece.get("traits", []) as Array).size(), 0, "no traits")
	var abilities: Array = piece.get("abilities", [])
	assert_true(abilities.has("basic_attack"), "has basic_attack")
	assert_true(abilities.has("luan_shen_yishi_jiluan"), "has out passive")
	assert_true(abilities.has("luan_shen_yiluan_jishi"), "has in passive")
	var visual: Dictionary = piece.get("visual", {})
	assert_eq(str(visual.get("motif", "")), "egg_stone", "motif egg_stone")
	assert_eq(str(visual.get("theme", "")), "earth", "theme earth")
	var flags: Dictionary = piece.get("flags", {})
	assert_true(bool(flags.get("copyable", false)), "copyable")
	assert_true(bool(flags.get("shop_eligible", false)), "shop eligible")
	assert_true(bool(flags.get("sellable", false)), "sellable")
	assert_true(bool(flags.get("benchable", false)), "benchable")
	assert_false(bool(flags.get("unique", true)), "not unique")
	# 两个被动数据与新效果类型校验。
	var out_ability: Dictionary = db.abilities.get("luan_shen_yishi_jiluan", {})
	assert_eq(str(out_ability.get("type", "")), "passive", "out passive type")
	assert_eq(str(out_ability.get("trigger", "")), "on_basic_attack", "out trigger")
	assert_eq(
		str(out_ability.get("condition", "")), "target_rarity_or_star_gte_self",
		"out condition"
	)
	var out_effect: Dictionary = (out_ability.get("effects", []) as Array)[0]
	assert_eq(str(out_effect.get("type", "")), "coin_flip_damage_modifier", "out effect type")
	assert_eq(str(out_effect.get("direction", "")), "out", "out direction")
	var in_ability: Dictionary = db.abilities.get("luan_shen_yiluan_jishi", {})
	assert_eq(str(in_ability.get("trigger", "")), "on_basic_attacked", "in trigger")
	assert_eq(
		str(in_ability.get("condition", "")), "source_rarity_and_star_lte_self",
		"in condition"
	)
	var in_effect: Dictionary = (in_ability.get("effects", []) as Array)[0]
	assert_eq(str(in_effect.get("direction", "")), "in", "in direction")
	assert_eq(str(out_effect.get("rounding", "")), "ceil", "out rounding")
	assert_eq(str(in_effect.get("rounding", "")), "ceil", "in rounding")
	# 进池：rarity 3 份数 16。
	var pool: Dictionary = db.shop_pools.get("standard_pool", {})
	var found := false
	for entry in pool.get("entries", []):
		if str((entry as Dictionary).get("piece_id", "")) == "luan_shen":
			found = true
	assert_true(found, "luan_shen in standard_pool")
	assert_eq(int((pool.get("copies_by_rarity", {}) as Dictionary).get("3", 0)), 16, "16 copies")
	assert_eq(db.errors.size(), 0, "no config errors")
	db.free()
	# 校验器拒绝非法抛硬币效果（不改真实数据）：num >= 1 / den >= 1。
	var bad_num = _new_db()
	bad_num._validate_coin_flip_effects({
		"type": "passive", "trigger": "on_basic_attack",
		"condition": "target_rarity_or_star_gte_self",
		"effects": [{
			"type": "coin_flip_damage_modifier", "direction": "out",
			"heads": {"num": 0, "den": 1}, "tails": {"num": 1, "den": 3}, "rounding": "ceil",
		}],
	}, "bad")
	assert_gt(float(bad_num.errors.size()), 0.0, "coin flip num 0 rejected")
	var bad_den = _new_db()
	bad_den._validate_coin_flip_effects({
		"type": "passive", "trigger": "on_basic_attacked",
		"condition": "source_rarity_and_star_lte_self",
		"effects": [{
			"type": "coin_flip_damage_modifier", "direction": "in",
			"heads": {"num": 1, "den": 3}, "tails": {"num": 3, "den": 0}, "rounding": "ceil",
		}],
	}, "bad")
	assert_gt(float(bad_den.errors.size()), 0.0, "coin flip den 0 rejected")
	bad_num.free()
	bad_den.free()


func test_mu_nie_data() -> void:
	var db = _new_db()
	db.load_all()
	var piece: Dictionary = db.pieces.get("mu_nie", {})
	assert_false(piece.is_empty(), "mu_nie piece data exists")
	assert_eq(str(piece.get("faction", "")), "ink_court", "mu_nie faction")
	assert_eq(int(piece.get("rarity", 0)), 2, "mu_nie rarity is 2")
	assert_eq(int(piece.get("cost", 0)), 3, "mu_nie costs 3 (test baseline)")
	var stats: Dictionary = piece.get("stats", {})
	assert_eq(int(stats.get("hp", 0)), 9, "mu_nie 1★ hp")
	assert_eq(int(stats.get("atk", 0)), 3, "mu_nie 1★ atk")
	assert_eq(int(stats.get("mov", 0)), 3, "mu_nie mov")
	assert_eq(int(stats.get("rng", 0)), 1, "mu_nie rng")
	assert_eq(str(piece.get("attack_pattern", "")), "any", "mu_nie attacks all 8 directions")
	assert_eq(str(piece.get("move_pattern", "")), "orthogonal", "mu_nie moves 4 directions")
	var traits: Array = piece.get("traits", [])
	assert_true(traits.has("damage_cut"), "mu_nie has damage_cut trait")
	var values: Dictionary = piece.get("keyword_values", {})
	assert_eq(int(values.get("damage_cut", 0)), 2, "1★ damage_cut baseline in keyword_values")
	var by_star: Dictionary = piece.get("keyword_values_by_star", {})
	for star in [1, 2, 3]:
		var entry: Dictionary = by_star.get(str(star), {})
		assert_eq(
			int(entry.get("damage_cut", 0)), 2 * star,
			"%d★ damage_cut value" % star
		)
	var abilities: Array = piece.get("abilities", [])
	assert_true(abilities.has("basic_attack"), "mu_nie basic attack")
	var flags: Dictionary = piece.get("flags", {})
	assert_true(bool(flags.get("shop_eligible", false)), "mu_nie shop eligible")
	assert_true(bool(flags.get("sellable", false)), "mu_nie sellable")
	assert_true(bool(flags.get("benchable", false)), "mu_nie benchable")
	var keyword: Dictionary = db.keywords.get("damage_cut", {})
	assert_eq(str(keyword.get("name_key", "")), "keyword.damage_cut.name", "damage_cut name key")
	assert_eq(
		str(keyword.get("description_key", "")), "keyword.damage_cut.desc",
		"damage_cut description key"
	)
	var pool: Dictionary = db.shop_pools.get("standard_pool", {})
	var in_pool := false
	for entry in pool.get("entries", []):
		if str(entry.get("piece_id", "")) == "mu_nie":
			in_pool = true
	assert_true(in_pool, "mu_nie is in standard_pool (rarity 2 => 18 copies)")
	# 内卷五词条等概率抽取保持原样：减伤不进入随机池。
	var involution: Dictionary = db.get_ability("involution")
	var two_star: Array = involution.get("star_effects", {}).get("2", [])
	var two_star_option: Dictionary = two_star[0] if not two_star.is_empty() else {}
	var keyword_pool: Array = two_star_option.get("keyword_pool", [])
	assert_eq(keyword_pool.size(), 5, "involution keyword pool remains five keywords")
	for entry in keyword_pool:
		assert_ne(
			str(entry.get("keyword", "")), "damage_cut",
			"damage_cut stays out of involution equal-share pool"
		)
	db.free()


func test_bao_an_data() -> void:
	var db = _new_db()
	assert_true(db.load_all(), "ConfigDB loads bao_an data")
	var piece: Dictionary = db.get_piece("bao_an")
	assert_false(piece.is_empty(), "bao_an piece data exists")
	assert_eq(int(piece.get("schema_version", 0)), 3, "schema_version 3")
	assert_eq(str(piece.get("name_key", "")), "piece.bao_an.name", "name key")
	assert_eq(str(piece.get("description_key", "")), "piece.bao_an.desc", "desc key")
	assert_eq(str(piece.get("faction", "")), "ink_court", "faction")
	assert_eq(str(piece.get("class", "")), "tank", "class")
	assert_eq(int(piece.get("rarity", 0)), 2, "rarity 2")
	assert_eq(int(piece.get("cost", 0)), 3, "cost 3")
	var stats: Dictionary = piece.get("stats", {})
	assert_eq(int(stats.get("hp", 0)), 12, "1★ hp 12")
	assert_eq(int(stats.get("atk", 0)), 2, "1★ atk 2")
	assert_eq(int(stats.get("mov", 0)), 1, "mov 1")
	assert_eq(int(stats.get("rng", 0)), 2, "rng 2")
	assert_eq(str(piece.get("attack_pattern", "")), "any", "attack_pattern any")
	assert_eq(str(piece.get("move_pattern", "")), "orthogonal", "move_pattern orthogonal")
	assert_eq(str(piece.get("ai_role", "")), "frontline", "ai_role frontline")
	var tags: Array = piece.get("tags", [])
	assert_true(tags.has("human") and tags.has("guard"), "tags human/guard")
	var traits: Array = piece.get("traits", [])
	assert_eq(traits.size(), 1, "exactly one trait")
	assert_true(traits.has("counterattack"), "traits counterattack")
	assert_false(piece.has("keyword_values"), "no keyword_values (counterattack is parameterless)")
	assert_false(piece.has("keyword_values_by_star"), "no keyword_values_by_star")
	assert_false(piece.has("stats_by_star"), "no stats_by_star (global star scaling)")
	var abilities: Array = piece.get("abilities", [])
	assert_true(abilities.has("basic_attack"), "abilities basic_attack")
	var visual: Dictionary = piece.get("visual", {})
	assert_eq(str(visual.get("motif", "")), "guard", "motif guard")
	assert_eq(str(visual.get("theme", "")), "ink", "theme ink")
	var flags: Dictionary = piece.get("flags", {})
	assert_false(bool(flags.get("unique", true)), "not unique")
	assert_true(bool(flags.get("copyable", false)), "copyable")
	assert_true(bool(flags.get("shop_eligible", false)), "shop eligible")
	assert_true(bool(flags.get("sellable", false)), "sellable")
	assert_true(bool(flags.get("benchable", false)), "benchable")
	var keyword: Dictionary = db.keywords.get("counterattack", {})
	assert_eq(str(keyword.get("name_key", "")), "keyword.counterattack.name", "keyword name key")
	assert_eq(
		str(keyword.get("description_key", "")), "keyword.counterattack.desc",
		"keyword description key"
	)
	var pool: Dictionary = db.shop_pools.get("standard_pool", {})
	assert_true(_pool_has(pool, "bao_an"), "bao_an in standard_pool")
	assert_eq(int((pool.get("copies_by_rarity", {}) as Dictionary).get("2", 0)), 18, "rarity 2 => 18 copies")
	assert_eq(db.errors.size(), 0, "no config errors")
	# 内卷池保持五词条等概率：反击不纳入。
	var involution: Dictionary = db.get_ability("involution")
	var two_star: Array = involution.get("star_effects", {}).get("2", [])
	var two_star_option: Dictionary = two_star[0] if not two_star.is_empty() else {}
	var keyword_pool: Array = two_star_option.get("keyword_pool", [])
	assert_eq(keyword_pool.size(), 5, "involution keyword pool remains five keywords")
	for entry in keyword_pool:
		assert_ne(str(entry.get("keyword", "")), "counterattack", "counterattack stays out of involution")
	db.free()


func _anjian_ability() -> Dictionary:
	return {
		"id": "bao_an_anjian",
		"schema_version": 3,
		"name_key": "ability.bao_an_anjian.name",
		"description_key": "ability.bao_an_anjian.desc",
		"type": "active",
		"gold_cost": 1,
		"action_cost": "action",
		"target": {
			"selector": "empty_cell", "pattern": "chebyshev", "range": 4,
			"exclude_self": true,
		},
		"effects": [{
			"type": "wall_placement", "wall_cells": 3, "hp_per_cell": 30,
			"max_active_per_caster": 1, "blocks_enemy_movement": true,
			"ally_pass_through": true,
		}],
	}


func test_anjian_wall_data_and_validation() -> void:
	var db = _new_db()
	assert_true(db.load_all(), "ConfigDB loads anjian data")
	var piece: Dictionary = db.get_piece("bao_an")
	var unlocks: Array = piece.get("ability_unlocks", [])
	assert_eq(unlocks.size(), 1, "bao_an declares one ability_unlock")
	assert_eq(str((unlocks[0] as Dictionary).get("ability", "")), "bao_an_anjian", "unlock id")
	assert_eq(int((unlocks[0] as Dictionary).get("min_star", 0)), 2, "unlock min_star 2")
	assert_true(db.abilities.has("bao_an_anjian"), "bao_an_anjian ability loaded")
	var ability: Dictionary = db.get_ability("bao_an_anjian")
	var effect: Dictionary = (ability.get("effects", []) as Array)[0]
	assert_eq(str(effect.get("type", "")), "wall_placement", "wall_placement effect loaded")
	assert_eq(int(effect.get("wall_cells", 0)), 3, "wall_cells 3")
	assert_eq(int(effect.get("hp_per_cell", 0)), 30, "hp_per_cell 30")
	assert_eq(int(effect.get("wall_cells_by_star", {}).get("2", 0)), 3, "2★ wall_cells 3")
	assert_eq(int(effect.get("wall_cells_by_star", {}).get("3", 0)), 5, "3★ wall_cells 5")
	assert_eq(int(effect.get("hp_per_cell_by_star", {}).get("2", 0)), 30, "2★ hp_per_cell 30")
	assert_eq(int(effect.get("hp_per_cell_by_star", {}).get("3", 0)), 60, "3★ hp_per_cell 60")
	var desc_by_star: Dictionary = ability.get("description_key_by_star", {})
	assert_eq(
		str(desc_by_star.get("3", "")), "ability.bao_an_anjian.desc_star3",
		"3★ description key mapped"
	)
	var previous_locale := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	var desc3 := str(TranslationServer.translate("ability.bao_an_anjian.desc_star3"))
	assert_true(desc3.contains("1×5") and desc3.contains("60"), "3★ desc translated with 1×5/60")
	assert_true(
		str(TranslationServer.translate("wall.anjian.per_cell")).contains("每格") \
			and str(TranslationServer.translate("wall.anjian.per_cell")).contains("%d"),
		"wall.anjian.per_cell key translated with %d placeholder"
	)
	var wall_desc := str(TranslationServer.translate("wall.anjian.desc"))
	assert_false(wall_desc.contains("每格 30"), "wall.anjian.desc no longer hardcodes 30")
	TranslationServer.set_locale(previous_locale)
	assert_eq(db.errors.size(), 0, "no config errors")

	var good = _new_db()
	good._validate_wall_placement_effects(_anjian_ability(), "good")
	assert_eq(good.errors.size(), 0, "valid wall_placement passes")
	good._validate_ability_unlocks({
		"ability_unlocks": [{"ability": "bao_an_anjian", "min_star": 2}],
	}, "good_piece")
	good.free()
	# wall_cells 合法范围奇数 1..5（1/3/5）；flags 缺省按 true。
	for cells_ok in [1, 3, 5]:
		var ok_db = _new_db()
		var ok_ability := _anjian_ability()
		var ok_effect: Dictionary = (ok_ability["effects"] as Array)[0]
		ok_effect["wall_cells"] = cells_ok
		ok_effect.erase("blocks_enemy_movement")
		ok_effect.erase("ally_pass_through")
		ok_db._validate_wall_placement_effects(ok_ability, "good_cells_%d" % cells_ok)
		assert_eq(ok_db.errors.size(), 0, "wall_cells %d accepted with default flags" % cells_ok)
		ok_db.free()
	# wall_cells_by_star / hp_per_cell_by_star / description_key_by_star 正例（含 int 键）。
	var good_maps = _new_db()
	good_maps.load_all()
	good_maps.errors.clear()
	var ability_maps := _anjian_ability()
	var effect_maps: Dictionary = (ability_maps["effects"] as Array)[0]
	effect_maps["wall_cells"] = 5
	effect_maps["hp_per_cell"] = 60
	effect_maps["wall_cells_by_star"] = {"1": 1, "2": 3, "3": 5}
	effect_maps["hp_per_cell_by_star"] = {1: 10, 2: 30, 3: 60}
	ability_maps["description_key_by_star"] = {"1": "k1", "2": "k2", "3": "k3"}
	good_maps._validate_wall_placement_effects(ability_maps, "good_maps")
	assert_eq(good_maps.errors.size(), 0, "by_star maps accepted (including int keys)")
	good_maps.free()

	var base_piece := {
		"name_key": "n", "faction": "zoo", "class": "warrior", "rarity": 1,
		"cost": 3, "abilities": ["basic_attack"], "stats": {"hp": 1, "atk": 1, "mov": 1, "rng": 1},
	}
	var bad_unlocks_cases: Array = [
		{"ability_unlocks": "not_array"},
		{"ability_unlocks": ["not_object"]},
		{"ability_unlocks": [{"ability": "not_an_ability", "min_star": 2}]},
		{"ability_unlocks": [{"ability": "bao_an_anjian", "min_star": 0}]},
		{"ability_unlocks": [{"ability": "bao_an_anjian", "min_star": 4}]},
		{"ability_unlocks": [{"ability": "bao_an_anjian", "min_star": 1.5}]},
		{"ability_unlocks": [{"ability": "bao_an_anjian"}]},
		{"ability_unlocks": [
			{"ability": "bao_an_anjian", "min_star": 2},
			{"ability": "bao_an_anjian", "min_star": 3},
		]},
	]
	for case in bad_unlocks_cases:
		var bad = _new_db()
		bad.load_all()
		bad.errors.clear()
		var payload: Dictionary = base_piece.duplicate(true)
		payload.merge(case, true)
		bad._validate_piece("bad_piece", payload)
		assert_gt(float(bad.errors.size()), 0.0, "invalid ability_unlocks rejected: %s" % str(case))
		bad.free()

	var bad_wall_cases: Array = []
	var missing := _anjian_ability()
	(missing["effects"][0] as Dictionary).erase("wall_cells")
	bad_wall_cases.append(missing)
	for patch in [
		{"effects": [{"type": "wall_placement", "wall_cells": 2, "hp_per_cell": 30, "max_active_per_caster": 1}]},
		{"effects": [{"type": "wall_placement", "wall_cells": 4, "hp_per_cell": 30, "max_active_per_caster": 1}]},
		{"effects": [{"type": "wall_placement", "wall_cells": 6, "hp_per_cell": 30, "max_active_per_caster": 1}]},
		{"effects": [{"type": "wall_placement", "wall_cells": 7, "hp_per_cell": 30, "max_active_per_caster": 1}]},
		{"effects": [{"type": "wall_placement", "wall_cells": 3, "hp_per_cell": 30, "max_active_per_caster": 1, "wall_cells_by_star": "bad"}]},
		{"effects": [{"type": "wall_placement", "wall_cells": 3, "hp_per_cell": 30, "max_active_per_caster": 1, "wall_cells_by_star": {"4": 3}}]},
		{"effects": [{"type": "wall_placement", "wall_cells": 3, "hp_per_cell": 30, "max_active_per_caster": 1, "wall_cells_by_star": {"3": 2}}]},
		{"effects": [{"type": "wall_placement", "wall_cells": 3, "hp_per_cell": 30, "max_active_per_caster": 1, "wall_cells_by_star": {"3": "5"}}]},
		{"effects": [{"type": "wall_placement", "wall_cells": 3, "hp_per_cell": 30, "max_active_per_caster": 1, "wall_cells_by_star": {"3": 1.5}}]},
		{"effects": [{"type": "wall_placement", "wall_cells": 3, "hp_per_cell": 30, "max_active_per_caster": 1, "hp_per_cell_by_star": "bad"}]},
		{"effects": [{"type": "wall_placement", "wall_cells": 3, "hp_per_cell": 30, "max_active_per_caster": 1, "hp_per_cell_by_star": {"0": 30}}]},
		{"effects": [{"type": "wall_placement", "wall_cells": 3, "hp_per_cell": 30, "max_active_per_caster": 1, "hp_per_cell_by_star": {"3": 0}}]},
		{"effects": [{"type": "wall_placement", "wall_cells": 3, "hp_per_cell": 30, "max_active_per_caster": 1, "hp_per_cell_by_star": {"3": 10000}}]},
		{"effects": [{"type": "wall_placement", "wall_cells": 3, "hp_per_cell": 30, "max_active_per_caster": 1, "hp_per_cell_by_star": {"3": 1.5}}]},
		{"description_key_by_star": "bad"},
		{"description_key_by_star": {"4": "k"}},
		{"description_key_by_star": {"3": ""}},
		{"description_key_by_star": {"3": 7}},
		{"effects": [{"type": "wall_placement", "wall_cells": 3, "hp_per_cell": 0, "max_active_per_caster": 1}]},
		{"effects": [{"type": "wall_placement", "wall_cells": 3, "hp_per_cell": 30, "max_active_per_caster": 0}]},
		{"effects": [{"type": "wall_placement", "wall_cells": 3, "hp_per_cell": 30, "max_active_per_caster": 1, "blocks_enemy_movement": "yes"}]},
		{"effects": [{"type": "wall_placement", "wall_cells": 3, "hp_per_cell": 30, "max_active_per_caster": 1, "blocks_enemy_movement": false}]},
		{"effects": [{"type": "wall_placement", "wall_cells": 3, "hp_per_cell": 30, "max_active_per_caster": 1, "ally_pass_through": false}]},
		{"effects": [
			{"type": "wall_placement", "wall_cells": 3, "hp_per_cell": 30, "max_active_per_caster": 1},
			{"type": "wall_placement", "wall_cells": 3, "hp_per_cell": 30, "max_active_per_caster": 1},
		]},
		{"action_cost": "none"},
		{"action_cost": "free"},
		{"gold_cost": -1},
		{"gold_cost": 100},
		{"gold_cost": "1"},
		{"target": {"selector": "enemy_non_hero", "pattern": "chebyshev", "range": 4}},
		{"target": {"selector": "empty_cell", "pattern": "orthogonal", "range": 4}},
		{"target": {"selector": "empty_cell", "pattern": "chebyshev", "range": 0}},
		{"target": {"selector": "empty_cell", "pattern": "chebyshev", "range": 8}},
		{"target": {"selector": "empty_cell", "pattern": "chebyshev", "range": 1.5}},
		{"target": "not_object"},
		{"type": "passive"},
	]:
		var candidate := _anjian_ability()
		candidate.merge(patch, true)
		bad_wall_cases.append(candidate)
	var missing_gold := _anjian_ability()
	missing_gold.erase("gold_cost")
	bad_wall_cases.append(missing_gold)
	for case in bad_wall_cases:
		var bad = _new_db()
		bad.load_all()
		bad.errors.clear()
		bad._validate_wall_placement_effects(case, "bad_ability")
		assert_gt(float(bad.errors.size()), 0.0, "invalid wall_placement rejected: %s" % str(case))
		bad.free()
	db.free()


func test_xiaoxue_data_and_validation() -> void:
	var db = _new_db()
	assert_true(db.load_all(), "ConfigDB loads xiaoxue data")
	var piece: Dictionary = db.get_piece("xiaoxue")
	assert_false(piece.is_empty(), "xiaoxue exists")
	assert_eq(int(piece.get("rarity", 0)), 4, "rarity 4")
	assert_eq(str(piece.get("faction", "")), "zoo", "faction zoo")
	assert_eq(int(piece.get("keyword_values", {}).get("dodge", 0)), 30, "dodge 30")
	var unlocks: Array = piece.get("keyword_unlocks", [])
	assert_eq(unlocks.size(), 1, "one keyword_unlock")
	assert_eq(str((unlocks[0] as Dictionary).get("keyword", "")), "dodge", "unlock dodge")
	assert_eq(int((unlocks[0] as Dictionary).get("min_star", 0)), 2, "unlock at 2★")
	var by_star: Dictionary = piece.get("stats_by_star", {})
	assert_eq(int(by_star.get("2", {}).get("mov", 0)), 3, "2★ mov override")
	assert_eq(int(by_star.get("3", {}).get("rng", 0)), 3, "3★ rng override")
	assert_true(_pool_has(db.shop_pools.get("standard_pool", {}), "xiaoxue"), "in standard_pool")
	assert_true(db.abilities.has("xiaoxue_wudawuzhuang"), "misdirect ability loaded")
	assert_true(db.abilities.has("xiaoxue_xuezhongmitu"), "confusion ability loaded")
	assert_eq(db.errors.size(), 0, "no config errors")
	# keyword_unlocks 负例。
	var base_piece := {
		"name_key": "n", "faction": "zoo", "class": "all-around", "rarity": 4,
		"cost": 3, "abilities": ["basic_attack"], "stats": {"hp": 16, "atk": 12, "mov": 2, "rng": 2},
	}
	for case in [
		{"keyword_unlocks": "not_array"},
		{"keyword_unlocks": ["not_object"]},
		{"keyword_unlocks": [{"keyword": "not_a_keyword", "min_star": 2}]},
		{"keyword_unlocks": [{"keyword": "", "min_star": 2}]},
		{"keyword_unlocks": [{"keyword": "dodge", "min_star": 0}]},
		{"keyword_unlocks": [{"keyword": "dodge", "min_star": 4}]},
		{"keyword_unlocks": [{"keyword": "dodge", "min_star": 1.5}]},
		{"keyword_unlocks": [{"keyword": "dodge"}]},
		{"keyword_unlocks": [
			{"keyword": "dodge", "min_star": 2}, {"keyword": "dodge", "min_star": 3},
		]},
	]:
		var bad = _new_db()
		bad.load_all()
		bad.errors.clear()
		var payload: Dictionary = base_piece.duplicate(true)
		payload.merge(case, true)
		bad._validate_piece("bad_piece", payload)
		assert_gt(float(bad.errors.size()), 0.0, "invalid keyword_unlocks rejected: %s" % str(case))
		bad.free()
	# attack_misdirect 负例。
	var good = _new_db()
	good._validate_attack_misdirect_effects({
		"type": "passive", "trigger": "on_basic_attack",
		"effects": [{"type": "attack_misdirect", "chance": 0.5}],
	}, "good")
	assert_eq(good.errors.size(), 0, "valid attack_misdirect passes")
	good.free()
	for case in [
		{"type": "active", "effects": [{"type": "attack_misdirect", "chance": 0.5}]},
		{"type": "passive", "effects": [{"type": "attack_misdirect", "chance": 0}]},
		{"type": "passive", "effects": [{"type": "attack_misdirect", "chance": 1.5}]},
		{"type": "passive", "effects": [{"type": "attack_misdirect", "chance": "0.5"}]},
		{"type": "passive", "effects": [{"type": "attack_misdirect"}]},
		{"type": "passive", "effects": [
			{"type": "attack_misdirect", "chance": 0.5},
			{"type": "attack_misdirect", "chance": 0.5},
		]},
	]:
		var bad2 = _new_db()
		bad2._validate_attack_misdirect_effects(case, "bad")
		assert_gt(float(bad2.errors.size()), 0.0, "invalid attack_misdirect rejected: %s" % str(case))
		bad2.free()
	# target_confusion 负例（含缺 target 自施放 / gold / action_cost / chance / duration / bool）。
	var good3 = _new_db()
	good3._validate_target_confusion_effects({
		"type": "active", "gold_cost": 4, "action_cost": "action",
		"effects": [{"type": "target_confusion", "chance": 0.5, "duration_turns": 1, "once_per_game": true}],
	}, "good")
	assert_eq(good3.errors.size(), 0, "valid target_confusion passes")
	good3.free()
	for case in [
		{"type": "passive", "gold_cost": 4, "action_cost": "action",
			"effects": [{"type": "target_confusion", "chance": 0.5, "duration_turns": 1, "once_per_game": true}]},
		{"type": "active", "gold_cost": 4, "action_cost": "action", "target": {},
			"effects": [{"type": "target_confusion", "chance": 0.5, "duration_turns": 1, "once_per_game": true}]},
		{"type": "active", "gold_cost": 4, "action_cost": "none",
			"effects": [{"type": "target_confusion", "chance": 0.5, "duration_turns": 1, "once_per_game": true}]},
		{"type": "active", "action_cost": "action",
			"effects": [{"type": "target_confusion", "chance": 0.5, "duration_turns": 1, "once_per_game": true}]},
		{"type": "active", "gold_cost": 100, "action_cost": "action",
			"effects": [{"type": "target_confusion", "chance": 0.5, "duration_turns": 1, "once_per_game": true}]},
		{"type": "active", "gold_cost": 4, "action_cost": "action",
			"effects": [{"type": "target_confusion", "chance": 0, "duration_turns": 1, "once_per_game": true}]},
		{"type": "active", "gold_cost": 4, "action_cost": "action",
			"effects": [{"type": "target_confusion", "chance": 0.5, "duration_turns": 0, "once_per_game": true}]},
		{"type": "active", "gold_cost": 4, "action_cost": "action",
			"effects": [{"type": "target_confusion", "chance": 0.5, "duration_turns": 13, "once_per_game": true}]},
		{"type": "active", "gold_cost": 4, "action_cost": "action",
			"effects": [{"type": "target_confusion", "chance": 0.5, "duration_turns": 1}]},
		{"type": "active", "gold_cost": 4, "action_cost": "action",
			"effects": [{"type": "target_confusion", "chance": 0.5, "duration_turns": 1, "once_per_game": "yes"}]},
		{"type": "active", "gold_cost": 4, "action_cost": "action",
			"effects": [
				{"type": "target_confusion", "chance": 0.5, "duration_turns": 1, "once_per_game": true},
				{"type": "target_confusion", "chance": 0.5, "duration_turns": 1, "once_per_game": true},
			]},
	]:
		var bad3 = _new_db()
		bad3._validate_target_confusion_effects(case, "bad")
		assert_gt(float(bad3.errors.size()), 0.0, "invalid target_confusion rejected: %s" % str(case))
		bad3.free()
	# stats_by_star mov/rng：合法可选 / 非法值拒绝。
	var good4 = _new_db()
	good4._validate_stats_by_star({
		"stats_by_star": {
			"1": {"hp": 16, "atk": 12, "mov": 2, "rng": 2},
			"2": {"hp": 32, "atk": 24, "mov": 3},
			"3": {"hp": 64, "atk": 48, "rng": 3},
		},
	}, "good")
	assert_eq(good4.errors.size(), 0, "optional mov/rng accepted")
	good4.free()
	for case in [
		{"stats_by_star": {"2": {"hp": 32, "atk": 24, "mov": -1}}},
		{"stats_by_star": {"2": {"hp": 32, "atk": 24, "mov": 1.5}}},
		{"stats_by_star": {"2": {"hp": 32, "atk": 24, "mov": "3"}}},
		{"stats_by_star": {"2": {"hp": 32, "atk": 24, "rng": 0}}},
		{"stats_by_star": {"2": {"hp": 32, "atk": 24, "rng": 2.5}}},
		{"stats_by_star": {"2": {"hp": 32, "atk": 24, "rng": "2"}}},
		{"stats_by_star": {"2": {"hp": 32, "mov": 2}}},
	]:
		var bad4 = _new_db()
		bad4._validate_stats_by_star(case, "bad")
		assert_gt(float(bad4.errors.size()), 0.0, "invalid stats_by_star rejected: %s" % str(case))
		bad4.free()
	db.free()


func test_shen_wang_gold_cap_data_and_validation() -> void:
	var db = _new_db()
	assert_true(db.load_all(), "ConfigDB loads shen_wang data")
	assert_true(db.pieces.has("shen_wang"), "shen_wang piece exists")
	assert_true(db.abilities.has("shen_wang_gold_cap"), "shen_wang_gold_cap ability exists")
	var ability: Dictionary = db.get_ability("shen_wang_gold_cap")
	assert_eq(str(ability.get("type", "")), "passive", "gold_cap ability is passive")
	assert_eq(str(ability.get("trigger", "")), "on_turn_end", "gold_cap trigger on_turn_end")
	var effect: Dictionary = (ability.get("effects", []) as Array)[0]
	assert_eq(str(effect.get("type", "")), "gold_cap_bonus", "gold_cap_bonus effect")
	var min_atk_table: Dictionary = effect.get("min_atk_by_star", {})
	var bonus_table: Dictionary = effect.get("bonus_by_star", {})
	for star in [1, 2, 3]:
		assert_eq(int(min_atk_table.get(str(star), 0)), 6 * star, "min_atk_by_star %d" % star)
		assert_eq(int(bonus_table.get(str(star), 0)), star, "bonus_by_star %d" % star)
	assert_true(_pool_has(db.shop_pools.get("standard_pool", {}), "shen_wang"), "in standard_pool")
	assert_eq(db.errors.size(), 0, "no config errors")

	# 合法数据（含 int 键）通过校验。
	var good = _new_db()
	good._validate_gold_cap_bonus_effects(ability, "good")
	assert_eq(good.errors.size(), 0, "valid gold_cap_bonus passes")
	good.free()
	var int_keys = _new_db()
	int_keys._validate_gold_cap_bonus_effects({
		"type": "passive", "trigger": "on_turn_end",
		"effects": [{
			"type": "gold_cap_bonus",
			"min_atk_by_star": {1: 6, 2: 12, 3: 18},
			"bonus_by_star": {1: 1, 2: 2, 3: 3},
		}],
	}, "good_int_keys")
	assert_eq(int_keys.errors.size(), 0, "int keys accepted")
	int_keys.free()

	# 只有含 gold_cap_bonus 效果的能力才触发本校验（其它 passive 不受影响）。
	var unrelated = _new_db()
	unrelated._validate_gold_cap_bonus_effects({
		"type": "active", "effects": [{"type": "damage", "flat": 3}],
	}, "unrelated")
	assert_eq(unrelated.errors.size(), 0, "unrelated ability not checked")
	unrelated.free()

	# 负例：缺键 / 非对象 / 非法键 / 非整数 / 越界 / ability 非 passive / trigger 非法。
	for case in [
		{"type": "passive", "trigger": "on_turn_end",
			"effects": [{"type": "gold_cap_bonus", "bonus_by_star": {"1": 1, "2": 2, "3": 3}}]},
		{"type": "passive", "trigger": "on_turn_end",
			"effects": [{"type": "gold_cap_bonus", "min_atk_by_star": {"1": 6, "2": 12, "3": 18}}]},
		{"type": "passive", "trigger": "on_turn_end",
			"effects": [{"type": "gold_cap_bonus", "min_atk_by_star": "bad", "bonus_by_star": {"1": 1, "2": 2, "3": 3}}]},
		{"type": "passive", "trigger": "on_turn_end",
			"effects": [{"type": "gold_cap_bonus", "min_atk_by_star": {"1": 6, "2": 12}, "bonus_by_star": {"1": 1, "2": 2, "3": 3}}]},
		{"type": "passive", "trigger": "on_turn_end",
			"effects": [{"type": "gold_cap_bonus", "min_atk_by_star": {"1": 6, "2": 12, "3": 18}, "bonus_by_star": {"1": 0, "2": 2, "3": 3}}]},
		{"type": "passive", "trigger": "on_turn_end",
			"effects": [{"type": "gold_cap_bonus", "min_atk_by_star": {"1": 0, "2": 12, "3": 18}, "bonus_by_star": {"1": 1, "2": 2, "3": 3}}]},
		{"type": "passive", "trigger": "on_turn_end",
			"effects": [{"type": "gold_cap_bonus", "min_atk_by_star": {"1": 6, "2": 12, "3": 18}, "bonus_by_star": {"1": 1, "2": 100, "3": 3}}]},
		{"type": "passive", "trigger": "on_turn_end",
			"effects": [{"type": "gold_cap_bonus", "min_atk_by_star": {"1": 6, "2": 12, "3": 18.5}, "bonus_by_star": {"1": 1, "2": 2, "3": 3}}]},
		{"type": "passive", "trigger": "on_turn_end",
			"effects": [{"type": "gold_cap_bonus", "min_atk_by_star": {"1": 6, "2": 12, "3": 18}, "bonus_by_star": {"1": 1, "2": 2, "4": 3}}]},
		{"type": "active", "trigger": "on_turn_end",
			"effects": [{"type": "gold_cap_bonus", "min_atk_by_star": {"1": 6, "2": 12, "3": 18}, "bonus_by_star": {"1": 1, "2": 2, "3": 3}}]},
		{"type": "passive", "trigger": "on_basic_attack",
			"effects": [{"type": "gold_cap_bonus", "min_atk_by_star": {"1": 6, "2": 12, "3": 18}, "bonus_by_star": {"1": 1, "2": 2, "3": 3}}]},
	]:
		var bad = _new_db()
		bad._validate_gold_cap_bonus_effects(case, "bad_ability")
		assert_gt(float(bad.errors.size()), 0.0, "invalid gold_cap_bonus rejected: %s" % str(case))
		bad.free()
	db.free()


func test_beining_xiyu_data_and_validation() -> void:
	var db = _new_db()
	assert_true(db.load_all(), "ConfigDB loads beining/xiyu data")
	assert_true(db.pieces.has("beining"), "beining piece exists")
	assert_true(db.pieces.has("xiyu"), "xiyu piece exists")
	assert_true(db.abilities.has("beining_huanxi"), "beining_huanxi exists")
	assert_true(db.abilities.has("xiyu_yurun"), "xiyu_yurun exists")
	var pool: Dictionary = db.shop_pools.get("standard_pool", {})
	assert_true(_pool_has(pool, "beining"), "beining in standard_pool")
	assert_false(_pool_has(pool, "xiyu"), "xiyu NOT in standard_pool")
	assert_eq(db.errors.size(), 0, "no config errors")
	# summon_unit 正例（含 int 键无关字段）与负例。
	var summon_good: Dictionary = db.get_ability("beining_huanxi")
	var good = _new_db()
	good._validate_summon_unit_effects(summon_good, "good")
	assert_eq(good.errors.size(), 0, "valid summon_unit passes")
	good._validate_summon_unit_effects({
		"type": "active", "gold_cost": 0, "action_cost": "action",
		"effects": [{
			"type": "summon_unit", "piece_id": "xiyu", "star": 1, "count": 1,
			"placement": "adjacent_right", "require_friendly_zone": false,
		}],
	}, "gold_zero")
	assert_eq(good.errors.size(), 0, "gold_cost 0 / flag false accepted")
	good.free()
	for case in [
		{"type": "passive", "gold_cost": 3, "action_cost": "action",
			"effects": [{"type": "summon_unit", "piece_id": "xiyu", "star": 1, "count": 1,
				"placement": "adjacent_right", "require_friendly_zone": true}]},
		{"type": "active", "gold_cost": 3, "action_cost": "none",
			"effects": [{"type": "summon_unit", "piece_id": "xiyu", "star": 1, "count": 1,
				"placement": "adjacent_right", "require_friendly_zone": true}]},
		{"type": "active", "gold_cost": 3, "action_cost": "action", "target": {},
			"effects": [{"type": "summon_unit", "piece_id": "xiyu", "star": 1, "count": 1,
				"placement": "adjacent_right", "require_friendly_zone": true}]},
		{"type": "active", "action_cost": "action",
			"effects": [{"type": "summon_unit", "piece_id": "xiyu", "star": 1, "count": 1,
				"placement": "adjacent_right", "require_friendly_zone": true}]},
		{"type": "active", "gold_cost": 100, "action_cost": "action",
			"effects": [{"type": "summon_unit", "piece_id": "xiyu", "star": 1, "count": 1,
				"placement": "adjacent_right", "require_friendly_zone": true}]},
		{"type": "active", "gold_cost": 3.5, "action_cost": "action",
			"effects": [{"type": "summon_unit", "piece_id": "xiyu", "star": 1, "count": 1,
				"placement": "adjacent_right", "require_friendly_zone": true}]},
		{"type": "active", "gold_cost": 3, "action_cost": "action",
			"effects": [{"type": "summon_unit", "piece_id": "", "star": 1, "count": 1,
				"placement": "adjacent_right", "require_friendly_zone": true}]},
		{"type": "active", "gold_cost": 3, "action_cost": "action",
			"effects": [{"type": "summon_unit", "piece_id": 7, "star": 1, "count": 1,
				"placement": "adjacent_right", "require_friendly_zone": true}]},
		{"type": "active", "gold_cost": 3, "action_cost": "action",
			"effects": [{"type": "summon_unit", "piece_id": "xiyu", "star": 0, "count": 1,
				"placement": "adjacent_right", "require_friendly_zone": true}]},
		{"type": "active", "gold_cost": 3, "action_cost": "action",
			"effects": [{"type": "summon_unit", "piece_id": "xiyu", "star": 4, "count": 1,
				"placement": "adjacent_right", "require_friendly_zone": true}]},
		{"type": "active", "gold_cost": 3, "action_cost": "action",
			"effects": [{"type": "summon_unit", "piece_id": "xiyu", "star": 1, "count": 2,
				"placement": "adjacent_right", "require_friendly_zone": true}]},
		{"type": "active", "gold_cost": 3, "action_cost": "action",
			"effects": [{"type": "summon_unit", "piece_id": "xiyu", "star": 1, "count": 1,
				"placement": "nearest", "require_friendly_zone": true}]},
		{"type": "active", "gold_cost": 3, "action_cost": "action",
			"effects": [{"type": "summon_unit", "piece_id": "xiyu", "star": 1, "count": 1,
				"placement": "adjacent_right", "require_friendly_zone": "yes"}]},
		{"type": "active", "gold_cost": 3, "action_cost": "action",
			"effects": [{"type": "summon_unit", "piece_id": "xiyu", "star": 1, "count": 1,
				"placement": "adjacent_right"}]},
		{"type": "active", "gold_cost": 3, "action_cost": "action",
			"effects": [
				{"type": "summon_unit", "piece_id": "xiyu", "star": 1, "count": 1,
					"placement": "adjacent_right", "require_friendly_zone": true},
				{"type": "summon_unit", "piece_id": "xiyu", "star": 1, "count": 1,
					"placement": "adjacent_right", "require_friendly_zone": true},
			]},
	]:
		var bad = _new_db()
		bad._validate_summon_unit_effects(case, "bad")
		assert_gt(float(bad.errors.size()), 0.0, "invalid summon_unit rejected: %s" % str(case))
		bad.free()
	# friendly_stat_buff 正例与负例。
	var aura_good: Dictionary = db.get_ability("xiyu_yurun")
	var good2 = _new_db()
	good2._validate_friendly_stat_buff_effects(aura_good, "good")
	assert_eq(good2.errors.size(), 0, "valid friendly_stat_buff passes")
	good2._validate_friendly_stat_buff_effects({
		"type": "passive",
		"effects": [{
			"type": "friendly_stat_buff", "stat": "max_hp",
			"amount_by_star": {1: 1, 2: 2, 3: 3}, "pattern": "chebyshev",
			"radius_by_star": {1: 1, 2: 1, 3: 2}, "exclude_self": false,
			"target": "friendly_normal",
		}],
	}, "int_keys_and_no_trigger")
	assert_eq(good2.errors.size(), 0, "int keys / default trigger accepted")
	good2.free()
	for case in [
		{"type": "active", "trigger": "on_turn_end",
			"effects": [aura_good["effects"][0]]},
		{"type": "passive", "trigger": "on_basic_attack",
			"effects": [aura_good["effects"][0]]},
		{"type": "passive", "trigger": "on_turn_end",
			"effects": [{"type": "friendly_stat_buff", "stat": "atk",
				"amount_by_star": {"1": 1, "2": 2, "3": 3}, "pattern": "chebyshev",
				"radius_by_star": {"1": 1, "2": 1, "3": 2}, "exclude_self": true,
				"target": "friendly_normal"}]},
		{"type": "passive", "trigger": "on_turn_end",
			"effects": [{"type": "friendly_stat_buff", "stat": "max_hp",
				"amount_by_star": {"1": 1, "2": 2}, "pattern": "chebyshev",
				"radius_by_star": {"1": 1, "2": 1, "3": 2}, "exclude_self": true,
				"target": "friendly_normal"}]},
		{"type": "passive", "trigger": "on_turn_end",
			"effects": [{"type": "friendly_stat_buff", "stat": "max_hp",
				"amount_by_star": {"1": 1, "2": 2, "3": 100}, "pattern": "chebyshev",
				"radius_by_star": {"1": 1, "2": 1, "3": 2}, "exclude_self": true,
				"target": "friendly_normal"}]},
		{"type": "passive", "trigger": "on_turn_end",
			"effects": [{"type": "friendly_stat_buff", "stat": "max_hp",
				"amount_by_star": {"1": 1, "2": 2, "3": 0}, "pattern": "chebyshev",
				"radius_by_star": {"1": 1, "2": 1, "3": 2}, "exclude_self": true,
				"target": "friendly_normal"}]},
		{"type": "passive", "trigger": "on_turn_end",
			"effects": [{"type": "friendly_stat_buff", "stat": "max_hp",
				"amount_by_star": {"1": 1, "2": 2, "3": 3}, "pattern": "chebyshev",
				"radius_by_star": {"1": 1, "2": 1, "3": 8}, "exclude_self": true,
				"target": "friendly_normal"}]},
		{"type": "passive", "trigger": "on_turn_end",
			"effects": [{"type": "friendly_stat_buff", "stat": "max_hp",
				"amount_by_star": {"1": 1, "2": 2, "3": 3}, "pattern": "manhattan",
				"radius_by_star": {"1": 1, "2": 1, "3": 2}, "exclude_self": true,
				"target": "friendly_normal"}]},
		{"type": "passive", "trigger": "on_turn_end",
			"effects": [{"type": "friendly_stat_buff", "stat": "max_hp",
				"amount_by_star": {"1": 1, "2": 2, "3": 3}, "pattern": "chebyshev",
				"radius_by_star": {"1": 1, "2": 1, "3": 2}, "exclude_self": "yes",
				"target": "friendly_normal"}]},
		{"type": "passive", "trigger": "on_turn_end",
			"effects": [{"type": "friendly_stat_buff", "stat": "max_hp",
				"amount_by_star": {"1": 1, "2": 2, "3": 3}, "pattern": "chebyshev",
				"radius_by_star": {"1": 1, "2": 1, "3": 2}, "exclude_self": true,
				"target": "friendly_all"}]},
		{"type": "passive", "trigger": "on_turn_end",
			"effects": [{"type": "friendly_stat_buff", "stat": "max_hp",
				"amount_by_star": {"0": 1, "1": 1, "2": 2}, "pattern": "chebyshev",
				"radius_by_star": {"1": 1, "2": 1, "3": 2}, "exclude_self": true,
				"target": "friendly_normal"}]},
		{"type": "passive", "trigger": "on_turn_end",
			"effects": [
				aura_good["effects"][0], aura_good["effects"][0],
			]},
	]:
		var bad2 = _new_db()
		bad2._validate_friendly_stat_buff_effects(case, "bad")
		assert_gt(float(bad2.errors.size()), 0.0,
			"invalid friendly_stat_buff rejected: %s" % str(case))
		bad2.free()
	db.free()


func test_gold_cost_by_star_validation() -> void:
	var db = _new_db()
	assert_true(db.load_all(), "ConfigDB loads beining_huanxi gold_cost_by_star")
	var ability: Dictionary = db.get_ability("beining_huanxi")
	var table: Dictionary = ability.get("gold_cost_by_star", {})
	for star in [1, 2, 3]:
		assert_eq(int(table.get(str(star), -1)), 4 - star, "%d★ gold_cost_by_star" % star)
	assert_eq(int(ability.get("gold_cost", -1)), 3, "base gold_cost kept as fallback")
	assert_eq(db.errors.size(), 0, "no config errors")
	# 正例：真数据 / 子集 / int 键 / 空表 / 无字段能力。
	var good = _new_db()
	good._validate_gold_cost_by_star(ability, "good_real")
	assert_eq(good.errors.size(), 0, "valid real gold_cost_by_star passes")
	for case in [
		{"gold_cost": 3, "gold_cost_by_star": {"2": 2}},
		{"gold_cost": 3, "gold_cost_by_star": {1: 3, 2: 2, 3: 1}},
		{"gold_cost": 3, "gold_cost_by_star": {}},
		{"gold_cost": 3},
		{"gold_cost": 0, "gold_cost_by_star": {"1": 0, "2": 99}},
	]:
		good._validate_gold_cost_by_star(case, "good")
	assert_eq(good.errors.size(), 0, "subset / int keys / empty / absent accepted")
	good.free()
	# 负例：非对象 / 非法键 / 非整数 float / string / bool / null / 负 / 超界 / 重复键。
	for case in [
		{"gold_cost_by_star": "bad"},
		{"gold_cost_by_star": ["1", "2", "3"]},
		{"gold_cost_by_star": {"0": 1}},
		{"gold_cost_by_star": {"4": 1}},
		{"gold_cost_by_star": {"a": 1}},
		{"gold_cost_by_star": {"1": 2.5}},
		{"gold_cost_by_star": {"1": "2"}},
		{"gold_cost_by_star": {"1": true}},
		{"gold_cost_by_star": {"1": null}},
		{"gold_cost_by_star": {"1": -1}},
		{"gold_cost_by_star": {"1": 100}},
		{"gold_cost_by_star": {"1": 1, 1: 2}},
	]:
		var bad = _new_db()
		bad._validate_gold_cost_by_star(case, "bad")
		assert_gt(float(bad.errors.size()), 0.0,
			"invalid gold_cost_by_star rejected: %s" % str(case))
		bad.free()
	db.free()


func test_pang_zi_nai_cha_mei_data_and_validation() -> void:
	var db = _new_db()
	assert_true(db.load_all(), "ConfigDB loads pang_zi / nai_cha_mei data")
	assert_eq(db.errors.size(), 0, "no config errors")
	assert_true(db.pieces.has("pang_zi"), "pang_zi exists")
	assert_true(db.pieces.has("nai_cha_mei"), "nai_cha_mei exists")
	assert_true(db.abilities.has("pang_zi_jianfei"), "pang_zi_jianfei exists")
	assert_true(db.abilities.has("nai_cha_mei_xubei"), "nai_cha_mei_xubei exists")
	var pool: Dictionary = db.shop_pools.get("standard_pool", {})
	assert_true(_pool_has(pool, "pang_zi"), "pang_zi in standard_pool")
	assert_true(_pool_has(pool, "nai_cha_mei"), "nai_cha_mei in standard_pool")
	var pangzi: Dictionary = db.get_piece("pang_zi")
	assert_eq(int(pangzi.get("rarity", 0)), 1, "pang_zi rarity 1")
	assert_eq(int(pangzi.get("cost", 0)), 3, "pang_zi cost 3")
	assert_eq(str(pangzi.get("faction", "")), "juan_wang", "pang_zi faction")
	assert_true((pangzi.get("traits", []) as Array).has("taunt"), "pang_zi taunt")
	var ncm: Dictionary = db.get_piece("nai_cha_mei")
	assert_eq(int(ncm.get("rarity", 0)), 1, "nai_cha_mei rarity 1")
	assert_eq(int(ncm.get("cost", 0)), 3, "nai_cha_mei cost 3")
	assert_eq(str(ncm.get("faction", "")), "juan_wang", "nai_cha_mei faction")
	assert_eq((ncm.get("traits", []) as Array).size(), 0, "nai_cha_mei no traits")
	# description_key_by_star 键 2/3 子集通过校验（全局调用）。
	var desc_db = _new_db()
	desc_db._validate_description_key_by_star(
		{"description_key_by_star": {"2": "k2", "3": "k3"}}, "good_star_keys"
	)
	assert_eq(desc_db.errors.size(), 0, "subset keys 2/3 accepted")
	desc_db._validate_description_key_by_star(
		{"description_key_by_star": {"4": "k4"}}, "bad_star_keys"
	)
	assert_gt(float(desc_db.errors.size()), 0.0, "invalid star key 4 rejected")
	desc_db.free()
	# self_damage_temp_gold 正例与负例。
	var jianfei: Dictionary = db.get_ability("pang_zi_jianfei")
	var good = _new_db()
	good._validate_self_damage_temp_gold_effects(jianfei, "good_real")
	assert_eq(good.errors.size(), 0, "real self_damage_temp_gold passes")
	good._validate_self_damage_temp_gold_effects({
		"type": "passive", "trigger": "on_turn_start",
		"effects": [{
			"type": "self_damage_temp_gold",
			"hp_cost_by_star": {1: 3, 2: 4, 3: 5},
			"gold_by_star": {1: 1, 2: 2, 3: 3},
		}],
	}, "int_keys")
	assert_eq(good.errors.size(), 0, "int keys accepted")
	good.free()
	var temp_effect: Dictionary = (jianfei.get("effects", []) as Array)[0]
	for case in [
		{"type": "active", "trigger": "on_turn_start", "effects": [temp_effect]},
		{"type": "passive", "trigger": "on_turn_end", "effects": [temp_effect]},
		{"type": "passive", "effects": [temp_effect]},
		{"type": "passive", "trigger": "on_turn_start", "effects": [temp_effect, temp_effect]},
		{"type": "passive", "trigger": "on_turn_start",
			"effects": [{"type": "self_damage_temp_gold",
				"hp_cost_by_star": {"1": 3, "2": 4}, "gold_by_star": {"1": 1, "2": 2, "3": 3}}]},
		{"type": "passive", "trigger": "on_turn_start",
			"effects": [{"type": "self_damage_temp_gold",
				"hp_cost_by_star": {"1": 3, "2": 4, "3": 5, "4": 6},
				"gold_by_star": {"1": 1, "2": 2, "3": 3}}]},
		{"type": "passive", "trigger": "on_turn_start",
			"effects": [{"type": "self_damage_temp_gold",
				"hp_cost_by_star": {"1": 0, "2": 4, "3": 5},
				"gold_by_star": {"1": 1, "2": 2, "3": 3}}]},
		{"type": "passive", "trigger": "on_turn_start",
			"effects": [{"type": "self_damage_temp_gold",
				"hp_cost_by_star": {"1": 3, "2": 4, "3": 5},
				"gold_by_star": {"1": 1, "2": 2, "3": 100}}]},
		{"type": "passive", "trigger": "on_turn_start",
			"effects": [{"type": "self_damage_temp_gold",
				"hp_cost_by_star": {"1": 3, "2": 4, "3": 5},
				"gold_by_star": {"1": 1, "2": 2, "3": 1.5}}]},
		{"type": "passive", "trigger": "on_turn_start",
			"effects": [{"type": "self_damage_temp_gold",
				"hp_cost_by_star": {"1": 3, "2": 4, "3": "5"},
				"gold_by_star": {"1": 1, "2": 2, "3": 3}}]},
		{"type": "passive", "trigger": "on_turn_start",
			"effects": [{"type": "self_damage_temp_gold",
				"hp_cost_by_star": {"1": 3, "2": 4, "3": 5},
				"gold_by_star": {"1": 1, "2": 2, "3": 3, 3: 3}}]},
	]:
		var bad = _new_db()
		bad._validate_self_damage_temp_gold_effects(case, "bad")
		assert_gt(float(bad.errors.size()), 0.0,
			"invalid self_damage_temp_gold rejected: %s" % str(case))
		bad.free()
	# hp_threshold_move 正例与负例。
	good = _new_db()
	good._validate_hp_threshold_move_effects(jianfei, "good_real")
	good._validate_hp_threshold_move_effects({
		"type": "passive",
		"effects": [{"type": "hp_threshold_move", "hp_percent": 100, "mov": 9}],
	}, "bounds")
	assert_eq(good.errors.size(), 0, "hp_threshold_move bounds accepted")
	good.free()
	for case in [
		{"type": "active", "effects": [{"type": "hp_threshold_move", "hp_percent": 50, "mov": 3}]},
		{"type": "passive", "effects": [
			{"type": "hp_threshold_move", "hp_percent": 50, "mov": 3},
			{"type": "hp_threshold_move", "hp_percent": 50, "mov": 3},
		]},
		{"type": "passive", "effects": [{"type": "hp_threshold_move", "hp_percent": 0, "mov": 3}]},
		{"type": "passive", "effects": [{"type": "hp_threshold_move", "hp_percent": 101, "mov": 3}]},
		{"type": "passive", "effects": [{"type": "hp_threshold_move", "hp_percent": 50.5, "mov": 3}]},
		{"type": "passive", "effects": [{"type": "hp_threshold_move", "hp_percent": 50, "mov": 0}]},
		{"type": "passive", "effects": [{"type": "hp_threshold_move", "hp_percent": 50, "mov": 10}]},
		{"type": "passive", "effects": [{"type": "hp_threshold_move", "hp_percent": 50, "mov": 3.5}]},
		{"type": "passive", "effects": [{"type": "hp_threshold_move", "hp_percent": 50}]},
		{"type": "passive", "effects": [{"type": "hp_threshold_move", "mov": 3}]},
	]:
		var bad = _new_db()
		bad._validate_hp_threshold_move_effects(case, "bad")
		assert_gt(float(bad.errors.size()), 0.0,
			"invalid hp_threshold_move rejected: %s" % str(case))
		bad.free()
	# heal_unit 正例与负例。
	var xubei: Dictionary = db.get_ability("nai_cha_mei_xubei")
	good = _new_db()
	good._validate_heal_unit_effects(xubei, "good_real")
	assert_eq(good.errors.size(), 0, "real heal_unit passes")
	var heal_effect: Dictionary = (xubei.get("effects", []) as Array)[0]
	var int_key_effect: Dictionary = heal_effect.duplicate(true)
	int_key_effect["heal_by_star"] = {1: 5, 2: 12, 3: 0}
	int_key_effect["hero_heal_by_star"] = {1: 0, 2: 2, 3: 5}
	int_key_effect["full_heal_by_star"] = {1: false, 2: false, 3: true}
	int_key_effect["allow_hero_by_star"] = {1: false, 2: true, 3: true}
	good._validate_heal_unit_effects({
		"type": "active", "gold_cost": 0, "action_cost": "none",
		"target": {"selector": "ally_board_any"},
		"effects": [int_key_effect],
	}, "int_keys_minimal_target")
	assert_eq(good.errors.size(), 0, "int keys / minimal target accepted")
	good.free()
	var bad_heal_cases: Array = [
		{"type": "passive"},
		{"action_cost": "action"},
		{"action_cost": "none", "gold_cost": 1},
		{"action_cost": "none", "gold_cost": 0.5},
		{"action_cost": "none", "gold_cost": 0, "target": {}},
		{"action_cost": "none", "gold_cost": 0, "target": "bad"},
		{"action_cost": "none", "gold_cost": 0, "target": {"selector": "enemy_non_hero"}},
		{"effects": [
			{"type": "heal_unit",
				"heal_by_star": {"1": 5, "2": 12, "3": 0},
				"hero_heal_by_star": {"1": 0, "2": 2, "3": 5},
				"full_heal_by_star": {"1": false, "2": false, "3": true},
				"allow_hero_by_star": {"1": false, "2": true, "3": true}},
		]},
		{"effects": [heal_effect, heal_effect]},
		{"effects": [{"type": "heal_unit", "once_per_turn": false,
			"heal_by_star": {"1": 5, "2": 12, "3": 0},
			"hero_heal_by_star": {"1": 0, "2": 2, "3": 5},
			"full_heal_by_star": {"1": false, "2": false, "3": true},
			"allow_hero_by_star": {"1": false, "2": true, "3": true}}]},
		{"effects": [{"type": "heal_unit", "once_per_turn": "yes",
			"heal_by_star": {"1": 5, "2": 12, "3": 0},
			"hero_heal_by_star": {"1": 0, "2": 2, "3": 5},
			"full_heal_by_star": {"1": false, "2": false, "3": true},
			"allow_hero_by_star": {"1": false, "2": true, "3": true}}]},
		{"effects": [{"type": "heal_unit", "once_per_turn": true,
			"heal_by_star": {"1": 5, "2": 12},
			"hero_heal_by_star": {"1": 0, "2": 2, "3": 5},
			"full_heal_by_star": {"1": false, "2": false, "3": true},
			"allow_hero_by_star": {"1": false, "2": true, "3": true}}]},
		{"effects": [{"type": "heal_unit", "once_per_turn": true,
			"heal_by_star": {"1": 5, "2": 12, "3": 1000},
			"hero_heal_by_star": {"1": 0, "2": 2, "3": 5},
			"full_heal_by_star": {"1": false, "2": false, "3": true},
			"allow_hero_by_star": {"1": false, "2": true, "3": true}}]},
		{"effects": [{"type": "heal_unit", "once_per_turn": true,
			"heal_by_star": {"1": 5, "2": 12, "3": 0},
			"hero_heal_by_star": {"1": 0, "2": 2, "3": -1},
			"full_heal_by_star": {"1": false, "2": false, "3": true},
			"allow_hero_by_star": {"1": false, "2": true, "3": true}}]},
		{"effects": [{"type": "heal_unit", "once_per_turn": true,
			"heal_by_star": {"1": 5, "2": 12, "3": 0},
			"hero_heal_by_star": {"1": 0, "2": 2, "3": 5},
			"full_heal_by_star": {"1": false, "2": "yes", "3": true},
			"allow_hero_by_star": {"1": false, "2": true, "3": true}}]},
		{"effects": [{"type": "heal_unit", "once_per_turn": true,
			"heal_by_star": {"1": 5, "2": 12, "3": 0},
			"hero_heal_by_star": {"1": 0, "2": 2, "3": 5},
			"full_heal_by_star": {"1": false, "2": false, "3": true},
			"allow_hero_by_star": {"1": false, "2": 1, "3": true}}]},
		{"effects": [{"type": "heal_unit", "once_per_turn": true,
			"heal_by_star": {"1": 5, "2": 12, "3": 0},
			"hero_heal_by_star": {"1": 0, "2": 2, "3": 5},
			"full_heal_by_star": {"1": false, "2": true},
			"allow_hero_by_star": {"1": false, "2": true, "3": true}}]},
		{"effects": [{"type": "heal_unit", "once_per_turn": true,
			"heal_by_star": {"1": 5, "2": 12, "3": 0},
			"hero_heal_by_star": {"1": 0, "2": 2, "3": 5},
			"full_heal_by_star": {"1": false, "2": false, "3": true},
			"allow_hero_by_star": {"1": false, "2": true, "3": true, "4": true}}]},
	]
	for patch in bad_heal_cases:
		var candidate: Dictionary = {
			"type": "active", "gold_cost": 0, "action_cost": "none",
			"target": {"selector": "ally_board_any"},
			"effects": [heal_effect],
		}
		candidate.merge(patch, true)
		var bad = _new_db()
		bad._validate_heal_unit_effects(candidate, "bad")
		assert_gt(float(bad.errors.size()), 0.0,
			"invalid heal_unit rejected: %s" % str(patch))
		bad.free()
	var missing_gold_candidate := {
		"type": "active", "action_cost": "none",
		"target": {"selector": "ally_board_any"}, "effects": [heal_effect],
	}
	var bad_missing_gold = _new_db()
	bad_missing_gold._validate_heal_unit_effects(missing_gold_candidate, "bad")
	assert_gt(float(bad_missing_gold.errors.size()), 0.0, "missing gold_cost rejected")
	bad_missing_gold.free()
	var missing_target_candidate := {
		"type": "active", "gold_cost": 0, "action_cost": "none",
		"effects": [heal_effect],
	}
	var bad_missing_target = _new_db()
	bad_missing_target._validate_heal_unit_effects(missing_target_candidate, "bad")
	assert_gt(float(bad_missing_target.errors.size()), 0.0, "missing target rejected")
	bad_missing_target.free()
	# 本地化键与描述可翻译。
	var previous_locale := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	assert_eq(str(TranslationServer.translate("piece.pang_zi.name")), "胖子", "pang_zi name")
	assert_eq(
		str(TranslationServer.translate("piece.nai_cha_mei.name")), "奶茶妹", "nai_cha_mei name"
	)
	assert_true(
		str(TranslationServer.translate("ability.nai_cha_mei_xubei.desc")).contains("5 点生命"),
		"xubei desc translates"
	)
	TranslationServer.set_locale(previous_locale)
	db.free()


func _pool_has(pool: Dictionary, piece_id: String) -> bool:
	for entry in pool.get("entries", []):
		if str((entry as Dictionary).get("piece_id", "")) == piece_id:
			return true
	return false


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


func test_fatian_ability_data_and_validation() -> void:
	var db = _new_db()
	var ok: bool = db.load_all()
	if not ok:
		for message in db.errors:
			fail(str(message))
	assert_true(ok, "ConfigDB.load_all() with fatian data")
	assert_true(db.abilities.has("monkey_enhance_fatiang"), "fatian ability missing")
	var fatian: Dictionary = db.abilities.get("monkey_enhance_fatiang", {})
	assert_false(bool(fatian.get("placeholder", false)), "placeholder removed")
	assert_eq(int(fatian.get("gold_cost", 0)), 3, "gold cost 3")
	assert_eq(str(fatian.get("action_cost", "")), "action", "action cost")
	var effects: Array = fatian.get("effects", [])
	assert_true(effects.size() >= 1, "fatian has effects")
	var effect: Dictionary = effects[0]
	assert_eq(str(effect.get("type", "")), "fatian_form", "effect type")
	assert_eq(int(effect.get("amplifier", 0)), 5, "amplifier 5")
	assert_eq(int(effect.get("footprint_radius", 0)), 1, "footprint radius 1")
	assert_eq(int(effect.get("attack_radius", 0)), 3, "attack radius 3")
	var cloud: Dictionary = db.abilities.get("monkey_somersault_cloud", {})
	var pools: Dictionary = cloud.get("enhancement_pools", {})
	var star3: Array = pools.get("3", [])
	assert_true(star3.has("monkey_enhance_fatiang"), "fatian in 3-star cloud pool")
	db.free()


func test_jingang_ability_data_and_validation() -> void:
	var db = _new_db()
	assert_true(db.load_all(), "ConfigDB loads jingang data")
	var ability: Dictionary = db.get_ability("monkey_enhance_jingang")
	assert_false(bool(ability.get("placeholder", false)), "jingang placeholder removed")
	assert_eq(str(ability.get("type", "")), "enhancement", "jingang is an enhancement")
	var effects: Array = ability.get("effects", [])
	assert_eq(effects.size(), 1, "jingang declares one effect")
	var effect: Dictionary = effects[0]
	assert_eq(str(effect.get("type", "")), "incoming_damage_halve", "generic halve effect")
	assert_eq(str(effect.get("rounding", "")), "ceil", "ceil rounding")
	assert_eq(int(effect.get("min", 0)), 1, "min 1")
	assert_eq(str(effect.get("status_seal", "")), "jin", "jin status seal")
	var pool3: Array = db.get_ability("monkey_somersault_cloud") \
		.get("enhancement_pools", {}).get("3", [])
	assert_true(pool3.has("monkey_enhance_jingang"), "jingang in 3-star cloud pool")
	assert_eq(pool3.size(), 4, "3-star pool has four slots after shenwai enhancement")
	assert_true(pool3.has("monkey_enhance_shenwaihuashen"), "shenwai in 3-star cloud pool")

	# 校验器拒绝非法 effect（不改真实数据）。
	var bad_rounding = _new_db()
	bad_rounding._validate_incoming_damage_halve_effects({
		"effects": [{"type": "incoming_damage_halve", "rounding": "floor", "min": 1}]
	}, "bad")
	assert_gt(bad_rounding.errors.size(), 0.0, "invalid rounding rejected")
	var bad_min = _new_db()
	bad_min._validate_incoming_damage_halve_effects({
		"effects": [{"type": "incoming_damage_halve", "rounding": "ceil", "min": 0}]
	}, "bad")
	assert_gt(bad_min.errors.size(), 0.0, "invalid min rejected")
	db.free()
	bad_rounding.free()
	bad_min.free()


func test_shenwai_clone_data_and_validation() -> void:
	var db = _new_db()
	assert_true(db.load_all(), "ConfigDB loads shenwai data")
	assert_true(db.pieces.has("monkey_king_clone"), "clone piece data exists")
	var clone: Dictionary = db.pieces.get("monkey_king_clone", {})
	assert_eq(int(clone.get("rarity", 0)), 1, "clone rarity 1")
	assert_true((clone.get("abilities", []) as Array).is_empty(), "clone has no abilities")
	assert_true((clone.get("traits", []) as Array).is_empty(), "clone has no traits")
	assert_eq(
		str(clone.get("visual", {}).get("motif", "")), "monkey", "clone reuses monkey art"
	)
	assert_true(bool(clone.get("flags", {}).get("summon_only", false)), "clone is summon-only")
	assert_true(bool(clone.get("flags", {}).get("sellable", false)), "clone is sellable")
	assert_eq(int(clone.get("sell_gold", -1)), 0, "clone sells for zero gold")
	assert_true(db.abilities.has("monkey_enhance_shenwaihuashen"), "shenwai ability exists")
	var ability: Dictionary = db.get_ability("monkey_enhance_shenwaihuashen")
	assert_false(bool(ability.get("placeholder", false)), "shenwai implemented")
	assert_eq(int(ability.get("gold_cost", 0)), 1, "1 gold")
	assert_eq(str(ability.get("action_cost", "")), "action", "consumes action")
	var effect: Dictionary = (ability.get("effects", []) as Array)[0]
	assert_eq(str(effect.get("type", "")), "shenwai_clones", "generic shenwai effect")
	assert_eq(int(effect.get("enemy_threshold", 0)), 5, "at least five enemies")
	assert_eq(int(effect.get("count_radius", 0)), 3, "count radius 3")
	assert_eq(int(effect.get("attack_radius", 0)), 2, "attack radius 2 (not count radius)")
	assert_eq(str(effect.get("summon_shape", "")), "front_band", "front-band summon shape")
	assert_eq(int(effect.get("summon_rows", 0)), 2, "two forward rows")
	assert_true(bool(effect.get("respect_board_cap", false)), "clones respect board cap")
	assert_eq(str(effect.get("entry_seq_order", "")), "front_to_back", "front-to-back entry seq")
	assert_eq(int(effect.get("max_clones", 0)), 4, "at most four clones")
	assert_eq(str(effect.get("clone_def_id", "")), "monkey_king_clone", "clone def id")

	# 棋子 sell_gold 可选，必须 >=0。
	var bad_piece = _new_db()
	bad_piece.load_all()
	bad_piece._validate_piece("bad_piece", {
		"name_key": "n", "faction": "zoo", "class": "warrior", "rarity": 1,
		"cost": 3, "abilities": ["basic_attack"], "stats": {"hp": 1, "atk": 1, "mov": 1, "rng": 1},
		"sell_gold": -1,
	})
	assert_gt(float(bad_piece.errors.size()), 0.0, "negative piece sell_gold rejected")
	bad_piece.free()

	# 校验器拒绝非法数字 / 布尔 / action_cost / clone_def_id。
	var bad = _new_db()
	bad._validate_shenwai_clone_effects({
		"action_cost": "none",
		"effects": [{
			"type": "shenwai_clones", "enemy_threshold": 0, "max_clones": -1,
			"rounding": "floor", "honor_taunt": "yes", "clone_def_id": "not_a_piece"
		}],
	}, "bad")
	assert_gt(float(bad.errors.size()), 4.0, "invalid shenwai data rejected")
	db.free()
	bad.free()
