extends "res://tests/test_case.gd"

## 单机沙盒「增减 buff」核心规则：atk / hp（按上限）调整与 clamp、重置基准、
## 英雄与分身、非沙盒 / 阶段 / 待处理 / 非法目标 / 非法 stat / 变身与法天象地拒绝。

const MatchStateScript = preload("res://core/model/match_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const SandboxRulesScript = preload("res://core/rules/sandbox_rules.gd")
const SandboxStatRulesScript = preload("res://core/rules/sandbox_stat_rules.gd")
const BattleUnitScript = preload("res://core/model/battle_unit.gd")

const RESULT_KEYS := [
	"ok", "error_code", "unit_id", "stat", "atk", "max_hp", "hp",
	"base_atk", "base_hp", "delta_atk", "delta_max_hp", "delta_hp",
]


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"stats": {"hp": 30, "atk": 25, "mov": 1, "rng": 1},
	}


func _blade_def() -> Dictionary:
	return {
		"id": "ink_blade",
		"rarity": 1,
		"is_hero": false,
		"stats": {"hp": 70, "atk": 12, "mov": 3, "rng": 1},
		"traits": [],
	}


func _shen_wang_def() -> Dictionary:
	return {
		"id": "shen_wang",
		"rarity": 2,
		"is_hero": false,
		"stats": {"hp": 6, "atk": 1, "mov": 3, "rng": 2},
		"stats_by_star": {
			"1": {"hp": 6, "atk": 1},
			"2": {"hp": 12, "atk": 2},
			"3": {"hp": 24, "atk": 4},
		},
	}


func _clone_def() -> Dictionary:
	return {
		"id": "monkey_king_clone",
		"rarity": 1,
		"is_hero": false,
		"stats": {"hp": 1, "atk": 1, "mov": 1, "rng": 2},
	}


func _pieces() -> Dictionary:
	return {
		"ink_blade": _blade_def(),
		"shen_wang": _shen_wang_def(),
		"monkey_king_clone": _clone_def(),
	}


func _heroes() -> Dictionary:
	return {"h_p": _hero_def(), "h_e": _hero_def()}


func _state(sandbox := true):
	var state = MatchStateScript.new()
	var ok: bool = state.setup(
		{
			"first_side": "player",
			"max_rounds": 5,
			"heroes": {"player": "h_p", "enemy": "h_e"},
			"board_piece_cap": {"base": 0, "bench_unlock_order": [], "bench_unlock_costs": []},
		},
		_heroes(),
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
	if sandbox:
		state.match_mode = "sandbox"
	MatchFlowScript.start_match(state)
	return state


func _spawn(state, side: String, cell: Vector2i, piece_id: String, star := 1) -> String:
	var result: Dictionary = SandboxRulesScript.spawn_piece(
		state, side, cell, piece_id, star, _pieces(), true
	)
	assert_true(bool(result.get("ok", false)), "spawn " + piece_id)
	return str(result.get("unit_id", ""))


func _assert_result_shape(result: Dictionary) -> void:
	for key in RESULT_KEYS:
		assert_true(result.has(key), "result key " + str(key))
	assert_eq(result.size(), RESULT_KEYS.size(), "result key count")


func test_atk_adjust_and_clamp() -> void:
	var state = _state()
	var pieces := _pieces()
	var heroes := _heroes()
	var uid := _spawn(state, "player", Vector2i(4, 6), "ink_blade")
	var unit = state.find_unit(uid)
	assert_eq(int(unit.atk), 12, "initial atk")

	var r: Dictionary = SandboxStatRulesScript.adjust_stat(state, uid, "atk", 1, pieces, heroes)
	_assert_result_shape(r)
	assert_true(bool(r["ok"]), "+1 ok")
	assert_eq(int(r["atk"]), 13, "+1 atk result")
	assert_eq(int(r["delta_atk"]), 1, "+1 delta")
	assert_eq(int(r["delta_max_hp"]), 0, "+1 hp delta 0")
	assert_eq(int(r["delta_hp"]), 0, "+1 current hp delta 0")
	assert_eq(int(r["max_hp"]), 70, "+1 max unchanged")
	assert_eq(int(r["hp"]), 70, "+1 hp unchanged")
	assert_eq(int(r["base_atk"]), 12, "base atk")
	assert_eq(int(r["base_hp"]), 70, "base hp")
	assert_eq(int(unit.atk), 13, "+1 unit atk")

	r = SandboxStatRulesScript.adjust_stat(state, uid, "atk", 5, pieces, heroes)
	assert_eq(int(r["atk"]), 18, "+5 atk")
	assert_eq(int(r["delta_atk"]), 5, "+5 delta")
	r = SandboxStatRulesScript.adjust_stat(state, uid, "atk", -1, pieces, heroes)
	assert_eq(int(r["atk"]), 17, "-1 atk")
	assert_eq(int(r["delta_atk"]), -1, "-1 delta")
	r = SandboxStatRulesScript.adjust_stat(state, uid, "atk", -5, pieces, heroes)
	assert_eq(int(r["atk"]), 12, "-5 atk")
	assert_eq(int(r["delta_atk"]), -5, "-5 delta")

	r = SandboxStatRulesScript.adjust_stat(state, uid, "atk", -100, pieces, heroes)
	assert_true(bool(r["ok"]), "lower clamp ok")
	assert_eq(int(r["atk"]), 0, "atk floor 0")
	assert_eq(int(r["delta_atk"]), -12, "floor actual delta")
	r = SandboxStatRulesScript.adjust_stat(state, uid, "atk", -5, pieces, heroes)
	assert_eq(int(unit.atk), 0, "atk stays 0")
	assert_eq(int(r["delta_atk"]), 0, "floor no-op delta")

	r = SandboxStatRulesScript.adjust_stat(state, uid, "atk", 100000, pieces, heroes)
	assert_eq(int(r["atk"]), 9999, "atk cap 9999")
	assert_eq(int(r["delta_atk"]), 9999, "cap actual delta")
	assert_eq(int(unit.atk), 9999, "unit atk capped")
	r = SandboxStatRulesScript.adjust_stat(state, uid, "atk", 1, pieces, heroes)
	assert_eq(int(r["atk"]), 9999, "atk stays capped")
	assert_eq(int(r["delta_atk"]), 0, "capped no-op delta")


func test_hp_increase_raises_max_and_current() -> void:
	var state = _state()
	var pieces := _pieces()
	var heroes := _heroes()
	var uid := _spawn(state, "player", Vector2i(4, 6), "ink_blade")
	var unit = state.find_unit(uid)

	var r: Dictionary = SandboxStatRulesScript.adjust_stat(state, uid, "hp", 10, pieces, heroes)
	_assert_result_shape(r)
	assert_true(bool(r["ok"]), "hp +10 ok")
	assert_eq(int(r["max_hp"]), 80, "max +10")
	assert_eq(int(r["hp"]), 80, "current +10")
	assert_eq(int(r["delta_max_hp"]), 10, "max delta")
	assert_eq(int(r["delta_hp"]), 10, "hp delta")
	assert_eq(int(r["delta_atk"]), 0, "atk delta 0")
	assert_eq(int(r["atk"]), 12, "atk unchanged")
	assert_eq(int(unit.max_hp), 80, "unit max")
	assert_eq(int(unit.hp), 80, "unit hp")

	unit.hp = 50
	r = SandboxStatRulesScript.adjust_stat(state, uid, "hp", 5, pieces, heroes)
	assert_eq(int(r["max_hp"]), 85, "max +5")
	assert_eq(int(r["hp"]), 55, "current hp +5 preserves gap")
	assert_eq(int(r["delta_max_hp"]), 5, "max delta 5")
	assert_eq(int(r["delta_hp"]), 5, "hp delta 5")


func test_hp_decrease_clamps_current_to_new_max() -> void:
	var state = _state()
	var pieces := _pieces()
	var heroes := _heroes()
	var uid := _spawn(state, "player", Vector2i(4, 6), "ink_blade")
	var unit = state.find_unit(uid)

	var r: Dictionary = SandboxStatRulesScript.adjust_stat(state, uid, "hp", -10, pieces, heroes)
	assert_true(bool(r["ok"]), "hp -10 ok")
	assert_eq(int(r["max_hp"]), 60, "max -10")
	assert_eq(int(r["hp"]), 60, "current follows -10")
	assert_eq(int(r["delta_max_hp"]), -10, "max delta -10")
	assert_eq(int(r["delta_hp"]), -10, "hp delta -10")
	assert_eq(int(unit.max_hp), 60, "unit max 60")
	assert_eq(int(unit.hp), 60, "unit hp 60")

	unit.hp = 20
	r = SandboxStatRulesScript.adjust_stat(state, uid, "hp", -10, pieces, heroes)
	assert_eq(int(r["max_hp"]), 50, "max 50")
	assert_eq(int(r["hp"]), 10, "hp 20-10=10")
	assert_eq(int(r["delta_hp"]), -10, "hp delta -10")

	unit.hp = 5
	r = SandboxStatRulesScript.adjust_stat(state, uid, "hp", -10, pieces, heroes)
	assert_eq(int(r["max_hp"]), 40, "max 40")
	assert_eq(int(r["hp"]), 1, "hp clamped to 1")
	assert_eq(int(r["delta_max_hp"]), -10, "max delta -10")
	assert_eq(int(r["delta_hp"]), -4, "hp 5 -> 1 actual delta -4")

	unit.hp = 1
	r = SandboxStatRulesScript.adjust_stat(state, uid, "hp", -10, pieces, heroes)
	assert_eq(int(r["max_hp"]), 30, "max 30")
	assert_eq(int(r["hp"]), 1, "hp floor stays 1")
	assert_eq(int(r["delta_hp"]), 0, "hp delta 0 at floor")


func test_hp_lower_bound_is_one() -> void:
	var state = _state()
	var pieces := _pieces()
	var heroes := _heroes()
	var uid := _spawn(state, "player", Vector2i(4, 6), "ink_blade")
	var unit = state.find_unit(uid)

	var r: Dictionary = SandboxStatRulesScript.adjust_stat(state, uid, "hp", -1000, pieces, heroes)
	assert_true(bool(r["ok"]), "huge hp minus ok")
	assert_eq(int(r["max_hp"]), 1, "max floor 1")
	assert_eq(int(r["hp"]), 1, "hp floor 1")
	assert_eq(int(r["delta_max_hp"]), -69, "max actual delta")
	assert_eq(int(r["delta_hp"]), -69, "hp actual delta")
	assert_eq(int(unit.max_hp), 1, "unit max 1")
	assert_eq(int(unit.hp), 1, "unit hp 1")

	r = SandboxStatRulesScript.adjust_stat(state, uid, "hp", -5, pieces, heroes)
	assert_true(bool(r["ok"]), "minus at floor ok")
	assert_eq(int(r["max_hp"]), 1, "max stays 1")
	assert_eq(int(r["delta_max_hp"]), 0, "max delta 0")
	assert_eq(int(r["delta_hp"]), 0, "hp delta 0")

	r = SandboxStatRulesScript.adjust_stat(state, uid, "hp", 5000, pieces, heroes)
	assert_eq(int(r["max_hp"]), 5001, "max grows from floor")
	assert_eq(int(r["hp"]), 5001, "hp grows from floor")
	r = SandboxStatRulesScript.adjust_stat(state, uid, "hp", 100000, pieces, heroes)
	assert_eq(int(r["max_hp"]), 9999, "max cap 9999")
	assert_eq(int(r["hp"]), 9999, "hp cap 9999")
	assert_eq(int(r["delta_max_hp"]), 4998, "cap actual delta")
	assert_eq(int(r["delta_hp"]), 4998, "hp cap actual delta")


func test_reset_uses_current_star_base_stats() -> void:
	var state = _state()
	var pieces := _pieces()
	var heroes := _heroes()
	var cells := [Vector2i(0, 5), Vector2i(1, 5), Vector2i(2, 5)]
	var expected := [Vector2(1, 6), Vector2(2, 12), Vector2(4, 24)]  # (atk, hp)
	for i in 3:
		var star := i + 1
		var uid := _spawn(state, "player", cells[i], "shen_wang", star)
		var unit = state.find_unit(uid)
		var exp_atk := int(expected[i].x)
		var exp_hp := int(expected[i].y)
		assert_eq(int(unit.atk), exp_atk, "star %d initial atk" % star)
		assert_eq(int(unit.max_hp), exp_hp, "star %d initial hp" % star)

		SandboxStatRulesScript.adjust_stat(state, uid, "atk", 7, pieces, heroes)
		SandboxStatRulesScript.adjust_stat(state, uid, "hp", 9, pieces, heroes)
		unit.bonuses = {"hp": 5, "atk": 3}
		unit.add_enhancement("monkey_enhance_yinshen")
		unit.equip_treasure("dinghai_shenzhen")
		unit.hp = 1

		var r: Dictionary = SandboxStatRulesScript.reset_stats(state, uid, pieces, heroes)
		_assert_result_shape(r)
		assert_true(bool(r["ok"]), "star %d reset ok" % star)
		assert_true(str(r["stat"]) in ["", "reset"], "reset stat field")
		assert_eq(int(r["atk"]), exp_atk, "star %d reset atk result" % star)
		assert_eq(int(r["max_hp"]), exp_hp, "star %d reset max result" % star)
		assert_eq(int(r["hp"]), exp_hp, "star %d reset hp result" % star)
		assert_eq(int(r["base_atk"]), exp_atk, "star %d base atk" % star)
		assert_eq(int(r["base_hp"]), exp_hp, "star %d base hp" % star)
		assert_eq(int(r["delta_atk"]), exp_atk - (exp_atk + 7), "star %d atk delta" % star)
		assert_eq(int(r["delta_max_hp"]), exp_hp - (exp_hp + 9), "star %d max delta" % star)
		assert_eq(int(r["delta_hp"]), exp_hp - 1, "star %d hp delta" % star)
		assert_eq(int(unit.atk), exp_atk, "star %d unit atk" % star)
		assert_eq(int(unit.max_hp), exp_hp, "star %d unit max" % star)
		assert_eq(int(unit.hp), exp_hp, "star %d unit hp full" % star)
		assert_eq(int(unit.star), star, "star unchanged")
		assert_eq(unit.bonuses, {"hp": 5, "atk": 3}, "bonuses preserved")
		assert_true(unit.has_enhancement("monkey_enhance_yinshen"), "enhancement preserved")
		assert_eq(str(unit.treasure_id), "dinghai_shenzhen", "treasure preserved")


func test_base_stats_for_unit_returns_current_star_base() -> void:
	var state = _state()
	var pieces := _pieces()
	var heroes := _heroes()
	var uid1 := _spawn(state, "player", Vector2i(4, 6), "ink_blade", 1)
	assert_eq(
		SandboxStatRulesScript.base_stats_for_unit(state.find_unit(uid1), pieces, heroes, state.star_scaling),
		{"atk": 12, "hp": 70},
		"1 star blade base"
	)
	var uid3 := _spawn(state, "player", Vector2i(5, 6), "ink_blade", 3)
	assert_eq(
		SandboxStatRulesScript.base_stats_for_unit(state.find_unit(uid3), pieces, heroes, state.star_scaling),
		{"atk": 48, "hp": 280},
		"3 star blade base"
	)
	assert_eq(
		SandboxStatRulesScript.base_stats_for_unit(
			state.find_unit("player_hero"), pieces, heroes, state.star_scaling
		),
		{"atk": 25, "hp": 30},
		"hero base"
	)
	assert_true(
		SandboxStatRulesScript.base_stats_for_unit(null, pieces, heroes).is_empty(),
		"null unit base empty"
	)
	var ghost = BattleUnitScript.new()
	ghost.setup_from_data("ghost", "missing_def", {}, "player", Vector2i(0, 0))
	assert_true(
		SandboxStatRulesScript.base_stats_for_unit(ghost, pieces, heroes).is_empty(),
		"missing def base empty"
	)


func test_hero_can_adjust_and_reset() -> void:
	var state = _state()
	var pieces := _pieces()
	var heroes := _heroes()
	var uid := "player_hero"
	var hero = state.find_unit(uid)
	assert_eq(int(hero.max_hp), 30, "hero initial max hp")
	assert_eq(int(hero.atk), 25, "hero initial atk")

	var r: Dictionary = SandboxStatRulesScript.adjust_stat(state, uid, "atk", 5, pieces, heroes)
	assert_true(bool(r["ok"]), "hero atk +5 ok")
	assert_eq(int(r["atk"]), 30, "hero atk result")
	assert_eq(int(r["base_atk"]), 25, "hero base atk")
	r = SandboxStatRulesScript.adjust_stat(state, uid, "hp", 6, pieces, heroes)
	assert_true(bool(r["ok"]), "hero hp +6 ok")
	assert_eq(int(r["max_hp"]), 36, "hero max result")
	assert_eq(int(r["hp"]), 36, "hero hp result")
	assert_eq(int(r["base_hp"]), 30, "hero base hp")

	hero.hp = 10
	r = SandboxStatRulesScript.reset_stats(state, uid, pieces, heroes)
	assert_true(bool(r["ok"]), "hero reset ok")
	assert_eq(int(r["atk"]), 25, "hero reset atk")
	assert_eq(int(r["max_hp"]), 30, "hero reset max")
	assert_eq(int(r["hp"]), 30, "hero reset hp")
	assert_eq(int(r["delta_atk"]), -5, "hero reset atk delta")
	assert_eq(int(r["delta_max_hp"]), -6, "hero reset max delta")
	assert_eq(int(r["delta_hp"]), 20, "hero reset hp delta")
	assert_eq(int(hero.atk), 25, "hero unit atk")
	assert_eq(int(hero.max_hp), 30, "hero unit max")
	assert_eq(int(hero.hp), 30, "hero unit hp")

	var enemy_id := "enemy_hero"
	r = SandboxStatRulesScript.adjust_stat(state, enemy_id, "hp", -5, pieces, heroes)
	assert_true(bool(r["ok"]), "enemy hero hp -5 ok")
	assert_eq(int(r["max_hp"]), 25, "enemy hero max 25")
	assert_eq(int(r["hp"]), 25, "enemy hero hp 25")
	r = SandboxStatRulesScript.reset_stats(state, enemy_id, pieces, heroes)
	assert_eq(int(r["max_hp"]), 30, "enemy hero reset max")
	assert_eq(int(r["hp"]), 30, "enemy hero reset hp")
	assert_eq(int(state.find_unit(enemy_id).atk), 25, "enemy hero atk restored")


func test_rejects_non_sandbox_and_null_state() -> void:
	var pieces := _pieces()
	var heroes := _heroes()
	var standard = _state(false)
	var uid := "p_blade"
	var std_unit = BattleUnitScript.new()
	std_unit.setup_from_data(uid, "ink_blade", _blade_def(), "player", Vector2i(4, 6))
	assert_true(standard.board.place(uid, Vector2i(4, 6)), "place standard unit")
	standard.get_player("player").add_unit(std_unit)
	var r: Dictionary = SandboxStatRulesScript.adjust_stat(standard, uid, "atk", 1, pieces, heroes)
	_assert_result_shape(r)
	assert_false(bool(r["ok"]), "standard rejected")
	assert_eq(str(r["error_code"]), SandboxStatRulesScript.ERR_NOT_SANDBOX, "not sandbox code")
	assert_eq(str(r["unit_id"]), uid, "fail echoes unit id")
	assert_eq(str(r["stat"]), "atk", "fail echoes stat")
	assert_eq(int(r["atk"]), 0, "fail no current when gate fails")
	assert_eq(int(r["delta_atk"]), 0, "fail delta 0")
	r = SandboxStatRulesScript.reset_stats(standard, uid, pieces, heroes)
	assert_false(bool(r["ok"]), "standard reset rejected")
	assert_eq(str(r["error_code"]), SandboxStatRulesScript.ERR_NOT_SANDBOX, "reset not sandbox code")
	assert_eq(int(standard.find_unit(uid).atk), 12, "unit untouched")

	var null_r: Dictionary = SandboxStatRulesScript.adjust_stat(null, "x", "atk", 1, pieces, heroes)
	assert_false(bool(null_r["ok"]), "null state rejected")
	assert_eq(str(null_r["error_code"]), SandboxStatRulesScript.ERR_NO_MATCH, "null match code")
	_assert_result_shape(null_r)
	var null_reset: Dictionary = SandboxStatRulesScript.reset_stats(null, "x", pieces, heroes)
	assert_eq(str(null_reset["error_code"]), SandboxStatRulesScript.ERR_NO_MATCH, "null reset code")


func test_rejects_wrong_phase_or_match_over() -> void:
	var state = _state()
	var pieces := _pieces()
	var heroes := _heroes()
	var uid := _spawn(state, "player", Vector2i(4, 6), "ink_blade")

	state.phase = MatchFlowScript.PHASE_TURN_START
	var r: Dictionary = SandboxStatRulesScript.adjust_stat(state, uid, "atk", 1, pieces, heroes)
	assert_false(bool(r["ok"]), "turn start rejected")
	assert_eq(str(r["error_code"]), SandboxStatRulesScript.ERR_PHASE, "turn start phase code")
	assert_eq(
		str(SandboxStatRulesScript.reset_stats(state, uid, pieces, heroes).get("error_code", "")),
		SandboxStatRulesScript.ERR_PHASE,
		"reset phase code"
	)

	state.phase = MatchFlowScript.PHASE_TURN_ACTIONS
	state.phase = MatchFlowScript.PHASE_MATCH_END
	r = SandboxStatRulesScript.adjust_stat(state, uid, "atk", 1, pieces, heroes)
	assert_eq(str(r["error_code"]), SandboxStatRulesScript.ERR_PHASE, "match end phase code")

	state.phase = MatchFlowScript.PHASE_TURN_ACTIONS
	state.winner = "player"
	r = SandboxStatRulesScript.adjust_stat(state, uid, "hp", 1, pieces, heroes)
	assert_eq(str(r["error_code"]), SandboxStatRulesScript.ERR_PHASE, "match over winner code")
	assert_eq(int(state.find_unit(uid).atk), 12, "unit untouched")
	assert_eq(int(state.find_unit(uid).max_hp), 70, "unit hp untouched")


func test_rejects_pending_merge_and_pending_chest() -> void:
	var state = _state()
	var pieces := _pieces()
	var heroes := _heroes()
	var uid := _spawn(state, "player", Vector2i(4, 6), "ink_blade")

	state.pending_merge = {"side": "player", "piece_id": "ink_blade", "star": 2}
	var r: Dictionary = SandboxStatRulesScript.adjust_stat(state, uid, "atk", 1, pieces, heroes)
	assert_false(bool(r["ok"]), "pending merge blocks adjust")
	assert_eq(str(r["error_code"]), SandboxStatRulesScript.ERR_PENDING_MERGE, "pending merge code")
	assert_eq(
		str(SandboxStatRulesScript.reset_stats(state, uid, pieces, heroes).get("error_code", "")),
		SandboxStatRulesScript.ERR_PENDING_MERGE,
		"pending merge blocks reset"
	)
	state.pending_merge = {}

	state.pending_chest = {"side": "player", "index": 0}
	r = SandboxStatRulesScript.adjust_stat(state, uid, "hp", 1, pieces, heroes)
	assert_false(bool(r["ok"]), "pending chest blocks adjust")
	assert_eq(str(r["error_code"]), SandboxStatRulesScript.ERR_PENDING_CHEST, "pending chest code")
	assert_eq(
		str(SandboxStatRulesScript.reset_stats(state, uid, pieces, heroes).get("error_code", "")),
		SandboxStatRulesScript.ERR_PENDING_CHEST,
		"pending chest blocks reset"
	)
	state.pending_chest = {}
	assert_true(
		bool(SandboxStatRulesScript.adjust_stat(state, uid, "atk", 1, pieces, heroes).get("ok", false)),
		"works again after clearing pending"
	)


func test_rejects_unknown_bench_and_dead_targets() -> void:
	var state = _state()
	var pieces := _pieces()
	var heroes := _heroes()
	var player = state.get_player("player")

	var r: Dictionary = SandboxStatRulesScript.adjust_stat(state, "missing_unit", "atk", 1, pieces, heroes)
	_assert_result_shape(r)
	assert_false(bool(r["ok"]), "unknown unit rejected")
	assert_eq(str(r["error_code"]), SandboxStatRulesScript.ERR_INVALID_TARGET, "unknown target code")

	# 未放到棋盘上的单位（模拟备战席/待放置：不在棋盘格上）应被拒绝。
	var bench_unit = BattleUnitScript.new()
	bench_unit.setup_from_data("player_bench_u", "ink_blade", _blade_def(), "player", Vector2i(4, 6))
	player.add_unit(bench_unit)
	r = SandboxStatRulesScript.adjust_stat(state, "player_bench_u", "atk", 1, pieces, heroes)
	assert_eq(str(r["error_code"]), SandboxStatRulesScript.ERR_INVALID_TARGET, "off-board unit code")
	r = SandboxStatRulesScript.reset_stats(state, "player_bench_u", pieces, heroes)
	assert_eq(str(r["error_code"]), SandboxStatRulesScript.ERR_INVALID_TARGET, "off-board reset code")
	assert_eq(int(bench_unit.atk), 12, "off-board unit untouched")
	player.remove_unit("player_bench_u")

	var uid := _spawn(state, "player", Vector2i(4, 6), "ink_blade")
	var unit = state.find_unit(uid)
	unit.alive = false
	r = SandboxStatRulesScript.adjust_stat(state, uid, "atk", 1, pieces, heroes)
	assert_eq(str(r["error_code"]), SandboxStatRulesScript.ERR_INVALID_TARGET, "dead unit code")
	unit.alive = true
	unit.hp = 0
	r = SandboxStatRulesScript.adjust_stat(state, uid, "hp", 1, pieces, heroes)
	assert_eq(str(r["error_code"]), SandboxStatRulesScript.ERR_INVALID_TARGET, "zero hp unit code")
	assert_eq(int(unit.max_hp), 70, "dead unit untouched")

	# 棋盘上存在但数据缺失的单位：找不到基准 → ERR_INVALID_TARGET。
	var ghost = BattleUnitScript.new()
	ghost.setup_from_data("ghost_u", "ghost_piece", {"stats": {"hp": 5, "atk": 2}}, "player", Vector2i(1, 5))
	state.board.place("ghost_u", Vector2i(1, 5))
	player.add_unit(ghost)
	r = SandboxStatRulesScript.adjust_stat(state, "ghost_u", "atk", 1, pieces, heroes)
	assert_eq(str(r["error_code"]), SandboxStatRulesScript.ERR_INVALID_TARGET, "missing piece data adjust")
	r = SandboxStatRulesScript.reset_stats(state, "ghost_u", pieces, heroes)
	assert_eq(str(r["error_code"]), SandboxStatRulesScript.ERR_INVALID_TARGET, "missing piece data reset")
	assert_eq(int(ghost.atk), 2, "ghost untouched")


func test_rejects_invalid_stat() -> void:
	var state = _state()
	var pieces := _pieces()
	var heroes := _heroes()
	var uid := _spawn(state, "player", Vector2i(4, 6), "ink_blade")
	var unit = state.find_unit(uid)
	for bad_stat in ["", "mov", "rng", "hp2", "ATK", "HP"]:
		var r: Dictionary = SandboxStatRulesScript.adjust_stat(state, uid, bad_stat, 1, pieces, heroes)
		_assert_result_shape(r)
		assert_false(bool(r["ok"]), "invalid stat " + bad_stat)
		assert_eq(str(r["error_code"]), SandboxStatRulesScript.ERR_INVALID_STAT, "invalid stat code")
		assert_eq(str(r["stat"]), bad_stat, "echo invalid stat")
		assert_eq(int(r["atk"]), 12, "invalid stat current atk")
		assert_eq(int(r["max_hp"]), 70, "invalid stat current max")
		assert_eq(int(r["delta_atk"]), 0, "invalid stat delta 0")
	assert_eq(int(unit.atk), 12, "unit untouched")
	assert_eq(int(unit.max_hp), 70, "unit max untouched")


func test_rejects_transformed_and_fatian_units() -> void:
	var state = _state()
	var pieces := _pieces()
	var heroes := _heroes()
	var uid := _spawn(state, "player", Vector2i(4, 6), "ink_blade")
	var unit = state.find_unit(uid)

	unit.add_timed_effect("transform", "player", 2, {"base_snapshot": {}})
	assert_true(unit.is_transformed(), "unit transformed")
	var r: Dictionary = SandboxStatRulesScript.adjust_stat(state, uid, "atk", 1, pieces, heroes)
	_assert_result_shape(r)
	assert_false(bool(r["ok"]), "transformed adjust rejected")
	assert_eq(str(r["error_code"]), SandboxStatRulesScript.ERR_STAT_LOCKED, "transformed code")
	assert_eq(int(r["atk"]), 12, "transformed fail current atk")
	assert_eq(
		str(SandboxStatRulesScript.reset_stats(state, uid, pieces, heroes).get("error_code", "")),
		SandboxStatRulesScript.ERR_STAT_LOCKED,
		"transformed reset rejected"
	)
	assert_eq(int(unit.atk), 12, "transformed untouched")

	unit.remove_timed_effects("transform")
	r = SandboxStatRulesScript.adjust_stat(state, uid, "atk", 1, pieces, heroes)
	assert_true(bool(r["ok"]), "works after transform ends")
	assert_eq(int(unit.atk), 13, "atk +1 after transform")

	unit.fatian_active = true
	r = SandboxStatRulesScript.adjust_stat(state, uid, "hp", 1, pieces, heroes)
	assert_false(bool(r["ok"]), "fatian adjust rejected")
	assert_eq(str(r["error_code"]), SandboxStatRulesScript.ERR_STAT_LOCKED, "fatian code")
	assert_eq(
		str(SandboxStatRulesScript.reset_stats(state, uid, pieces, heroes).get("error_code", "")),
		SandboxStatRulesScript.ERR_STAT_LOCKED,
		"fatian reset rejected"
	)
	assert_eq(int(unit.atk), 13, "fatian untouched")
	unit.fatian_active = false
	r = SandboxStatRulesScript.reset_stats(state, uid, pieces, heroes)
	assert_true(bool(r["ok"]), "reset works after fatian ends")
	assert_eq(int(unit.atk), 12, "reset atk after fatian")
	assert_eq(int(unit.max_hp), 70, "reset max after fatian")


func test_bonuses_are_untouched() -> void:
	var state = _state()
	var pieces := _pieces()
	var heroes := _heroes()
	var uid := _spawn(state, "player", Vector2i(4, 6), "ink_blade")
	var unit = state.find_unit(uid)
	unit.bonuses = {"hp": 4, "atk": 2}

	var r: Dictionary = SandboxStatRulesScript.adjust_stat(state, uid, "atk", 3, pieces, heroes)
	assert_true(bool(r["ok"]), "atk adjust with bonuses")
	assert_eq(int(unit.atk), 15, "atk uses current stat + delta")
	assert_eq(unit.bonuses, {"hp": 4, "atk": 2}, "bonuses unchanged after atk")
	r = SandboxStatRulesScript.adjust_stat(state, uid, "hp", 5, pieces, heroes)
	assert_true(bool(r["ok"]), "hp adjust with bonuses")
	assert_eq(int(unit.max_hp), 75, "max uses current + delta")
	assert_eq(int(unit.hp), 75, "hp follows delta")
	assert_eq(unit.bonuses, {"hp": 4, "atk": 2}, "bonuses unchanged after hp")

	r = SandboxStatRulesScript.reset_stats(state, uid, pieces, heroes)
	assert_true(bool(r["ok"]), "reset with bonuses")
	assert_eq(int(unit.atk), 12, "reset to base atk ignoring bonuses")
	assert_eq(int(unit.max_hp), 70, "reset to base hp ignoring bonuses")
	assert_eq(int(unit.hp), 70, "reset hp full ignoring bonuses")
	assert_eq(unit.bonuses, {"hp": 4, "atk": 2}, "bonuses preserved after reset")


func test_shenwai_clone_can_be_adjusted() -> void:
	var state = _state()
	var pieces := _pieces()
	var heroes := _heroes()
	var uid := _spawn(state, "enemy", Vector2i(2, 1), "monkey_king_clone")
	var clone = state.find_unit(uid)
	clone.shenwai_caster_id = "enemy_hero"

	var r: Dictionary = SandboxStatRulesScript.adjust_stat(state, uid, "atk", 3, pieces, heroes)
	_assert_result_shape(r)
	assert_true(bool(r["ok"]), "clone atk adjust ok")
	assert_eq(int(clone.atk), 4, "clone atk 1+3")
	assert_eq(int(r["base_atk"]), 1, "clone base atk")
	r = SandboxStatRulesScript.adjust_stat(state, uid, "hp", 5, pieces, heroes)
	assert_true(bool(r["ok"]), "clone hp adjust ok")
	assert_eq(int(clone.max_hp), 6, "clone max 1+5")
	assert_eq(int(clone.hp), 6, "clone hp 1+5")
	assert_eq(str(clone.shenwai_caster_id), "enemy_hero", "clone binding preserved")

	r = SandboxStatRulesScript.reset_stats(state, uid, pieces, heroes)
	assert_true(bool(r["ok"]), "clone reset ok")
	assert_eq(int(clone.atk), 1, "clone reset atk")
	assert_eq(int(clone.max_hp), 1, "clone reset max")
	assert_eq(int(clone.hp), 1, "clone reset hp")
	assert_eq(str(clone.shenwai_caster_id), "enemy_hero", "clone binding still preserved")


func test_zero_delta_ok_without_changes() -> void:
	var state = _state()
	var pieces := _pieces()
	var heroes := _heroes()
	var uid := _spawn(state, "player", Vector2i(4, 6), "ink_blade")
	var unit = state.find_unit(uid)

	var r: Dictionary = SandboxStatRulesScript.adjust_stat(state, uid, "atk", 0, pieces, heroes)
	_assert_result_shape(r)
	assert_true(bool(r["ok"]), "atk delta 0 ok")
	assert_eq(int(r["atk"]), 12, "atk unchanged")
	assert_eq(int(r["delta_atk"]), 0, "delta atk 0")
	assert_eq(int(r["delta_max_hp"]), 0, "delta max 0")
	assert_eq(int(r["delta_hp"]), 0, "delta hp 0")
	r = SandboxStatRulesScript.adjust_stat(state, uid, "hp", 0, pieces, heroes)
	assert_true(bool(r["ok"]), "hp delta 0 ok")
	assert_eq(int(unit.max_hp), 70, "max unchanged")
	assert_eq(int(unit.hp), 70, "hp unchanged")
	assert_eq(int(r["delta_max_hp"]), 0, "delta max 0")
	assert_eq(int(r["delta_hp"]), 0, "delta hp 0")
