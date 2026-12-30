extends TestCase

## 胖子（pang_zi）/ 奶茶妹（nai_cha_mei）表现层单测（不加载主场景）：
## - chubby / milk_tea 矢量徽记几何（边界、杯型、软尺/珍珠不越界）；
## - 减肥 / 续杯 助手：数据驱动识别、按星描述、中文 fallback、错误码 → 短标 / toast 映射；
## - 技能栏：胖子被动行（不可点击 / 无价签 / 绝不「未接入」）；奶茶妹 0 金主动行（可用 / 已用置灰 / 非回合）；
## - 介绍框：胖子有效移动（≤50% → 3，否则 1，base mov 不变）、嘲讽词条、按星技能描述；
## - 续杯选目标：1★ 不含英雄 / 2★ 含英雄 / 护罩内排除；
## - turn_start_presentation / heal_presentation：切片、去重、seq 回退、非法跳过、died 仍播金币、estimate；
## - 金币牌不再绘制临时金币小字（temp>0 与 temp==0 呈现一致、sync_gold 不再下发临时金币、兼容旧假金币牌）；
## - move_controller：广 5 参 setup 传入 abilities 后低血胖子可达格为 3 格移动。

const Emblems := preload("res://scripts/art/piece_emblems.gd")
const Chubby := preload("res://scripts/art/piece_emblem_chubby.gd")
const MilkTea := preload("res://scripts/art/piece_emblem_milk_tea.gd")
const PangZiHelper := preload("res://scripts/ui/pang_zi_skill_helper.gd")
const HealHelper := preload("res://scripts/ui/heal_unit_skill_helper.gd")
const HealUnitRulesScript := preload("res://core/rules/heal_unit_rules.gd")
const SkillEntries := preload("res://scripts/main_skill_entries.gd")
const PieceInfoBuilder := preload("res://scripts/ui/piece_info_builder.gd")
const TurnStartPresentation := preload("res://scripts/match/turn_start_presentation.gd")
const HealPresentation := preload("res://scripts/match/heal_presentation.gd")
const MoveController := preload("res://scripts/match/move_controller.gd")
const GoldPurseView := preload("res://scripts/shop/gold_purse_view.gd")
const GoldPurseLayout := preload("res://scripts/shop/gold_purse_layout.gd")
const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")
const EconomyRulesScript := preload("res://core/rules/economy_rules.gd")
const StateSync := preload("res://scripts/main_state_sync.gd")
const MatchStateScript := preload("res://core/model/match_state.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")

const PANG_ZI_ABILITY := "pang_zi_jianfei"
const HEAL_ABILITY := "nai_cha_mei_xubei"
const PANG_CELL := Vector2i(3, 4)
const NCM_CELL := Vector2i(1, 5)
const ALLY_CELL := Vector2i(2, 5)
const ALLY2_CELL := Vector2i(3, 5)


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


class FakeState extends RefCounted:
	var turn_start_seq := 0
	var turn_start_events: Array = []
	var heal_seq := 0
	var heal_events: Array = []


class FakeBoard extends RefCounted:
	var requested_centers: Array = []
	var fx_nodes: Array = []
	var damage_calls: Array = []

	func is_inside_tree() -> bool:
		return true

	func get_global_transform() -> Transform2D:
		return Transform2D.IDENTITY

	func add_fx(node) -> void:
		fx_nodes.append(node)

	func cell_global_center(cell: Vector2i) -> Vector2:
		requested_centers.append(cell)
		return Vector2((7 - cell.x) * 72.0 + 36.0, (7 - cell.y) * 72.0 + 36.0)

	func cell_global_rect(cell: Vector2i) -> Rect2:
		var center := Vector2((7 - cell.x) * 72.0 + 36.0, (7 - cell.y) * 72.0 + 36.0)
		return Rect2(center - Vector2(36, 36), Vector2(72, 72))

	func spawn_damage_number_at(
		global_pos: Vector2, amount: int, base_size := 72.0, intensity := 1.0,
		color := Color("#ff6a55"), outline := Color(0.16, 0.02, 0.01, 0.95)
	) -> void:
		damage_calls.append({
			"pos": global_pos, "amount": amount, "base_size": base_size,
			"color": color, "outline": outline,
		})

	func fx_named(node_name: String) -> Array:
		var out: Array = []
		for node in fx_nodes:
			if node != null and str(node.name) == node_name:
				out.append(node)
		return out

	func free_fx() -> void:
		for node in fx_nodes:
			if node is Node and is_instance_valid(node):
				(node as Node).free()
		fx_nodes.clear()


class FakeHost extends RefCounted:
	var _board = null
	var enqueued: Array = []

	func _enqueue(kind: String, play: Callable, estimate: float) -> void:
		enqueued.append({"kind": kind, "play": play, "estimate": estimate})


class FakeMoveBoard extends RefCounted:
	var last_cells: Array = []
	var owner_id := ""

	func set_move_targets(cells: Array, owner := "") -> void:
		last_cells = cells.duplicate()
		owner_id = owner

	func clear_move_targets() -> void:
		last_cells = []


class FakePurseTemp extends RefCounted:
	var current := -1
	var cap := -1
	var temp := -1

	func set_gold(value: int, limit: int) -> void:
		current = value
		cap = limit

	func set_temp_gold(value: int) -> void:
		temp = value


class FakePurseLegacy extends RefCounted:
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


# --- emblems ----------------------------------------------------------------

func test_pang_zi_nai_cha_mei_motifs_and_geometry() -> void:
	var pang := _json("res://data/pieces/juan_wang/pang_zi.json")
	var ncm := _json("res://data/pieces/juan_wang/nai_cha_mei.json")
	assert_false(pang.is_empty() or ncm.is_empty(), "pang_zi / nai_cha_mei data readable")
	assert_eq(Emblems.motif_for(pang), "chubby", "pang_zi resolves to chubby")
	assert_eq(Emblems.motif_for(ncm), "milk_tea", "nai_cha_mei resolves to milk_tea")
	assert_eq(str(pang.get("visual", {}).get("theme", "")), "earth", "pang_zi theme earth")
	assert_eq(str(ncm.get("visual", {}).get("theme", "")), "earth", "nai_cha_mei theme earth")
	var r := 48.0
	var body := Chubby.body_points(Vector2.ZERO, r)
	assert_eq(body.size(), Chubby.BODY_SAMPLES, "chubby body sample count")
	var max_body := 0.0
	for point in body:
		max_body = maxf(max_body, (point as Vector2).length())
	assert_gt(max_body, r * 0.62, "chubby belly is readable")
	assert_le(max_body, r * 1.06, "chubby belly stays inside the emblem footprint")
	var tape := Chubby.tape_points(Vector2.ZERO, r)
	var max_tape := 0.0
	for point in tape:
		max_tape = maxf(max_tape, (point as Vector2).length())
	assert_le(max_tape, r * 1.06, "measuring tape stays inside the emblem footprint")
	assert_le((Chubby.COIN_CENTER.length() + Chubby.COIN_RADIUS) * r, r * 1.02,
		"chubby coin stays inside the token")
	var cup := MilkTea.cup_points(Vector2.ZERO, r)
	assert_eq(cup.size(), 4, "milk tea cup has four corners")
	var max_cup := 0.0
	for point in cup:
		max_cup = maxf(max_cup, (point as Vector2).length())
	assert_le(max_cup, r * 1.06, "milk tea cup stays inside the emblem footprint")
	assert_almost_eq(MilkTea.half_width_at(MilkTea.CUP_TOP_Y), MilkTea.CUP_TOP_HALF, 0.001,
		"cup top half width")
	assert_almost_eq(MilkTea.half_width_at(MilkTea.CUP_BOTTOM_Y), MilkTea.CUP_BOTTOM_HALF, 0.001,
		"cup bottom half width")
	for item in MilkTea.PEARLS:
		var pos: Vector2 = item[0]
		var s: float = float(item[1])
		assert_gt(pos.y, 0.0, "pearls sit in the lower cup")
		assert_le(absf(pos.x) + s, MilkTea.half_width_at(pos.y) + 0.02,
			"pearls stay inside the cup walls")
	assert_le((MilkTea.STRAW_TOP.length() + 0.06) * r, r * 1.06, "straw stays inside the token")


# --- helpers ----------------------------------------------------------------

func test_pang_zi_helper_detects_passive_and_descriptions() -> void:
	var previous := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	var config = _config()
	var ability: Dictionary = config.get_ability(PANG_ZI_ABILITY)
	assert_true(PangZiHelper.is_pang_zi_passive(ability), "pang_zi_jianfei is the diet passive")
	assert_false(PangZiHelper.is_pang_zi_passive(config.get_ability("basic_attack")),
		"basic_attack is not the diet passive")
	assert_false(PangZiHelper.is_pang_zi_passive(config.get_ability(HEAL_ABILITY)),
		"续杯 is not the diet passive")
	assert_false(PangZiHelper.is_pang_zi_passive({}), "empty ability is not the diet passive")
	assert_eq(PangZiHelper.detail_for(ability), "被动 · 回合开始", "passive row short detail")
	var d1 := PangZiHelper.description(ability, 1)
	assert_true(d1.contains("3 点") and d1.contains("1 枚"), "1★ desc carries hp cost / gold")
	assert_true(d1.contains("移动变为 3"), "1★ desc carries move override")
	assert_true(PangZiHelper.description(ability, 2).contains("4 点"), "2★ desc carries 4 hp cost")
	assert_true(PangZiHelper.description(ability, 2).contains("2 枚"), "2★ desc carries 2 gold")
	assert_true(PangZiHelper.description(ability, 3).contains("5 点"), "3★ desc carries 5 hp cost")
	for key in [
		"ability.pang_zi_jianfei.desc",
		"ability.pang_zi_jianfei.desc_star2",
		"ability.pang_zi_jianfei.desc_star3",
	]:
		assert_true(str(PangZiHelper.DESC_FALLBACKS.get(key, "")).contains("临时金币"),
			"fallback keeps zh_CN wording for %s" % key)
	assert_eq(PangZiHelper.resolve_description("ability.pang_zi_jianfei.desc", "ability.pang_zi_jianfei.desc"),
		PangZiHelper.DESC_FALLBACKS["ability.pang_zi_jianfei.desc"], "missing translation falls back")
	assert_eq(PangZiHelper.resolve_description("unknown.key", "unknown.key"), "", "unknown key -> empty")
	assert_eq(PangZiHelper.description({}), "", "missing ability -> empty desc")
	config.free()
	TranslationServer.set_locale(previous)


func test_heal_helper_detects_ability_and_maps_codes() -> void:
	var previous := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	var config = _config()
	var ability: Dictionary = config.get_ability(HEAL_ABILITY)
	assert_true(HealHelper.is_heal_ability(ability), "nai_cha_mei_xubei is heal_unit")
	assert_false(HealHelper.is_heal_ability(config.get_ability("basic_attack")),
		"basic_attack is not heal_unit")
	assert_false(HealHelper.is_heal_ability(config.get_ability(PANG_ZI_ABILITY)),
		"pang_zi_jianfei is not heal_unit")
	assert_false(HealHelper.is_heal_ability({}), "empty ability is not heal_unit")
	assert_true(HealHelper.description(ability, 1).contains("5 点"), "1★ desc heals 5")
	assert_true(HealHelper.description(ability, 2).contains("12 点"), "2★ desc heals 12")
	assert_true(HealHelper.description(ability, 2).contains("英雄恢复 2 点"), "2★ hero heals 2")
	assert_true(HealHelper.description(ability, 3).contains("回满"), "3★ desc full heals")
	for key in [
		"ability.nai_cha_mei_xubei.desc",
		"ability.nai_cha_mei_xubei.desc_star2",
		"ability.nai_cha_mei_xubei.desc_star3",
	]:
		assert_true(str(HealHelper.DESC_FALLBACKS.get(key, "")).contains("0 金"),
			"fallback keeps zh_CN wording for %s" % key)
	assert_eq(HealHelper.resolve_description("k", "k"), "", "unknown key -> empty")
	assert_eq(HealHelper.detail(""), "", "empty code -> no detail")
	assert_eq(HealHelper.detail(HealUnitRulesScript.ERR_ABILITY_USED_THIS_TURN), "本回合已用", "used detail")
	assert_eq(HealHelper.detail(HealUnitRulesScript.ERR_NOT_YOUR_TURN), "非我方回合", "not turn detail")
	assert_eq(HealHelper.detail(HealUnitRulesScript.ERR_NO_TARGET), "没有可选目标", "no target detail")
	assert_eq(HealHelper.detail("ERR_OTHER"), "不可用", "unknown detail falls back")
	assert_eq(HealHelper.error_text(HealUnitRulesScript.ERR_ABILITY_USED_THIS_TURN), "本 回 合 已 用", "used toast")
	assert_eq(HealHelper.error_text(HealUnitRulesScript.ERR_HERO_NOT_ALLOWED), "需 选 择 非 英 雄 棋 子",
		"hero not allowed toast")
	assert_eq(HealHelper.error_text(HealUnitRulesScript.ERR_INVALID_TARGET), "目 标 不 可 用", "invalid toast")
	assert_eq(HealHelper.error_text(HealUnitRulesScript.ERR_NO_TARGET), "请 先 选 择 目 标", "no target toast")
	assert_eq(HealHelper.error_text(HealUnitRulesScript.ERR_NO_CASTER), "施 法 者 不 在 场", "no caster toast")
	assert_eq(HealHelper.error_text(HealUnitRulesScript.ERR_NOT_YOUR_TURN), "现 在 不 是 你 的 回 合", "not turn toast")
	assert_eq(HealHelper.error_text(HealUnitRulesScript.ERR_CANNOT_ACT), "不 可 用", "cannot act toast")
	assert_eq(HealHelper.error_text(HealUnitRulesScript.ERR_NO_ABILITY), "无 法 使 用 续 杯", "fallback toast")
	config.free()
	TranslationServer.set_locale(previous)


# --- skill rows / helpers on real state -------------------------------------

func test_pang_zi_passive_row_and_heal_entry_states() -> void:
	var previous := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	var config = _config()
	var state = _state()
	var pang = _add_unit(state, config, "p_pz", "pang_zi", PANG_CELL, "player", 1)
	var pang2 = _add_unit(state, config, "p_pz2", "pang_zi", Vector2i(4, 4), "player", 2)
	var ncm = _add_unit(state, config, "p_ncm", "nai_cha_mei", NCM_CELL)
	if pang == null or pang2 == null or ncm == null:
		config.free()
		return
	var p_entries: Array = _entries_for(state, config, pang)
	assert_eq(p_entries.size(), 1, "pang_zi exposes only the passive row")
	var p_entry: Dictionary = p_entries[0]
	assert_eq(str(p_entry.get("id", "")), PANG_ZI_ABILITY, "passive row id")
	assert_eq(str(p_entry.get("name", "")), "减肥", "passive row name from zh_CN")
	assert_eq(str(p_entry.get("kind", "")), "passive", "passive kind")
	assert_true(bool(p_entry.get("passive", false)), "passive flag true")
	assert_false(bool(p_entry.get("available", true)), "passive row is non-clickable")
	assert_eq(int(p_entry.get("cost", -1)), 0, "passive row costs no gold")
	assert_eq(str(p_entry.get("detail", "")), "被动 · 回合开始", "passive row short detail")
	assert_true(str(p_entry.get("desc", "")).contains("临时金币"), "passive desc by star (1★)")
	assert_false(str(p_entry.get("desc", "")).contains("未接入"), "never shows 未接入")
	var p2_entry: Dictionary = _entries_for(state, config, pang2)[0]
	assert_true(str(p2_entry.get("desc", "")).contains("4 点"), "passive desc follows unit star (2★)")
	var h_entry: Dictionary = _entries_for(state, config, ncm)[0]
	assert_eq(str(h_entry.get("id", "")), HEAL_ABILITY, "heal row id")
	assert_eq(str(h_entry.get("name", "")), "续杯", "heal row name from zh_CN")
	assert_eq(str(h_entry.get("kind", "")), "heal", "heal kind")
	assert_eq(int(h_entry.get("cost", -1)), 0, "heal costs 0 gold")
	assert_true(bool(h_entry.get("available", false)), "heal available on own turn")
	assert_eq(str(h_entry.get("detail", "")), "", "available heal has no detail")
	assert_false(bool(h_entry.get("dimmed", false)), "fresh heal row is not dimmed")
	assert_true(str(h_entry.get("desc", "")).contains("5 点"), "heal desc by star (1★)")
	config.free()
	TranslationServer.set_locale(previous)


func test_heal_entry_states_follow_public_state() -> void:
	var previous := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	var config = _config()
	var state = _state()
	var ncm = _add_unit(state, config, "p_ncm", "nai_cha_mei", NCM_CELL)
	if ncm == null:
		config.free()
		return
	var ability: Dictionary = config.get_ability(HEAL_ABILITY)
	ncm.mark_free_ability_used(HEAL_ABILITY)
	assert_eq(HealHelper.check(state, ncm, ability),
		HealUnitRulesScript.ERR_ABILITY_USED_THIS_TURN, "used heal check error code")
	assert_false(HealHelper.available(state, ncm, ability), "used heal unavailable")
	var used_entry: Dictionary = _entries_for(state, config, ncm)[0]
	assert_false(bool(used_entry.get("available", true)), "used heal row unavailable")
	assert_true(bool(used_entry.get("dimmed", false)), "used heal row dimmed")
	assert_eq(str(used_entry.get("detail", "")), "本回合已用", "used heal row detail")
	state.active_side = "enemy"
	var off_entry: Dictionary = _entries_for(state, config, ncm)[0]
	assert_false(bool(off_entry.get("available", true)), "off-turn heal row unavailable")
	assert_eq(str(off_entry.get("detail", "")), "非我方回合", "off-turn detail")
	config.free()
	TranslationServer.set_locale(previous)


func test_heal_targets_follow_star_and_shield() -> void:
	var config = _config()
	var state = _state()
	var ncm = _add_unit(state, config, "p_ncm", "nai_cha_mei", NCM_CELL, "player", 1)
	var ally = _add_unit(state, config, "p_ally", "ink_blade", ALLY_CELL)
	var ally2 = _add_unit(state, config, "p_ally2", "ink_blade", ALLY2_CELL)
	var ncm2 = _add_unit(state, config, "p_ncm2", "nai_cha_mei", Vector2i(4, 5), "player", 2)
	if ncm == null or ally == null or ally2 == null or ncm2 == null:
		config.free()
		return
	var ability: Dictionary = config.get_ability(HEAL_ABILITY)
	var hero = state.get_hero("player")
	assert_true(hero != null, "player hero exists")
	# 1★：只含非英雄友方（含自己），不含英雄。
	var t1: Dictionary = HealUnitRulesScript.targets(state, ncm, ability)
	assert_true(t1.has(NCM_CELL), "1★ targets include self")
	assert_true(t1.has(ALLY_CELL) and t1.has(ALLY2_CELL), "1★ targets include friendly pieces")
	assert_false(t1.has(hero.pos), "1★ targets exclude the hero")
	assert_eq(str(t1.get(ALLY_CELL, "")), "p_ally", "target map cell -> unit_id")
	# 护罩内的友方不能被续杯选中。
	ally2.add_timed_effect("protection_shield", "player", 5, {"blocks_targeting": true})
	var t1_shield: Dictionary = HealUnitRulesScript.targets(state, ncm, ability)
	assert_false(t1_shield.has(ALLY2_CELL), "shielded ally is not a heal target")
	# 2★：可含英雄。
	var t2: Dictionary = HealUnitRulesScript.targets(state, ncm2, ability)
	assert_true(t2.has(hero.pos), "2★ targets include the hero")
	assert_false(HealUnitRulesScript.can_target(state, ncm, hero, ability),
		"1★ can_target rejects the hero")
	assert_true(HealUnitRulesScript.can_target(state, ncm2, hero, ability),
		"2★ can_target accepts the hero")
	assert_false(HealUnitRulesScript.can_target(state, ncm, state.find_unit("enemy_hero"), ability),
		"enemy hero is never a heal target")
	# check 错误码：用掉后 ERR_ABILITY_USED_THIS_TURN；非回合 ERR_NOT_YOUR_TURN。
	ncm.mark_free_ability_used(HEAL_ABILITY)
	assert_eq(HealHelper.check(state, ncm, ability), HealUnitRulesScript.ERR_ABILITY_USED_THIS_TURN,
		"used heal check")
	assert_true(HealUnitRulesScript.targets(state, ncm, ability).is_empty(),
		"used heal has no targets")
	state.active_side = "enemy"
	assert_eq(HealHelper.check(state, ncm2, ability), HealUnitRulesScript.ERR_NOT_YOUR_TURN,
		"off-turn heal check")
	config.free()


# --- info box (effective move) ----------------------------------------------

func test_piece_info_builder_shows_effective_mov_for_pang_zi() -> void:
	var previous := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	var config = _config()
	var state = _state()
	var pang = _add_unit(state, config, "p_pz", "pang_zi", PANG_CELL)
	if pang == null:
		config.free()
		return
	var full_info: Dictionary = PieceInfoBuilder.for_unit(config, pang, state)
	assert_eq(int(full_info.get("mov", -1)), 1, "full HP info shows base mov 1")
	assert_eq(str(full_info["stat_rows"][2]["value"]), "1", "full HP stat row 1")
	assert_eq(str(full_info.get("skill_title", "")), "减肥", "info skill title")
	pang.hp = 3
	var low_info: Dictionary = PieceInfoBuilder.for_unit(config, pang, state)
	assert_eq(int(low_info.get("mov", -1)), 3, "low HP info shows effective mov 3")
	assert_eq(str(low_info["stat_rows"][2]["value"]), "3", "low HP stat row 3")
	assert_eq(int(pang.mov), 1, "base mov unchanged")
	var rows: Array = low_info.get("trait_rows", [])
	assert_eq(rows.size(), 1, "pang_zi has taunt row")
	assert_eq(str(rows[0].get("name", "")), "嘲讽", "taunt row localized")
	config.free()
	TranslationServer.set_locale(previous)


# --- turn_start presentation ------------------------------------------------

func _turn_start_event(overrides := {}) -> Dictionary:
	var event := {
		"type": "self_damage_gold", "side": "enemy", "unit_id": "e_pz",
		"ability_id": PANG_ZI_ABILITY, "star": 1, "hp_cost": 3,
		"hp_before": 6, "hp_after": 3, "gold_gain": 1, "gold_after": 1,
		"temp_gold_after": 1, "cell": {"col": 2, "row": 1}, "died": false,
	}
	for key in overrides:
		event[key] = overrides[key]
	return event


func _setup_turn_start() -> Array:
	var host := FakeHost.new()
	var board := FakeBoard.new()
	host._board = board
	var p = TurnStartPresentation.new()
	p.setup(host, Callable(host, "_enqueue"))
	return [host, board, p]


func test_turn_start_presentation_enqueues_dedupes_and_resets() -> void:
	var pair := _setup_turn_start()
	var host: FakeHost = pair[0]
	var board: FakeBoard = pair[1]
	var p = pair[2]
	var state := FakeState.new()
	assert_almost_eq(TurnStartPresentation.ESTIMATE, 0.60, 0.0001, "estimate is 0.60s")
	state.turn_start_events = [_turn_start_event()]
	state.turn_start_seq = 1
	p.check(state)
	assert_eq(host.enqueued.size(), 1, "one public event -> one turn_start presentation")
	var entry: Dictionary = host.enqueued[0]
	assert_eq(str(entry.get("kind", "")), "turn_start", "enqueued as turn_start")
	assert_almost_eq(float(entry.get("estimate", 0.0)), 0.60, 0.0001, "estimate 0.60s")
	assert_eq(board.requested_centers, [Vector2i(2, 1)],
		"center comes from board.cell_global_center (180° view handled by board)")
	p.check(state)
	assert_eq(host.enqueued.size(), 1, "same seq/snapshot does not replay")
	state.turn_start_events.append(_turn_start_event({
		"unit_id": "e_pz2", "cell": [3, 1], "hp_cost": 4, "gold_gain": 2,
	}))
	state.turn_start_seq = 2
	p.check(state)
	assert_eq(host.enqueued.size(), 2, "only the new slice event is enqueued")
	assert_eq(board.requested_centers[1], Vector2i(3, 1), "[col,row] cell parsed")
	p.check(state)
	assert_eq(host.enqueued.size(), 2, "repeat sync still does not replay")
	state.turn_start_seq = 0
	state.turn_start_events = []
	p.check(state)
	assert_eq(p._last_seq, 0, "seq rollback resets the counter")
	state.turn_start_events = [_turn_start_event()]
	state.turn_start_seq = 1
	p.check(state)
	assert_eq(host.enqueued.size(), 3, "same event replays after rematch reset")
	p.reset()
	assert_eq(p._seen.size(), 0, "reset clears dedupe keys")
	assert_eq(p._last_seq, 0, "reset clears seq cursor")


func test_turn_start_presentation_play_labels_and_died_gold() -> void:
	var pair := _setup_turn_start()
	var host: FakeHost = pair[0]
	var board: FakeBoard = pair[1]
	var p = pair[2]
	var state := FakeState.new()
	state.turn_start_events = [_turn_start_event({
		"died": true, "hp_before": 2, "hp_after": -1, "hp_cost": 3, "gold_gain": 1,
	})]
	state.turn_start_seq = 1
	p.check(state)
	assert_eq(host.enqueued.size(), 1, "died event still enqueues turn_start")
	var duration: float = (host.enqueued[0]["play"] as Callable).call()
	assert_almost_eq(duration, 0.55, 0.0001, "play returns its duration")
	assert_eq(board.fx_named("TurnStartFx").size(), 1, "warm gold ring FX attached")
	assert_eq(board.damage_calls.size(), 1, "self damage number recorded")
	assert_eq(int(board.damage_calls[0].get("amount", 0)), 3, "red number equals hp_cost")
	var gold_labels: Array = board.fx_named("TurnStartTempGold")
	assert_eq(gold_labels.size(), 1, "temporary gold float text attached even when died")
	if gold_labels.size() == 1:
		assert_eq(str(gold_labels[0].text), "临 时 +1", "temporary gold text format")
		assert_true((gold_labels[0] as Label).visible, "gold label kept visible")
	board.free_fx()


func test_turn_start_presentation_skips_invalid_events_and_old_state() -> void:
	var pair := _setup_turn_start()
	var host: FakeHost = pair[0]
	var p = pair[2]
	var state := FakeState.new()
	state.turn_start_seq = 7
	state.turn_start_events = [
		"not a dictionary",
		{"type": "other", "cell": {"col": 1, "row": 6}},
		_turn_start_event({"cell": {"col": -1, "row": 6}}),
		_turn_start_event({"cell": {"col": 8, "row": 6}}),
		_turn_start_event({"cell": "bad"}),
		_turn_start_event({"cell": null}),
		_turn_start_event({"cell": Vector2i(4, 6)}),
	]
	p.check(state)
	assert_eq(host.enqueued.size(), 1, "only the valid turn_start event is enqueued")
	var old_state := RefCounted.new()
	p.check(old_state)
	p.check(null)
	assert_eq(host.enqueued.size(), 1, "old state fields are absent -> ignored")
	assert_eq(TurnStartPresentation.public_cell(Vector2i(1, 2)), Vector2i(1, 2), "Vector2i accepted")
	assert_eq(TurnStartPresentation.public_cell([4, 6]), Vector2i(4, 6), "[col,row] accepted")
	assert_eq(TurnStartPresentation.public_cell({"col": 7, "row": 0}), Vector2i(7, 0), "{col,row} accepted")
	assert_eq(TurnStartPresentation.public_cell(null), Vector2i(-1, -1), "missing cell sentinel")
	var base := _turn_start_event()
	assert_ne(TurnStartPresentation.event_key(0, base), TurnStartPresentation.event_key(1, base),
		"index separates identical events")
	assert_ne(TurnStartPresentation.event_key(0, base),
		TurnStartPresentation.event_key(0, _turn_start_event({"died": true})),
		"content changes the key")
	assert_eq(TurnStartPresentation.event_key(0, base),
		TurnStartPresentation.event_key(0, _turn_start_event()), "same index/content gives same key")


# --- heal presentation ------------------------------------------------------

func _heal_event(overrides := {}) -> Dictionary:
	var event := {
		"type": "heal_unit", "caster_id": "p_ncm", "ability_id": HEAL_ABILITY,
		"target_id": "p_ally", "target_cell": {"col": 2, "row": 5}, "star": 1,
		"hp_before": 3, "hp_after": 8, "max_hp": 10, "healed": 5, "target_is_hero": false,
	}
	for key in overrides:
		event[key] = overrides[key]
	return event


func _setup_heal() -> Array:
	var host := FakeHost.new()
	var board := FakeBoard.new()
	host._board = board
	var p = HealPresentation.new()
	p.setup(host, Callable(host, "_enqueue"))
	return [host, board, p]


func test_heal_presentation_enqueues_plays_and_handles_full_hp() -> void:
	var pair := _setup_heal()
	var host: FakeHost = pair[0]
	var board: FakeBoard = pair[1]
	var p = pair[2]
	var state := FakeState.new()
	assert_almost_eq(HealPresentation.ESTIMATE, 0.55, 0.0001, "estimate 0.55s")
	assert_almost_eq(HealPresentation.ESTIMATE_ZERO, 0.25, 0.0001, "full HP estimate 0.25s")
	state.heal_events = [_heal_event()]
	state.heal_seq = 1
	p.check(state)
	assert_eq(host.enqueued.size(), 1, "one heal event -> one heal presentation")
	var entry: Dictionary = host.enqueued[0]
	assert_eq(str(entry.get("kind", "")), "heal", "enqueued as heal")
	assert_almost_eq(float(entry.get("estimate", 0.0)), 0.55, 0.0001, "estimate 0.55s")
	assert_eq(board.requested_centers, [Vector2i(2, 5)], "target cell center requested")
	var duration: float = (entry["play"] as Callable).call()
	assert_almost_eq(duration, 0.55, 0.0001, "play duration matches estimate")
	assert_eq(board.fx_named("HealFX").size(), 1, "heal ring FX attached")
	var nums: Array = board.fx_named("HealNumber")
	assert_eq(nums.size(), 1, "green +N label attached when healed > 0")
	if nums.size() == 1:
		assert_eq(str(nums[0].text), "+5", "heal number text")
	# 幂等 + seq 回退 + reset。
	var before := host.enqueued.size()
	p.check(state)
	assert_eq(host.enqueued.size(), before, "repeat sync does not replay")
	state.heal_seq = 0
	state.heal_events = []
	p.check(state)
	assert_eq(p._last_seq, 0, "seq rollback resets the counter")
	state.heal_events = [_heal_event()]
	state.heal_seq = 1
	p.check(state)
	assert_eq(host.enqueued.size(), before + 1, "same event replays after rematch reset")
	p.reset()
	assert_eq(p._seen.size(), 0, "reset clears dedupe keys")
	assert_eq(p._last_seq, 0, "reset clears seq cursor")
	board.free_fx()


func test_heal_presentation_full_hp_short_feedback() -> void:
	var pair := _setup_heal()
	var host: FakeHost = pair[0]
	var board: FakeBoard = pair[1]
	var p = pair[2]
	var state := FakeState.new()
	state.heal_events = [_heal_event({
		"target_id": "p_ncm", "target_cell": [1, 5], "hp_before": 5, "hp_after": 5, "healed": 0,
	})]
	state.heal_seq = 1
	p.check(state)
	assert_eq(host.enqueued.size(), 1, "full HP event still enqueues a heal presentation")
	var entry: Dictionary = host.enqueued[0]
	assert_almost_eq(float(entry.get("estimate", 0.0)), 0.25, 0.0001,
		"full HP estimate is 0.25s")
	assert_eq(board.requested_centers, [Vector2i(1, 5)], "accepted [col,row] target cell")
	var duration: float = (entry["play"] as Callable).call()
	assert_almost_eq(duration, 0.25, 0.0001, "full HP play duration")
	assert_eq(board.fx_named("HealFX").size(), 1, "full HP still plays the short ring")
	assert_eq(board.fx_named("HealNumber").size(), 0, "full HP shows no +N number")
	board.free_fx()


func test_heal_presentation_skips_invalid_events_and_old_state() -> void:
	var pair := _setup_heal()
	var host: FakeHost = pair[0]
	var p = pair[2]
	var state := FakeState.new()
	state.heal_seq = 5
	state.heal_events = [
		"not a dictionary",
		{"type": "other", "target_cell": {"col": 1, "row": 6}},
		_heal_event({"target_cell": {"col": 8, "row": 5}}),
		_heal_event({"target_cell": "bad"}),
		_heal_event({"target_cell": null}),
		_heal_event({"target_cell": Vector2i(3, 5)}),
	]
	p.check(state)
	assert_eq(host.enqueued.size(), 1, "only the valid heal event is enqueued")
	p.check(RefCounted.new())
	p.check(null)
	assert_eq(host.enqueued.size(), 1, "old state fields absent -> ignored")
	assert_eq(HealPresentation.public_cell({"col": 0, "row": 7}), Vector2i(0, 7), "{col,row} accepted")
	var base := _heal_event()
	assert_ne(HealPresentation.event_key(0, base), HealPresentation.event_key(1, base),
		"index separates identical events")
	assert_ne(HealPresentation.event_key(0, base),
		HealPresentation.event_key(0, _heal_event({"healed": 0})),
		"content changes the key")
	assert_eq(HealPresentation.event_key(0, base),
		HealPresentation.event_key(0, _heal_event()), "same index/content gives same key")


# --- gold purse: temporary gold is not rendered -----------------------------

func _label_texts(node: Node) -> Array:
	var out: Array = []
	for child in node.get_children():
		if child is Label:
			out.append((child as Label).text)
		out.append_array(_label_texts(child))
	return out


func _purse_snapshot(purse) -> Dictionary:
	return {
		"value": purse._value.text,
		"cap": purse._cap_label.text,
		"value_pos": purse._value.position,
		"cap_pos": purse._cap_label.position,
		"labels": _label_texts(purse),
	}


func test_gold_purse_never_renders_temporary_gold_label() -> void:
	var purse = GoldPurseView.new()
	purse._font = LobbyTheme.make_fang_song_font()
	purse._bold_font = LobbyTheme.make_emboldened_font(purse._font)
	purse._build()
	purse.size = Vector2(320, 38)
	purse.set_gold(100, 100)
	purse.layout_for(Rect2(Vector2.ZERO, purse.size))
	assert_eq(purse._value.text, "100", "value text unchanged")
	assert_eq(purse._cap_label.text, "/ 100", "cap text unchanged")
	assert_false(purse.has_method("set_temp_gold"), "gold purse no longer accepts temp gold display")
	assert_eq(_label_texts(purse), ["金", "100", "/ 100"], "only seal / value / cap labels")
	for text in _label_texts(purse):
		assert_false(str(text).contains("临时"), "no label renders 临时: %s" % str(text))
	# temp_turn_gold > 0 与 == 0 走 sync_gold 后呈现完全一致（当前金币本身仍含临时金币）。
	var economy := {"mode": "fixed_reset", "grant_per_turn": 100}
	var state = _state()
	var player = state.get_player("player")
	player.gold = 103
	player.temp_turn_gold = 3
	var fake := FakeSyncMain.new()
	fake._gold_purse = purse
	fake._economy = economy
	var director := FakeDirector.new()
	director.state = state
	var flow := FakeFlow.new()
	flow.director = director
	fake._local_turn_flow = flow
	var sync = StateSync.new()
	sync.setup(fake)
	sync.sync_gold()
	var with_temp := _purse_snapshot(purse)
	assert_eq(str(with_temp["value"]), "103", "value still shows gold including temp")
	assert_false(str(with_temp["labels"]).contains("临时"), "temp>0 renders no 临时 text")
	player.temp_turn_gold = 0
	sync.sync_gold()
	var without_temp := _purse_snapshot(purse)
	assert_eq(with_temp, without_temp, "temp>0 and temp==0 render identically")
	purse.free()


func test_gold_purse_layout_stable_with_temp_gold_narrow() -> void:
	var purse = GoldPurseView.new()
	purse._font = LobbyTheme.make_fang_song_font()
	purse._bold_font = LobbyTheme.make_emboldened_font(purse._font)
	purse._build()
	var rect: Rect2 = GoldPurseLayout.rect_for(
		Rect2(Vector2(809.0, 72.0), Vector2(246.0, 430.0)),
		Rect2(Vector2(809.0, 547.0), Vector2(370.0, 195.0)),
		Vector2(1366, 768), 0.768
	)
	purse.layout_for(rect)
	purse.set_gold(101, 100)
	for temp in [0, 21]:
		purse.set_gold(101 + temp, 100)
		var before := _purse_snapshot(purse)
		assert_false(str(before["labels"]).contains("临时"),
			"1366x768 temp=%d: no temp label text" % temp)
		# 当前金币 + 上限两枚标签都留在文字区内，不被挤到进度线 / 钱币区。
		var area: Rect2 = purse._text_area
		for child in [purse._value, purse._cap_label]:
			var child_rect: Rect2 = (child as Control).get_rect()
			assert_ge(child_rect.position.x, area.position.x - 0.5,
				"temp=%d: label starts inside text area" % temp)
			assert_le(child_rect.end.x, area.end.x + 0.5,
				"temp=%d: label ends inside text area" % temp)
	# 更窄牌面 + 三位数：金币 / 上限仍不越出文字区。
	purse.layout_for(Rect2(Vector2.ZERO, Vector2(200, 29.2)))
	purse.set_gold(333, 100)
	var narrow_area: Rect2 = purse._text_area
	for child in [purse._value, purse._cap_label]:
		var narrow_rect: Rect2 = (child as Control).get_rect()
		assert_ge(narrow_rect.position.x, narrow_area.position.x - 0.5,
			"narrow: label starts inside text area")
		assert_le(narrow_rect.end.x, narrow_area.end.x + 0.5,
			"narrow: label ends inside text area")
	purse.free()


func test_sync_gold_ignores_temporary_gold_and_keeps_legacy_purse_compatible() -> void:
	var economy := {"mode": "fixed_reset", "grant_per_turn": 100}
	var state = _state()
	var player = state.get_player("player")
	player.gold_cap_bonus = 1
	player.gold = 101
	player.temp_turn_gold = 2
	var purse := FakePurseTemp.new()
	var fake := FakeSyncMain.new()
	fake._gold_purse = purse
	fake._economy = economy
	var director := FakeDirector.new()
	director.state = state
	var flow := FakeFlow.new()
	flow.director = director
	fake._local_turn_flow = flow
	var sync = StateSync.new()
	sync.setup(fake)
	sync.sync_gold()
	assert_eq(purse.current, 101, "purse shows current gold")
	assert_eq(purse.cap, 101, "purse cap unchanged (temp gold not in cap)")
	assert_eq(purse.temp, -1, "sync_gold no longer pushes temp gold to the purse")
	assert_eq(EconomyRulesScript.gold_cap_for_player(economy, player), 101,
		"temp gold does not affect the cap")
	# 旧假金币牌只有 set_gold(value, limit)：不报错、仍正确刷新金币与上限。
	var legacy := FakePurseLegacy.new()
	var fake2 := FakeSyncMain.new()
	fake2._gold_purse = legacy
	fake2._economy = economy
	var flow2 := FakeFlow.new()
	flow2.director = director
	fake2._local_turn_flow = flow2
	var sync2 = StateSync.new()
	sync2.setup(fake2)
	sync2.sync_gold()
	assert_eq(legacy.current, 101, "legacy purse still receives current gold")
	assert_eq(legacy.cap, 101, "legacy purse still receives cap")
	assert_false(legacy.has_method("set_temp_gold"), "legacy fake lacks set_temp_gold")


# --- move controller effective move -----------------------------------------

func test_move_controller_passes_abilities_for_low_hp_pang_zi() -> void:
	var config = _config()
	var state = _state()
	var pang = _add_unit(state, config, "p_pz", "pang_zi", PANG_CELL)
	if pang == null:
		config.free()
		return
	# 满血：基础移动 1 → 上下左右 4 格。
	var board := FakeMoveBoard.new()
	var ctrl = MoveController.new()
	ctrl.setup(board, state, Callable(), Callable(), config.abilities)
	assert_true(ctrl.select("p_pz"), "full HP pang_zi selectable")
	assert_eq(board.last_cells.size(), 4, "full HP pang_zi reaches 4 cells (move 1)")
	assert_eq(board.owner_id, "p_pz", "move target owner passed for highlight gating")
	ctrl.clear()
	assert_eq(board.last_cells.size(), 0, "clear empties move targets")
	# 低血（hp 3 / 6 = 50%）：有效移动 3 → 24 格；不需要改 unit.mov。
	pang.hp = 3
	assert_true(ctrl.select("p_pz"), "low HP pang_zi selectable")
	assert_eq(board.last_cells.size(), 24, "low HP pang_zi reaches 24 cells (move 3)")
	assert_true(board.last_cells.has(Vector2i(PANG_CELL.x, PANG_CELL.y - 3)),
		"3-step cell reached")
	ctrl.clear()
	# 旧 4 参 setup：无 abilities → 低血也按 base mov 1（兼容既有调用 / 测试）。
	var legacy_inst = MoveController.new()
	var legacy_board := FakeMoveBoard.new()
	legacy_inst.setup(legacy_board, state, Callable(), Callable())
	assert_true(legacy_inst.select("p_pz"), "legacy setup selectable")
	assert_eq(legacy_board.last_cells.size(), 4, "legacy setup ignores threshold override")
	config.free()
