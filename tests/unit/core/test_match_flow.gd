extends "res://tests/test_case.gd"

const MatchStateScript = preload("res://core/model/match_state.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")


func _hero_def(id: String) -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


func _unit_def() -> Dictionary:
	return {
		"rarity": 1,
		"stats": {"hp": 10, "atk": 1, "mov": 1, "rng": 1},
	}


func _state(max_rounds := 30):
	var state = MatchStateScript.new()
	var ok: bool = state.setup(
		{"first_side": "player", "max_rounds": max_rounds, "heroes": {"player": "h_p", "enemy": "h_e"}},
		{"h_p": _hero_def("h_p"), "h_e": _hero_def("h_e")},
		{
			"cols": 8,
			"rows": 8,
			"hero_start": {
				"player": {"col": 3, "row": 7},
				"enemy": {"col": 4, "row": 0},
			},
		}
	)
	assert_true(ok, "state setup")
	_add_unit(state, "p_unit", "player", Vector2i(1, 6))
	_add_unit(state, "e_unit", "enemy", Vector2i(6, 1))
	return state


func _add_unit(state, id: String, side: String, pos: Vector2i) -> void:
	var unit = BattleUnitScript.new()
	unit.setup_from_data(id, id, _unit_def(), side, pos)
	state.get_player(side).add_unit(unit)
	state.board.place(id, pos)


func test_start_match_enters_actions() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	assert_eq(state.phase, MatchFlowScript.PHASE_TURN_ACTIONS)
	assert_eq(state.active_side, "player")
	assert_eq(state.round, 1)


func test_end_turn_switches_side_then_round() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)

	var first: Dictionary = MatchFlowScript.end_turn(state, "player")
	assert_true(first.ok)
	assert_eq(state.active_side, "enemy")
	assert_eq(state.round, 1)

	var second: Dictionary = MatchFlowScript.end_turn(state, "enemy")
	assert_true(second.ok)
	assert_eq(state.active_side, "player")
	assert_eq(state.round, 2)


func test_wrong_side_is_rejected() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)

	var result: Dictionary = MatchFlowScript.end_turn(state, "enemy")
	assert_false(result.ok)
	assert_eq(result.error_code, "ERR_NOT_YOUR_TURN")
	assert_eq(state.active_side, "player")


func test_units_reset_on_their_turn() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var unit = state.find_unit("p_unit")
	unit.mark_acted()

	MatchFlowScript.end_turn(state, "player")
	MatchFlowScript.end_turn(state, "enemy")

	assert_eq(state.round, 2)
	assert_eq(state.active_side, "player")
	assert_false(unit.has_acted_this_turn)


func test_hero_death_ends_match() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	state.get_hero("enemy").take_damage(999)

	var result: Dictionary = MatchFlowScript.end_turn(state, "player")
	assert_true(result.ok)
	assert_eq(state.winner, "player")
	assert_eq(state.phase, MatchFlowScript.PHASE_MATCH_END)


func test_both_heroes_dead_is_draw() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	state.get_hero("player").take_damage(999)
	state.get_hero("enemy").take_damage(999)

	var result: Dictionary = MatchFlowScript.end_turn(state, "player")
	assert_true(result.ok)
	assert_eq(state.winner, "draw")
	assert_eq(state.phase, MatchFlowScript.PHASE_MATCH_END)


func test_30_rounds_is_draw() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	var result: Dictionary = {}
	for i in 60:
		result = MatchFlowScript.end_turn(state, state.active_side)
		if not result.ok:
			break

	assert_eq(state.winner, "draw")
	assert_eq(state.round, 30)
	assert_eq(state.phase, MatchFlowScript.PHASE_MATCH_END)


func test_max_rounds_from_match_data() -> void:
	var state = _state(5)
	MatchFlowScript.start_match(state)
	var result: Dictionary = {}
	for i in 20:
		result = MatchFlowScript.end_turn(state, state.active_side)
		if not result.ok:
			break

	assert_eq(state.winner, "draw")
	assert_eq(state.round, 5)
	assert_eq(state.max_rounds, 5)


func test_normal_unit_death_removed() -> void:
	var state = _state()
	var unit = state.find_unit("e_unit")
	unit.take_damage(999)
	MatchFlowScript.resolve_deaths(state)

	assert_eq(state.get_player("enemy").get_unit("e_unit"), null)
	assert_eq(state.board.unit_at(Vector2i(6, 1)), "")


func test_can_end_turn_checks_side_and_phase() -> void:
	var state = _state()
	MatchFlowScript.start_match(state)
	assert_true(MatchFlowScript.can_end_turn(state, "player"))
	assert_false(MatchFlowScript.can_end_turn(state, "enemy"))


func test_start_match_clears_xiaoxue_events_and_rng() -> void:
	var DodgeRules = preload("res://core/rules/dodge_rules.gd")
	var MisTargetRules = preload("res://core/rules/mis_target_rules.gd")
	var MisData = preload("res://core/rules/mis_target_rules_data.gd")
	var TargetConfusionRules = preload("res://core/rules/target_confusion_rules.gd")
	var ConfData = preload("res://core/rules/target_confusion_rules_data.gd")
	var state = _state()
	MatchFlowScript.start_match(state)
	DodgeRules.record_event(state, {"type": "dodge", "unit_id": "a", "source_id": "b",
		"source_kind": "attack", "cell": Vector2i(1, 1)})
	MisTargetRules.record_event(state, {"type": "misdirect_attack", "attacker_id": "a"})
	TargetConfusionRules.record_events(state, [{"type": "confusion_cast", "caster_id": "a"}])
	assert_eq(state.dodge_events.size(), 1, "dodge event recorded")
	assert_eq(int(state.dodge_seq), 1, "dodge seq 1")
	assert_eq(state.misdirect_events.size(), 1, "misdirect event recorded")
	assert_eq(int(state.misdirect_seq), 1, "misdirect seq 1")
	assert_eq(state.confusion_events.size(), 1, "confusion event recorded")
	assert_eq(int(state.confusion_seq), 1, "confusion seq 1")
	assert_true(state.has_meta(DodgeRules.EVENTS_META), "dodge meta written")
	assert_true(state.has_meta(MisData.EVENTS_META), "misdirect meta written")
	assert_true(state.has_meta(ConfData.EVENTS_META), "confusion meta written")
	DodgeRules.rng_for(state)
	MisTargetRules.rng_for(state)
	assert_true(state.has_meta(DodgeRules.RNG_META), "dodge rng cached")
	assert_true(state.has_meta(MisData.RNG_META), "misdirect rng cached")
	MatchFlowScript.start_match(state)
	assert_eq(state.dodge_events, [], "start_match clears dodge events")
	assert_eq(int(state.dodge_seq), 0, "start_match resets dodge seq")
	assert_eq(state.misdirect_events, [], "start_match clears misdirect events")
	assert_eq(int(state.misdirect_seq), 0, "start_match resets misdirect seq")
	assert_eq(state.confusion_events, [], "start_match clears confusion events")
	assert_eq(int(state.confusion_seq), 0, "start_match resets confusion seq")
	assert_eq(state.get_meta(DodgeRules.EVENTS_META, ["x"]), [], "dodge meta cleared")
	assert_eq(state.get_meta(MisData.EVENTS_META, ["x"]), [], "misdirect meta cleared")
	assert_eq(state.get_meta(ConfData.EVENTS_META, ["x"]), [], "confusion meta cleared")
	assert_false(state.has_meta(DodgeRules.RNG_META), "dodge rng reset")
	assert_false(state.has_meta(MisData.RNG_META), "misdirect rng reset")


func test_shen_wang_gold_cap_turn_end_order_next_grant_and_rematch_reset() -> void:
	var state = _state()
	# 肾王（1★ atk 6 达标）与一只带内卷被动的棋子（产生 passive_triggered 事件）。
	var kidney = BattleUnitScript.new()
	kidney.setup_from_data("p_kidney", "shen_wang", {
		"rarity": 2, "attack_pattern": "any", "move_pattern": "orthogonal",
		"abilities": ["basic_attack", "shen_wang_gold_cap"],
		"stats": {"hp": 6, "atk": 1, "mov": 3, "rng": 2},
	}, "player", Vector2i(2, 6), 1)
	kidney.atk = 6
	kidney.entry_seq = state.next_entry_seq()
	state.get_player("player").add_unit(kidney)
	assert_true(state.board.place("p_kidney", Vector2i(2, 6)), "place kidney")
	var passive_unit = state.find_unit("p_unit")
	var passive_abilities: Array[String] = ["basic_attack", "involution"]
	passive_unit.abilities = passive_abilities
	# 给玩家单位挂一条敌方拥有的持续效果，使本回合结束产生 duration 事件。
	passive_unit.add_timed_effect("stealth", "enemy", 1)
	var abilities := {
		"basic_attack": {"id": "basic_attack", "type": "basic"},
		"shen_wang_gold_cap": {
			"id": "shen_wang_gold_cap", "type": "passive", "trigger": "on_turn_end",
			"effects": [{
				"type": "gold_cap_bonus",
				"min_atk_by_star": {"1": 6, "2": 12, "3": 18},
				"bonus_by_star": {"1": 1, "2": 2, "3": 3},
			}],
		},
		"involution": {
			"id": "involution", "type": "passive", "trigger": "on_turn_end",
			"condition": "did_not_act_this_turn",
			"star_effects": {"1": [{"weight": 100, "hp": 1, "atk": 1}]},
		},
	}
	var economy := {
		"mode": "fixed_reset", "grant_per_turn": 100, "reset_on_turn_start": true,
	}
	MatchFlowScript.start_match(state, economy, abilities)
	var player = state.get_player("player")
	assert_eq(player.gold, 100, "turn start grant 100")
	assert_eq(player.gold_cap_bonus, 0, "bonus starts 0")
	var result: Dictionary = MatchFlowScript.end_turn(
		state, "player", economy, {}, abilities
	)
	assert_true(bool(result.get("ok", false)), "end_turn ok")
	assert_eq(player.gold_cap_bonus, 1, "kidney triggers +1 at player turn end")
	var types: Array = []
	for event in result.events:
		types.append(str((event as Dictionary).get("type", "")))
	var turn_end_index := types.find("turn_end")
	var passive_index := types.find("passive_triggered")
	var gold_cap_index := types.find("gold_cap_bonus")
	var duration_index := types.find("stealth_expired")
	assert_true(passive_index > turn_end_index, "passive event after turn_end")
	assert_true(gold_cap_index > passive_index, "gold_cap event after passive events")
	assert_true(duration_index > gold_cap_index, "duration events after gold_cap event")
	var gold_event: Dictionary = result.events[gold_cap_index]
	assert_eq(str(gold_event.get("side", "")), "player", "gold_cap event side")
	assert_eq(int(gold_event.get("bonus", 0)), 1, "gold_cap event bonus 1")
	assert_eq(int(gold_event.get("gold_cap_bonus", 0)), 1, "gold_cap cumulative 1")
	# 敌方结束回合 → 玩家新回合开始：发放 = 基础 100 + bonus 1。
	var enemy_result: Dictionary = MatchFlowScript.end_turn(
		state, "enemy", economy, {}, abilities
	)
	assert_true(bool(enemy_result.get("ok", false)), "enemy end_turn ok")
	assert_eq(state.active_side, "player", "back to player")
	assert_eq(player.gold, 101, "next turn grant = 100 + 1 bonus")
	# 重赛 start_match 清零。
	MatchFlowScript.start_match(state, economy, abilities)
	assert_eq(player.gold_cap_bonus, 0, "start_match resets gold_cap_bonus")
	assert_eq(player.gold, 100, "rematch gold back to base 100")
