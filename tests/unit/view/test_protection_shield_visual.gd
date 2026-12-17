extends TestCase

## 画地为牢护罩纯表现单测（不加载主场景）：
## - 罩沿刻度珠几何与亮珠数（普通 5 / 英雄 2）；
## - 护罩视图状态机（入场/刻度熄灭/截选闪亮/免疫涟漪/收拢淡出）；
## - 介绍框 shield_line 组装与布局（与七十二变行共存）；
## - 技能栏条目：识别 protection_shield 主动强化、己方有罩「罩剩N」+ 描述状态、敌方罩不影响；
## - 表现控制器：从公开状态/事件挂接护罩、移动后旧格收拢、客机事件消费不重复。

const ShieldArt := preload("res://scripts/art/protection_shield_art.gd")
const ShieldView := preload("res://scripts/board/protection_shield_view.gd")
const ShieldVisuals := preload("res://scripts/board/protection_shield_visuals.gd")
const SkillEntries := preload("res://scripts/main_skill_entries.gd")
const PieceInfoBuilder := preload("res://scripts/ui/piece_info_builder.gd")
const PieceInfoLayout := preload("res://scripts/ui/piece_info_layout.gd")
const MatchStateScript := preload("res://core/model/match_state.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")
const MovementRulesScript := preload("res://core/rules/movement_rules.gd")

const HUADI_ID := "monkey_enhance_huadi"


class FakeBoard extends Control:
	var views: Dictionary = {}
	var dying: Dictionary = {}
	var _fx_layer: Control

	func _init() -> void:
		_fx_layer = Control.new()
		_fx_layer.name = "FxLayer"
		add_child(_fx_layer)

	func unit_view(unit_id: String):
		return views.get(unit_id, null)

	func is_unit_dying(unit_id: String) -> bool:
		return bool(dying.get(unit_id, false))

	func cell_global_rect(cell: Vector2i) -> Rect2:
		return Rect2(float(cell.x) * 90.0, float(cell.y) * 90.0, 80.0, 80.0)


class FakeMain extends RefCounted:
	var _state = null
	var _board = null
	var _config = null
	var _rematch_in_progress := false
	var _online_turn_flow = null
	var _local_turn_flow = null

	func get_node_or_null(path: String):
		if path == "/root/ConfigDB":
			return _config
		return null

	func _current_match_state():
		return _state

	func _piece_display_name(piece: Dictionary, fallback_id: String) -> String:
		var key := str(piece.get("name_key", "")) if typeof(piece) == TYPE_DICTIONARY else ""
		if key != "":
			var translated := str(TranslationServer.translate(key))
			if translated != "" and translated != key:
				return translated
		return fallback_id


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
		"stats": {"hp": 10, "atk": 4, "mov": 2, "rng": 1},
	}


func _monkey_def() -> Dictionary:
	return {
		"id": "monkey_king",
		"is_hero": false,
		"rarity": 1,
		"cost": 3,
		"attack_pattern": "forward_arc",
		"move_pattern": "airwalk",
		"abilities": ["basic_attack"],
		"traits": [],
		"stats": {"hp": 3, "atk": 3, "mov": 2, "rng": 1},
	}


func _shield_ability() -> Dictionary:
	return {
		"id": HUADI_ID,
		"type": "enhancement",
		"gold_cost": 5,
		"action_cost": "action",
		"target": {"selector": "friendly_board_any", "global": true, "exclude_self": true},
		"effects": [{
			"type": "protection_shield",
			"duration_turns": 5,
			"hero_duration_turns": 2,
			"max_per_side": 1,
			"casts_per_turn": 1,
		}],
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


func _add_unit(state, side: String, unit_id: String, def: Dictionary, pos: Vector2i):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, str(def.get("id", "x")), def, side, pos, 1)
	unit.entry_seq = state.next_entry_seq()
	state.get_player(side).add_unit(unit)
	assert_true(state.board.place(unit_id, pos), "place %s" % unit_id)
	return unit


func test_bead_counts_geometry_and_lit_rule() -> void:
	assert_eq(ShieldArt.bead_count(false), 5, "normal shield has 5 beads")
	assert_eq(ShieldArt.bead_count(true), 2, "hero shield has 2 beads")
	assert_eq(ShieldArt.bead_count(false, 5), 5, "data max_turns 5 keeps 5 beads")
	assert_eq(ShieldArt.bead_count(true, 2), 2, "data max_turns 2 keeps 2 beads")

	var size := Vector2(106.0, 106.0)
	var normal_pos: Array = ShieldArt.bead_positions(size, 5, false)
	assert_eq(normal_pos.size(), 5, "5 bead positions")
	assert_almost_eq(float(normal_pos[0].x + normal_pos[4].x), size.x, 0.01,
		"beads are centered along the top rim")
	assert_lt(float(normal_pos[0].x), float(normal_pos[4].x), "beads ordered left to right")
	assert_almost_eq(float(normal_pos[0].y), float(normal_pos[4].y), 0.001,
		"beads share the rim line")
	assert_lt(float(normal_pos[0].y), size.y * 0.5, "beads sit on the outer rim, not the center")

	var hero_pos: Array = ShieldArt.bead_positions(size, 2, true)
	assert_eq(hero_pos.size(), 2, "hero has 2 bead positions")
	assert_gt(float(hero_pos[1].x - hero_pos[0].x), 1.0, "hero beads are spaced")

	var normal_outer: Rect2 = ShieldArt.frame_rect(size, false)
	assert_gt(normal_outer.position.x, -10.0, "normal outer frame wraps the token")
	assert_lt(normal_outer.position.x, 0.0, "normal outer frame grows beyond the token rect")
	var hero_outer: Rect2 = ShieldArt.frame_rect(size, true)
	assert_gt(hero_outer.size.x, size.x, "hero outer frame wraps the round token")

	assert_true(ShieldArt.is_bead_lit(0, 5), "first bead lit at 5")
	assert_true(ShieldArt.is_bead_lit(4, 5), "fifth bead lit at 5")
	assert_false(ShieldArt.is_bead_lit(4, 4), "fifth bead dark at 4")
	assert_true(ShieldArt.is_bead_lit(1, 2), "second bead lit at 2")
	assert_false(ShieldArt.is_bead_lit(2, 2), "third bead absent/dark at 2")
	assert_false(ShieldArt.is_bead_lit(0, 0), "no bead lit at 0")

	# 古金/墨色：不是玉青/绿色/朱红。
	assert_gt(ProtectionShieldArt_GOLD().r, ProtectionShieldArt_GOLD().g,
		"antique gold stays warm (red > green)")


func ProtectionShieldArt_GOLD() -> Color:
	return ShieldArt.GOLD


func test_shield_view_lifecycle_tick_flash_immune_collapse() -> void:
	var view = ShieldView.new()
	view.configure(5, 5, false)
	assert_eq(view.remaining_turns, 5, "remaining stored")
	assert_eq(view.max_beads, 5, "bead count stored")
	assert_false(view.is_hero_shield, "normal shield flag")

	view.play_appear()
	assert_true(view.is_appearing(), "appear starts")
	assert_true(view.is_animating(), "appear animates")
	view.advance(0.31)
	assert_eq(str(view.phase), "active", "appear settles into active")
	assert_false(view.is_animating(), "steady state is static (no breathing loop)")

	view.set_remaining(4)
	assert_eq(view.remaining_turns, 4, "remaining drops to 4")
	assert_eq(view.bead_pulse_index, 4, "rightmost lit bead just extinguished")
	assert_gt(view.bead_pulse_left, 0.0, "extinguished bead pulses softly")
	assert_gt(view.tick_glow_left, 0.0, "shield briefly glows on tick")
	view.advance(0.3)
	assert_eq(view.bead_pulse_index, -1, "bead pulse ends")
	assert_false(view.is_animating(), "idle again after tick")

	view.play_blocked_flash()
	assert_gt(view.flash_left, 0.0, "blocked attempt flashes the shield")
	view.advance(0.31)
	assert_almost_eq(view.flash_left, 0.0, 0.0001, "flash lasts ~0.3s")

	view.play_immune()
	assert_gt(view.ripple_left, 0.0, "immune damage starts ripple")
	view.advance(0.35)
	assert_almost_eq(view.ripple_left, 0.0, 0.0001, "ripple fades")

	view.play_collapse()
	assert_true(view.is_collapsing(), "collapse starts")
	view.advance(0.29)
	assert_eq(str(view.phase), "done", "collapse ends without leaving an empty shield")
	view.free()


func test_hero_shield_uses_two_beads_and_extinguishes_second() -> void:
	var view = ShieldView.new()
	view.configure(2, ShieldArt.bead_count(true, 2), true)
	assert_eq(view.max_beads, 2, "hero shield uses 2 beads")
	assert_true(view.is_hero_shield, "hero shield flag")
	view.play_appear()
	view.advance(0.31)
	view.set_remaining(1)
	assert_eq(view.remaining_turns, 1, "hero shield remaining 1")
	assert_eq(view.bead_pulse_index, 1, "second bead extinguished")
	view.free()


func test_piece_info_shield_line_and_layout_coexist_with_transform() -> void:
	var config = load("res://autoload/config_db.gd").new()
	assert_true(config.load_all(), "ConfigDB loads")
	var state = _state()
	var monkey = _add_unit(
		state, "player", "p_monkey", config.get_piece("monkey_king") if not config.get_piece("monkey_king").is_empty() else _monkey_def(), Vector2i(3, 5)
	)
	var effect: Dictionary = monkey.add_timed_effect(
		"protection_shield", "player", 5,
		{"caster_id": "p_cast", "cell": Vector2i(3, 5), "max_turns": 5,
		 "is_hero_shield": false, "enhancement_id": HUADI_ID}
	)
	assert_false(effect.is_empty(), "shield effect attached")
	assert_eq(
		PieceInfoBuilder.shield_line_for(monkey),
		"画地为牢 · 剩 5 回合（无法被选中 · 免疫伤害）",
		"shield line text"
	)
	var info: Dictionary = PieceInfoBuilder.for_unit(config, monkey)
	assert_eq(
		str(info.get("shield_line", "")),
		"画地为牢 · 剩 5 回合（无法被选中 · 免疫伤害）",
		"builder exposes shield_line"
	)

	# 无护罩：空串。
	var plain = _add_unit(state, "player", "p_plain", _blade_def(), Vector2i(4, 5))
	assert_eq(PieceInfoBuilder.shield_line_for(plain), "", "no shield -> empty line")
	var plain_info: Dictionary = PieceInfoBuilder.for_unit(config, plain)
	assert_eq(str(plain_info.get("shield_line", "x")), "", "builder keeps empty shield_line")

	# 布局：单行 / 与七十二变行共存 / 长文本换行增高 / 属性笺不被压。
	var font := SystemFont.new()
	var base: Dictionary = {
		"name": "墨刀客", "meta": "墨庭 · 3 金", "rarity": 1, "star": 2,
		"is_hero": false,
		"stat_rows": [
			{"label": "生命", "value": "140"}, {"label": "攻击", "value": "24"},
			{"label": "移动", "value": "3"}, {"label": "射程", "value": "1"},
		],
		"skill_title": "", "skill_desc": "暂无", "bonus_lines": [],
	}
	var anchor := Rect2(100, 100, 80, 80)
	var screen := Vector2(1600, 1000)
	var plain_layout: Dictionary = PieceInfoLayout.compute(font, base, anchor, screen, 1.0)
	var shield_info := base.duplicate(true)
	shield_info["shield_line"] = "画地为牢 · 剩 5 回合（无法被选中 · 免疫伤害）"
	var shield_layout: Dictionary = PieceInfoLayout.compute(font, shield_info, anchor, screen, 1.0)
	assert_true(bool(shield_layout["has_shield"]), "shield section flagged")
	assert_eq(str(shield_layout["shield_text"]), str(shield_info["shield_line"]), "shield text kept")
	assert_gt(float(shield_layout["shield_size"].y), 0.0, "shield line measured")
	assert_gt(float(shield_layout["box"].y), float(plain_layout["box"].y), "panel grows for shield line")
	var chips: Array = shield_layout["chips"]
	if not chips.is_empty():
		var chip_rect: Rect2 = chips[0]["rect"]
		assert_ge(
			chip_rect.position.y,
			float(shield_layout["shield_pos"].y) + float(shield_layout["shield_size"].y),
			"stat chips stay below the shield line"
		)

	var both := shield_info.duplicate(true)
	both["transform_line"] = "由猴哥「七十二变」所变 · 原形：猴哥（1★）· 复制：墨刀客 · 剩余 3 回合"
	var both_layout: Dictionary = PieceInfoLayout.compute(font, both, anchor, screen, 1.0)
	assert_true(bool(both_layout["has_transform"]), "transform section kept")
	assert_true(bool(both_layout["has_shield"]), "shield section kept alongside transform")
	assert_true(
		float(both_layout["shield_pos"].y) >= float(both_layout["transform_pos"].y) + float(both_layout["transform_size"].y),
		"shield line stacks after transform line"
	)
	assert_gt(float(both_layout["box"].y), float(shield_layout["box"].y), "both lines add height")
	assert_gt(
		float(both_layout["box"].y), float(plain_layout["box"].y), "coexisting lines grow panel"
	)
	config.free()


func test_skill_entries_recognize_shield_and_disable_with_own_shield() -> void:
	var config = load("res://autoload/config_db.gd").new()
	assert_true(config.load_all(), "ConfigDB loads")
	var state = _state()
	var monkey = _add_unit(state, "player", "p_monkey", config.get_piece("monkey_king"), Vector2i(3, 5))
	monkey.abilities.clear()
	monkey.abilities.append("basic_attack")
	monkey.set_enhancements([HUADI_ID])
	var ally = _add_unit(state, "player", "p_ally", config.get_piece("ink_blade"), Vector2i(4, 5))
	var enemy_ally = _add_unit(state, "enemy", "e_ally", config.get_piece("ink_blade"), Vector2i(4, 2))
	var fake_main = FakeMain.new()
	fake_main._state = state
	fake_main._config = config
	var entries = SkillEntries.new()
	entries.setup(fake_main)

	var list: Array = entries.piece_skill_entries(monkey)
	var shield_entry: Dictionary = _entry_by_id(list, HUADI_ID)
	assert_false(shield_entry.is_empty(), "shield ability appears in skill bar")
	assert_eq(int(shield_entry.get("cost", 0)), 5, "shield entry costs 5 gold")
	assert_eq(str(shield_entry.get("kind", "")), "shield", "data-driven shield kind")
	assert_true(bool(shield_entry.get("available", false)), "castable with no own shield")
	assert_eq(str(shield_entry.get("detail", "")), "", "no disabled detail when castable")
	assert_false(str(shield_entry.get("desc", "")).contains("未接入"), "never shows 未接入")
	assert_true(str(shield_entry.get("desc", "")).length() > 0, "description comes from localization")

	# 施放后：己方有罩 → 行禁用、短状态「罩剩5」、描述末尾带完整状态。
	var cast: Dictionary = ProtectionShieldRulesScript.apply(
		state, monkey.battle_unit_id, ally.battle_unit_id, _shield_ability()
	)
	assert_true(bool(cast.get("ok", false)), "shield cast ok")
	list = entries.piece_skill_entries(monkey)
	shield_entry = _entry_by_id(list, HUADI_ID)
	assert_false(bool(shield_entry.get("available", true)), "row disabled while own shield is up")
	assert_eq(str(shield_entry.get("detail", "")), "罩剩5", "short state 罩剩5")
	var desc := str(shield_entry.get("desc", ""))
	assert_true(desc.contains("我方护罩 · 剩 5 回合（目标："), "desc carries full shield status")
	assert_false(desc.contains("未接入"), "still no 未接入")

	# 剩余回合变化：短状态与描述跟随。
	var effect = ally.protection_shield_effect()
	effect["remaining_turns"] = 2
	list = entries.piece_skill_entries(monkey)
	shield_entry = _entry_by_id(list, HUADI_ID)
	assert_eq(str(shield_entry.get("detail", "")), "罩剩2", "short state follows remaining turns")
	assert_true(str(shield_entry.get("desc", "")).contains("剩 2 回合"), "desc follows remaining turns")

	# 敌方罩不写进己方技能栏：新局仅敌方有罩，己方条目仍可用且无「我方护罩」。
	var state2 = _state()
	var monkey2 = _add_unit(state2, "player", "p_monkey2", config.get_piece("monkey_king"), Vector2i(3, 5))
	monkey2.abilities.clear()
	monkey2.abilities.append("basic_attack")
	monkey2.set_enhancements([HUADI_ID])
	_add_unit(state2, "player", "p_ally2", config.get_piece("ink_blade"), Vector2i(4, 5))
	var enemy_caster = _add_unit(
		state2, "enemy", "e_monkey", config.get_piece("monkey_king"), Vector2i(3, 2)
	)
	enemy_caster.set_enhancements([HUADI_ID])
	_add_unit(state2, "enemy", "e_ally2", config.get_piece("ink_blade"), Vector2i(4, 2))
	MatchFlowScript.end_turn(state2, "player")
	var enemy_cast: Dictionary = ProtectionShieldRulesScript.apply(
		state2, enemy_caster.battle_unit_id, "e_ally2", _shield_ability()
	)
	assert_true(bool(enemy_cast.get("ok", false)), "enemy shield cast ok")
	MatchFlowScript.end_turn(state2, "enemy")
	fake_main._state = state2
	list = entries.piece_skill_entries(monkey2)
	shield_entry = _entry_by_id(list, HUADI_ID)
	assert_true(bool(shield_entry.get("available", false)), "enemy shield does not disable own row")
	assert_false(str(shield_entry.get("desc", "")).contains("我方护罩"), "enemy shield not shown in own bar")
	config.free()


func _entry_by_id(entries: Array, entry_id: String) -> Dictionary:
	for entry in entries:
		if typeof(entry) == TYPE_DICTIONARY and str(entry.get("id", "")) == entry_id:
			return entry
	return {}


func test_visuals_sync_attaches_shield_and_collapses_on_move() -> void:
	var state = _state()
	var caster = _add_unit(state, "player", "p_caster", _monkey_def(), Vector2i(2, 5))
	caster.set_enhancements([HUADI_ID])
	var ally = _add_unit(state, "player", "p_ally", _blade_def(), Vector2i(4, 5))
	var cast: Dictionary = ProtectionShieldRulesScript.apply(
		state, caster.battle_unit_id, ally.battle_unit_id, _shield_ability()
	)
	assert_true(bool(cast.get("ok", false)), "cast ok")
	assert_eq(int(state.shield_seq), 1, "cast event recorded")

	var board = FakeBoard.new()
	var ally_view := Control.new()
	ally_view.size = Vector2(106, 106)
	board.views["p_ally"] = ally_view
	var fake_main = FakeMain.new()
	fake_main._state = state
	fake_main._board = board
	var visuals = ShieldVisuals.new()
	visuals.setup(fake_main)

	visuals.sync(state)
	assert_eq(visuals.active_view_count(), 1, "shield view attached from public state")
	var node = visuals.shield_view("p_ally")
	assert_true(is_instance_valid(node), "shield node exists")
	assert_eq(node.get_parent(), ally_view, "shield is a child of the protected unit view")
	assert_eq(node.max_beads, 5, "normal shield has 5 beads")
	assert_eq(node.remaining_turns, 5, "remaining turns synced")
	assert_eq(str(node.phase), "appear", "new shield plays cast appearance")
	assert_eq(visuals.collapse_count(), 0, "no collapse on cast")

	# 客机 shield_visual_requested 消费：同序号再次同步不重复挂接/不重复播事件。
	visuals.on_client_visual(state.shield_events)
	visuals.sync(state)
	assert_eq(visuals.active_view_count(), 1, "no duplicate shield view")

	# 刻度珠：过一整轮（己方+敌方回合结束）后剩余 5→4，熄灭 1 颗。
	MatchFlowScript.end_turn(state, "player")
	MatchFlowScript.end_turn(state, "enemy")
	visuals.sync(state)
	assert_eq(node.remaining_turns, 4, "remaining turns tick to 4")
	assert_eq(node.bead_pulse_index, 4, "lost bead pulses on tick")
	assert_eq(visuals.active_view_count(), 1, "shield stays after tick")

	# 走出罩格：旧格收拢淡出、不跟随移动；罩视图从棋子视图上摘除。
	var moved: bool = MovementRulesScript.move_unit(
		state.board, ally, Vector2i(4, 5) + Vector2i(1, 0), {}, state
	)
	assert_true(moved, "ally moves out of the shield cell")
	assert_eq(int(state.shield_seq), 2, "move-out records shield_ended event")
	assert_eq(str((state.shield_events[0] as Dictionary).get("reason", "")), "moved", "reason moved")
	visuals.sync(state)
	assert_eq(visuals.active_view_count(), 0, "shield view detached on move-out")
	assert_false(visuals.has_shield_view("p_ally"), "no attached shield after leaving")
	assert_eq(visuals.collapse_count(), 1, "old-cell collapse plays")
	var collapse_child = _find_named(board._fx_layer, "ProtectionShieldCollapse")
	assert_true(collapse_child != null, "collapse fx placed on board fx layer")
	if collapse_child != null:
		assert_eq(collapse_child.get_parent(), board._fx_layer, "collapse is independent of the moved view")
		assert_eq(str(collapse_child.phase), "collapse", "collapse animates out")

	visuals.reset()
	assert_eq(visuals.active_view_count(), 0, "reset clears views")
	assert_eq(visuals.collapse_count(), 0, "reset clears collapses")
	ally_view.free()
	board.free()


func test_dying_shield_rides_the_dying_view_during_collapse() -> void:
	var state = _state()
	var caster = _add_unit(state, "player", "p_caster", _monkey_def(), Vector2i(2, 5))
	caster.set_enhancements([HUADI_ID])
	var ally = _add_unit(state, "player", "p_ally", _blade_def(), Vector2i(4, 5))
	assert_true(bool(ProtectionShieldRulesScript.apply(
		state, caster.battle_unit_id, ally.battle_unit_id, _shield_ability()
	).get("ok", false)), "cast ok")
	var board = FakeBoard.new()
	var ally_view := Control.new()
	ally_view.size = Vector2(106, 106)
	board.views["p_ally"] = ally_view
	var fake_main = FakeMain.new()
	fake_main._state = state
	fake_main._board = board
	var visuals = ShieldVisuals.new()
	visuals.setup(fake_main)
	visuals.sync(state)
	var shield = visuals.shield_view("p_ally")
	assert_true(is_instance_valid(shield), "shield attached")
	board.dying["p_ally"] = true
	var events: Array = ProtectionShieldRulesScript.end_shield_on_unit(state, ally, "target_died")
	assert_false(events.is_empty(), "death ended shield recorded")
	visuals.sync(state)
	assert_eq(visuals.active_view_count(), 0, "shield no longer active after death")
	assert_eq(visuals.collapse_count(), 0, "no standalone collapse when riding dying view")
	assert_true(is_instance_valid(shield), "shield node stays on the dying view")
	assert_eq(shield.get_parent(), ally_view, "shield keeps following the dying piece")
	assert_true(bool(shield.is_collapsing()), "shield collapses on the dying piece")
	ally_view.free()
	board.free()


func _find_named(layer, prefix: String):
	if not is_instance_valid(layer):
		return null
	for child in layer.get_children():
		if str(child.name).begins_with(prefix):
			return child
	return null
