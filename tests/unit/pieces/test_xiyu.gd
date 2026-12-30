extends "res://tests/test_case.gd"

## 犀玉（`xiyu`）数据 / 星级属性 / 技能 / 几何 / 三合 / 出售 / 本地化：
## - rarity 1（三合升星后 rarity 仍 1）/ cost 0 / sell_gold 1 / 不在商店池；
## - stats_by_star：1★ 7/2/2/1、2★ 14/4/2/1、3★ 28/8/2/1（mov 2 / rng 1 三档不变）；
## - attack_pattern any + rng 1 = 1C 8 邻格；move_pattern orthogonal + mov 2 = 2D 菱形 12 格；
## - 被动 xiyu_yurun：passive on_turn_end friendly_stat_buff max_hp 1/2/3、1C/1C/2C；
## - 可三合（不是 summon_only）、卖价 1 金、返池 0、稀有度 1 打英雄 1 点。

const MatchStateScript = preload("res://core/model/match_state.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const BoardStateScript = preload("res://core/model/board_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const StarRulesScript = preload("res://core/rules/star_rules.gd")
const MergeRulesScript = preload("res://core/rules/merge_rules.gd")
const DeploymentRulesScript = preload("res://core/rules/deployment_rules.gd")
const SellRulesScript = preload("res://core/rules/sell_rules.gd")
const TargetingRulesScript = preload("res://core/rules/targeting_rules.gd")
const MovementRulesScript = preload("res://core/rules/movement_rules.gd")
const AttackRulesScript = preload("res://core/rules/attack_rules.gd")
const HpAuraRulesScript = preload("res://core/rules/hp_aura_rules.gd")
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


func _pool_has(pool: Dictionary, piece_id: String) -> bool:
	for entry in pool.get("entries", []):
		if str((entry as Dictionary).get("piece_id", "")) == piece_id:
			return true
	return false


func test_xiyu_data_matches_spec() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var piece: Dictionary = db.get_piece("xiyu")
	assert_false(piece.is_empty(), "xiyu piece data exists")
	assert_eq(int(piece.get("schema_version", 0)), 3, "schema_version 3")
	assert_eq(str(piece.get("name_key", "")), "piece.xiyu.name", "name key")
	assert_eq(str(piece.get("description_key", "")), "piece.xiyu.desc", "desc key")
	assert_eq(str(piece.get("faction", "")), "juan_wang", "faction")
	assert_eq(str(piece.get("class", "")), "all-around", "class")
	assert_eq(int(piece.get("rarity", 0)), 1, "rarity 1")
	assert_eq(int(piece.get("cost", 0)), 0, "cost 0 (not shop-bought)")
	assert_eq(int(piece.get("sell_gold", -1)), 1, "sell_gold 1")
	var stats: Dictionary = piece.get("stats", {})
	assert_eq(int(stats.get("hp", 0)), 7, "1★ hp 7")
	assert_eq(int(stats.get("atk", 0)), 2, "1★ atk 2")
	assert_eq(int(stats.get("mov", 0)), 2, "1★ mov 2")
	assert_eq(int(stats.get("rng", 0)), 1, "1★ rng 1")
	var by_star: Dictionary = piece.get("stats_by_star", {})
	var expected := [
		{"hp": 7, "atk": 2, "mov": 2, "rng": 1},
		{"hp": 14, "atk": 4, "mov": 2, "rng": 1},
		{"hp": 28, "atk": 8, "mov": 2, "rng": 1},
	]
	for index in 3:
		var entry: Dictionary = by_star.get(str(index + 1), {})
		for key in ["hp", "atk", "mov", "rng"]:
			assert_eq(
				int(entry.get(key, -1)), expected[index][key],
				"%d★ %s" % [index + 1, key]
			)
	var tags: Array = piece.get("tags", [])
	assert_true(tags.has("melee") and tags.has("rhino") and tags.has("jade"),
		"tags melee/rhino/jade")
	assert_eq((piece.get("traits", []) as Array).size(), 0, "no traits")
	var abilities: Array = piece.get("abilities", [])
	assert_true(abilities.has("basic_attack"), "basic_attack")
	assert_true(abilities.has("xiyu_yurun"), "xiyu_yurun")
	assert_eq(str(piece.get("attack_pattern", "")), "any", "attack_pattern any")
	assert_eq(str(piece.get("move_pattern", "")), "orthogonal", "move_pattern orthogonal")
	assert_eq(str(piece.get("ai_role", "")), "frontline", "ai_role frontline")
	var visual: Dictionary = piece.get("visual", {})
	assert_eq(str(visual.get("motif", "")), "rhino_jade", "motif rhino_jade")
	assert_eq(str(visual.get("theme", "")), "jade", "theme jade")
	var flags: Dictionary = piece.get("flags", {})
	assert_false(bool(flags.get("unique", true)), "not unique")
	assert_true(bool(flags.get("copyable", false)), "copyable")
	assert_false(bool(flags.get("shop_eligible", true)), "not shop eligible")
	assert_true(bool(flags.get("sellable", false)), "sellable")
	assert_true(bool(flags.get("benchable", false)), "benchable")
	assert_false(bool(flags.get("summon_only", false)), "NOT summon_only (can merge)")
	var ability: Dictionary = db.get_ability("xiyu_yurun")
	assert_eq(str(ability.get("type", "")), "passive", "ability passive")
	assert_eq(str(ability.get("trigger", "")), "on_turn_end", "trigger on_turn_end")
	assert_false(ability.has("condition"), "no condition")
	assert_true(HpAuraRulesScript.is_hp_aura_passive(ability), "friendly_stat_buff passive")
	var effect: Dictionary = HpAuraRulesScript.effect_for(ability)
	assert_eq(str(effect.get("stat", "")), "max_hp", "stat max_hp")
	assert_eq(str(effect.get("pattern", "")), "chebyshev", "pattern chebyshev")
	assert_eq(str(effect.get("target", "")), "friendly_normal", "target friendly_normal")
	assert_true(bool(effect.get("exclude_self", false)), "exclude self")
	var amounts: Dictionary = effect.get("amount_by_star", {})
	var radii: Dictionary = effect.get("radius_by_star", {})
	for star in [1, 2, 3]:
		assert_eq(int(amounts.get(str(star), 0)), star, "amount %d★" % star)
		assert_eq(int(radii.get(str(star), 0)), 1 if star < 3 else 2, "radius %d★" % star)
	assert_eq(str(ability.get("visual", {}).get("skill", "")), "yurun", "visual skill yurun")
	assert_eq(db.errors.size(), 0, "no config errors")
	db.free()


func test_xiyu_star_stats_and_geometry() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var piece: Dictionary = db.get_piece("xiyu")
	var expected := [[7, 2, 2, 1], [14, 4, 2, 1], [28, 8, 2, 1]]
	for index in 3:
		var star: int = index + 1
		var base: Dictionary = StarRulesScript.base_stats_for(piece, star, STAR_SCALING)
		assert_eq(int(base.get("hp", 0)), expected[index][0], "%d★ base hp" % star)
		assert_eq(int(base.get("atk", 0)), expected[index][1], "%d★ base atk" % star)
		assert_eq(int(base.get("mov", -1)), expected[index][2], "%d★ base mov" % star)
		assert_eq(int(base.get("rng", -1)), expected[index][3], "%d★ base rng" % star)
		var unit = BattleUnitScript.new()
		unit.setup_from_data("u_xiyu_%d" % star, "xiyu", piece, "player", Vector2i(3, 3), star)
		StarRulesScript.apply_to_unit(unit, piece, STAR_SCALING)
		assert_eq(unit.max_hp, expected[index][0], "%d★ hp" % star)
		assert_eq(unit.atk, expected[index][1], "%d★ atk" % star)
		assert_eq(unit.mov, expected[index][2], "%d★ mov unchanged" % star)
		assert_eq(unit.rng, expected[index][3], "%d★ rng unchanged" % star)
		assert_eq(unit.rarity, 1, "%d★ rarity stays 1" % star)
		# 攻击 1C 切比雪夫 1 = 8 邻格。
		var cells: Array = TargetingRulesScript.attack_cells(unit)
		assert_eq(cells.size(), 8, "%d★ attack 1C = 8 cells" % star)
		assert_true(cells.has(Vector2i(4, 4)), "1C includes diagonal")
		assert_false(cells.has(Vector2i(5, 3)), "1C excludes distance 2")
		# 移动 2D 曼哈顿 BFS 2 步 = 12 格（菱形）。
		var board = BoardStateScript.new()
		board.setup(8, 8)
		board.place(unit.battle_unit_id, Vector2i(3, 3))
		var reachable: Dictionary = MovementRulesScript.reachable_cells(board, unit)
		assert_eq(reachable.size(), 12, "%d★ move 2D = 12 cells" % star)
		assert_true(reachable.has(Vector2i(5, 3)), "2D includes (dx=2,dy=0)")
		assert_true(reachable.has(Vector2i(4, 4)), "2D includes (dx=1,dy=1)")
		assert_false(reachable.has(Vector2i(5, 5)), "2D excludes (dx=2,dy=2)")
		assert_false(reachable.has(Vector2i(6, 3)), "2D excludes (dx=3,dy=0)")
	db.free()


func test_xiyu_merge_sell_hero_damage_and_localization() -> void:
	var db = ConfigScript.new()
	assert_true(db.load_all(), "ConfigDB loads")
	var pieces: Dictionary = db.pieces
	assert_false(_pool_has(db.shop_pools.get("standard_pool", {}), "xiyu"),
		"xiyu NOT in standard_pool")
	# 3×1★ -> 2★。
	var state = _state()
	var player = state.get_player("player")
	player.ensure_bench()
	for index in 3:
		player.set_bench_piece(index, "xiyu", 1)
	var merged: Dictionary = MergeRulesScript.try_merge(state, "player", "xiyu", 1, pieces)
	assert_true(bool(merged.get("ok", false)), "1★ -> 2★ merge ok")
	var bench_index := int(((merged.get("merges", []) as Array)[0] as Dictionary).get("index", -1))
	assert_eq(player.bench_piece(bench_index), "xiyu", "merged 2★ xiyu on bench")
	assert_eq(player.bench_star(bench_index), 2, "merged star 2")
	var deployed: Dictionary = DeploymentRulesScript.deploy_from_bench(
		state, "player", bench_index, Vector2i(1, 6), pieces
	)
	assert_true(bool(deployed.get("ok", false)), "deploy 2★ ok")
	var two = state.find_unit(str(deployed.get("unit_id", "")))
	assert_true(two != null, "2★ xiyu on board")
	if two != null:
		assert_eq(two.max_hp, 14, "2★ hp 14")
		assert_eq(two.atk, 4, "2★ atk 4")
		assert_eq(two.mov, 2, "2★ mov 2")
		assert_eq(two.rng, 1, "2★ rng 1")
		assert_eq(two.rarity, 1, "2★ rarity stays 1")
	# 3×2★ -> 3★。
	var state3 = _state()
	var player3 = state3.get_player("player")
	player3.ensure_bench()
	for index in 3:
		player3.set_bench_piece(index, "xiyu", 2)
	var merged3: Dictionary = MergeRulesScript.try_merge(state3, "player", "xiyu", 2, pieces)
	assert_true(bool(merged3.get("ok", false)), "2★ -> 3★ merge ok")
	var idx3 := int(((merged3.get("merges", []) as Array)[0] as Dictionary).get("index", -1))
	assert_eq(player3.bench_star(idx3), 3, "merged star 3")
	var deployed3: Dictionary = DeploymentRulesScript.deploy_from_bench(
		state3, "player", idx3, Vector2i(1, 6), pieces
	)
	var three = state3.find_unit(str(deployed3.get("unit_id", "")))
	assert_true(three != null, "3★ xiyu on board")
	if three != null:
		assert_eq(three.max_hp, 28, "3★ hp 28")
		assert_eq(three.atk, 8, "3★ atk 8")
		assert_eq(three.mov, 2, "3★ mov 2")
		assert_eq(three.rng, 1, "3★ rng 1")
		assert_eq(three.rarity, 1, "3★ rarity stays 1")
	# 卖价 1 金、返池 0（不在池中）。
	var sell_state = _state()
	var sell_player = sell_state.get_player("player")
	var sell_piece: Dictionary = db.get_piece("xiyu")
	var sell_unit = BattleUnitScript.new()
	sell_unit.setup_from_data("p_sell_xiyu", "xiyu", sell_piece, "player", Vector2i(1, 6), 1)
	StarRulesScript.apply_to_unit(sell_unit, sell_piece, STAR_SCALING)
	sell_player.add_unit(sell_unit)
	assert_true(sell_state.board.place("p_sell_xiyu", Vector2i(1, 6)), "place xiyu for sale")
	var before_gold := int(sell_player.gold)
	var sold: Dictionary = SellRulesScript.sell_unit(sell_state, "player", "p_sell_xiyu", pieces, 0)
	assert_true(bool(sold.get("ok", false)), "sell xiyu ok")
	assert_eq(int(sold.get("gold", 0)), 1, "sell gold 1")
	assert_eq(int(sold.get("returned", -1)), 0, "returns 0 copies (not in pool)")
	assert_eq(int(sell_player.gold), before_gold + 1, "player gold +1")
	# 稀有度 1 打英雄 1 点。
	var dmg_state = _state()
	var dmg_unit = BattleUnitScript.new()
	dmg_unit.setup_from_data("p_xiyu", "xiyu", sell_piece, "player", Vector2i(4, 1), 1)
	StarRulesScript.apply_to_unit(dmg_unit, sell_piece, STAR_SCALING)
	dmg_unit.entry_seq = dmg_state.next_entry_seq()
	dmg_state.get_player("player").add_unit(dmg_unit)
	assert_true(dmg_state.board.place("p_xiyu", Vector2i(4, 1)), "place xiyu")
	assert_eq(
		AttackRulesScript.damage_for(dmg_state, dmg_unit, dmg_state.get_hero("enemy")),
		1, "xiyu -> hero damage equals rarity 1"
	)
	# 本地化。
	var file := FileAccess.open("res://data/localization/zh_CN.csv", FileAccess.READ)
	assert_true(file != null, "open localization csv")
	if file != null:
		var text := file.get_as_text()
		file.close()
		for key in [
			"piece.xiyu.name", "piece.xiyu.desc",
			"ability.xiyu_yurun.name", "ability.xiyu_yurun.desc",
		]:
			assert_true(text.contains(key + ","), "csv has %s" % key)
	var previous_locale := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	assert_eq(str(TranslationServer.translate("piece.xiyu.name")), "犀玉", "piece name")
	var piece_desc := str(TranslationServer.translate("piece.xiyu.desc"))
	assert_true(piece_desc.contains("犀玉"), "piece desc uses correct name 犀玉")
	assert_false(piece_desc.contains("玉犀"), "piece desc typo 玉犀 removed")
	assert_eq(
		str(TranslationServer.translate("ability.xiyu_yurun.name")), "玉润",
		"ability name"
	)
	var desc := str(TranslationServer.translate("ability.xiyu_yurun.desc"))
	assert_true(desc.contains("1C") and desc.contains("2C"), "desc mentions radii")
	TranslationServer.set_locale(previous_locale)
	db.free()
