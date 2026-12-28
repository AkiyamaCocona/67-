extends TestCase

## 保安「安检」技能栏条目 + 文案单测（不加载主场景）：
## - 1★ 保安技能栏无安检；2★/3★ 出现「安检」行（cost=1、kind=wall、描述来自 zh_CN，绝不「未接入」）；
## - 可用性：可放 → available=true；已行动 → 「已行动」；独立额度已用 → QUOTA_SPENT_DETAIL；
##   金币不足 → 「金币不足」；自有墙仍在（下个己方回合）→ 「墙未毁」；4C 内无空格 → 「无空位」；
## - 选点/攻击错误 toast 文案（语义同规格 §2.10）；提示语「请选择一个空格」。

const SkillEntries := preload("res://scripts/main_skill_entries.gd")
const WallHelper := preload("res://scripts/ui/wall_skill_helper.gd")
const AnjianWallRulesScript := preload("res://core/rules/anjian_wall_rules.gd")
const MatchStateScript := preload("res://core/model/match_state.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")

const ABILITY_ID := "bao_an_anjian"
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
	state.get_player("player").gold = 50
	state.get_player("enemy").gold = 50
	state.get_player("player").ensure_bench()
	state.get_player("enemy").ensure_bench()
	return state


func _add_unit(state, config, unit_id: String, piece_id: String, cell: Vector2i, star := 1):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, piece_id, config.get_piece(piece_id), "player", cell, star)
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.has_acted_this_turn = false
	unit.entry_seq = state.next_entry_seq()
	assert_true(state.board.place(unit_id, cell), "place %s" % unit_id)
	state.get_player("player").add_unit(unit)
	return unit


func _entry_by_id(entries: Array, entry_id: String) -> Dictionary:
	for entry in entries:
		if typeof(entry) == TYPE_DICTIONARY and str(entry.get("id", "")) == entry_id:
			return entry
	return {}


func _entries_for(state, config, unit) -> Array:
	var fake := FakeMain.new()
	fake.state = state
	fake.config = config
	var entries = SkillEntries.new()
	entries.setup(fake)
	return entries.piece_skill_entries(unit)


func test_skill_entry_hidden_at_1_star_and_available_at_2_and_3_stars() -> void:
	var previous := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	var config = _config()
	var expected_desc2 := str(TranslationServer.translate("ability.bao_an_anjian.desc"))
	var expected_desc3 := str(TranslationServer.translate("ability.bao_an_anjian.desc_star3"))
	assert_true(expected_desc2 != "" and expected_desc2 != "ability.bao_an_anjian.desc",
		"ability.bao_an_anjian.desc localized")
	assert_true(expected_desc3 != "" and expected_desc3 != "ability.bao_an_anjian.desc_star3",
		"ability.bao_an_anjian.desc_star3 localized")
	assert_ne(expected_desc2, expected_desc3, "2★ and 3★ descriptions differ")
	for star in [1, 2, 3]:
		var state = _state()
		var unit = _add_unit(
			state, config, "u_bao_%d" % star, "bao_an", CASTER_CELL, star
		)
		var entries: Array = _entries_for(state, config, unit)
		var entry := _entry_by_id(entries, ABILITY_ID)
		if star == 1:
			assert_true(entry.is_empty(), "1★ bao_an must not show 安检")
			assert_true(entries.is_empty(), "1★ bao_an has no skill rows at all")
			continue
		assert_false(entry.is_empty(), "%d★ bao_an shows 安检" % star)
		assert_eq(str(entry.get("name", "")), "安检", "%d★ entry name localized" % star)
		assert_eq(int(entry.get("cost", -1)), 1, "%d★ entry costs 1 gold" % star)
		assert_eq(str(entry.get("kind", "")), WallHelper.KIND, "%d★ kind is wall" % star)
		assert_true(bool(entry.get("available", false)), "%d★ castable with gold and empty cells" % star)
		assert_eq(str(entry.get("detail", "x")), "", "%d★ available row has no disabled detail" % star)
		var expected_desc := expected_desc2 if star == 2 else expected_desc3
		var desc := str(entry.get("desc", ""))
		assert_eq(desc, expected_desc, "%d★ desc matches star-specific zh_CN text" % star)
		assert_false(desc.contains("未接入"), "never shows 未接入")
		assert_true(desc.contains("4C"), "desc keeps 4C wording")
		if star == 2:
			assert_true(desc.contains("1×3"), "2★ desc keeps 1x3")
			assert_true(desc.contains("30"), "2★ desc keeps 30 per cell")
		else:
			assert_true(desc.contains("1×5"), "3★ desc shows 1x5")
			assert_true(desc.contains("60"), "3★ desc shows 60 per cell")
	TranslationServer.set_locale(previous)
	config.free()


func test_skill_entry_states_for_acted_wall_exists_gold_and_no_cells() -> void:
	var previous := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	var config = _config()
	# 已行动（未放墙）。
	var state_a = _state()
	var unit_a = _add_unit(state_a, config, "u_acted", "bao_an", CASTER_CELL, 2)
	unit_a.has_acted_this_turn = true
	var acted_entry := _entry_by_id(_entries_for(state_a, config, unit_a), ABILITY_ID)
	assert_false(bool(acted_entry.get("available", true)), "acted unit row disabled")
	assert_eq(str(acted_entry.get("detail", "")), "已行动", "acted detail")
	assert_eq(str(acted_entry.get("name", "")), "安检", "name")

	# 独立额度已用：沿用既有 QUOTA_SPENT_DETAIL。
	var state_q = _state()
	var unit_q = _add_unit(state_q, config, "u_quota", "bao_an", CASTER_CELL, 2)
	unit_q.action_quotas = {"move": true, "attack": true, "action_skill": true}
	unit_q.action_skill_used_this_turn = true
	var quota_entry := _entry_by_id(_entries_for(state_q, config, unit_q), ABILITY_ID)
	assert_false(bool(quota_entry.get("available", true)), "quota spent disables row")
	assert_eq(str(quota_entry.get("detail", "")), SkillEntries.QUOTA_SPENT_DETAIL,
		"quota spent reuses existing detail")

	# 金币不足。
	var state_g = _state()
	var unit_g = _add_unit(state_g, config, "u_gold", "bao_an", CASTER_CELL, 2)
	state_g.get_player("player").gold = 0
	var gold_entry := _entry_by_id(_entries_for(state_g, config, unit_g), ABILITY_ID)
	assert_false(bool(gold_entry.get("available", true)), "insufficient gold disables row")
	assert_eq(str(gold_entry.get("detail", "")), "金币不足", "gold detail")

	# 墙未毁：同一保安下个己方回合仍因自己名下墙存活被拒（ERR_WALL_EXISTS）。
	var state_w = _state()
	var unit_w = _add_unit(state_w, config, "u_wall", "bao_an", CASTER_CELL, 2)
	var ability: Dictionary = config.get_ability(ABILITY_ID)
	var cast: Dictionary = AnjianWallRulesScript.apply(
		state_w, "u_wall", ability, Vector2i(3, 5)
	)
	assert_true(bool(cast.get("ok", false)), "cast 1x3 wall ok")
	assert_eq(_entry_by_id(_entries_for(state_w, config, unit_w), ABILITY_ID).get("detail", ""),
		"已行动", "same turn cast shows acted")
	MatchFlowScript.end_turn(state_w, "player")
	MatchFlowScript.end_turn(state_w, "enemy")
	var wall_entry := _entry_by_id(_entries_for(state_w, config, unit_w), ABILITY_ID)
	assert_false(bool(wall_entry.get("available", true)), "own wall alive disables row next turn")
	assert_eq(str(wall_entry.get("detail", "")), "墙未毁", "own wall detail")

	# 4C 内无空格（中格必须完全空格）：核心返回 ERR_NO_EMPTY_CELL。
	var state_n = _state()
	var center := Vector2i(2, 2)
	var unit_n = _add_unit(state_n, config, "u_nocell", "bao_an", center, 2)
	var blocker: Array[Vector2i] = []
	for dy in range(-4, 5):
		for dx in range(-4, 5):
			if dx == 0 and dy == 0:
				continue
			var cell := center + Vector2i(dx, dy)
			if state_n.board.is_inside(cell) and not state_n.board.is_occupied(cell):
				blocker.append(cell)
	assert_true(state_n.board.place_wall("blocker_wall", "other_unit", "enemy", blocker, 1, 1),
		"place blocker wall")
	var no_cell_entry := _entry_by_id(_entries_for(state_n, config, unit_n), ABILITY_ID)
	assert_false(bool(no_cell_entry.get("available", true)), "no empty 4C cell disables row")
	assert_eq(str(no_cell_entry.get("detail", "")), "无空位", "no cell detail")
	TranslationServer.set_locale(previous)
	config.free()


func test_wall_helper_error_texts_and_prompt() -> void:
	var previous := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	assert_eq(WallHelper.error_text(AnjianWallRulesScript.ERR_WALL_EXISTS),
		"安检墙尚未被摧毁", "wall exists toast")
	assert_eq(WallHelper.error_text(AnjianWallRulesScript.ERR_OCCUPIED),
		"此处无法放置安检墙", "occupied toast")
	assert_eq(WallHelper.error_text(AnjianWallRulesScript.ERR_INVALID_CELL),
		"此处无法放置安检墙", "invalid cell toast")
	assert_eq(WallHelper.error_text(AnjianWallRulesScript.ERR_NOT_ENOUGH_GOLD),
		"金币不足", "gold toast")
	assert_eq(WallHelper.error_text(AnjianWallRulesScript.ERR_CANNOT_ACT),
		"本回合已无法行动", "cannot act toast")
	for code in [
		AnjianWallRulesScript.ERR_OUT_OF_RANGE,
		AnjianWallRulesScript.ERR_FRIENDLY_WALL,
		AnjianWallRulesScript.ERR_WALL_NOT_FOUND,
	]:
		assert_eq(WallHelper.error_text(code), "无法攻击该安检墙", "attack wall error %s" % code)
	assert_eq(WallHelper.prompt_text(), "请选择一个空格", "selection prompt from zh_CN")
	assert_eq(WallHelper.detail(AnjianWallRulesScript.ERR_WALL_EXISTS), "墙未毁", "short wall detail")
	assert_eq(WallHelper.detail(AnjianWallRulesScript.ERR_NO_EMPTY_CELL), "无空位", "short no cell detail")
	assert_eq(WallHelper.detail(AnjianWallRulesScript.ERR_CANNOT_ACT), "已行动", "short acted detail")
	# 技能描述翻译缺失（空串 / 返回 key）时的中文回退（2★ 原文本 + 3★ 新文本）。
	var ability_desc_key := "ability.bao_an_anjian.desc"
	var star3_desc_key := "ability.bao_an_anjian.desc_star3"
	for missing in ["", ability_desc_key]:
		var fallback_desc := WallHelper.resolve_description(ability_desc_key, missing)
		assert_true(fallback_desc.contains("4C"), "2★ desc fallback keeps 4C")
		assert_true(fallback_desc.contains("1×3"), "2★ desc fallback keeps 1x3")
		assert_true(fallback_desc.contains("30"), "2★ desc fallback keeps 30")
		assert_true(fallback_desc.contains("安检墙"), "2★ desc fallback keeps 安检墙")
	for missing in ["", star3_desc_key]:
		var fallback_star3 := WallHelper.resolve_description(star3_desc_key, missing)
		assert_true(fallback_star3.contains("4C"), "3★ desc fallback keeps 4C")
		assert_true(fallback_star3.contains("1×5"), "3★ desc fallback keeps 1x5")
		assert_true(fallback_star3.contains("60"), "3★ desc fallback keeps 60")
		assert_true(fallback_star3.contains("安检墙"), "3★ desc fallback keeps 安检墙")
	assert_eq(WallHelper.resolve_description(ability_desc_key, "translated"), "translated",
		"normal ability description prefers translation")
	assert_eq(WallHelper.resolve_description("unknown.key", ""), "", "unknown key has no fallback")
	TranslationServer.set_locale(previous)


func test_wall_helper_description_follows_star() -> void:
	var previous := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	var config = _config()
	var ability: Dictionary = config.get_ability(ABILITY_ID)
	var desc1 := WallHelper.description(ability, 1)
	var desc2 := WallHelper.description(ability, 2)
	var desc3 := WallHelper.description(ability, 3)
	assert_eq(desc1, desc2, "1★/2★ fall back to base description_key")
	assert_ne(desc2, desc3, "3★ uses description_key_by_star")
	assert_eq(desc2, str(TranslationServer.translate("ability.bao_an_anjian.desc")),
		"2★ helper returns base desc")
	assert_eq(desc3, str(TranslationServer.translate("ability.bao_an_anjian.desc_star3")),
		"3★ helper returns desc_star3")
	assert_true(desc2.contains("1×3") and desc2.contains("30"), "2★ helper keeps 1x3/30 text")
	assert_true(desc3.contains("1×5") and desc3.contains("60"), "3★ helper keeps 1x5/60 text")
	config.free()
	TranslationServer.set_locale(previous)
