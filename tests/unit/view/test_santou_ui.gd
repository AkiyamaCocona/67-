extends TestCase

## 猴哥 2★ 强化「三头六臂」表现层 / UI 查询单测（不加载主场景）：
## - 技能栏：纯被动行（不可点击释放、无价签、不显示「未接入」），不占技能槽；
## - 三头六臂猴哥移动/普攻后耗行动技能仍可放；用过 1 个后该类禁用（「技能已用」）；
##   免费技能（筋斗云）不占额度照旧；无三头六臂回归「已行动」；
## - 绿框/可行动查询（highlightable / actionable）按剩余类别 + 免费技能；
## - MoveController 按移动额度判断（移动后不再给可达格，普攻/技能后仍可移动）；
## - 七十二变复制无/有三头六臂形态时被动行与额度切换、变回恢复；
## - 介绍框被动行 passive_line 与布局；
## - 技能行被动样式与不可点击（HeroSkillMenu 不发出 skill_chosen/skill_held）。

const SkillEntries := preload("res://scripts/main_skill_entries.gd")
const MatchDirectorQueries := preload("res://scripts/match/match_director_queries.gd")
const MoveControllerScript := preload("res://scripts/match/move_controller.gd")
const PieceInfoBuilder := preload("res://scripts/ui/piece_info_builder.gd")
const PieceInfoLayout := preload("res://scripts/ui/piece_info_layout.gd")
const HeroSkillMenu := preload("res://scripts/ui/hero_skill_menu.gd")
const HeroSkillRow := preload("res://scripts/ui/hero_skill_row.gd")
const MatchStateScript := preload("res://core/model/match_state.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const ActionRulesScript := preload("res://core/rules/action_rules.gd")
const MovementRulesScript := preload("res://core/rules/movement_rules.gd")
const AttackRulesScript := preload("res://core/rules/attack_rules.gd")
const StealthRulesScript := preload("res://core/rules/stealth_rules.gd")
const QishierRulesScript := preload("res://core/rules/qishier_rules.gd")
const DurationRulesScript := preload("res://core/rules/duration_rules.gd")
const EnhancementRulesScript := preload("res://core/rules/enhancement_rules.gd")
const BattleRNGScript := preload("res://core/rng/battle_rng.gd")

const SANTS_ID := "monkey_enhance_santou"
const YINSHEN_ID := "monkey_enhance_yinshen"
const HUADI_ID := "monkey_enhance_huadi"
const QISHIER_ID := "monkey_enhance_qishier"
const CLOUD_ID := "monkey_somersault_cloud"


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


class FakeBoard extends Control:
	var move_targets: Array = []
	var clear_count := 0

	func set_move_targets(cells, _owner_id := "") -> void:
		move_targets = Array(cells)

	func clear_move_targets() -> void:
		move_targets = []
		clear_count += 1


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


func _blade_def() -> Dictionary:
	return {
		"id": "ink_blade",
		"is_hero": false,
		"rarity": 1,
		"cost": 3,
		"attack_pattern": "any",
		"move_pattern": "orthogonal",
		"abilities": ["basic_attack"],
		"traits": [],
		"stats": {"hp": 20, "atk": 5, "mov": 2, "rng": 1},
		"flags": {"shop_eligible": true, "sellable": true, "benchable": true},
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


func _place(
	state,
	unit_id: String,
	def: Dictionary,
	side: String,
	pos: Vector2i,
	enhancements: Array = [],
	config = null,
	star := 1,
	traits_abilities: Dictionary = {}
):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, str(def.get("id", "x")), def, side, pos, star)
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.has_acted_this_turn = false
	unit.entry_seq = state.next_entry_seq()
	if not enhancements.is_empty():
		unit.set_enhancements(enhancements)
		var abilities: Dictionary = traits_abilities
		if abilities.is_empty() and config != null:
			abilities = config.abilities
		EnhancementRulesScript.apply_traits(unit, unit.enhancements, abilities)
	assert_true(state.board.place(unit_id, pos), "place %s" % unit_id)
	state.get_player(side).add_unit(unit)
	return unit


func _monkey(state, config, unit_id: String, pos: Vector2i, enhancements: Array, side := "player"):
	return _place(
		state, unit_id, config.get_piece("monkey_king"), side, pos, enhancements, config
	)


func _blade(state, config, unit_id: String, pos: Vector2i, side := "enemy"):
	var def: Dictionary = config.get_piece("ink_blade")
	if def.is_empty():
		def = _blade_def()
	return _place(state, unit_id, def, side, pos, [], config)


func _entries_for(host, unit) -> Array:
	var entries = SkillEntries.new()
	entries.setup(host)
	return entries.piece_skill_entries(unit)


func _entry_by_id(entries: Array, entry_id: String) -> Dictionary:
	for entry in entries:
		if typeof(entry) == TYPE_DICTIONARY and str(entry.get("id", "")) == entry_id:
			return entry
	return {}


func test_passive_row_and_action_skill_quota_progression() -> void:
	TranslationServer.set_locale("zh_CN")
	var config = _config()
	var state = _state()
	var monkey = _monkey(
		state, config, "p_monkey", Vector2i(3, 5), [SANTS_ID, YINSHEN_ID, HUADI_ID]
	)
	var enemy = _blade(state, config, "e_blade", Vector2i(3, 3))
	_place(state, "p_ally", config.get_piece("ink_blade"), "player", Vector2i(4, 5), [], config)
	var host = FakeHost.new()
	host.state = state
	host.config = config

	var list := _entries_for(host, monkey)
	var passive := _entry_by_id(list, SANTS_ID)
	assert_false(passive.is_empty(), "santou passive row exists")
	assert_eq(str(passive.get("kind", "")), "passive", "passive kind")
	assert_true(bool(passive.get("passive", false)), "passive flag")
	assert_false(bool(passive.get("available", true)), "passive row is not castable")
	assert_eq(int(passive.get("cost", -1)), 0, "passive row costs 0")
	assert_eq(str(passive.get("detail", "")), "被动", "passive row detail")
	assert_true(str(passive.get("desc", "")).length() > 0, "passive row has description")
	assert_false(str(passive.get("desc", "")).contains("未接入"), "passive never says 未接入")
	for entry in list:
		assert_false(str(entry.get("detail", "")).contains("未接入"),
			"no 未接入 row for implemented santou kit")
	var stealth0 := _entry_by_id(list, YINSHEN_ID)
	var shield0 := _entry_by_id(list, HUADI_ID)
	assert_true(bool(stealth0.get("available", false)), "stealth available before acting")
	assert_eq(str(stealth0.get("detail", "")), "", "stealth no disabled detail")
	assert_true(bool(shield0.get("available", false)), "shield available before acting")
	assert_eq(str(shield0.get("detail", "")), "", "shield no disabled detail")

	# 普通移动（凌空）后：普攻与耗行动技能额度都还在。
	assert_true(
		MovementRulesScript.move_unit(state.board, monkey, Vector2i(3, 4), config.abilities, state),
		"airwalk move succeeds"
	)
	monkey.mark_moved()
	list = _entries_for(host, monkey)
	stealth0 = _entry_by_id(list, YINSHEN_ID)
	shield0 = _entry_by_id(list, HUADI_ID)
	assert_true(bool(stealth0.get("available", false)), "stealth available after move")
	assert_true(bool(shield0.get("available", false)), "shield available after move")
	assert_eq(str(_entry_by_id(list, CLOUD_ID).get("detail", "")), "未激活",
		"cloud stays inert in own half")

	# 普攻后：耗行动技能额度仍在。
	var enemy_hp_before: int = int(enemy.hp)
	var hit: Dictionary = AttackRulesScript.apply_attack(
		state, "p_monkey", "e_blade", {}, config.abilities, BattleRNGScript.new(1)
	)
	assert_true(bool(hit.get("ok", false)), "attack succeeds after move")
	assert_lt(float(enemy.hp), float(enemy_hp_before), "enemy took damage")
	list = _entries_for(host, monkey)
	stealth0 = _entry_by_id(list, YINSHEN_ID)
	shield0 = _entry_by_id(list, HUADI_ID)
	assert_true(bool(stealth0.get("available", false)), "stealth available after move+attack")
	assert_true(bool(shield0.get("available", false)), "shield available after move+attack")
	assert_eq(str(_entry_by_id(list, SANTS_ID).get("kind", "")), "passive",
		"passive row stays")

	# 施放隐身法（唯一的耗行动技能）：技能类额度用掉，另一个耗行动技能禁用。
	var cast: Dictionary = StealthRulesScript.apply(
		state, "p_monkey", config.get_ability(YINSHEN_ID)
	)
	assert_true(bool(cast.get("ok", false)), "stealth cast succeeds after move+attack")
	list = _entries_for(host, monkey)
	stealth0 = _entry_by_id(list, YINSHEN_ID)
	shield0 = _entry_by_id(list, HUADI_ID)
	assert_false(bool(stealth0.get("available", true)), "stealth row disabled while stealthed")
	assert_true(str(stealth0.get("detail", "")).contains("隐"), "stealth row shows 隐 N 回合")
	assert_false(bool(shield0.get("available", true)), "shield disabled after skill quota spent")
	assert_eq(str(shield0.get("detail", "")), "技能已用", "shield row explains skill quota")

	# 免费技能（筋斗云）不占额度：三类额度用完后仍可放。
	var state2 = _state()
	var monkey2 = _monkey(state2, config, "p_m2", Vector2i(3, 0), [SANTS_ID, YINSHEN_ID, HUADI_ID])
	monkey2.has_acted_this_turn = true
	monkey2.moved_this_turn = true
	monkey2.attacks_made_this_turn = 1
	monkey2.action_skill_used_this_turn = true
	host.state = state2
	list = _entries_for(host, monkey2)
	var cloud := _entry_by_id(list, CLOUD_ID)
	assert_true(bool(cloud.get("available", false)), "cloud usable after all quotas spent")
	assert_eq(str(cloud.get("detail", "")), "", "cloud row has no disabled detail")
	assert_false(bool(_entry_by_id(list, YINSHEN_ID).get("available", true)),
		"action skill still disabled")
	assert_eq(str(_entry_by_id(list, YINSHEN_ID).get("detail", "")), "技能已用",
		"action skill explains quota even when acted")
	assert_eq(str(_entry_by_id(list, SANTS_ID).get("kind", "")), "passive",
		"passive row unaffected by spent quotas")
	config.free()


func test_non_santou_regression_skill_entries() -> void:
	TranslationServer.set_locale("zh_CN")
	var config = _config()
	var state = _state()
	var monkey = _monkey(state, config, "p_monkey", Vector2i(3, 5), [YINSHEN_ID, HUADI_ID])
	var host = FakeHost.new()
	host.state = state
	host.config = config

	var list := _entries_for(host, monkey)
	assert_true(_entry_by_id(list, SANTS_ID).is_empty(), "no passive row without santou")
	assert_true(bool(_entry_by_id(list, YINSHEN_ID).get("available", false)),
		"non-santou stealth available initially")
	assert_true(
		MovementRulesScript.move_unit(state.board, monkey, Vector2i(3, 4), config.abilities, state),
		"default move"
	)
	monkey.mark_moved()
	list = _entries_for(host, monkey)
	assert_false(bool(_entry_by_id(list, YINSHEN_ID).get("available", true)),
		"default stealth disabled after move")
	assert_eq(str(_entry_by_id(list, YINSHEN_ID).get("detail", "")), "已行动",
		"default uses 已行动 wording")
	assert_false(bool(_entry_by_id(list, HUADI_ID).get("available", true)),
		"default shield disabled after move")
	assert_eq(str(_entry_by_id(list, HUADI_ID).get("detail", "")), "已行动",
		"default shield uses 已行动 wording")
	config.free()


func test_qishier_swaps_passive_row_and_restores_quota_ui() -> void:
	var config = _config()
	# 1) 变身为无三头六臂的墨刀客：被动行消失、剩余额度失去；变回后恢复。
	var state = _state()
	var monkey = _monkey(state, config, "p_monkey", Vector2i(3, 5), [SANTS_ID, QISHIER_ID])
	_blade(state, config, "e_target", Vector2i(4, 5))
	var host = FakeHost.new()
	host.state = state
	host.config = config
	var cast: Dictionary = QishierRulesScript.apply(
		state, "p_monkey", "e_target", config.get_ability(QISHIER_ID)
	)
	assert_true(bool(cast.get("ok", false)), "transform into blade ok")
	var list := _entries_for(host, monkey)
	assert_true(_entry_by_id(list, SANTS_ID).is_empty(), "copied non-santou form has no passive row")
	var locked := _entry_by_id(list, QISHIER_ID)
	assert_false(locked.is_empty(), "locked 七十二变 row appended")
	assert_eq(str(locked.get("detail", "")), "变身中 · 剩 3 回合", "locked row detail")
	assert_false(ActionRulesScript.uses_separate_quotas(monkey), "form lost santou quotas")
	assert_false(ActionRulesScript.can_move(monkey), "transformed form cannot move")
	assert_false(ActionRulesScript.can_attack(monkey), "transformed form cannot attack")

	# 2) 变身为也带三头六臂的目标：复制到被动行，剩余移动/普攻额度可用。
	var state2 = _state()
	var monkey2 = _monkey(state2, config, "p_m2", Vector2i(3, 5), [SANTS_ID, QISHIER_ID])
	var target_m = _monkey(
		state2, config, "e_m", Vector2i(4, 5), [SANTS_ID], "enemy"
	)
	host.state = state2
	var cast2: Dictionary = QishierRulesScript.apply(
		state2, "p_m2", "e_m", config.get_ability(QISHIER_ID)
	)
	assert_true(bool(cast2.get("ok", false)), "transform into santou target ok")
	list = _entries_for(host, monkey2)
	assert_false(_entry_by_id(list, SANTS_ID).is_empty(), "copied santou passive row shown")
	assert_true(ActionRulesScript.uses_separate_quotas(monkey2), "copy has santou quotas")
	assert_true(ActionRulesScript.can_move(monkey2), "unused move quota kept")
	assert_false(ActionRulesScript.can_use_action_skill(monkey2), "qishier used skill quota")
	assert_true(ActionRulesScript.can_attack(monkey2), "unused attack quota kept")
	assert_true(target_m != null, "target exists")

	# 3) 变回原身：被动行恢复，已用技能额度保留、未用移动/普攻恢复。
	for i in 3:
		DurationRulesScript.tick_turn_end(state2, "enemy")
	assert_false(monkey2.is_transformed(), "transform expired")
	host.state = state2
	list = _entries_for(host, monkey2)
	assert_false(_entry_by_id(list, SANTS_ID).is_empty(), "passive row restored after revert")
	assert_eq(str(_entry_by_id(list, SANTS_ID).get("kind", "")), "passive",
		"restored row is passive")
	var qishier_after := _entry_by_id(list, QISHIER_ID)
	assert_false(bool(qishier_after.get("available", true)),
		"qishier stays disabled after revert (skill quota kept)")
	assert_eq(str(qishier_after.get("detail", "")), "技能已用",
		"reverted qishier row explains skill quota")
	assert_true(ActionRulesScript.can_move(monkey2), "unused move restored after revert")
	assert_true(ActionRulesScript.can_attack(monkey2), "unused attack restored after revert")
	config.free()


func test_highlightable_and_actionable_queries_for_santou() -> void:
	var config = _config()
	var state = _state()
	var monkey = _monkey(state, config, "p_monkey", Vector2i(3, 5), [SANTS_ID])
	var host = FakeHost.new()
	host.state = state
	host.config = config
	var queries = MatchDirectorQueries.new()
	queries.setup(host)

	assert_true(queries.actionable_unit_ids().has("p_monkey"), "santou actionable at start")
	assert_true(queries.highlightable_unit_ids().has("p_monkey"), "santou highlighted at start")
	monkey.moved_this_turn = true
	monkey.mark_acted()
	assert_true(queries.actionable_unit_ids().has("p_monkey"), "still actionable after move")
	assert_true(queries.highlightable_unit_ids().has("p_monkey"), "still highlighted after move")
	monkey.attacks_made_this_turn = 1
	assert_true(queries.actionable_unit_ids().has("p_monkey"), "still actionable after attack")
	monkey.action_skill_used_this_turn = true
	assert_false(queries.actionable_unit_ids().has("p_monkey"), "exhausted not actionable")
	assert_false(
		queries.highlightable_unit_ids().has("p_monkey"),
		"exhausted without free skill loses green border"
	)

	# 三类额度用完后筋斗云仍可用：只亮绿框（不接收左键），保持 highlightable。
	state.board.move(monkey.pos, Vector2i(3, 0))
	monkey.pos = Vector2i(3, 0)
	assert_false(queries.actionable_unit_ids().has("p_monkey"),
		"free-skill-only monkey is not left-click actionable")
	assert_true(queries.highlightable_unit_ids().has("p_monkey"),
		"free-skill-only monkey keeps green border indicator")
	monkey.cloud_used_this_turn = true
	assert_false(queries.highlightable_unit_ids().has("p_monkey"),
		"green border off once free skill is also used")

	# 非拥有者回归：移动后不再可行动；免费技能可用时只亮绿框。
	var state2 = _state()
	var plain = _monkey(state2, config, "p_plain", Vector2i(3, 5), [])
	host.state = state2
	assert_true(queries.actionable_unit_ids().has("p_plain"), "default actionable at start")
	plain.moved_this_turn = true
	plain.mark_acted()
	assert_false(queries.actionable_unit_ids().has("p_plain"), "default done after move")
	assert_false(queries.highlightable_unit_ids().has("p_plain"),
		"default done after move without free skill")
	state2.board.move(plain.pos, Vector2i(3, 0))
	plain.pos = Vector2i(3, 0)
	assert_true(queries.highlightable_unit_ids().has("p_plain"),
		"default cloud still lights green border")
	assert_false(queries.actionable_unit_ids().has("p_plain"),
		"default cloud-only is not actionable")
	config.free()


func test_move_controller_uses_move_quota() -> void:
	var config = _config()
	var state = _state()
	var monkey = _monkey(state, config, "p_monkey", Vector2i(3, 5), [SANTS_ID, YINSHEN_ID])
	var board = FakeBoard.new()
	var controller = MoveControllerScript.new()
	controller.setup(
		board, state, func() -> bool: return true, func(_id, _cell) -> bool: return true
	)

	assert_true(controller.select("p_monkey"), "santou can select to move")
	assert_gt(float(board.move_targets.size()), 0.0, "reachable cells shown")
	board.move_targets = []

	# 普攻/技能后（尚未移动）：仍可选中移动。
	monkey.attacks_made_this_turn = 1
	monkey.action_skill_used_this_turn = true
	monkey.mark_acted()
	assert_true(controller.select("p_monkey"), "santou can still move after attack/skill")
	assert_gt(float(board.move_targets.size()), 0.0, "reachable cells shown after other actions")
	controller.clear()

	# 移动额度用掉后：不再显示可达格/选中。
	monkey.moved_this_turn = true
	assert_false(controller.select("p_monkey"), "santou cannot select to move twice")
	assert_true(board.move_targets.is_empty(), "no move targets after move quota spent")

	# 非拥有者回归：行动后不可移动。
	var state2 = _state()
	var plain = _monkey(state2, config, "p_plain", Vector2i(3, 5), [])
	controller.bind_state(state2)
	assert_true(controller.select("p_plain"), "default can select before acting")
	controller.clear()
	plain.mark_acted()
	assert_false(controller.select("p_plain"), "default cannot move after acting")
	board.free()
	config.free()


func test_piece_info_passive_line_and_layout() -> void:
	TranslationServer.set_locale("zh_CN")
	var config = _config()
	var state = _state()
	var monkey = _monkey(state, config, "p_monkey", Vector2i(3, 5), [SANTS_ID])
	var info: Dictionary = PieceInfoBuilder.for_unit(config, monkey)
	var line := str(info.get("passive_line", ""))
	assert_true(line.contains("三头六臂"), "passive line names santou, got '%s'" % line)
	assert_true(line.contains("被动"), "passive line marks passive, got '%s'" % line)
	assert_true(line.contains("移动"), "passive line describes move quota")
	assert_false(line.contains("未接入"), "passive line never says 未接入")
	# 无三头六臂：空串。
	var plain = _monkey(state, config, "p_plain", Vector2i(4, 5), [])
	assert_eq(str(PieceInfoBuilder.for_unit(config, plain).get("passive_line", "x")), "",
		"no passive line without quota enhancement")

	var font := SystemFont.new()
	var anchor := Rect2(100, 100, 80, 80)
	var screen := Vector2(1600, 1000)
	var base := {
		"name": "猴哥", "meta": "动物园 · 3 金", "rarity": 1, "star": 1,
		"is_hero": false,
		"stat_rows": [
			{"label": "生命", "value": "3"}, {"label": "攻击", "value": "3"},
			{"label": "移动", "value": "2"}, {"label": "射程", "value": "1"},
		],
		"skill_title": "", "skill_desc": "暂无", "bonus_lines": [],
	}
	var plain_layout: Dictionary = PieceInfoLayout.compute(font, base, anchor, screen, 1.0)
	var passive := base.duplicate(true)
	passive["passive_line"] = line
	var passive_layout: Dictionary = PieceInfoLayout.compute(font, passive, anchor, screen, 1.0)
	assert_true(bool(passive_layout["has_passive"]), "passive section flagged")
	assert_eq(str(passive_layout["passive_text"]), line, "passive text kept")
	assert_gt(float(passive_layout["passive_size"].y), 0.0, "passive line measured")
	assert_gt(float(passive_layout["box"].y), float(plain_layout["box"].y),
		"panel grows for passive line")
	# 与七十二变/护罩共存时顺序：变身 → 护罩 → 被动 → 属性笺。
	var both := passive.duplicate(true)
	both["transform_line"] = "由猴哥「七十二变」所变 · 原形：猴哥（1★）· 复制：墨刀客 · 剩余 3 回合"
	both["shield_line"] = "画地为牢 · 剩 5 回合（无法被选中 · 免疫伤害）"
	var both_layout: Dictionary = PieceInfoLayout.compute(font, both, anchor, screen, 1.0)
	assert_true(
		float(both_layout["passive_pos"].y)
			>= float(both_layout["shield_pos"].y) + float(both_layout["shield_size"].y),
		"passive line stacks after shield line"
	)
	var chips: Array = both_layout["chips"]
	if not chips.is_empty():
		assert_ge(
			float(chips[0]["rect"].position.y),
			float(both_layout["passive_pos"].y) + float(both_layout["passive_size"].y),
			"stat chips stay below the passive line"
		)
	config.free()


func test_passive_skill_row_is_non_clickable_and_unpriced() -> void:
	var menu = HeroSkillMenu.new()
	menu.setup(SystemFont.new())
	var chosen := [0]
	var held := [0]
	menu.skill_chosen.connect(func(_id: String) -> void: chosen[0] += 1)
	menu.skill_held.connect(func(_id: String) -> void: held[0] += 1)
	var skills := [
		{
			"id": SANTS_ID, "name": "三头六臂", "cost": 0, "desc": "被动：每回合可分别移动、普攻与施放 1 个消耗行动的技能。",
			"detail": "被动", "kind": "passive", "passive": true, "available": false,
		},
	]
	menu.show_for(Rect2(100, 100, 80, 80), "猴哥", skills, 10, false, Vector2(1600, 1000), 1.0)
	assert_true(menu.is_showing(), "menu shows passive row")
	assert_eq(menu.skill_button_count(), 1, "one passive row")
	var row = menu._rows[0]
	assert_true(bool(row.passive), "row knows it is passive")
	assert_false(row._cost_view.visible, "passive row hides the gold price tag")
	assert_eq(row.mouse_default_cursor_shape, Control.CURSOR_ARROW,
		"passive row uses arrow cursor")
	assert_eq(row._name_label.get_theme_color("font_color"), HeroSkillRow.IVORY,
		"passive row stays bright even when can_act=false")
	menu.press_skill(0)
	menu.hold_skill(0)
	assert_eq(chosen[0], 0, "pressing passive row never emits skill_chosen")
	assert_eq(held[0], 0, "holding passive row never emits skill_held")
	row.mouse_entered.emit()
	assert_true(menu._desc_tooltip.is_tip_showing(), "hovering passive row shows its description")
	assert_true(menu._desc_tooltip.tip_text().contains("消耗行动的技能"),
		"passive tooltip carries description text")
	menu.hide_menu(false)
	menu.free()
