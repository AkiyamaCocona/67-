extends TestCase

## 肾王（shen_wang）表现层单测（不加载主场景）：
## - kidney 徽记：数据 motif / 模块加载 / 豆形轮廓几何（右侧肾门凹陷、不出令牌）/ 外部 4 图已入库（token_bg #f5f1e6、矢量回退保留）；
## - 技能栏被动行「补肾」（不可点 / 无价签 / 无「未接入」/ 短标「被动 · 回合结束」/ 名称与描述本地化）；
## - 介绍框 skill_title=「补肾」+ 描述非空（不重复写 passive_line）；
## - 七十二变复制体形态（猴哥变身成肾王）：技能栏仍显示「补肾」被动行、不出现「未接入」；
## - 金币牌上限：main_state_sync.sync_gold 按 player.gold_cap_bonus 计入（100 → 101，总封顶 999）；
## - 被动助手 fallback / 非被动不误识别。

const Emblems := preload("res://scripts/art/piece_emblems.gd")
const Kidney := preload("res://scripts/art/piece_emblem_kidney.gd")
const PieceArtAssets := preload("res://scripts/art/piece_art_assets.gd")
const SkillEntries := preload("res://scripts/main_skill_entries.gd")
const GoldCapHelper := preload("res://scripts/ui/gold_cap_skill_helper.gd")
const GoldCapBonusRulesScript := preload("res://core/rules/gold_cap_bonus_rules.gd")
const EconomyRulesScript := preload("res://core/rules/economy_rules.gd")
const EnhancementRulesScript := preload("res://core/rules/enhancement_rules.gd")
const QishierRulesScript := preload("res://core/rules/qishier_rules.gd")
const PieceInfoBuilder := preload("res://scripts/ui/piece_info_builder.gd")
const StateSync := preload("res://scripts/main_state_sync.gd")
const GoldPurseLayout := preload("res://scripts/shop/gold_purse_layout.gd")
const MatchStateScript := preload("res://core/model/match_state.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")

const ABILITY_ID := "shen_wang_gold_cap"
const QISHIER_ID := "monkey_enhance_qishier"
const CASTER_CELL := Vector2i(1, 5)


class FakeMain extends RefCounted:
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


class FakePurse extends RefCounted:
	var current := -1
	var cap := -1

	func set_gold(value: int, limit: int) -> void:
		current = value
		cap = limit


class FakeDirector extends RefCounted:
	var state = null


class FakeFlow extends RefCounted:
	var director = null


class FakeSyncMain extends RefCounted:
	var _gold_purse = null
	var _local_turn_flow = null
	var _online_turn_flow = null
	var _online := false
	var _net = null
	var _economy: Dictionary = {}


func _json(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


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
	state.get_player("player").ensure_bench()
	state.get_player("enemy").ensure_bench()
	return state


func _add_unit(
	state, config, unit_id: String, star := 1, side := "player", cell := CASTER_CELL
):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(
		unit_id, "shen_wang", config.get_piece("shen_wang"), side, cell, star
	)
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.has_acted_this_turn = false
	unit.entry_seq = state.next_entry_seq()
	assert_true(state.board.place(unit_id, cell), "place %s" % unit_id)
	state.get_player(side).add_unit(unit)
	return unit


func _add_monkey(state, config, unit_id: String, cell: Vector2i):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(
		unit_id, "monkey_king", config.get_piece("monkey_king"), "player", cell, 1
	)
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.has_acted_this_turn = false
	unit.entry_seq = state.next_entry_seq()
	unit.set_enhancements([QISHIER_ID])
	EnhancementRulesScript.apply_traits(unit, unit.enhancements, config.abilities)
	assert_true(state.board.place(unit_id, cell), "place %s" % unit_id)
	state.get_player("player").add_unit(unit)
	return unit


func _entries_for(state, config, unit) -> Array:
	var fake := FakeMain.new()
	fake.state = state
	fake.config = config
	var entries = SkillEntries.new()
	entries.setup(fake)
	return entries.piece_skill_entries(unit)


func _find_entry(entries: Array, entry_id: String) -> Dictionary:
	for entry in entries:
		if typeof(entry) == TYPE_DICTIONARY and str(entry.get("id", "")) == entry_id:
			return entry
	return {}


# --- kidney emblem ----------------------------------------------------------

func test_shen_wang_data_uses_kidney_motif_with_external_art() -> void:
	var piece := _json("res://data/pieces/juan_wang/shen_wang.json")
	assert_false(piece.is_empty(), "shen_wang data readable")
	assert_eq(str(piece.get("visual", {}).get("motif", "")), "kidney", "motif is kidney")
	assert_eq(str(piece.get("visual", {}).get("theme", "")), "earth", "theme is earth")
	assert_eq(Emblems.motif_for(piece), "kidney", "dispatcher resolves kidney")
	var script = load("res://scripts/art/piece_emblem_kidney.gd")
	assert_true(script != null, "kidney emblem module loads")
	assert_true((script as Script).can_instantiate(), "kidney emblem instantiates")
	var has_draw := false
	for method in (script as Script).get_script_method_list():
		if str(method.get("name", "")) == "draw":
			has_draw = true
	assert_true(has_draw, "kidney emblem exposes draw(canvas, center, r, pal)")
	PieceArtAssets.clear_cache()
	assert_eq(
		PieceArtAssets.missing_slots(piece), [],
		"shen_wang external 4-slot art is installed"
	)
	assert_eq(
		PieceArtAssets.missing_report({"shen_wang": piece}), [],
		"shen_wang is omitted from the missing-art report"
	)
	assert_true(PieceArtAssets.token_texture(piece) != null, "token.png loads")
	assert_true(PieceArtAssets.shop_head_texture(piece) != null, "head.png loads")
	assert_true(PieceArtAssets.shop_bg_texture(piece) != null, "shop_bg.png loads")
	var full := PieceArtAssets.full_texture(piece)
	assert_true(full != null, "full.png loads")
	assert_true(
		PieceArtAssets.showcase_texture(piece) == full,
		"intro box prefers dedicated full.png"
	)
	assert_eq(
		PieceArtAssets.token_bg_color(piece, Color("#3f493f")),
		Color("#f5f1e6"),
		"shen_wang uses warm paper token background"
	)


func test_kidney_emblem_geometry_stays_within_the_token() -> void:
	var r := 48.0
	var body := Kidney.body_points(Vector2.ZERO, r)
	assert_eq(body.size(), Kidney.BODY_SAMPLES, "kidney outline point count")
	var max_radius := 0.0
	var min_radius := 9999.0
	for point in body:
		var dist := (point as Vector2).length()
		max_radius = maxf(max_radius, dist)
		min_radius = minf(min_radius, dist)
	assert_gt(max_radius, r * 0.80, "bean silhouette is large enough to read")
	assert_le(max_radius, r * 1.06, "bean silhouette stays inside the emblem footprint")
	assert_lt(min_radius, r * 0.60, "right-side renal notch indents the bean")
	assert_gt(Kidney.COIN_CENTER.length() + Kidney.COIN_RADIUS, 0.90, "coin is readable")
	assert_le(Kidney.COIN_CENTER.length() + Kidney.COIN_RADIUS, 1.0, "coin stays inside the token")
	assert_almost_eq(Kidney._rotate(Vector2(1, 0), 0.0).x, 1.0, 0.0001, "rotate zero is identity")


# --- skill row / intro box / helper -----------------------------------------

func test_shen_wang_skill_row_is_a_passive_entry() -> void:
	var previous := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	var config = _config()
	var state = _state()
	var unit = _add_unit(state, config, "u_shen_1")
	var entries: Array = _entries_for(state, config, unit)
	assert_eq(entries.size(), 1, "shen_wang exposes only the passive row (basic_attack hidden)")
	var entry: Dictionary = entries[0]
	assert_eq(str(entry.get("id", "")), ABILITY_ID, "passive row id")
	assert_eq(str(entry.get("name", "")), "补肾", "passive row name from zh_CN")
	assert_eq(int(entry.get("cost", -1)), 0, "passive costs no gold")
	assert_eq(str(entry.get("kind", "")), "passive", "kind passive")
	assert_true(bool(entry.get("passive", false)), "passive flag true")
	assert_false(bool(entry.get("available", true)), "passive is non-clickable")
	assert_eq(str(entry.get("detail", "")), GoldCapHelper.DETAIL_TEXT, "passive short detail")
	var desc := str(entry.get("desc", ""))
	assert_true(desc.contains("6") and desc.contains("18"), "passive desc carries thresholds")
	assert_true(desc.contains("金币上限"), "passive desc describes gold cap")
	assert_false(desc.contains("未接入"), "passive row never shows 未接入")
	TranslationServer.set_locale(previous)
	config.free()


## 七十二变复制体形态（猴哥变身成肾王）：复制体按当前形态的 abilities 含 shen_wang_gold_cap，
## 技能栏仍显示「补肾」被动行（kind passive、不可点、无价签、无「未接入」）。
func test_shen_wang_form_under_qishier_shows_passive_row() -> void:
	var previous := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	var config = _config()
	var state = _state()
	var monkey = _add_monkey(state, config, "p_monkey", Vector2i(3, 5))
	var target = _add_unit(state, config, "e_shen", 1, "enemy", Vector2i(4, 5))
	var cast: Dictionary = QishierRulesScript.apply(
		state, "p_monkey", "e_shen", config.get_ability(QISHIER_ID)
	)
	assert_true(bool(cast.get("ok", false)), "monkey transforms into shen_wang: %s" % str(cast))
	assert_true(monkey.is_transformed(), "monkey is transformed")
	assert_eq(str(monkey.def_id), "shen_wang", "copy form def_id is shen_wang")
	assert_true(monkey.abilities.has(ABILITY_ID), "copy form carries shen_wang_gold_cap")
	assert_true(target != null, "target exists")
	var entries: Array = _entries_for(state, config, monkey)
	var entry := _find_entry(entries, ABILITY_ID)
	assert_false(entry.is_empty(), "copy form exposes 补肾 passive row")
	assert_eq(str(entry.get("kind", "")), "passive", "copy form passive kind")
	assert_true(bool(entry.get("passive", false)), "copy form passive flag")
	assert_false(bool(entry.get("available", true)), "copy form passive is non-clickable")
	assert_eq(int(entry.get("cost", -1)), 0, "copy form passive costs no gold")
	assert_eq(str(entry.get("name", "")), "补肾", "copy form passive name from zh_CN")
	assert_eq(str(entry.get("detail", "")), GoldCapHelper.DETAIL_TEXT, "copy form short detail")
	var desc := str(entry.get("desc", ""))
	assert_true(desc.contains("6") and desc.contains("18"), "copy form desc carries thresholds")
	assert_true(desc.contains("金币上限"), "copy form desc describes gold cap")
	for item in entries:
		assert_false(str(item.get("detail", "")).contains("未接入"),
			"copy form skill row never shows 未接入")
	var locked := _find_entry(entries, QISHIER_ID)
	assert_eq(str(locked.get("detail", "")), "变身中 · 剩 3 回合", "locked 七十二变 row appended")
	TranslationServer.set_locale(previous)
	config.free()


func test_shen_wang_intro_box_shows_passive_skill() -> void:
	var previous := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	var config = _config()
	var state = _state()
	var unit = _add_unit(state, config, "u_shen_info")
	var info: Dictionary = PieceInfoBuilder.for_unit(config, unit, state)
	assert_eq(str(info.get("name", "")), "肾王", "intro box name")
	assert_eq(str(info.get("skill_title", "")), "补肾", "intro box skill title")
	var desc := str(info.get("skill_desc", ""))
	assert_true(desc.contains("6") and desc.contains("18"), "intro box skill desc from ability data")
	assert_true(desc != "暂无", "intro box skill desc not fallback 暂无")
	assert_eq(str(info.get("passive_line", "")), "", "no duplicated passive_line for a single passive")
	var shop: Dictionary = PieceInfoBuilder.for_shop(config, "shen_wang", 1, {})
	assert_eq(str(shop.get("skill_title", "")), "补肾", "shop card shows passive title")
	TranslationServer.set_locale(previous)
	config.free()


func test_gold_cap_helper_matches_passive_effect_only() -> void:
	var previous := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	var config = _config()
	var ability: Dictionary = config.get_ability(ABILITY_ID)
	assert_true(GoldCapBonusRulesScript.is_gold_cap_bonus_passive(ability), "core detects passive")
	assert_true(GoldCapHelper.is_gold_cap_passive(ability), "helper detects passive")
	assert_false(GoldCapHelper.is_gold_cap_passive(config.get_ability("basic_attack")),
		"basic_attack is not a gold_cap passive")
	assert_false(GoldCapHelper.is_gold_cap_passive({}), "empty ability is not a gold_cap passive")
	assert_eq(GoldCapHelper.detail_for(ability), "被动 · 回合结束", "short detail")
	var desc := GoldCapHelper.description(ability)
	assert_true(desc.contains("金币上限"), "description localized / fallback with 金币上限")
	assert_eq(
		GoldCapHelper.DESC_FALLBACKS.get(str(ability.get("description_key", "")), ""),
		"回合结束时，若攻击力 ≥ 6（1★）/ 12（2★）/ 18（3★），你的每回合金币上限永久 +1 / +2 / +3。",
		"fallback keeps zh_CN wording"
	)
	assert_eq(GoldCapHelper.description({}), "", "missing description_key -> empty")
	assert_eq(GoldCapHelper.description({"description_key": "unknown.shen_wang.key"}), "",
		"unknown description_key without translation -> empty")
	TranslationServer.set_locale(previous)
	config.free()


# --- gold purse cap wiring ------------------------------------------------

func test_sync_gold_includes_gold_cap_bonus_for_display() -> void:
	var economy := {"mode": "fixed_reset", "grant_per_turn": 100}
	var state = _state()
	var player = state.get_player("player")
	assert_eq(EconomyRulesScript.gold_cap_for_player(economy, player), 100, "base cap is 100")
	player.gold_cap_bonus = 1
	assert_eq(EconomyRulesScript.gold_cap_for_player(economy, player), 101, "cap +1 = 101")
	player.gold_cap_bonus = 3
	player.own_turn_index = 2
	assert_eq(EconomyRulesScript.gold_cap_for_player(economy, player), 103, "cap +3 = 103")
	assert_eq(EconomyRulesScript.gold_cap_for_player(economy, null), 0, "null player -> 0")

	var purse := FakePurse.new()
	var fake := FakeSyncMain.new()
	fake._gold_purse = purse
	fake._economy = economy
	var director := FakeDirector.new()
	director.state = state
	var flow := FakeFlow.new()
	flow.director = director
	fake._local_turn_flow = flow
	player.gold_cap_bonus = 1
	player.gold = 100
	var sync = StateSync.new()
	sync.setup(fake)
	sync.sync_gold()
	assert_eq(purse.current, 100, "purse shows current gold")
	assert_eq(purse.cap, 101, "purse cap includes gold_cap_bonus")
	player.gold = 101
	player.gold_cap_bonus = 2
	sync.sync_gold()
	assert_eq(purse.current, 101, "purse follows current gold")
	assert_eq(purse.cap, 102, "purse cap follows cumulative bonus")
	# 总封顶 999：测试模式 100 + bonus 999 仍封顶 999，金币牌显示 999 / 999 并走进度线。
	player.gold_cap_bonus = 999
	assert_eq(
		EconomyRulesScript.gold_cap_for_player(economy, player), 999,
		"cap clamps to 999 when bonus is 999"
	)
	player.gold = 999
	sync.sync_gold()
	assert_eq(purse.current, 999, "purse shows capped current gold")
	assert_eq(purse.cap, 999, "purse cap clamps to 999")
	assert_false(GoldPurseLayout.uses_pips(999), "cap 999 uses progress bar, not pips")
