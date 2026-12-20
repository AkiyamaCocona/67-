extends TestCase

## 画地为牢目标选择与拦截反馈（纯视图/手势，不加载主场景）：
## - 聚焦层友方目标暖金/月白金框、自定义提示「请选择一个友方目标」；
## - 技能选目标：罩内单位不亮框、松手给拦截信号且不提交；点自己给轻提示信号；合法目标正常提交；
## - 攻击瞄准：射向罩内目标不产生合法准星（valid=false），松手给拦截信号且不提交。

const SkillTargetGesture := preload("res://scripts/match/skill_target_gesture.gd")
const AttackGesture := preload("res://scripts/match/attack_gesture.gd")
const TargetingFocusOverlay := preload("res://scripts/ui/targeting_focus_overlay.gd")
const MatchStateScript := preload("res://core/model/match_state.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")

const HUADI_ID := "monkey_enhance_huadi"
const CELL := 80.0


class FakeBoard extends Control:
	signal unit_press_started(unit_id: String)
	var cells: Dictionary = {}
	var views: Dictionary = {}
	var skill_target_calls: Array = []
	var cleared_targets := 0

	func cell_at_global(global_pos: Vector2) -> Vector2i:
		var local: Vector2 = get_global_transform().affine_inverse() * global_pos
		if local.x < 0.0 or local.y < 0.0 or local.x > 640.0 or local.y > 640.0:
			return Vector2i(-1, -1)
		return Vector2i(int(local.x / CELL), int(local.y / CELL))

	func cell_global_center(cell: Vector2i) -> Vector2:
		return get_global_transform() * Vector2((float(cell.x) + 0.5) * CELL, (float(cell.y) + 0.5) * CELL)

	func cell_global_rect(cell: Vector2i) -> Rect2:
		var center := cell_global_center(cell)
		return Rect2(center - Vector2(CELL, CELL) * 0.5, Vector2(CELL, CELL))

	func unit_cell(unit_id: String) -> Vector2i:
		return cells.get(unit_id, Vector2i(-1, -1))

	func unit_view(unit_id: String):
		return views.get(unit_id, null)

	func unit_global_center(unit_id: String) -> Vector2:
		return cell_global_center(unit_cell(unit_id))

	func unit_edge_point(unit_id: String, _direction: Vector2) -> Vector2:
		return unit_global_center(unit_id)

	func cancel_unit_press(_unit_id: String) -> void:
		pass

	func set_attack_range_cells(_cells: Array, _owner_id := "") -> void:
		pass

	func clear_attack_range_cells() -> void:
		pass

	func set_skill_targets(cells_list: Array, show_tile := true) -> void:
		skill_target_calls.append({"cells": cells_list.duplicate(), "show_tile": show_tile})

	func clear_skill_targets() -> void:
		cleared_targets += 1


class FakeArrow extends Control:
	var begun := 0
	var stopped := 0

	func begin(_origin: Vector2, _edge_provider: Callable = Callable()) -> void:
		begun += 1

	func stop() -> void:
		stopped += 1

	func set_aim(_global_pos: Vector2, _valid: bool, _center := Vector2.ZERO, _rect := Rect2()) -> void:
		pass


func _hero_def() -> Dictionary:
	return {
		"is_hero": true, "rarity": 0, "attack_pattern": "any", "move_pattern": "any",
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


func _def(piece_id := "ink_blade") -> Dictionary:
	return {
		"id": piece_id, "is_hero": false, "rarity": 1, "cost": 3,
		"attack_pattern": "any", "move_pattern": "orthogonal",
		"abilities": ["basic_attack"], "traits": [],
		"stats": {"hp": 10, "atk": 4, "mov": 2, "rng": 1},
	}


func _shield_ability() -> Dictionary:
	return {
		"id": HUADI_ID, "type": "enhancement", "gold_cost": 5, "action_cost": "action",
		"target": {"selector": "friendly_board_any", "global": true, "exclude_self": true},
		"effects": [{
			"type": "protection_shield", "duration_turns": 5, "hero_duration_turns": 2,
			"max_per_side": 1, "casts_per_turn": 1,
		}],
	}


func _state():
	var state = MatchStateScript.new()
	state.setup(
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
	MatchFlowScript.start_match(state)
	state.get_player("player").gold = 100
	state.get_player("enemy").gold = 100
	return state


func _add(state, side: String, unit_id: String, pos: Vector2i, piece_id := "ink_blade"):
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, piece_id, _def(piece_id), side, pos, 1)
	unit.entry_seq = state.next_entry_seq()
	state.get_player(side).add_unit(unit)
	assert_true(state.board.place(unit_id, pos), "place %s" % unit_id)
	return unit


func test_focus_overlay_ally_kind_uses_warm_gold_and_custom_prompt() -> void:
	var overlay = TargetingFocusOverlay.new()
	overlay.setup(SystemFont.new())
	var board := Control.new()
	overlay.begin(
		TargetingFocusOverlay.PROMPT_ALLY_TEXT, board, [Vector2i(1, 2)], "ally"
	)
	assert_true(overlay.is_active(), "ally focus active")
	assert_eq(overlay.highlight_kind(), "ally", "ally highlight kind")
	assert_eq(overlay._border, TargetingFocusOverlay.ALLY_BORDER, "warm gold ally border")
	assert_ne(overlay._border, TargetingFocusOverlay.SKILL_BORDER, "distinct from skill red")
	assert_ne(overlay._border, TargetingFocusOverlay.MOVE_BORDER, "distinct from cloud green")
	assert_eq(overlay._prompt.text, "请选择一个友方目标", "ally prompt text")
	assert_true(overlay.is_prompt_visible(), "prompt visible before choosing")

	overlay.begin_selection()
	assert_false(overlay.is_prompt_visible(), "prompt hides once selecting")
	overlay.end()
	assert_false(overlay.visible, "focus hidden after end")
	overlay.free()
	board.free()


func test_skill_gesture_filters_shielded_target_and_reports_feedback() -> void:
	var state = _state()
	var caster = _add(state, "player", "p_caster", Vector2i(2, 5), "monkey_king")
	var shielded = _add(state, "player", "p_shielded", Vector2i(4, 5))
	var open_ally = _add(state, "player", "p_open", Vector2i(5, 5))
	caster.set_enhancements([HUADI_ID])
	assert_true(bool(ProtectionShieldRulesScript.apply(
		state, caster.battle_unit_id, shielded.battle_unit_id, _shield_ability()
	).get("ok", false)), "shield applied")

	var board := FakeBoard.new()
	board.cells = {
		caster.battle_unit_id: Vector2i(2, 5),
		shielded.battle_unit_id: Vector2i(4, 5),
		open_ally.battle_unit_id: Vector2i(5, 5),
	}
	board.size = Vector2(640, 640)
	var arrow := FakeArrow.new()
	var focus = TargetingFocusOverlay.new()
	focus.setup(SystemFont.new())
	var gesture = SkillTargetGesture.new()
	gesture.setup(board, arrow, func() -> Variant: return state, func() -> bool: return true, focus)
	var ability := _shield_ability()
	# 规则层 targets 已经排除罩内单位；这里只放合法友方目标。
	var targets := {open_ally.pos: open_ally.battle_unit_id}
	var blocked_ids: Array = []
	var self_attempts: Array = []
	var targeted: Array = []
	gesture.target_blocked_by_shield.connect(func(uid: String) -> void: blocked_ids.append(uid))
	gesture.self_target_attempted.connect(func(cid: String) -> void: self_attempts.append(cid))
	gesture.ability_targeted.connect(
		func(cid: String, aid: String, tid: String) -> void:
			targeted.append([cid, aid, tid])
	)
	var validator := func(target) -> bool: return target != null

	assert_true(
		gesture.begin(
			caster.battle_unit_id, ability, targets, false, Vector2.ZERO, validator,
			"请选择一个友方目标", "ally"
		),
		"shield target gesture begins"
	)
	assert_true(focus.is_active(), "focus active during shield targeting")
	assert_eq(focus.highlight_kind(), "ally", "shield targeting uses ally focus")
	assert_eq(focus._prompt.text, "请选择一个友方目标", "shield prompt text")
	if not board.skill_target_calls.is_empty():
		assert_false(bool(board.skill_target_calls[0]["show_tile"]),
			"tile red highlight hidden behind focus frame")
	assert_eq(
		board.skill_target_calls[0]["cells"],
		[open_ally.pos],
		"only legal friendly targets are passed to the board"
	)

	# 松手在罩内友方：拦截反馈，不提交。
	gesture.press_at(board.cell_global_center(shielded.pos))
	assert_false(gesture.release_at(board.cell_global_center(shielded.pos)),
		"releasing on a shielded ally is rejected")
	assert_eq(blocked_ids, [shielded.battle_unit_id], "shield blocked signal emitted")
	assert_true(targeted.is_empty(), "no cast submitted on shielded target")
	assert_false(gesture.is_active(), "targeting ends after blocked attempt")
	assert_false(focus.is_active(), "focus ends after blocked attempt")

	# 点自己：轻提示信号，不提交。
	gesture.begin(
		caster.battle_unit_id, ability, targets, false, Vector2.ZERO, validator,
		"请选择一个友方目标", "ally"
	)
	gesture.press_at(board.cell_global_center(caster.pos))
	assert_false(gesture.release_at(board.cell_global_center(caster.pos)),
		"clicking self is rejected")
	assert_eq(self_attempts, [caster.battle_unit_id], "self target attempt signal")
	assert_true(targeted.is_empty(), "no cast submitted when clicking self")

	# 合法友方目标：正常提交。
	gesture.begin(
		caster.battle_unit_id, ability, targets, false, Vector2.ZERO, validator,
		"请选择一个友方目标", "ally"
	)
	gesture.press_at(board.cell_global_center(open_ally.pos))
	assert_true(gesture.release_at(board.cell_global_center(open_ally.pos)),
		"releasing on a legal ally casts")
	assert_eq(targeted.size(), 1, "cast submitted once")
	if targeted.size() == 1:
		assert_eq(targeted[0], [caster.battle_unit_id, HUADI_ID, open_ally.battle_unit_id],
			"cast payload uses caster/ability/target")
	gesture.free()
	focus.free()
	arrow.free()
	board.free()


func test_attack_gesture_reports_shield_block_without_submitting() -> void:
	var state = _state()
	var attacker = _add(state, "enemy", "e_attacker", Vector2i(4, 4))
	var shielded = _add(state, "player", "p_shielded", Vector2i(4, 5))
	var caster = _add(state, "player", "p_caster", Vector2i(2, 5), "monkey_king")
	caster.set_enhancements([HUADI_ID])
	assert_true(bool(ProtectionShieldRulesScript.apply(
		state, caster.battle_unit_id, shielded.battle_unit_id, _shield_ability()
	).get("ok", false)), "shield applied")
	# 切到敌方回合（施法后自动换手太长，这里直接让敌方为行动方）。
	MatchFlowScript.end_turn(state, "player")

	var board := FakeBoard.new()
	board.cells = {attacker.battle_unit_id: Vector2i(4, 4), shielded.battle_unit_id: Vector2i(4, 5)}
	board.size = Vector2(640, 640)
	var arrow := FakeArrow.new()
	var gesture = AttackGesture.new()
	gesture.setup(board, state, arrow, func() -> bool: return true, func() -> void: pass, {})
	var blocked: Array = []
	var requested: Array = []
	gesture.attack_blocked_by_shield.connect(
		func(aid: String, tid: String) -> void: blocked.append([aid, tid])
	)
	gesture.attack_requested.connect(
		func(aid: String, tid: String, _cell: Vector2i = Vector2i(-1, -1)) -> void: requested.append([aid, tid])
	)
	gesture._candidate_id = attacker.battle_unit_id
	gesture._aiming = true

	var info: Dictionary = gesture._target_info(
		board.cell_global_center(shielded.pos)
	)
	assert_false(bool(info.get("valid", true)), "shielded target is not a valid reticle target")
	assert_true(bool(info.get("shield_blocked", false)), "target info flags shield block")
	assert_false(bool(info.get("taunt_blocked", true)), "shield block is not taunt")

	assert_false(gesture.finish_aim_at(board.cell_global_center(shielded.pos)),
		"releasing on shielded target does not attack")
	assert_eq(blocked, [[attacker.battle_unit_id, shielded.battle_unit_id]],
		"attack blocked-by-shield signal emitted")
	assert_true(requested.is_empty(), "no attack submitted")
	assert_false(gesture.is_aiming(), "aim ends after blocked release")
	gesture.free()
	arrow.free()
	board.free()
