extends TestCase

## 卵神 `luan_shen` 表现层（纯表现，不加载主场景）：
## - 两被动的数据驱动识别（coin_flip_damage_modifier）+ 行短标「被动 · 抛硬币」；
## - 技能栏两行不可点击被动行（无价签、无「未接入」、悬停有名字与描述、点击/长按不释放）；
## - 介绍框棋盘单位 passive_line 列出两被动（以石击卵？→ 以卵击石？），备战席/商店不显示；
## - 被动常驻，不因召唤失调/行动置灰或消失（表现只读，不判规则）。

const Helper := preload("res://scripts/ui/coin_flip_skill_helper.gd")
const Builder := preload("res://scripts/ui/piece_info_builder.gd")
const SkillEntries := preload("res://scripts/main_skill_entries.gd")
const HeroSkillMenu := preload("res://scripts/ui/hero_skill_menu.gd")
const HeroSkillRow := preload("res://scripts/ui/hero_skill_row.gd")
const MatchStateScript := preload("res://core/model/match_state.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")

const OUT_ID := "luan_shen_yishi_jiluan"
const IN_ID := "luan_shen_yiluan_jishi"


func _json(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


func _piece() -> Dictionary:
	return _json("res://data/pieces/juan_wang/luan_shen.json")


class FakeConfig:
	var abilities: Dictionary = {}

	func get_ability(id: String) -> Dictionary:
		return abilities.get(id, {})


class FakeHost extends RefCounted:
	var state = null
	var config = null
	var _board = null

	func get_node_or_null(path: String):
		if path == "/root/ConfigDB":
			return config
		return null

	func _current_match_state():
		return state

	func _piece_display_name(piece: Dictionary, fallback_id: String) -> String:
		var key := str(piece.get("name_key", "")) if typeof(piece) == TYPE_DICTIONARY else ""
		if key != "":
			var translated := str(TranslationServer.translate(key))
			if translated != "" and translated != key:
				return translated
		return fallback_id


class FakeUnit extends RefCounted:
	var abilities: Array = []
	var enhancements: Array = []


func _config():
	var config = load("res://autoload/config_db.gd").new()
	assert_true(config.load_all(), "ConfigDB loads")
	return config


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"attack_pattern": "any",
		"move_pattern": "any",
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


func _state():
	var state = MatchStateScript.new()
	var ok: bool = state.setup(
		{
			"first_side": "player",
			"max_rounds": 30,
			"heroes": {"player": "h_p", "enemy": "h_e"},
			"star_scaling": {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]},
		},
		{"h_p": _hero_def(), "h_e": _hero_def()},
		{
			"cols": 8,
			"rows": 8,
			"deployment": {
				"player": {"rows": [6, 7]},
				"enemy": {"rows": [0, 1]},
			},
			"hero_start": {
				"player": {"col": 0, "row": 7},
				"enemy": {"col": 7, "row": 0},
			},
		}
	)
	assert_true(ok, "state setup")
	MatchFlowScript.start_match(state)
	state.get_player("player").gold = 100
	state.get_player("enemy").gold = 100
	return state


func _place_piece(state, config, unit_id: String, piece_id: String, side: String, pos: Vector2i):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, piece_id, config.get_piece(piece_id), side, pos, 1)
	unit.entry_seq = state.next_entry_seq()
	assert_true(state.board.place(unit_id, pos), "place %s" % unit_id)
	state.get_player(side).add_unit(unit)
	return unit


func test_data_declares_two_coin_flip_passives() -> void:
	var piece := _piece()
	assert_false(piece.is_empty(), "luan_shen data is readable")
	assert_eq(str(piece.get("visual", {}).get("motif", "")), "egg_stone", "dedicated motif")
	assert_eq(str(piece.get("faction", "")), "juan_wang", "same faction as huge_root")
	var abilities: Array = piece.get("abilities", [])
	assert_true(abilities.has(OUT_ID), "out passive declared")
	assert_true(abilities.has(IN_ID), "in passive declared")
	assert_true(
		abilities.find(OUT_ID) < abilities.find(IN_ID),
		"out passive declared before in passive (passive_line order)"
	)


func test_both_passives_detected_from_data() -> void:
	var out := _json("res://data/abilities/luan_shen_yishi_jiluan.json")
	var inside := _json("res://data/abilities/luan_shen_yiluan_jishi.json")
	assert_true(Helper.is_coin_flip_passive(out), "以石击卵？ is a coin-flip passive")
	assert_true(Helper.is_coin_flip_passive(inside), "以卵击石？ is a coin-flip passive")
	assert_eq(Helper.detail_for(out), "被动 · 抛硬币", "short label on skill row")
	assert_eq(Helper.detail_for(inside), "被动 · 抛硬币", "same short label for both passives")
	assert_false(
		Helper.is_coin_flip_passive({"effects": [{"type": "action_quota"}]}),
		"unrelated passive not detected"
	)
	assert_false(Helper.is_coin_flip_passive({}), "empty ability not detected")
	assert_eq(Helper.desc_for({}), "", "missing description_key yields empty desc")


func test_info_passive_line_lists_both_passives_in_order() -> void:
	var config := FakeConfig.new()
	config.abilities[OUT_ID] = {
		"name_key": "", "description_key": "", "effects": [{"type": "coin_flip_damage_modifier"}],
	}
	config.abilities[IN_ID] = {
		"name_key": "", "description_key": "", "effects": [{"type": "coin_flip_damage_modifier"}],
	}
	config.abilities["basic_attack"] = {"effects": [{"type": "basic_attack"}]}
	var line := Builder.coin_flip_line_for_ids(
		config, ["basic_attack", OUT_ID, IN_ID]
	)
	assert_true(line.find(OUT_ID) >= 0, "out passive in passive_line")
	assert_true(line.find(IN_ID) >= 0, "in passive in passive_line")
	assert_true(line.find(OUT_ID) < line.find(IN_ID), "out passive listed before in passive")
	assert_false(line.find("basic_attack") >= 0, "basic attack not listed as passive")
	assert_eq(Builder.coin_flip_line_for_ids(config, []), "", "no passive -> empty line")
	var unit := FakeUnit.new()
	unit.abilities = ["basic_attack", OUT_ID, IN_ID]
	assert_eq(Builder.coin_flip_line_for(config, unit), line, "unit line matches ids line")


func test_board_unit_passive_line_uses_localized_names_and_desc() -> void:
	var previous_locale := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	var config = _config()
	var state = _state()
	var luan = _place_piece(state, config, "p_luan", "luan_shen", "player", Vector2i(3, 5))
	var info: Dictionary = Builder.for_unit(config, luan)
	var line := str(info.get("passive_line", ""))
	assert_true(line.contains("以石击卵？"), "out passive localized name in passive_line, got '%s'" % line)
	assert_true(line.contains("以卵击石？"), "in passive localized name in passive_line")
	assert_true(
		line.find("以石击卵？") < line.find("以卵击石？"),
		"out passive before in passive"
	)
	assert_true(line.contains("稀有度"), "out passive description text included")
	assert_true(line.contains("掷硬币"), "description text comes from zh_CN")
	var flat: Dictionary = Builder.for_bench(config, "luan_shen", 1, {}, {})
	assert_eq(str(flat.get("passive_line", "")), "", "bench passive_line stays hidden")
	var shop: Dictionary = Builder.for_shop(config, "luan_shen", 1, {})
	assert_eq(str(shop.get("passive_line", "")), "", "shop passive_line stays hidden")
	# 无抛硬币被动的棋子回归：passive_line 为空。
	var blade = _place_piece(state, config, "p_blade", "ink_blade", "player", Vector2i(1, 5))
	assert_eq(str(Builder.for_unit(config, blade).get("passive_line", "")), "",
		"non-coin-flip unit has empty passive_line")
	config.free()
	TranslationServer.set_locale(previous_locale)


func test_skill_entries_two_passive_rows_always_shown() -> void:
	var previous_locale := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	var config = _config()
	var state = _state()
	var luan = _place_piece(state, config, "p_luan", "luan_shen", "player", Vector2i(3, 5))
	var host := FakeHost.new()
	host.state = state
	host.config = config
	var entries = SkillEntries.new()
	entries.setup(host)
	var list: Array = entries.piece_skill_entries(luan)
	assert_eq(list.size(), 2, "exactly two passive rows (no active skill row)")
	var out_entry: Dictionary = list[0]
	var in_entry: Dictionary = list[1]
	assert_eq(str(out_entry.get("id", "")), OUT_ID, "out passive row first")
	assert_eq(str(in_entry.get("id", "")), IN_ID, "in passive row second")
	for entry in [out_entry, in_entry]:
		assert_eq(str(entry.get("kind", "")), "passive", "passive kind")
		assert_true(bool(entry.get("passive", false)), "passive flag")
		assert_false(bool(entry.get("available", true)), "passive row is never castable")
		assert_eq(int(entry.get("cost", -1)), 0, "passive row costs 0")
		assert_eq(str(entry.get("detail", "")), "被动 · 抛硬币", "short label")
		assert_false(str(entry.get("desc", "")).contains("未接入"), "never says 未接入")
		assert_true(str(entry.get("desc", "")).length() > 0, "hover description present")
	assert_eq(str(out_entry.get("name", "")), "以石击卵？", "out passive localized name")
	assert_eq(str(in_entry.get("name", "")), "以卵击石？", "in passive localized name")
	assert_true(str(out_entry.get("desc", "")).contains("×3"), "out desc mentions ×3")
	assert_true(str(in_entry.get("desc", "")).contains("掷硬币"), "in desc from zh_CN")
	# 召唤失调 / 已行动：被动行照旧（不置灰、不消失、仍无「未接入」）。
	luan.summoned_this_turn = true
	list = entries.piece_skill_entries(luan)
	assert_eq(list.size(), 2, "passive rows persist while summoning sick")
	assert_eq(str(list[0].get("detail", "")), "被动 · 抛硬币", "detail unaffected by sick")
	luan.summoned_this_turn = false
	luan.mark_acted()
	list = entries.piece_skill_entries(luan)
	assert_eq(list.size(), 2, "passive rows persist after acting")
	assert_false(bool(list[0].get("available", true)), "still not castable after acting")
	# 无被动棋子回归：墨刀客没有被动行。
	var blade = _place_piece(state, config, "p_blade", "ink_blade", "player", Vector2i(1, 5))
	assert_true(entries.piece_skill_entries(blade).is_empty(), "ink_blade has no skill rows")
	config.free()
	TranslationServer.set_locale(previous_locale)


func test_passive_skill_rows_are_non_clickable_and_unpriced() -> void:
	var menu = HeroSkillMenu.new()
	menu.setup(SystemFont.new())
	var chosen := [0]
	var held := [0]
	menu.skill_chosen.connect(func(_id: String) -> void: chosen[0] += 1)
	menu.skill_held.connect(func(_id: String) -> void: held[0] += 1)
	var skills := [
		{
			"id": OUT_ID, "name": "以石击卵？", "cost": 0, "desc": "被动描述 A",
			"detail": "被动 · 抛硬币", "kind": "passive", "passive": true, "available": false,
		},
		{
			"id": IN_ID, "name": "以卵击石？", "cost": 0, "desc": "被动描述 B",
			"detail": "被动 · 抛硬币", "kind": "passive", "passive": true, "available": false,
		},
	]
	menu.show_for(Rect2(100, 100, 80, 80), "卵神", skills, 100, true, Vector2(1600, 1000), 1.0)
	assert_true(menu.is_showing(), "menu shows passive rows")
	assert_eq(menu.skill_button_count(), 2, "two passive rows")
	for i in 2:
		var row = menu._rows[i]
		assert_true(bool(row.passive), "row knows it is passive")
		assert_false(row._cost_view.visible, "passive row hides the gold price tag")
		assert_eq(row.mouse_default_cursor_shape, Control.CURSOR_ARROW,
			"passive row uses arrow cursor")
		assert_eq(row._name_label.get_theme_color("font_color"), HeroSkillRow.IVORY,
			"passive row stays bright")
		menu.press_skill(i)
		menu.hold_skill(i)
	assert_eq(chosen[0], 0, "pressing passive rows never emits skill_chosen")
	assert_eq(held[0], 0, "holding passive rows never emits skill_held")
	var row0 = menu._rows[0]
	row0.mouse_entered.emit()
	assert_true(menu._desc_tooltip.is_tip_showing(), "hovering passive row shows description")
	assert_eq(menu._desc_tooltip.tip_title(), "以石击卵？", "passive tooltip carries name")
	assert_true(menu._desc_tooltip.tip_text().contains("被动描述 A"),
		"passive tooltip carries description")
	menu.hide_menu(false)
	menu.free()
