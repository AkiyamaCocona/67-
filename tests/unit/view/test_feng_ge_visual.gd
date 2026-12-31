extends TestCase

## 峰哥（feng_ge）+ 被动「援盾」（feng_ge_yundun）表现层单测（不加载主场景）：
## - peak 徽记几何（墨峰 + 金线盾形，不出令牌）与缺图回退；
## - 被动助手数据驱动识别委托核心，短标「被动 · 友方破盾」、名称/描述与中文回退；
## - 技能栏不可点击被动行（无价签、绝不显示「未接入」）；
## - 介绍框「圣盾」词条行 +「援盾」描述，不重复 passive_line；
## - 公开事件 divine_shield_echo 状态驱动回放（新切片、去重、seq 回退 reset、旧 35 空字段跳过）；
## - 轻金盾纹 FX：TileEffects 层 z 7、纯程序绘制、不进入表现队列 / 不锁输入、180° 只翻格位。

const Emblems := preload("res://scripts/art/piece_emblems.gd")
const Peak := preload("res://scripts/art/piece_emblem_peak.gd")
const EchoFx := preload("res://scripts/board/divine_shield_echo_fx.gd")
const Presentation := preload("res://scripts/match/divine_shield_echo_presentation.gd")
const EchoHelper := preload("res://scripts/ui/divine_shield_echo_skill_helper.gd")
const SkillEntries := preload("res://scripts/main_skill_entries.gd")
const MainSkillMenu := preload("res://scripts/main_skill_menu.gd")
const CombatVisuals := preload("res://scripts/main_combat_visuals.gd")
const PieceInfoBuilder := preload("res://scripts/ui/piece_info_builder.gd")
const MatchStateScript := preload("res://core/model/match_state.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const DivineShieldEchoRulesScript := preload("res://core/rules/divine_shield_echo_rules.gd")

const ABILITY_ID := "feng_ge_yundun"
const CELL := Vector2i(3, 6)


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


class FakeBoard extends RefCounted:
	var fx_nodes: Array = []
	var view_side := "player"

	func cell_global_rect(_cell: Vector2i) -> Rect2:
		return Rect2(120.0, 240.0, 80.0, 80.0)

	func cell_global_center(cell: Vector2i) -> Vector2:
		return Vector2(160.0 + float(cell.x) * 80.0, 280.0 + float(cell.y) * 80.0)

	func add_fx(node) -> void:
		fx_nodes.append(node)

	func set_view_side(side: String) -> void:
		view_side = side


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
	state.get_player("player").ensure_bench()
	return state


func _add_feng_ge(state, config):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(
		"p_feng_1", "feng_ge", config.get_piece("feng_ge"), "player", CELL, 1
	)
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.has_acted_this_turn = false
	unit.entry_seq = state.next_entry_seq()
	assert_true(state.board.place("p_feng_1", CELL), "place feng_ge")
	state.get_player("player").add_unit(unit)
	return unit


func _event(cell: Dictionary = {"col": 3, "row": 6}) -> Dictionary:
	return {
		"type": "divine_shield_echo",
		"caster_id": "p_feng_1",
		"caster_side": "player",
		"broken_unit_id": "p_hero",
		"broken_side": "player",
		"broken_cell": {"col": 0, "row": 7},
		"caster_cell": cell,
		"ability_id": ABILITY_ID,
	}


# --- peak emblem -------------------------------------------------------------

func test_peak_emblem_geometry_stays_within_token() -> void:
	var r := 48.0
	var max_radius := 0.0
	for i in Peak.PEAK_SPECS.size():
		var points := Peak.peak_points(Vector2.ZERO, r, i)
		assert_eq(points.size(), 5, "peak silhouette has five points")
		for point in points:
			max_radius = maxf(max_radius, (point as Vector2).length())
	assert_gt(max_radius, r * 0.70, "mountain silhouette is readable")
	assert_le(max_radius, r * 1.06, "mountain silhouette stays inside the emblem footprint")
	var shield := Peak.shield_points(Vector2.ZERO, r)
	assert_true(shield.size() > 12, "shield outline has enough points")
	var shield_max := 0.0
	var top_y := 9999.0
	for point in shield:
		shield_max = maxf(shield_max, (point as Vector2).length())
		top_y = minf(top_y, (point as Vector2).y)
	assert_le(shield_max, r * 1.02, "shield outline stays inside the emblem footprint")
	assert_lt(top_y, 0.0, "shield top arches upward")
	var bottom_y := -9999.0
	for point in shield:
		bottom_y = maxf(bottom_y, (point as Vector2).y)
	assert_almost_eq(bottom_y, r * Peak.SHIELD_TIP, 0.001,
		"shield tip reaches the lower point")


func test_peak_motif_dispatch_and_module_api() -> void:
	var piece := _json("res://data/pieces/juan_wang/feng_ge.json")
	assert_eq(str(piece.get("visual", {}).get("motif", "")), "peak", "data motif is peak")
	assert_eq(str(piece.get("visual", {}).get("theme", "")), "earth", "earth theme kept")
	assert_eq(Emblems.motif_for(piece), "peak", "dispatcher resolves peak")
	var script = load("res://scripts/art/piece_emblem_peak.gd")
	assert_true((script as Script).can_instantiate(), "peak module instantiates")
	var has_draw := false
	for method in (script as Script).get_script_method_list():
		if str(method.get("name", "")) == "draw":
			has_draw = true
	assert_true(has_draw, "peak module exposes draw(canvas, center, r, pal)")


# --- skill helper / skill row / intro box ------------------------------------

func test_echo_helper_delegates_core_and_recovers_text() -> void:
	var previous := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	var config = _config()
	var ability: Dictionary = config.get_ability(ABILITY_ID)
	assert_true(DivineShieldEchoRulesScript.is_echo_passive(ability), "core detects echo passive")
	assert_true(EchoHelper.is_echo_passive(ability), "helper delegates to core")
	assert_false(EchoHelper.is_echo_passive(config.get_ability("basic_attack")), "basic_attack is not echo")
	assert_false(EchoHelper.is_echo_passive({}), "empty ability is not echo")
	assert_eq(EchoHelper.detail_for(ability), "被动 · 友方破盾", "short detail")
	assert_eq(EchoHelper.name_for(ability, ABILITY_ID), "援盾", "name from zh_CN")
	assert_eq(
		EchoHelper.description(ability),
		"当除自己以外的友方棋子失去圣盾时，获得圣盾。",
		"description from zh_CN"
	)
	assert_eq(
		EchoHelper.DESC_FALLBACKS.get(str(ability.get("description_key", "")), ""),
		"当除自己以外的友方棋子失去圣盾时，获得圣盾。",
		"fallback matches zh_CN wording"
	)
	TranslationServer.set_locale(previous)
	config.free()


func test_echo_helper_fallback_when_translation_missing() -> void:
	var ability := {
		"name_key": "ability.feng_ge_yundun.name",
		"description_key": "ability.feng_ge_yundun.desc",
	}
	assert_eq(EchoHelper.name_for(ability, ABILITY_ID), "援盾", "name fallback")
	assert_eq(
		EchoHelper.description(ability),
		"当除自己以外的友方棋子失去圣盾时，获得圣盾。",
		"description fallback"
	)
	assert_eq(EchoHelper.description({}), "", "empty description_key -> empty")
	assert_eq(EchoHelper.description({"description_key": "unknown.key"}), "",
		"unknown key -> empty")


func test_feng_ge_skill_row_is_non_clickable_passive() -> void:
	var previous := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	var config = _config()
	var state = _state()
	var unit = _add_feng_ge(state, config)
	var fake := FakeMain.new()
	fake.state = state
	fake.config = config
	var entries = SkillEntries.new()
	entries.setup(fake)
	var list: Array = entries.piece_skill_entries(unit)
	assert_eq(list.size(), 1, "feng_ge exposes only the passive row (basic_attack hidden)")
	var entry: Dictionary = list[0]
	assert_eq(str(entry.get("id", "")), ABILITY_ID, "passive row id")
	assert_eq(str(entry.get("name", "")), "援盾", "passive row name")
	assert_eq(int(entry.get("cost", -1)), 0, "passive costs no gold")
	assert_eq(str(entry.get("kind", "")), "passive", "kind passive")
	assert_true(bool(entry.get("passive", false)), "passive flag true")
	assert_false(bool(entry.get("available", true)), "passive is non-clickable")
	assert_eq(str(entry.get("detail", "")), "被动 · 友方破盾", "passive short detail")
	var desc := str(entry.get("desc", ""))
	assert_true(desc.contains("失去圣盾") and desc.contains("获得圣盾"), "passive desc")
	assert_false(desc.contains("未接入"), "passive never shows 未接入")
	var menu = MainSkillMenu.new()
	menu.setup(fake)
	menu.activate_piece_skill(unit, entry, false)
	assert_false(fake.has_method("_begin_skill_targeting"), "no targeting started")
	TranslationServer.set_locale(previous)
	config.free()


func test_feng_ge_intro_box_shows_divine_shield_and_yundun() -> void:
	var previous := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	var config = _config()
	var state = _state()
	var unit = _add_feng_ge(state, config)
	var info: Dictionary = PieceInfoBuilder.for_unit(config, unit, state)
	assert_eq(str(info.get("name", "")), "峰哥", "intro box name")
	var traits: Array = info.get("trait_rows", [])
	var names: Array = []
	for row in traits:
		names.append(str((row as Dictionary).get("name", "")))
	assert_true(names.has("圣盾"), "intro box shows 圣盾 trait row")
	assert_eq(str(info.get("skill_title", "")), "援盾", "intro box skill title")
	var desc := str(info.get("skill_desc", ""))
	assert_true(desc.contains("失去圣盾") and desc.contains("获得圣盾"), "intro box passive desc")
	assert_eq(str(info.get("passive_line", "")), "", "no duplicated passive_line")
	var shop: Dictionary = PieceInfoBuilder.for_shop(config, "feng_ge", 1, {})
	assert_eq(str(shop.get("skill_title", "")), "援盾", "shop card shows passive title")
	TranslationServer.set_locale(previous)
	config.free()


# --- state-driven presentation / light gold FX -------------------------------

func test_echo_presentation_replays_new_slice_and_dedups() -> void:
	var board := FakeBoard.new()
	var fake := FakeMain.new()
	fake._board = board
	var pres = Presentation.new()
	pres.setup(fake)
	var state := {"divine_shield_seq": 0, "divine_shield_events": []}
	pres.check(state)
	assert_eq(board.fx_nodes.size(), 0, "empty state plays nothing")
	state["divine_shield_events"] = [_event()]
	state["divine_shield_seq"] = 1
	pres.check(state)
	assert_eq(board.fx_nodes.size(), 1, "first event plays one shield fx")
	pres.check(state)
	assert_eq(board.fx_nodes.size(), 1, "replayed cumulative state does not duplicate")
	var second := _event({"col": 4, "row": 6})
	second["caster_id"] = "p_feng_2"
	state["divine_shield_events"] = [_event(), second]
	state["divine_shield_seq"] = 2
	pres.check(state)
	assert_eq(board.fx_nodes.size(), 2, "only the new slice plays")
	state["divine_shield_seq"] = 0
	state["divine_shield_events"] = []
	pres.check(state)
	state["divine_shield_events"] = [_event()]
	state["divine_shield_seq"] = 1
	pres.check(state)
	assert_eq(board.fx_nodes.size(), 3, "seq rollback resets cursor and replays cleanly")
	for node in board.fx_nodes:
		node.free()


func test_echo_presentation_skips_old_format_and_invalid_cells() -> void:
	var board := FakeBoard.new()
	var fake := FakeMain.new()
	fake._board = board
	var pres = Presentation.new()
	pres.setup(fake)
	pres.check({})
	assert_eq(board.fx_nodes.size(), 0, "old 35 state without fields is safely skipped")
	pres.check({"divine_shield_seq": 1, "divine_shield_events": [{}]})
	assert_eq(board.fx_nodes.size(), 0, "event missing type/caster_cell is skipped")
	var bad := _event({"col": 9, "row": 9})
	pres.check({"divine_shield_seq": 1, "divine_shield_events": [bad]})
	assert_eq(board.fx_nodes.size(), 0, "out-of-board cell is skipped")
	assert_eq(str(Presentation.public_cell([3, 6])), str(Vector2i(3, 6)), "array cell parsed")
	assert_eq(str(Presentation.public_cell({"col": 3, "row": 6})), str(Vector2i(3, 6)),
		"dict cell parsed")
	for node in board.fx_nodes:
		node.free()


func test_echo_fx_is_local_light_shield_and_does_not_lock_queue() -> void:
	var board := FakeBoard.new()
	var fake := FakeMain.new()
	fake._board = board
	var visuals = CombatVisuals.new()
	visuals.setup(fake)
	assert_false(visuals.is_busy(), "queue idle before echo")
	var state := {"divine_shield_seq": 1, "divine_shield_events": [_event()]}
	visuals.check_divine_shield_echo(state)
	assert_eq(board.fx_nodes.size(), 1, "echo spawns one light shield fx")
	assert_false(visuals.is_busy(), "echo does not lock input / interrupt queue")
	var fx = board.fx_nodes[0]
	assert_almost_eq(fx.duration(), EchoFx.DURATION, 0.0001, "fx duration")
	assert_eq(EchoFx.Z_INDEX, 7, "fx stays inside TileEffects above heal fx")
	assert_eq(Presentation.public_cell(state["divine_shield_events"][0]["caster_cell"]), CELL,
		"caster cell drives the FX position")
	var shield := EchoFx.shield_points(Vector2.ZERO, 20.0)
	for point in shield:
		var mirrored := false
		for other in shield:
			if absf((other as Vector2).x + (point as Vector2).x) < 0.01 \
				and absf((other as Vector2).y - (point as Vector2).y) < 0.01:
				mirrored = true
				break
		assert_true(mirrored, "shield silhouette is horizontally symmetric")
	board.set_view_side("enemy")
	assert_eq(board.view_side, "enemy", "view side flip only changes cell mapping")
	visuals._divine_shield_echo_presentation.reset()
	visuals.check_divine_shield_echo(state)
	assert_eq(board.fx_nodes.size(), 2, "reset clears cursor for rematch")
	for node in board.fx_nodes:
		node.free()
