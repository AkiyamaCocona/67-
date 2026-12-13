extends "res://tests/test_case.gd"

## 猴哥筋斗云：激活条件、每回合 1 次、不消耗行动、己方空格落点、
## 召唤失调拒绝、随机强化不重复、事件入账。

const MatchStateScript = preload("res://core/model/match_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const CloudRulesScript = preload("res://core/rules/cloud_rules.gd")
const AbilityRulesScript = preload("res://core/rules/ability_rules.gd")
const BattleRNGScript = preload("res://core/rng/battle_rng.gd")

const CLOUD_ID := "monkey_somersault_cloud"


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


func _monkey_def() -> Dictionary:
	return {
		"id": "monkey_king",
		"is_hero": false,
		"rarity": 1,
		"cost": 3,
		"attack_pattern": "forward_arc",
		"move_pattern": "airwalk",
		"abilities": ["basic_attack", CLOUD_ID],
		"stats": {"hp": 3, "atk": 3, "mov": 2, "rng": 1},
	}


func _ability() -> Dictionary:
	return {
		"id": CLOUD_ID,
		"type": "active",
		"action_cost": "none",
		"gold_cost": 0,
		"effects": [{"type": "cloud_move", "grant_enhancement": true}],
		"enhancement_pools": {
			"1": ["e1", "e2", "e3"],
			"2": ["e4", "e5", "e6"],
			"3": ["e7", "e8", "e9"],
		},
	}


func _state() -> Variant:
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
	var player = state.get_player("player")
	player.gold = 100
	player.ensure_bench()
	return state


func _add_monkey(state, pos: Vector2i, star := 1, side := "player"):
	var player = state.get_player(side)
	var unit = BattleUnitScript.new()
	unit.setup_from_data(
		"%s_monkey_king_1" % side, "monkey_king", _monkey_def(), side, pos, star
	)
	assert_true(state.board.place(unit.battle_unit_id, pos), "place monkey")
	player.add_unit(unit)
	return unit


func test_requires_enemy_area() -> void:
	var state = _state()
	var monkey = _add_monkey(state, Vector2i(3, 5))
	assert_eq(CloudRulesScript.check(state, monkey, _ability()),
		CloudRulesScript.ERR_NOT_ACTIVATED, "own half is not active")
	monkey.pos = Vector2i(3, 0)
	state.board.move(Vector2i(3, 5), Vector2i(3, 0))
	assert_eq(CloudRulesScript.check(state, monkey, _ability()), "", "enemy row activates")


func test_apply_moves_and_grants_one_enhancement() -> void:
	var state = _state()
	var monkey = _add_monkey(state, Vector2i(3, 0))
	var result: Dictionary = CloudRulesScript.apply(
		state, monkey.battle_unit_id, Vector2i(3, 7), _ability(),
		BattleRNGScript.new(3)
	)
	assert_true(bool(result.get("ok", false)), "apply ok")
	assert_eq(monkey.pos, Vector2i(3, 7), "moved to friendly cell")
	assert_eq(state.board.unit_at(Vector2i(3, 0)), "", "origin cleared")
	assert_eq(state.board.unit_at(Vector2i(3, 7)), monkey.battle_unit_id, "destination occupied")
	assert_true(monkey.cloud_used_this_turn, "cloud used flag")
	assert_false(monkey.has_acted_this_turn, "cloud does not consume the turn action")
	assert_eq(monkey.enhancements.size(), 1, "one enhancement gained")
	assert_true(["e1", "e2", "e3"].has(str(monkey.enhancements[0])), "from 1-star pool")
	assert_eq(int(state.cloud_seq), 1, "cloud event seq")
	assert_eq(str((state.cloud_events[0] as Dictionary).get("caster_id", "")),
		monkey.battle_unit_id, "event caster")
	assert_eq(state.cloud_events[0].get("from_cell", Vector2i.ZERO), Vector2i(3, 0),
		"event from cell")
	assert_eq(state.cloud_events[0].get("to_cell", Vector2i.ZERO), Vector2i(3, 7),
		"event to cell")


func test_once_per_turn_and_begin_turn_resets() -> void:
	var state = _state()
	var monkey = _add_monkey(state, Vector2i(3, 0))
	var first: Dictionary = CloudRulesScript.apply(
		state, monkey.battle_unit_id, Vector2i(2, 7), _ability()
	)
	assert_true(bool(first.get("ok", false)), "first use ok")
	var again: Dictionary = CloudRulesScript.apply(
		state, monkey.battle_unit_id, Vector2i(4, 7), _ability()
	)
	assert_false(bool(again.get("ok", false)), "second use rejected")
	assert_eq(str(again.get("error_code", "")), CloudRulesScript.ERR_ALREADY_USED,
		"already used")
	monkey.begin_turn()
	state.board.remove_at(Vector2i(2, 7))
	monkey.pos = Vector2i(3, 0)
	state.board.place(monkey.battle_unit_id, monkey.pos)
	assert_eq(CloudRulesScript.check(state, monkey, _ability()), "", "new turn resets")


func test_summoning_sickness_rejected_but_acted_is_allowed() -> void:
	var state = _state()
	var monkey = _add_monkey(state, Vector2i(3, 0))
	monkey.entered_board_this_turn = true
	assert_eq(CloudRulesScript.check(state, monkey, _ability()),
		CloudRulesScript.ERR_SUMMONING_SICK, "summoning sick")
	monkey.entered_board_this_turn = false
	monkey.has_acted_this_turn = true
	assert_eq(CloudRulesScript.check(state, monkey, _ability()), "",
		"already acted can still cloud")


func test_rejects_invalid_targets() -> void:
	var state = _state()
	var monkey = _add_monkey(state, Vector2i(3, 0))
	var occupied: Dictionary = CloudRulesScript.apply(
		state, monkey.battle_unit_id, Vector2i(0, 7), _ability()
	)
	assert_false(bool(occupied.get("ok", false)), "hero cell is occupied")
	var middle: Dictionary = CloudRulesScript.apply(
		state, monkey.battle_unit_id, Vector2i(3, 4), _ability()
	)
	assert_false(bool(middle.get("ok", false)), "middle row is not friendly")
	assert_false(state.board.is_occupied(Vector2i(3, 4)), "no move on reject")
	assert_false(monkey.cloud_used_this_turn, "no use on reject")


func test_enhancements_do_not_repeat() -> void:
	var state = _state()
	var monkey = _add_monkey(state, Vector2i(3, 0))
	monkey.set_enhancements(["e1", "e2"])
	var first: Dictionary = CloudRulesScript.apply(
		state, monkey.battle_unit_id, Vector2i(3, 7), _ability(),
		BattleRNGScript.new(9)
	)
	assert_true(bool(first.get("ok", false)), "apply ok")
	assert_eq(str(first.get("enhancement_id", "")), "e3", "only missing 1-star enhancement")
	monkey.begin_turn()
	state.board.remove_at(Vector2i(3, 7))
	monkey.pos = Vector2i(3, 0)
	state.board.place(monkey.battle_unit_id, monkey.pos)
	var second: Dictionary = CloudRulesScript.apply(
		state, monkey.battle_unit_id, Vector2i(4, 7), _ability(),
		BattleRNGScript.new(9)
	)
	assert_true(bool(second.get("ok", false)), "movement still works")
	assert_eq(str(second.get("enhancement_id", "")), "", "all 1-star enhancements owned")
	assert_eq(monkey.enhancements.size(), 3, "no duplicate added")


## 通用「免费行动」层：不按技能 id 判断，只看 action_cost == "none"。
func test_free_action_query_is_generic() -> void:
	var state = _state()
	var monkey = _add_monkey(state, Vector2i(3, 0))
	var cloud := _ability()
	assert_true(AbilityRulesScript.is_free_action(cloud), "cloud is free")
	assert_false(AbilityRulesScript.is_free_action({"id": "x", "effects": []}),
		"missing action_cost costs the turn action")
	assert_true(AbilityRulesScript.can_use_free(state, monkey, cloud), "cloud available")
	monkey.mark_acted()
	assert_true(AbilityRulesScript.can_use_free(state, monkey, cloud),
		"free skill survives the normal action")
	monkey.cloud_used_this_turn = true
	assert_false(AbilityRulesScript.can_use_free(state, monkey, cloud), "once per turn")
	monkey.cloud_used_this_turn = false
	state.board.remove_at(Vector2i(3, 0))
	monkey.pos = Vector2i(3, 5)
	state.board.place(monkey.battle_unit_id, monkey.pos)
	assert_false(AbilityRulesScript.can_use_free(state, monkey, cloud),
		"not activated in own area")


func test_uses_star_pool_and_enemy_mirror() -> void:
	var state = _state()
	var enemy_monkey = _add_monkey(state, Vector2i(3, 7), 2, "enemy")
	# 让敌方成为行动方。
	MatchFlowScript.end_turn(state, "player")
	assert_eq(str(state.active_side), "enemy", "enemy turn")
	var cells: Array = CloudRulesScript.target_cells(state, enemy_monkey, _ability())
	assert_true(cells.has(Vector2i(3, 1)), "enemy friendly area is top rows")
	assert_false(cells.has(Vector2i(3, 6)), "player friendly rows are not enemy targets")
	var result: Dictionary = CloudRulesScript.apply(
		state, enemy_monkey.battle_unit_id, Vector2i(3, 1), _ability(),
		BattleRNGScript.new(1)
	)
	assert_true(bool(result.get("ok", false)), "enemy cloud ok")
	assert_true(["e4", "e5", "e6"].has(str(result.get("enhancement_id", ""))),
		"2-star pool used")
