extends TestCase

## 小雪（xiaoxue）技能栏 / 技能助手单测（不加载主场景）：
## - 助手按数据识别被动误打误撞 / 3★ 限定主动雪中迷途、描述中文 fallback、错误码文案；
## - 技能栏条目：1★/2★ 只有被动行（无价签、不可点击、绝不「未接入」），3★ 多出 4 金主动行；
## - 主动行状态：可释放 / 金币不足 / 已行动 / 非我方回合 / 限定技已用（用过后置灰禁用）。

const Helper := preload("res://scripts/ui/xiaoxue_skill_helper.gd")
const SkillEntries := preload("res://scripts/main_skill_entries.gd")
const MatchStateScript := preload("res://core/model/match_state.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const TargetConfusionRulesScript := preload("res://core/rules/target_confusion_rules.gd")

const PASSIVE_ID := "xiaoxue_wudawuzhuang"
const CONFUSION_ID := "xiaoxue_xuezhongmitu"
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


func _add_unit(state, config, unit_id: String, star: int, cell := CASTER_CELL):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, "xiaoxue", config.get_piece("xiaoxue"), "player", cell, star)
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.has_acted_this_turn = false
	unit.entry_seq = state.next_entry_seq()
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


func _entry_by_id(entries: Array, entry_id: String) -> Dictionary:
	for entry in entries:
		if typeof(entry) == TYPE_DICTIONARY and str(entry.get("id", "")) == entry_id:
			return entry
	return {}


func test_helper_detects_passive_and_limited_active_by_effect_type() -> void:
	var config = _config()
	var passive: Dictionary = config.get_ability(PASSIVE_ID)
	var active: Dictionary = config.get_ability(CONFUSION_ID)
	assert_true(Helper.is_misdirect_passive(passive), "attack_misdirect passive recognised")
	assert_false(Helper.is_confusion_ability(passive), "passive is not the active")
	assert_true(Helper.is_confusion_ability(active), "target_confusion active recognised")
	assert_false(Helper.is_misdirect_passive(active), "active is not the passive")
	assert_true(Helper.is_xiaoxue_ability(passive), "passive is a xiaoxue ability")
	assert_true(Helper.is_xiaoxue_ability(active), "active is a xiaoxue ability")
	assert_false(Helper.is_xiaoxue_ability(config.get_ability("basic_attack")), "basic attack is neither")
	assert_eq(Helper.passive_detail(), "被动 · 误打误撞", "passive row short label")
	config.free()


func test_description_uses_localization_and_falls_back_to_chinese() -> void:
	var previous := str(TranslationServer.get_locale())
	var config = _config()
	var active: Dictionary = config.get_ability(CONFUSION_ID)
	var passive: Dictionary = config.get_ability(PASSIVE_ID)
	TranslationServer.set_locale("zh_CN")
	var zh_active := Helper.description(active)
	assert_true(zh_active.contains("4 金"), "zh_CN desc carries 4 gold cost")
	assert_true(zh_active.contains("50%"), "zh_CN desc carries 50% chance")
	var zh_passive := Helper.description(passive)
	assert_true(zh_passive.contains("50%"), "zh_CN passive desc carries 50%")
	assert_true(zh_passive.contains("敌方英雄"), "zh_CN passive desc mentions enemy hero")
	var active_key := "ability.xiaoxue_xuezhongmitu.desc"
	var passive_key := "ability.xiaoxue_wudawuzhuang.desc"
	for missing in ["", active_key]:
		var fallback := Helper.resolve_description(active_key, missing)
		assert_true(fallback.contains("4 金") and fallback.contains("限定技"),
			"missing active translation falls back to the Chinese final text")
	for missing in ["", passive_key]:
		var fallback := Helper.resolve_description(passive_key, missing)
		assert_true(fallback.contains("50%") and fallback.contains("敌方英雄"),
			"missing passive translation falls back too")
	assert_eq(Helper.resolve_description(active_key, "translated"), "translated",
		"normal translation is preferred")
	assert_eq(Helper.resolve_description("unknown.key", ""), "", "unknown key has no fallback")
	assert_eq(Helper.description({}), "", "empty ability -> empty description")
	TranslationServer.set_locale(previous)
	config.free()


func test_error_text_and_detail_mapping() -> void:
	assert_eq(Helper.TOAST_LIMITED_USED, "限 定 技 已 用", "limited used toast text (spaced style)")
	assert_eq(Helper.error_text("ERR_LIMITED_USED"), "限 定 技 已 用", "ERR_LIMITED_USED toast")
	assert_eq(Helper.error_text("ERR_NOT_ENOUGH_GOLD"), "金 币 不 足", "gold toast")
	assert_eq(Helper.error_text("ERR_CANNOT_ACT"), "该 棋 子 本 回 合 已 行 动", "acted toast")
	assert_eq(Helper.error_text("ERR_PENDING_MERGE"), "请 先 处 理 当 前 选 择", "pending toast")
	assert_eq(Helper.error_text("ERR_NOT_YOUR_TURN"), "现 在 不 是 你 的 回 合", "turn toast")
	assert_eq(Helper.error_text("ERR_WHAT"), "无 法 施 放 雪 中 迷 途", "unknown code fallback")
	assert_eq(Helper.DETAIL_LIMITED_USED, "限定技已用", "short limited-used label")
	assert_eq(Helper.DETAIL_NO_GOLD, "金币不足", "short gold label")
	assert_eq(Helper.DETAIL_ACTED, "已行动", "short acted label")


func test_skill_entries_star_gating_passive_row_and_limited_active() -> void:
	var previous := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	var config = _config()
	var state = _state()
	var u1 = _add_unit(state, config, "u_x1", 1, Vector2i(1, 5))
	var entries1: Array = _entries_for(state, config, u1)
	assert_eq(entries1.size(), 1, "1★ xiaoxue shows only the passive row")
	var passive := _entry_by_id(entries1, PASSIVE_ID)
	assert_false(passive.is_empty(), "passive row present at 1★")
	assert_eq(str(passive.get("kind", "")), Helper.KIND_PASSIVE, "passive kind")
	assert_true(bool(passive.get("passive", false)), "passive flag true")
	assert_eq(int(passive.get("cost", -1)), 0, "passive has no price tag")
	assert_eq(str(passive.get("detail", "")), "被动 · 误打误撞", "passive short detail")
	assert_false(bool(passive.get("available", true)), "passive row is not clickable")
	assert_false(str(passive.get("desc", "")).contains("未接入"), "passive never shows 未接入")
	assert_true(_entry_by_id(entries1, CONFUSION_ID).is_empty(), "1★ has no 雪中迷途 row")
	# 2★ 仍未解锁主动，只多 2★ 闪避（印章/词条由数据驱动，与技能栏无关）。
	var u2 = _add_unit(state, config, "u_x2", 2, Vector2i(2, 5))
	var entries2: Array = _entries_for(state, config, u2)
	assert_eq(entries2.size(), 1, "2★ xiaoxue still shows only the passive row")
	assert_true(_entry_by_id(entries2, CONFUSION_ID).is_empty(), "2★ has no 雪中迷途 row")
	# 3★ 解锁限定主动：4 金、kind=confusion、可释放、无「未接入」。
	var u3 = _add_unit(state, config, "u_x3", 3, Vector2i(3, 5))
	var entries3: Array = _entries_for(state, config, u3)
	assert_eq(entries3.size(), 2, "3★ xiaoxue shows passive + active")
	var active := _entry_by_id(entries3, CONFUSION_ID)
	assert_false(active.is_empty(), "3★ shows 雪中迷途")
	assert_eq(str(active.get("kind", "")), Helper.KIND_CONFUSION, "active kind")
	assert_eq(int(active.get("cost", -1)), 4, "active costs 4 gold")
	assert_eq(str(active.get("name", "")), "雪中迷途", "active localized name")
	assert_true(bool(active.get("available", false)), "active castable with gold/action")
	assert_eq(str(active.get("detail", "x")), "", "available row has no disabled detail")
	var desc := str(active.get("desc", ""))
	assert_true(desc.contains("4 金") and desc.contains("限定技"), "desc comes from localized data")
	assert_false(desc.contains("未接入"), "active never shows 未接入")
	config.free()
	TranslationServer.set_locale(previous)


func test_limited_active_entry_states_after_use_gold_and_action() -> void:
	var previous := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	var config = _config()
	# 金币不足。
	var state_g = _state()
	var u_g = _add_unit(state_g, config, "u_gold", 3)
	state_g.get_player("player").gold = 3
	var gold_entry := _entry_by_id(_entries_for(state_g, config, u_g), CONFUSION_ID)
	assert_false(bool(gold_entry.get("available", true)), "3 gold disables the 4-gold skill")
	assert_eq(str(gold_entry.get("detail", "")), "金币不足", "gold detail")
	# 已行动。
	var state_a = _state()
	var u_a = _add_unit(state_a, config, "u_acted", 3)
	u_a.has_acted_this_turn = true
	var acted_entry := _entry_by_id(_entries_for(state_a, config, u_a), CONFUSION_ID)
	assert_false(bool(acted_entry.get("available", true)), "acted unit disables the row")
	assert_eq(str(acted_entry.get("detail", "")), "已行动", "acted detail")
	# 非我方回合。
	var state_t = _state()
	var u_t = _add_unit(state_t, config, "u_turn", 3)
	state_t.active_side = "enemy"
	var turn_entry := _entry_by_id(_entries_for(state_t, config, u_t), CONFUSION_ID)
	assert_false(bool(turn_entry.get("available", true)), "enemy turn disables the row")
	assert_eq(str(turn_entry.get("detail", "")), "非我方回合", "turn detail")
	# 释放一次后：扣 4 金 + 耗行动 + limited_used；再次打开显示「限定技已用」且不可用。
	var state = _state()
	var unit = _add_unit(state, config, "u_cast", 3)
	var ability: Dictionary = config.get_ability(CONFUSION_ID)
	var cast: Dictionary = TargetConfusionRulesScript.apply(state, "u_cast", ability)
	assert_true(bool(cast.get("ok", false)), "core cast succeeds")
	assert_true(Helper.is_limited_used(unit, ability), "helper reads limited_used")
	assert_eq(Helper.check(state, unit, ability), "ERR_LIMITED_USED", "used skill reported first")
	assert_eq(Helper.error_text(Helper.check(state, unit, ability), unit), Helper.TOAST_LIMITED_USED,
		"reuse toast is limited-used text")
	var used_entry := _entry_by_id(_entries_for(state, config, unit), CONFUSION_ID)
	assert_false(bool(used_entry.get("available", true)), "used skill row disabled")
	assert_eq(str(used_entry.get("detail", "")), "限定技已用", "used row shows 限定技已用")
	assert_ne(str(used_entry.get("detail", "")), "未接入", "never 未接入")
	assert_eq(Helper.confusion_detail(state, unit, ability), "限定技已用", "detail helper agrees")
	config.free()
	TranslationServer.set_locale(previous)
