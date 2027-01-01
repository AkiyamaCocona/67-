extends TestCase

## 哲宇·炎之男（zhe_yu）表现层单测：篮球徽记分发、缺图提醒、技能栏条目与冻结禁用。
## 纯表现层；不加载主场景、不执行规则、不掷骰。

const Emblems := preload("res://scripts/art/piece_emblems.gd")
const PieceArtAssets := preload("res://scripts/art/piece_art_assets.gd")
const Helper := preload("res://scripts/ui/zheyu_skill_helper.gd")
const SkillEntries := preload("res://scripts/main_skill_entries.gd")
const KeywordStamps := preload("res://scripts/art/keyword_stamps.gd")
const MatchStateScript := preload("res://core/model/match_state.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const FreezeRulesScript := preload("res://core/rules/freeze_rules.gd")

const CASTER_CELL := Vector2i(2, 6)


class FakeMain extends RefCounted:
	var state = null
	var config = null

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


func _config():
	var config = load("res://autoload/config_db.gd").new()
	assert_true(config.load_all(), "ConfigDB loads")
	return config


func _hero_def() -> Dictionary:
	return {
		"is_hero": true, "rarity": 0, "attack_pattern": "any", "move_pattern": "any",
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


func _state():
	var state = MatchStateScript.new()
	var ok: bool = state.setup(
		{
			"first_side": "player", "max_rounds": 30,
			"heroes": {"player": "h_p", "enemy": "h_e"},
			"star_scaling": {"hp": [1.0, 2.0, 4.0], "atk": [1.0, 2.0, 4.0]},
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
	state.get_player("player").gold = 50
	return state


func _add_unit(state, config, unit_id: String, star: int, cell := CASTER_CELL):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, "zhe_yu", config.get_piece("zhe_yu"), "player", cell, star)
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.has_acted_this_turn = false
	unit.entry_seq = state.next_entry_seq()
	assert_true(state.board.place(unit_id, cell), "place %s" % unit_id)
	state.get_player("player").add_unit(unit)
	return unit


func test_basketball_motif_dispatch_and_missing_art_report() -> void:
	var config = _config()
	var piece: Dictionary = config.get_piece("zhe_yu")
	assert_eq(str(piece.get("visual", {}).get("motif", "")), "basketball", "zhe_yu uses basketball motif")
	assert_eq(Emblems.motif_for(piece), "basketball", "dispatcher resolves basketball")
	assert_eq(int(piece.get("rarity", 0)), 2, "rarity 2")
	assert_eq(int(piece.get("cost", 0)), 3, "cost 3")
	assert_eq(int(piece.get("stats", {}).get("rng", 0)), 3, "3C range")
	assert_eq(int(piece.get("stats", {}).get("mov", 0)), 3, "3M movement")
	PieceArtAssets.clear_cache()
	assert_eq(
		PieceArtAssets.missing_slots(piece),
		["head", "shop_bg", "token", "full"],
		"no external art: all four slots fall back to vector"
	)
	var report := PieceArtAssets.missing_report({"zhe_yu": piece})
	assert_eq(report.size(), 1, "zhe_yu listed in missing-art report")
	var all_pieces := {}
	var dir := DirAccess.open("res://data/pieces")
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		var path := "res://data/pieces".path_join(entry)
		if dir.current_is_dir():
			var sub := DirAccess.open(path)
			sub.list_dir_begin()
			var child := sub.get_next()
			while child != "":
				if child.ends_with(".json"):
					var f = FileAccess.open(path.path_join(child), FileAccess.READ)
					if f != null:
						var parsed: Variant = JSON.parse_string(f.get_as_text())
						if typeof(parsed) == TYPE_DICTIONARY and parsed.has("id"):
							all_pieces[str(parsed["id"])] = parsed
					child = sub.get_next()
			sub.list_dir_end()
		entry = dir.get_next()
	dir.list_dir_end()
	var ids: Array = []
	for row in PieceArtAssets.missing_report(all_pieces):
		ids.append(str(row["id"]))
	assert_eq(ids.size(), 13, "thirteen pieces without external art")
	assert_true(ids.has("zhe_yu"), "zhe_yu included in missing-art report")


func test_helper_detects_abilities_by_effect_type() -> void:
	var config = _config()
	assert_true(Helper.is_shot_passive(config.get_ability("zheyu_sanfen")), "shot passive detected")
	assert_true(Helper.is_chase_passive(config.get_ability("zheyu_zhuifen")), "chase passive detected")
	assert_true(Helper.is_active(config.get_ability("zheyu_yanzhisanfen")), "active buff detected")
	assert_false(Helper.is_active(config.get_ability("zheyu_sanfen")), "passive is not active")
	assert_eq(Helper.FROZEN_DETAIL, "已 被 冰 封", "frozen disabled hint")
	var desc := Helper.description(config.get_ability("zheyu_yanzhisanfen"))
	assert_true(desc.contains("本回合的下一次普攻"), "3★ description includes exact key phrase")
	# 8 项既有关键词单字映射完全不变（冻结用独立角标，不挤占映射）。
	assert_eq(KeywordStamps.GLYPHS.size(), 9, "keyword glyphs unchanged (dodge added earlier, no freeze glyph)")
	assert_false(KeywordStamps.GLYPHS.has("freeze"), "freeze has no keyword stamp glyph")


func test_hp_band_chance_and_chase_detail() -> void:
	TranslationServer.set_locale("zh_CN")
	var config = _config()
	var state = _state()
	var unit = _add_unit(state, config, "p_zheyu_1", 1)
	var shot: Dictionary = config.get_ability("zheyu_sanfen")
	var chase: Dictionary = config.get_ability("zheyu_zhuifen")
	unit.hp = unit.max_hp
	assert_eq(Helper.shot_detail(state, unit, shot), "被动 · 命中 40%", "above 50% -> 40%")
	unit.hp = int(round(float(unit.max_hp) * 0.50))
	assert_eq(Helper.shot_detail(state, unit, shot), "被动 · 命中 50%", "25% < hp <= 50% -> 50%")
	unit.hp = int(round(float(unit.max_hp) * 0.25))
	assert_eq(Helper.shot_detail(state, unit, shot), "被动 · 命中 60%", "hp <= 25% -> 60%")
	assert_eq(Helper.chase_detail(state, unit, chase), "被动 · 未落后", "equal hero hp -> no chase")
	state.get_hero("player").hp = 12
	state.get_hero("enemy").hp = 20
	assert_eq(Helper.chase_detail(state, unit, chase), "被动 · 落后生效", "own hero behind -> chase")
	assert_eq(Helper.shot_detail(state, unit, shot), "被动 · 命中 70%", "60% + 10% chase")


func test_skill_entries_by_star_and_frozen_disable() -> void:
	TranslationServer.set_locale("zh_CN")
	var config = _config()
	var state = _state()
	var entries_script = SkillEntries.new()
	var fake := FakeMain.new()
	fake.state = state
	fake.config = config
	entries_script.setup(fake)
	var unit = _add_unit(state, config, "p_zheyu_1", 3)
	var entries: Array = entries_script.piece_skill_entries(unit)
	assert_eq(entries.size(), 3, "3★ shows two passives + one active")
	assert_eq(str(entries[0]["kind"]), Helper.KIND_SHOT, "shot passive row")
	assert_eq(str(entries[1]["kind"]), Helper.KIND_CHASE, "chase passive row")
	assert_eq(str(entries[2]["kind"]), Helper.KIND_ACTIVE, "active row")
	assert_eq(int(entries[2]["cost"]), 3, "3 gold cost")
	assert_false(bool(entries[2]["available"]), "condition not met -> disabled")
	assert_eq(str(entries[2]["detail"]), "需英雄 ≤15 或自身 ≤25%", "condition hint")
	state.get_hero("player").hp = 12
	entries = entries_script.piece_skill_entries(unit)
	assert_true(bool(entries[2]["available"]), "hero hp <= 15 -> castable")
	FreezeRulesScript.apply(state, unit, 2, "three_point_kill", "p_zheyu_1")
	assert_eq(FreezeRulesScript.frozen_turns(unit), 2, "self freeze two turns")
	entries = entries_script.piece_skill_entries(unit)
	for entry in entries:
		assert_false(bool(entry["available"]), "frozen disables every skill row")
		assert_true(bool(entry["dimmed"]), "frozen dims every skill row")
		assert_eq(str(entry["detail"]), Helper.FROZEN_DETAIL, "frozen hint on every row")
	# 英雄冻结同样禁全部英雄技能行。
	var hero_entries: Array = entries_script.hero_skill_entries("player")
	for entry in hero_entries:
		assert_eq(str(entry["detail"]), Helper.FROZEN_DETAIL, "frozen hero skill disabled")


## 3★ 增益行短标的 90% / ×3 必须从能力数据 next_shot_buff 读取（单一权威源），
## 不再在 UI 硬编码；数据改了 UI 跟随，缺字段的最小夹具回退默认不报错。
func test_buff_ready_detail_reads_chance_and_multiplier_from_data() -> void:
	var config = _config()
	var active: Dictionary = config.get_ability("zheyu_yanzhisanfen")
	assert_eq(
		Helper.buff_ready_detail(active),
		"下 一 普 攻 · 90% / ×3",
		"real data renders 90% / x3"
	)

	var tweaked := active.duplicate(true)
	for raw in tweaked.get("effects", []):
		if typeof(raw) == TYPE_DICTIONARY \
			and str((raw as Dictionary).get("type", "")) == "next_shot_buff":
			(raw as Dictionary)["chance"] = 0.8
			(raw as Dictionary)["damage_multiplier"] = 2.0
	assert_eq(
		Helper.buff_ready_detail(tweaked),
		"下 一 普 攻 · 80% / ×2",
		"UI follows data values"
	)

	assert_eq(
		Helper.buff_ready_detail({}),
		"下 一 普 攻 · 90% / ×3",
		"missing effect falls back to decision defaults"
	)


## 技能条目集成：挂 next_shot_buff 后，3★ 主动行 detail 走数据驱动短标。
func test_active_entry_buff_detail_is_data_driven() -> void:
	TranslationServer.set_locale("zh_CN")
	var config = _config()
	var state = _state()
	var unit = _add_unit(state, config, "p_zheyu_buff_detail", 3)
	var entries_script = SkillEntries.new()
	var fake := FakeMain.new()
	fake.state = state
	fake.config = config
	entries_script.setup(fake)

	unit.three_point_buff_active = true
	var entries: Array = entries_script.piece_skill_entries(unit)
	assert_eq(entries.size(), 3, "3 entries at 3 star")
	assert_eq(str(entries[2]["kind"]), Helper.KIND_ACTIVE, "third row is active")
	assert_eq(
		str(entries[2]["detail"]),
		"下 一 普 攻 · 90% / ×3",
		"buffed active row shows data-driven coverage"
	)
