extends "res://tests/test_case.gd"

## 回合结束被动：硕根「内卷」（docs/prompts/新棋子设计卡-硕根.md §5）。
## 覆盖：未行动才触发、行动后不触发、召唤失调/控制仍触发、1★ 10% 替代、
## 2★/3★ 数值且不掷骰、只影响己方棋盘、多个硕根独立、+N/+N 同时加最大与当前生命、
## MatchFlow.end_turn 接线与加成跨回合保留。

const MatchStateScript = preload("res://core/model/match_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const PassiveRulesScript = preload("res://core/rules/passive_rules.gd")


## 可指定掷骰结果并统计调用次数的假 RNG；queue 非空时按顺序取。
class FixedRNG:
	var value := 1
	var queue: Array = []
	var calls := 0

	func randi_range(from: int, to: int) -> int:
		calls += 1
		if not queue.is_empty():
			return clampi(int(queue.pop_front()), from, to)
		return clampi(value, from, to)


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


func _root_def() -> Dictionary:
	return {
		"id": "huge_root",
		"is_hero": false,
		"rarity": 1,
		"cost": 3,
		"attack_pattern": "any",
		"move_pattern": "orthogonal",
		"abilities": ["basic_attack", "involution"],
		"stats": {"hp": 2, "atk": 2, "mov": 1, "rng": 1},
	}


func _involution() -> Dictionary:
	return {
		"id": "involution",
		"type": "passive",
		"trigger": "on_turn_end",
		"condition": "did_not_act_this_turn",
		"star_effects": {
			"1": [
				{"weight": 90, "hp": 1, "atk": 1},
				{"weight": 10, "hp": 10, "atk": 10},
			],
			"2": [{"weight": 100, "hp": 2, "atk": 2}],
			"3": [{"weight": 100, "hp": 4, "atk": 4}],
		},
	}


func _involution_with_pool() -> Dictionary:
	var ability := _involution()
	ability["star_effects"]["2"] = [{
		"weight": 100,
		"hp": 2,
		"atk": 2,
		"keyword_chance": 20,
		"keyword_pool": [
			{"keyword": "divine_shield", "shares": 1, "max_stacks": 1},
			{"keyword": "taunt", "shares": 1, "max_stacks": 1},
			{"keyword": "windfury", "shares": 1, "max_stacks": 1},
			{"keyword": "lifesteal", "shares": 1, "max_stacks": 1},
			{"keyword": "thorns", "shares": 1, "max_stacks": 99},
		],
	}]
	return ability


func _abilities() -> Dictionary:
	return {
		"basic_attack": {"id": "basic_attack", "type": "basic"},
		"involution": _involution(),
	}


func _abilities_with_pool() -> Dictionary:
	return {
		"basic_attack": {"id": "basic_attack", "type": "basic"},
		"involution": _involution_with_pool(),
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
	return state


func _add_root(state, pos: Vector2i, star := 1, side := "player"):
	var player = state.get_player(side)
	var unit = BattleUnitScript.new()
	unit.setup_from_data(
		"%s_huge_root_%d_%d" % [side, pos.x, pos.y], "huge_root", _root_def(), side, pos, star
	)
	assert_true(state.board.place(unit.battle_unit_id, pos), "place root")
	player.add_unit(unit)
	return unit


func test_triggers_when_did_not_act() -> void:
	var state = _state()
	var root = _add_root(state, Vector2i(3, 6))
	var events: Array = PassiveRulesScript.resolve_turn_end(
		state, "player", _abilities(), FixedRNG.new()
	)
	assert_eq(events.size(), 1, "one passive event")
	assert_eq(int(root.hp), 3, "current hp +1")
	assert_eq(int(root.max_hp), 3, "max hp +1")
	assert_eq(int(root.atk), 3, "atk +1")
	assert_eq(int(root.bonuses.get("hp", 0)), 1, "bonus hp recorded")
	assert_eq(int(root.bonuses.get("atk", 0)), 1, "bonus atk recorded")
	assert_eq(str(events[0].get("unit_id", "")), root.battle_unit_id, "event unit")


func test_no_trigger_after_acting() -> void:
	var state = _state()
	var root = _add_root(state, Vector2i(3, 6))
	root.mark_acted()
	var rng := FixedRNG.new()
	var events: Array = PassiveRulesScript.resolve_turn_end(
		state, "player", _abilities(), rng
	)
	assert_eq(events.size(), 0, "acted this turn: no trigger")
	assert_eq(int(root.hp), 2, "hp unchanged")
	assert_eq(int(root.atk), 2, "atk unchanged")
	assert_eq(rng.calls, 0, "no roll when not triggering")


func test_summoning_sick_and_controlled_still_trigger() -> void:
	var state = _state()
	var root = _add_root(state, Vector2i(3, 6))
	root.entered_board_this_turn = true
	var events: Array = PassiveRulesScript.resolve_turn_end(
		state, "player", _abilities(), FixedRNG.new()
	)
	assert_eq(events.size(), 1, "summoning sick still triggers")
	assert_eq(int(root.hp), 3, "summoning sick gains +1/+1")
	# 被冻结/眩晕而没能行动：同样没有 has_acted。
	root.has_acted_this_turn = false
	events = PassiveRulesScript.resolve_turn_end(
		state, "player", _abilities(), FixedRNG.new()
	)
	assert_eq(events.size(), 1, "controlled unit still triggers")


func test_ten_percent_replaces_with_ten() -> void:
	var state = _state()
	var root = _add_root(state, Vector2i(3, 6))
	var rng := FixedRNG.new()
	rng.value = 95
	var events: Array = PassiveRulesScript.resolve_turn_end(
		state, "player", _abilities(), rng
	)
	assert_eq(events.size(), 1, "triggered")
	assert_eq(int(root.hp), 12, "exactly +10 hp (not +11)")
	assert_eq(int(root.max_hp), 12, "exactly +10 max hp")
	assert_eq(int(root.atk), 12, "exactly +10 atk")
	assert_eq(int(events[0].get("roll", 0)), 95, "roll recorded")


func test_two_star_does_not_roll() -> void:
	var state = _state()
	var root = _add_root(state, Vector2i(3, 6), 2)
	var rng := FixedRNG.new()
	rng.value = 95
	var events: Array = PassiveRulesScript.resolve_turn_end(
		state, "player", _abilities(), rng
	)
	assert_eq(events.size(), 1, "2 star triggers")
	assert_eq(int(root.hp), 4, "2 star +2 hp (base 2)")
	assert_eq(int(root.atk), 4, "2 star +2 atk")
	assert_eq(rng.calls, 0, "2 star never rolls")


func test_three_star_does_not_roll() -> void:
	var state = _state()
	var root = _add_root(state, Vector2i(3, 6), 3)
	var rng := FixedRNG.new()
	var events: Array = PassiveRulesScript.resolve_turn_end(
		state, "player", _abilities(), rng
	)
	assert_eq(events.size(), 1, "3 star triggers")
	assert_eq(int(root.hp), 6, "3 star +4 hp (base 2)")
	assert_eq(int(root.atk), 6, "3 star +4 atk")
	assert_eq(rng.calls, 0, "3 star never rolls")


func test_only_active_side_board_units() -> void:
	var state = _state()
	var player_root = _add_root(state, Vector2i(3, 6))
	var enemy_root = _add_root(state, Vector2i(4, 1), 1, "enemy")
	PassiveRulesScript.resolve_turn_end(state, "player", _abilities(), FixedRNG.new())
	assert_eq(int(player_root.hp), 3, "active side gains")
	assert_eq(int(enemy_root.hp), 2, "other side unchanged")
	PassiveRulesScript.resolve_turn_end(state, "enemy", _abilities(), FixedRNG.new())
	assert_eq(int(enemy_root.hp), 3, "enemy gains on its own turn end")


func test_multiple_roots_independent() -> void:
	var state = _state()
	var a = _add_root(state, Vector2i(3, 6))
	var b = _add_root(state, Vector2i(4, 6))
	var events: Array = PassiveRulesScript.resolve_turn_end(
		state, "player", _abilities(), FixedRNG.new()
	)
	assert_eq(events.size(), 2, "each root triggers")
	assert_eq(int(a.hp), 3, "first root gains")
	assert_eq(int(b.hp), 3, "second root gains")


func test_two_star_keyword_pool_draws_on_trigger() -> void:
	var state = _state()
	var root = _add_root(state, Vector2i(3, 6), 2)
	var rng := FixedRNG.new()
	rng.queue = [20, 1]
	var events: Array = PassiveRulesScript.resolve_turn_end(
		state, "player", _abilities_with_pool(), rng
	)
	assert_eq(events.size(), 1, "passive triggers")
	assert_true(root.has_trait("divine_shield"), "keyword granted")
	assert_eq(str(events[0].get("keyword", "")), "divine_shield", "event records keyword")
	assert_eq(rng.calls, 2, "chance roll + keyword roll")


func test_two_star_keyword_chance_can_fail() -> void:
	var state = _state()
	var root = _add_root(state, Vector2i(3, 6), 2)
	var rng := FixedRNG.new()
	rng.queue = [21]
	PassiveRulesScript.resolve_turn_end(state, "player", _abilities_with_pool(), rng)
	assert_eq(root.traits.size(), 0, "no keyword")
	assert_eq(rng.calls, 1, "only the chance roll")


func test_acted_root_does_not_roll_keyword() -> void:
	var state = _state()
	var root = _add_root(state, Vector2i(3, 6), 2)
	root.mark_acted()
	var rng := FixedRNG.new()
	rng.queue = [20, 1]
	var events: Array = PassiveRulesScript.resolve_turn_end(
		state, "player", _abilities_with_pool(), rng
	)
	assert_eq(events.size(), 0, "no passive trigger")
	assert_eq(rng.calls, 0, "no roll when involution does not actually trigger")
	assert_eq(root.traits.size(), 0, "no keyword")


func test_three_star_does_not_use_two_star_pool() -> void:
	var state = _state()
	var root = _add_root(state, Vector2i(3, 6), 3)
	var rng := FixedRNG.new()
	rng.queue = [20, 1]
	PassiveRulesScript.resolve_turn_end(state, "player", _abilities_with_pool(), rng)
	assert_eq(rng.calls, 0, "3 star has no 2 star pool")
	assert_eq(root.traits.size(), 0, "no keyword")


func test_two_star_pool_skips_owned_keyword() -> void:
	var state = _state()
	var root = _add_root(state, Vector2i(3, 6), 2)
	root.add_trait("taunt")
	var rng := FixedRNG.new()
	rng.queue = [20, 2]
	PassiveRulesScript.resolve_turn_end(state, "player", _abilities_with_pool(), rng)
	assert_eq(root.keyword_value("taunt"), 1, "taunt stays single")
	assert_true(root.has_trait("windfury"), "second eligible keyword drawn")


func test_thorns_stack_across_triggers() -> void:
	var state = _state()
	var root = _add_root(state, Vector2i(3, 6), 2)
	for i in range(2):
		var rng := FixedRNG.new()
		rng.queue = [20, 5]
		PassiveRulesScript.resolve_turn_end(state, "player", _abilities_with_pool(), rng)
	assert_eq(root.keyword_value("thorns"), 2, "thorns stacks each trigger")


func test_end_turn_applies_and_keeps_bonus() -> void:
	var state = _state()
	var root = _add_root(state, Vector2i(3, 6))
	var rng := FixedRNG.new()
	var result: Dictionary = MatchFlowScript.end_turn(
		state, "player", {}, {}, _abilities(), rng
	)
	assert_true(bool(result.get("ok", false)), "end turn ok")
	assert_eq(int(root.hp), 3, "passive applied on turn end")
	assert_eq(int(root.max_hp), 3, "max hp applied on turn end")
	assert_eq(state.active_side, "enemy", "turn switched")
	# 对方回合结束 → 回到我方；加成保留，行动重置后再次未行动可再触发。
	MatchFlowScript.end_turn(state, "enemy", {}, {}, _abilities(), FixedRNG.new())
	assert_eq(int(root.hp), 3, "bonus persists across the opponent turn")
	assert_false(root.has_acted_this_turn, "begin_turn resets acted flag")
	MatchFlowScript.end_turn(state, "player", {}, {}, _abilities(), FixedRNG.new())
	assert_eq(int(root.hp), 4, "second idle turn stacks +1")
	assert_eq(int(root.bonuses.get("hp", 0)), 2, "bonuses accumulate")
