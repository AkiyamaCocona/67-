extends TestCase

## 贝宁（beining）/ 犀玉（xiyu）表现层单测（不加载主场景）：
## - shell / rhino_jade 矢量徽记几何（等距边界、无外部图回退）；
## - 唤犀 / 玉润 助手：数据驱动识别、描述中文 fallback、错误码 → 短标 / toast 映射；
## - 技能栏条目：贝宁「唤犀」3 金主动（可释放 / 各失败态 detail 与 available）；
##   犀玉「玉润」不可点击被动行（无价签、绝不「未接入」、描述非空）；
## - 介绍框 skill_summary 显示唤犀 / 玉润（无 passive_line 重复）；
## - summon_presentation：公开 summon_seq/summon_events 去重、seq 回退清空、
##   非法事件跳过、kind/estimate、cell 格式解析与 180° 坐标取自 board。

const Emblems := preload("res://scripts/art/piece_emblems.gd")
const Shell := preload("res://scripts/art/piece_emblem_shell.gd")
const RhinoJade := preload("res://scripts/art/piece_emblem_rhino_jade.gd")
const SummonHelper := preload("res://scripts/ui/summon_unit_skill_helper.gd")
const HpAuraHelper := preload("res://scripts/ui/hp_aura_skill_helper.gd")
const SkillEntries := preload("res://scripts/main_skill_entries.gd")
const PieceInfoBuilder := preload("res://scripts/ui/piece_info_builder.gd")
const SummonPresentation := preload("res://scripts/match/summon_presentation.gd")
const SummonFx := preload("res://scripts/board/summon_fx.gd")
const MatchStateScript := preload("res://core/model/match_state.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")

const BEINING_ABILITY := "beining_huanxi"
const XIYU_ABILITY := "xiyu_yurun"
const FRIENDLY_CELL := Vector2i(1, 6)
const XIYU_CELL := Vector2i(2, 6)
const OUTSIDE_CELL := Vector2i(1, 5)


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


class FakeUnit extends RefCounted:
	var action_quotas: Dictionary = {}
	var action_skill_used_this_turn := false


class FakeState extends RefCounted:
	var summon_seq := 0
	var summon_events: Array = []


class FakeBoard extends RefCounted:
	var requested_centers: Array = []

	func cell_global_center(cell: Vector2i) -> Vector2:
		requested_centers.append(cell)
		# 模拟 180° 翻转后的屏幕坐标：只由棋盘给出，控制器不自算。
		return Vector2((7 - cell.x) * 72.0 + 36.0, (7 - cell.y) * 72.0 + 36.0)

	func cell_global_rect(cell: Vector2i) -> Rect2:
		var center := Vector2((7 - cell.x) * 72.0 + 36.0, (7 - cell.y) * 72.0 + 36.0)
		return Rect2(center - Vector2(36, 36), Vector2(72, 72))


class FakeHost extends RefCounted:
	var _board = null
	var enqueued: Array = []

	func _enqueue(kind: String, play: Callable, estimate: float) -> void:
		enqueued.append({"kind": kind, "play": play, "estimate": estimate})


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
	state.get_player("enemy").gold = 50
	state.get_player("player").ensure_bench()
	state.get_player("enemy").ensure_bench()
	return state


func _add_unit(
	state, config, unit_id: String, piece_id: String, cell: Vector2i,
	side := "player", star := 1
):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, piece_id, config.get_piece(piece_id), side, cell, star)
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.has_acted_this_turn = false
	unit.entry_seq = state.next_entry_seq()
	assert_true(state.board.place(unit_id, cell), "place %s" % unit_id)
	state.get_player(side).add_unit(unit)
	return unit


func _entries_for(state, config, unit) -> Array:
	var fake := FakeMain.new()
	fake.state = state
	fake.config = config
	var entries = SkillEntries.new()
	entries.setup(fake)
	return entries.piece_skill_entries(unit)


func _entry_by_id(entries: Array, entry_id: String) -> Dictionary:
	for entry in entries:
		if typeof(entry) == TYPE_DICTIONARY and str(entry.get("id", "")) == entry_id:
			return entry
	return {}


# --- emblems / data ---------------------------------------------------------

func test_beining_xiyu_data_motifs_themes_and_geometry() -> void:
	var beining := _json("res://data/pieces/juan_wang/beining.json")
	var xiyu := _json("res://data/pieces/juan_wang/xiyu.json")
	assert_false(beining.is_empty(), "beining data readable")
	assert_false(xiyu.is_empty(), "xiyu data readable")
	assert_eq(Emblems.motif_for(beining), "shell", "beining motif resolves to shell")
	assert_eq(Emblems.motif_for(xiyu), "rhino_jade", "xiyu motif resolves to rhino_jade")
	assert_eq(str(beining.get("visual", {}).get("theme", "")), "earth", "beining theme earth")
	assert_eq(str(xiyu.get("visual", {}).get("theme", "")), "jade", "xiyu theme jade")
	var r := 48.0
	var outline := Shell.outline_points(Vector2.ZERO, r)
	assert_eq(outline.size(), Shell.SAMPLES + 1, "shell outline sample count")
	var max_shell := 0.0
	for point in outline:
		max_shell = maxf(max_shell, (point as Vector2).length())
	assert_gt(max_shell, r * 0.85, "shell fan is large enough to read")
	assert_le(max_shell, r * 1.06, "shell fan stays inside the emblem footprint")
	var body := Shell.body_points(Vector2.ZERO, r)
	assert_eq(body.size(), outline.size() + 2, "shell body adds two hinge corners")
	var horn := RhinoJade.horn_points(Vector2.ZERO, r)
	assert_true(horn.size() >= RhinoJade.HORN_SAMPLES * 2, "rhino horn has both bezier edges")
	var max_horn := 0.0
	var top_y := 0.0
	for point in horn:
		var v: Vector2 = point
		max_horn = maxf(max_horn, v.length())
		top_y = minf(top_y, v.y)
	assert_gt(max_horn, r * 0.85, "horn + ring silhouette is readably large")
	assert_le(max_horn, r * 1.06, "rhino horn stays inside the emblem footprint")
	assert_lt(top_y, -r * 0.85, "horn tip rises near the top of the token")


# --- helpers ----------------------------------------------------------------

func test_helpers_detect_abilities_and_descriptions() -> void:
	var previous := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	var config = _config()
	var huanxi: Dictionary = config.get_ability(BEINING_ABILITY)
	var yurun: Dictionary = config.get_ability(XIYU_ABILITY)
	assert_true(SummonHelper.is_summon_ability(huanxi), "summon_unit active recognised")
	assert_false(SummonHelper.is_summon_ability(yurun), "passive aura is not a summon")
	assert_false(SummonHelper.is_summon_ability(config.get_ability("basic_attack")),
		"basic attack is not a summon")
	assert_false(SummonHelper.is_summon_ability({}), "empty dict is not a summon")
	assert_true(HpAuraHelper.is_hp_aura_passive(yurun), "friendly_stat_buff passive recognised")
	assert_false(HpAuraHelper.is_hp_aura_passive(huanxi), "summon active is not an hp aura")
	assert_false(HpAuraHelper.is_hp_aura_passive(config.get_ability("basic_attack")),
		"basic attack is not an hp aura")
	assert_false(HpAuraHelper.is_hp_aura_passive({}), "empty dict is not an hp aura")
	var zh_huanxi := SummonHelper.description(huanxi)
	assert_true(zh_huanxi.contains("3 金") and zh_huanxi.contains("犀玉"),
		"zh_CN summon desc carries cost and summoned piece")
	var zh_yurun := HpAuraHelper.description(yurun)
	assert_true(zh_yurun.contains("生命上限") and zh_yurun.contains("1C"),
		"zh_CN aura desc carries hp cap and radius")
	assert_true(SummonHelper.DESC_FALLBACKS.has("ability.beining_huanxi.desc"),
		"summon fallback table keyed by description_key")
	var huanxi_fallback := str(SummonHelper.DESC_FALLBACKS["ability.beining_huanxi.desc"])
	assert_true(huanxi_fallback.contains("1★ 3 金") and huanxi_fallback.contains("2★ 2 金")
		and huanxi_fallback.contains("3★ 1 金") and huanxi_fallback.contains("1★ 犀玉"),
		"summon fallback keeps zh_CN per-star wording")
	assert_true(str(HpAuraHelper.DESC_FALLBACKS["ability.xiyu_yurun.desc"]).contains("生命上限"),
		"aura fallback keeps zh_CN wording")
	assert_eq(SummonHelper.description({}), "", "empty ability -> empty summon desc")
	assert_eq(SummonHelper.description({"description_key": "unknown.beining.key"}), "",
		"unknown summon key -> empty")
	assert_eq(HpAuraHelper.description({}), "", "empty ability -> empty aura desc")
	assert_eq(HpAuraHelper.description({"description_key": "unknown.xiyu.key"}), "",
		"unknown aura key -> empty")
	assert_eq(HpAuraHelper.detail_for(yurun), "被动 · 回合结束", "aura passive short label")
	TranslationServer.set_locale(previous)
	config.free()


func test_helper_detail_and_error_text_mapping() -> void:
	assert_eq(SummonHelper.KIND_SUMMON, "summon", "summon kind constant")
	assert_eq(SummonHelper.detail(""), "", "available -> empty detail")
	assert_eq(SummonHelper.detail(SummonHelper.SummonUnitRulesScript.ERR_NOT_IN_FRIENDLY_ZONE),
		"需在己方最下两行", "friendly zone detail")
	assert_eq(SummonHelper.detail(SummonHelper.SummonUnitRulesScript.ERR_SUMMON_CELL_BLOCKED),
		"右侧格不可用", "cell blocked detail")
	assert_eq(SummonHelper.detail(SummonHelper.SummonUnitRulesScript.ERR_BOARD_CAP),
		"棋盘上限已满", "board cap detail")
	assert_eq(SummonHelper.detail(SummonHelper.SummonUnitRulesScript.ERR_NOT_ENOUGH_GOLD),
		"金币不足", "gold detail")
	assert_eq(SummonHelper.detail(SummonHelper.SummonUnitRulesScript.ERR_CANNOT_ACT),
		"已行动", "acted detail")
	assert_eq(SummonHelper.detail(SummonHelper.SummonUnitRulesScript.ERR_PENDING_MERGE),
		"请先处理当前选择", "pending merge detail")
	assert_eq(SummonHelper.detail(SummonHelper.SummonUnitRulesScript.ERR_PENDING_CHEST),
		"请先处理当前选择", "pending chest detail")
	assert_eq(SummonHelper.detail(SummonHelper.SummonUnitRulesScript.ERR_NOT_YOUR_TURN),
		"非我方回合", "not your turn detail")
	assert_eq(SummonHelper.detail(SummonHelper.SummonUnitRulesScript.ERR_PHASE),
		"非我方回合", "phase detail")
	assert_eq(SummonHelper.detail("ERR_WHAT"), "不可用", "unknown code detail fallback")
	# 三头六臂等独立额度单位行动技能额度已用 → 「技能已用」/ 专属 toast。
	var quota := FakeUnit.new()
	quota.action_quotas = {"action_skill": true}
	quota.action_skill_used_this_turn = true
	assert_eq(SummonHelper.detail(SummonHelper.SummonUnitRulesScript.ERR_CANNOT_ACT, quota),
		"技能已用", "quota spent detail")
	assert_eq(SummonHelper.error_text(SummonHelper.SummonUnitRulesScript.ERR_CANNOT_ACT, quota),
		"本 回 合 已 用 过 主 动 技 能", "quota spent toast")
	assert_eq(SummonHelper.error_text(SummonHelper.SummonUnitRulesScript.ERR_NOT_IN_FRIENDLY_ZONE),
		"需 在 己 方 最 下 两 行", "friendly zone toast")
	assert_eq(SummonHelper.error_text(SummonHelper.SummonUnitRulesScript.ERR_SUMMON_CELL_BLOCKED),
		"右 侧 格 不 可 用", "cell blocked toast")
	assert_eq(SummonHelper.error_text(SummonHelper.SummonUnitRulesScript.ERR_BOARD_CAP),
		"棋 盘 上 限 已 满", "board cap toast")
	assert_eq(SummonHelper.error_text(SummonHelper.SummonUnitRulesScript.ERR_NOT_ENOUGH_GOLD),
		"金 币 不 足", "gold toast")
	assert_eq(SummonHelper.error_text(SummonHelper.SummonUnitRulesScript.ERR_CANNOT_ACT),
		"该 棋 子 本 回 合 已 行 动", "acted toast")
	assert_eq(SummonHelper.error_text(SummonHelper.SummonUnitRulesScript.ERR_PENDING_MERGE),
		"请 先 处 理 当 前 选 择", "pending toast")
	assert_eq(SummonHelper.error_text(SummonHelper.SummonUnitRulesScript.ERR_NOT_YOUR_TURN),
		"现 在 不 是 你 的 回 合", "turn toast")
	assert_eq(SummonHelper.error_text("ERR_WHAT"), "无 法 召 唤 犀 玉", "unknown code toast fallback")
	assert_eq(SummonHelper.TOAST_FALLBACK, "无 法 召 唤 犀 玉", "fallback constant")


# --- skill rows / intro box -------------------------------------------------

func test_beining_summon_entry_states() -> void:
	var previous := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	var config = _config()
	var state = _state()
	var unit = _add_unit(state, config, "u_bn", "beining", FRIENDLY_CELL)
	var entries: Array = _entries_for(state, config, unit)
	assert_eq(entries.size(), 1, "beining exposes only the active summon row")
	var entry := _entry_by_id(entries, BEINING_ABILITY)
	assert_false(entry.is_empty(), "唤犀 row present")
	assert_eq(str(entry.get("name", "")), "唤犀", "localized name 唤犀")
	assert_eq(int(entry.get("cost", -1)), 3, "唤犀 costs 3 gold")
	assert_eq(str(entry.get("kind", "")), SummonHelper.KIND_SUMMON, "kind summon")
	assert_true(bool(entry.get("available", false)), "castable in friendly zone with empty right cell")
	assert_eq(str(entry.get("detail", "x")), "", "available row has no disabled detail")
	var desc := str(entry.get("desc", ""))
	assert_true(desc.contains("3 金") and desc.contains("犀玉"), "desc from localized data")
	assert_false(desc.contains("未接入"), "active row never shows 未接入")
	# 右侧格被占用。
	var state_b = _state()
	var unit_b = _add_unit(state_b, config, "u_bn_b", "beining", FRIENDLY_CELL)
	var _blocker = _add_unit(state_b, config, "u_xy_b", "xiyu", XIYU_CELL)
	var blocked := _entry_by_id(_entries_for(state_b, config, unit_b), BEINING_ABILITY)
	assert_false(bool(blocked.get("available", true)), "blocked right cell disables the row")
	assert_eq(str(blocked.get("detail", "")), "右侧格不可用", "blocked detail")
	# 不在己方最下两行。
	var state_z = _state()
	var unit_z = _add_unit(state_z, config, "u_bn_z", "beining", OUTSIDE_CELL)
	var zone := _entry_by_id(_entries_for(state_z, config, unit_z), BEINING_ABILITY)
	assert_false(bool(zone.get("available", true)), "outside friendly zone disables the row")
	assert_eq(str(zone.get("detail", "")), "需在己方最下两行", "zone detail")
	# 金币不足。
	var state_g = _state()
	var unit_g = _add_unit(state_g, config, "u_bn_g", "beining", FRIENDLY_CELL)
	state_g.get_player("player").gold = 2
	var gold := _entry_by_id(_entries_for(state_g, config, unit_g), BEINING_ABILITY)
	assert_false(bool(gold.get("available", true)), "2 gold disables the 3-gold skill")
	assert_eq(str(gold.get("detail", "")), "金币不足", "gold detail")
	# 已行动。
	var state_a = _state()
	var unit_a = _add_unit(state_a, config, "u_bn_a", "beining", FRIENDLY_CELL)
	unit_a.has_acted_this_turn = true
	var acted := _entry_by_id(_entries_for(state_a, config, unit_a), BEINING_ABILITY)
	assert_false(bool(acted.get("available", true)), "acted unit disables the row")
	assert_eq(str(acted.get("detail", "")), "已行动", "acted detail")
	# 三头六臂等独立额度：行动技能额度已用 → 技能已用。
	var state_q = _state()
	var unit_q = _add_unit(state_q, config, "u_bn_q", "beining", FRIENDLY_CELL)
	unit_q.action_quotas = {"action_skill": true}
	unit_q.action_skill_used_this_turn = true
	var quota_entry := _entry_by_id(_entries_for(state_q, config, unit_q), BEINING_ABILITY)
	assert_false(bool(quota_entry.get("available", true)), "spent action skill quota disables the row")
	assert_eq(str(quota_entry.get("detail", "")), "技能已用", "quota spent detail")
	# 待处理三合。
	var state_p = _state()
	var unit_p = _add_unit(state_p, config, "u_bn_p", "beining", FRIENDLY_CELL)
	state_p.pending_merge = {"side": "player", "piece_id": "beining", "star": 2}
	var pending := _entry_by_id(_entries_for(state_p, config, unit_p), BEINING_ABILITY)
	assert_false(bool(pending.get("available", true)), "pending merge disables the row")
	assert_eq(str(pending.get("detail", "")), "请先处理当前选择", "pending detail")
	# 非我方回合。
	var state_t = _state()
	var unit_t = _add_unit(state_t, config, "u_bn_t", "beining", FRIENDLY_CELL)
	state_t.active_side = "enemy"
	var turn := _entry_by_id(_entries_for(state_t, config, unit_t), BEINING_ABILITY)
	assert_false(bool(turn.get("available", true)), "enemy turn disables the row")
	assert_eq(str(turn.get("detail", "")), "非我方回合", "turn detail")
	# 棋盘上限已满（初始上限 7，放满 7 枚普通棋子）。
	var state_c = _state()
	var unit_c = _add_unit(state_c, config, "u_bn_c", "beining", Vector2i(0, 6))
	for i in 6:
		_add_unit(state_c, config, "u_fill_%d" % i, "xiyu", Vector2i(i + 1, 7))
	var cap := _entry_by_id(_entries_for(state_c, config, unit_c), BEINING_ABILITY)
	assert_false(bool(cap.get("available", true)), "board cap reached disables the row")
	assert_eq(str(cap.get("detail", "")), "棋盘上限已满", "board cap detail")
	TranslationServer.set_locale(previous)
	config.free()


## 唤犀金币费用按星级（1★ 3 / 2★ 2 / 3★ 1）：数据驱动、技能栏价签按当前星级显示、金币边界可用性。
func test_beining_star_scaled_cost_and_gold_boundaries() -> void:
	var previous := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	var config = _config()
	var ability: Dictionary = config.get_ability(BEINING_ABILITY)
	assert_eq(SummonHelper.gold_cost_for(ability, 1), 3, "1★ gold cost is 3")
	assert_eq(SummonHelper.gold_cost_for(ability, 2), 2, "2★ gold cost is 2")
	assert_eq(SummonHelper.gold_cost_for(ability, 3), 1, "3★ gold cost is 1")
	var custom: Dictionary = ability.duplicate(true)
	custom["gold_cost_by_star"] = {"1": 5, "2": 4, "3": 0}
	assert_eq(SummonHelper.gold_cost_for(custom, 1), 5, "custom 1★ cost is data-driven")
	assert_eq(SummonHelper.gold_cost_for(custom, 2), 4, "custom 2★ cost is data-driven")
	assert_eq(SummonHelper.gold_cost_for(custom, 3), 0, "custom 3★ cost is data-driven")
	var legacy: Dictionary = ability.duplicate(true)
	legacy.erase("gold_cost_by_star")
	assert_eq(SummonHelper.gold_cost_for(legacy, 2), 3, "missing star table falls back to gold_cost")
	var desc := SummonHelper.description(ability)
	assert_true(desc.contains("1★ 3 金") and desc.contains("2★ 2 金")
		and desc.contains("3★ 1 金") and desc.contains("1★ 犀玉"),
		"description carries per-star gold costs and summoned 1★ xiyu")
	var fallback_desc := str(SummonHelper.DESC_FALLBACKS.get("ability.beining_huanxi.desc", ""))
	assert_true(fallback_desc.contains("1★ 3 金") and fallback_desc.contains("2★ 2 金")
		and fallback_desc.contains("3★ 1 金") and fallback_desc.contains("1★ 犀玉"),
		"fallback keeps zh_CN per-star wording")
	# 技能栏价签按星级：3 / 2 / 1。
	var state = _state()
	var u1 = _add_unit(state, config, "u_bn_s1", "beining", Vector2i(0, 6), "player", 1)
	var u2 = _add_unit(state, config, "u_bn_s2", "beining", Vector2i(2, 6), "player", 2)
	var u3 = _add_unit(state, config, "u_bn_s3", "beining", Vector2i(4, 6), "player", 3)
	for pair in [[u1, 3], [u2, 2], [u3, 1]]:
		var entry := _entry_by_id(_entries_for(state, config, pair[0]), BEINING_ABILITY)
		assert_eq(int(entry.get("cost", -1)), int(pair[1]), "skill row price follows star")
		assert_true(bool(entry.get("available", false)), "castable with 50 gold")
		assert_eq(str(entry.get("detail", "x")), "", "available row has no disabled detail")
	# 金币边界：1★ 2 金不可用 / 3 金可用。
	var state1 = _state()
	var a1 = _add_unit(state1, config, "u_b1", "beining", FRIENDLY_CELL)
	state1.get_player("player").gold = 2
	var e1 := _entry_by_id(_entries_for(state1, config, a1), BEINING_ABILITY)
	assert_false(bool(e1.get("available", true)), "1★ at 2 gold is not castable")
	assert_eq(str(e1.get("detail", "")), "金币不足", "1★ gold detail")
	state1.get_player("player").gold = 3
	e1 = _entry_by_id(_entries_for(state1, config, a1), BEINING_ABILITY)
	assert_true(bool(e1.get("available", false)), "1★ at 3 gold is castable")
	# 2★：1 金不可用 / 2 金可用。
	var state2 = _state()
	var a2 = _add_unit(state2, config, "u_b2", "beining", FRIENDLY_CELL, "player", 2)
	state2.get_player("player").gold = 1
	var e2 := _entry_by_id(_entries_for(state2, config, a2), BEINING_ABILITY)
	assert_false(bool(e2.get("available", true)), "2★ at 1 gold is not castable")
	assert_eq(str(e2.get("detail", "")), "金币不足", "2★ gold detail")
	state2.get_player("player").gold = 2
	e2 = _entry_by_id(_entries_for(state2, config, a2), BEINING_ABILITY)
	assert_true(bool(e2.get("available", false)), "2★ at 2 gold is castable")
	# 3★：0 金不可用 / 1 金可用。
	var state3 = _state()
	var a3 = _add_unit(state3, config, "u_b3", "beining", FRIENDLY_CELL, "player", 3)
	state3.get_player("player").gold = 0
	var e3 := _entry_by_id(_entries_for(state3, config, a3), BEINING_ABILITY)
	assert_false(bool(e3.get("available", true)), "3★ at 0 gold is not castable")
	assert_eq(str(e3.get("detail", "")), "金币不足", "3★ gold detail")
	state3.get_player("player").gold = 1
	e3 = _entry_by_id(_entries_for(state3, config, a3), BEINING_ABILITY)
	assert_true(bool(e3.get("available", false)), "3★ at 1 gold is castable")
	TranslationServer.set_locale(previous)
	config.free()


func test_xiyu_passive_row_is_non_clickable_with_description() -> void:
	var previous := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	var config = _config()
	var state = _state()
	var unit = _add_unit(state, config, "u_xy", "xiyu", XIYU_CELL)
	var entries: Array = _entries_for(state, config, unit)
	assert_eq(entries.size(), 1, "xiyu exposes only the passive row")
	var entry: Dictionary = entries[0]
	assert_eq(str(entry.get("id", "")), XIYU_ABILITY, "passive row id")
	assert_eq(str(entry.get("name", "")), "玉润", "passive row name from zh_CN")
	assert_eq(int(entry.get("cost", -1)), 0, "passive costs no gold (no price tag)")
	assert_eq(str(entry.get("kind", "")), "passive", "kind passive")
	assert_true(bool(entry.get("passive", false)), "passive flag true")
	assert_false(bool(entry.get("available", true)), "passive is non-clickable")
	assert_eq(str(entry.get("detail", "")), "被动 · 回合结束", "passive short detail")
	var desc := str(entry.get("desc", ""))
	assert_true(desc.contains("生命上限") and desc.contains("1C"), "passive desc carries rules text")
	assert_false(desc.contains("未接入"), "passive row never shows 未接入")
	TranslationServer.set_locale(previous)
	config.free()


func test_intro_box_shows_huanxi_and_yurun() -> void:
	var previous := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	var config = _config()
	var state = _state()
	var beining = _add_unit(state, config, "u_bn_info", "beining", FRIENDLY_CELL)
	var xiyu = _add_unit(state, config, "u_xy_info", "xiyu", XIYU_CELL)
	var bn_info: Dictionary = PieceInfoBuilder.for_unit(config, beining, state)
	assert_eq(str(bn_info.get("name", "")), "贝宁", "beining intro name")
	assert_eq(str(bn_info.get("skill_title", "")), "唤犀", "beining intro skill title")
	var bn_desc := str(bn_info.get("skill_desc", ""))
	assert_true(bn_desc.contains("3 金") and bn_desc.contains("犀玉"), "beining intro desc")
	assert_false(bn_desc.contains("未接入"), "beining intro never 未接入")
	assert_eq(str(bn_info.get("passive_line", "")), "", "no duplicated passive_line for beining")
	var xy_info: Dictionary = PieceInfoBuilder.for_unit(config, xiyu, state)
	assert_eq(str(xy_info.get("name", "")), "犀玉", "xiyu intro name")
	assert_eq(str(xy_info.get("skill_title", "")), "玉润", "xiyu intro skill title")
	var xy_desc := str(xy_info.get("skill_desc", ""))
	assert_true(xy_desc.contains("生命上限"), "xiyu intro desc carries 生命上限")
	assert_true(xy_desc != "暂无", "xiyu intro desc not fallback 暂无")
	assert_eq(str(xy_info.get("passive_line", "")), "", "no duplicated passive_line for xiyu")
	var shop: Dictionary = PieceInfoBuilder.for_shop(config, "beining", 1, state.star_scaling)
	assert_eq(str(shop.get("skill_title", "")), "唤犀", "beining shop card shows 唤犀")
	var bench: Dictionary = PieceInfoBuilder.for_bench(
		config, "xiyu", 1, {}, state.star_scaling
	)
	assert_eq(str(bench.get("skill_title", "")), "玉润", "xiyu bench card shows 玉润")
	TranslationServer.set_locale(previous)
	config.free()


# --- summon presentation ----------------------------------------------------

func _summon_event(overrides := {}) -> Dictionary:
	var event := {
		"type": "summon",
		"caster_id": "p_bn",
		"ability_id": BEINING_ABILITY,
		"unit_id": "player_xiyu_1",
		"def_id": "xiyu",
		"star": 1,
		"side": "player",
		"cell": {"col": 2, "row": 6},
	}
	for key in overrides:
		event[key] = overrides[key]
	return event


func _setup_summon_presentation() -> Array:
	var host := FakeHost.new()
	var board := FakeBoard.new()
	host._board = board
	var p := SummonPresentation.new()
	p.setup(host, Callable(host, "_enqueue"))
	return [host, board, p]


func test_summon_presentation_enqueues_dedupes_and_resets() -> void:
	var pair := _setup_summon_presentation()
	var host: FakeHost = pair[0]
	var board: FakeBoard = pair[1]
	var p = pair[2]
	var state := FakeState.new()
	assert_almost_eq(SummonPresentation.ESTIMATE, 0.40, 0.0001, "estimate is 0.40s")
	assert_almost_eq(SummonFx.DURATION, 0.40, 0.0001, "fx duration matches estimate")
	state.summon_events = [_summon_event()]
	state.summon_seq = 1
	p.check(state)
	assert_eq(host.enqueued.size(), 1, "one public event -> one summon presentation")
	var entry: Dictionary = host.enqueued[0]
	assert_eq(str(entry.get("kind", "")), "summon", "enqueued as summon")
	assert_almost_eq(float(entry.get("estimate", 0.0)), 0.40, 0.0001, "estimate 0.40s")
	assert_true((entry.get("play") as Callable).is_valid(), "play callback is valid")
	assert_eq(board.requested_centers, [Vector2i(2, 6)],
		"center comes from board.cell_global_center (180° view handled by board)")
	# 幂等：同一 seq / 全量累积快照重投不重播。
	p.check(state)
	assert_eq(host.enqueued.size(), 1, "same seq/snapshot does not replay")
	# 累积快照：旧事件仍在，seq 增长只播新增那条。
	state.summon_events.append(_summon_event({"unit_id": "player_xiyu_2", "cell": [3, 6]}))
	state.summon_seq = 2
	p.check(state)
	assert_eq(host.enqueued.size(), 2, "only the new slice event is enqueued")
	assert_eq(board.requested_centers[1], Vector2i(3, 6), "[col,row] cell parsed")
	p.check(state)
	assert_eq(host.enqueued.size(), 2, "repeat sync still does not replay")
	# seq 回退（重赛 / 新局）清计数，同内容可再次播放。
	state.summon_seq = 0
	state.summon_events = []
	p.check(state)
	assert_eq(p._last_seq, 0, "seq rollback resets the counter")
	state.summon_events = [_summon_event()]
	state.summon_seq = 1
	p.check(state)
	assert_eq(host.enqueued.size(), 3, "same event replays after rematch reset")
	p.reset()
	assert_eq(p._seen.size(), 0, "reset clears dedupe keys")
	assert_eq(p._last_seq, 0, "reset clears seq cursor")


func test_summon_presentation_skips_invalid_events_and_handles_old_state() -> void:
	var pair := _setup_summon_presentation()
	var host: FakeHost = pair[0]
	var p = pair[2]
	var state := FakeState.new()
	state.summon_seq = 7
	state.summon_events = [
		"not a dictionary",
		{"type": "other", "cell": {"col": 1, "row": 6}},
		_summon_event({"cell": {"col": -1, "row": 6}}),
		_summon_event({"cell": {"col": 8, "row": 6}}),
		_summon_event({"cell": "bad"}),
		_summon_event({"cell": null}),
		_summon_event({"cell": Vector2i(4, 6)}),
	]
	p.check(state)
	assert_eq(host.enqueued.size(), 1, "only the valid summon event is enqueued")
	# 旧状态没有 summon_seq / summon_events：安全跳过，不报错不入队。
	var old_state := RefCounted.new()
	p.check(old_state)
	p.check(null)
	assert_eq(host.enqueued.size(), 1, "old state fields are absent -> ignored")
	assert_eq(SummonPresentation.public_cell(Vector2i(1, 2)), Vector2i(1, 2), "Vector2i accepted")
	assert_eq(SummonPresentation.public_cell([4, 6]), Vector2i(4, 6), "[col,row] accepted")
	assert_eq(SummonPresentation.public_cell({"col": 7, "row": 0}), Vector2i(7, 0), "{col,row} accepted")
	assert_eq(SummonPresentation.public_cell(null), Vector2i(-1, -1), "missing cell is sentinel")
	var base := _summon_event()
	assert_ne(SummonPresentation.event_key(0, base), SummonPresentation.event_key(1, base),
		"index separates identical events")
	assert_ne(
		SummonPresentation.event_key(0, base),
		SummonPresentation.event_key(0, _summon_event({"cell": {"col": 3, "row": 6}})),
		"content changes the key"
	)
	assert_eq(SummonPresentation.event_key(0, base),
		SummonPresentation.event_key(0, _summon_event()), "same index/content gives same key")
