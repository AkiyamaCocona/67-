extends "res://tests/test_case.gd"

## 操作守卫矩阵：命令 × 回合/阶段/pending/匹配结束。
## 只测“能不能发起”，不测具体规则（具体规则仍由 director/core 校验）。

const MatchStateScript = preload("res://core/model/match_state.gd")
const MatchFlowScript = preload("res://core/rules/match_flow.gd")
const Gate = preload("res://core/rules/action_gate_rules.gd")

const COMMON_COMMANDS := [
	Gate.CMD_INTERACT,
	Gate.CMD_MOVE,
	Gate.CMD_ATTACK,
	Gate.CMD_ATTACK_WALL,
	Gate.CMD_USE_ABILITY,
	Gate.CMD_END_TURN,
	Gate.CMD_UPGRADE,
	Gate.CMD_REFRESH,
	Gate.CMD_LOCK,
	Gate.CMD_BUY,
	Gate.CMD_DEPLOY,
	Gate.CMD_SELL_UNIT,
	Gate.CMD_SELL_BENCH,
	Gate.CMD_UNLOCK_BENCH,
]


func _hero_def() -> Dictionary:
	return {
		"is_hero": true,
		"rarity": 0,
		"stats": {"hp": 30, "atk": 1, "mov": 1, "rng": 1},
	}


func _state():
	var state = MatchStateScript.new()
	var ok: bool = state.setup(
		{"first_side": "player", "max_rounds": 30, "heroes": {"player": "h_p", "enemy": "h_e"}},
		{"h_p": _hero_def(), "h_e": _hero_def()},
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
	state.phase = MatchFlowScript.PHASE_TURN_ACTIONS
	return state


func test_normal_turn_allows_common_commands() -> void:
	var state = _state()
	for command in COMMON_COMMANDS:
		assert_eq("", Gate.check(state, "player", command), command)
	assert_eq(
		Gate.ERR_PENDING_MERGE,
		Gate.check(state, "player", Gate.CMD_PLACE_MERGED),
		"placement without pending merge"
	)
	assert_eq(
		Gate.ERR_PENDING_CHEST,
		Gate.check(state, "player", Gate.CMD_CHOOSE_CHEST, 0),
		"choose without pending chest"
	)
	assert_eq(
		Gate.ERR_MATCH_OVER,
		Gate.check(state, "player", Gate.CMD_REMATCH),
		"rematch before match end"
	)


func test_wrong_side_and_phase_are_rejected() -> void:
	var state = _state()
	assert_eq(
		Gate.ERR_NOT_YOUR_TURN,
		Gate.check(state, "enemy", Gate.CMD_END_TURN),
		"enemy cannot end player turn"
	)
	state.phase = MatchFlowScript.PHASE_TURN_END
	assert_eq(
		Gate.ERR_PHASE,
		Gate.check(state, "player", Gate.CMD_END_TURN),
		"phase guard"
	)


func test_pending_merge_blocks_everything_except_placement() -> void:
	var state = _state()
	state.pending_merge = {
		"side": "player",
		"piece_id": "a1",
		"star": 2,
		"bonuses": {},
	}
	assert_eq("", Gate.check(state, "player", Gate.CMD_PLACE_MERGED))
	assert_eq(
		Gate.ERR_NOT_YOUR_TURN,
		Gate.check(state, "enemy", Gate.CMD_PLACE_MERGED),
		"only the pending side may place"
	)
	for command in COMMON_COMMANDS:
		assert_eq(
			Gate.ERR_PENDING_MERGE,
			Gate.check(state, "player", command),
			command
		)
	assert_eq(
		Gate.ERR_PENDING_MERGE,
		Gate.check(state, "player", Gate.CMD_OPEN_CHEST, 0),
		"open chest during merge"
	)


func test_pending_chest_allows_choose_and_same_index_reopen() -> void:
	var state = _state()
	state.pending_chest = {"side": "player", "index": 3}
	assert_eq("", Gate.check(state, "player", Gate.CMD_CHOOSE_CHEST, 3))
	assert_eq(
		Gate.ERR_PENDING_CHEST,
		Gate.check(state, "player", Gate.CMD_CHOOSE_CHEST, 4),
		"wrong chest index"
	)
	assert_eq(
		Gate.ERR_NOT_YOUR_TURN,
		Gate.check(state, "enemy", Gate.CMD_CHOOSE_CHEST, 3),
		"only owner chooses"
	)
	assert_eq(
		"",
		Gate.check(state, "player", Gate.CMD_OPEN_CHEST, 3),
		"same chest may reopen locally"
	)
	assert_eq(
		Gate.ERR_PENDING_CHEST,
		Gate.check(state, "player", Gate.CMD_OPEN_CHEST, 2),
		"other chest stays locked"
	)
	for command in COMMON_COMMANDS:
		assert_eq(
			Gate.ERR_PENDING_CHEST,
			Gate.check(state, "player", command),
			command
		)


func test_match_over_only_allows_rematch() -> void:
	var state = _state()
	state.winner = "player"
	state.phase = MatchFlowScript.PHASE_MATCH_END
	assert_eq("", Gate.check(state, "player", Gate.CMD_REMATCH))
	assert_eq(
		Gate.ERR_MATCH_OVER,
		Gate.check(state, "player", Gate.CMD_END_TURN),
		"no commands after match end"
	)


func test_null_state_and_unknown_command() -> void:
	assert_eq(Gate.ERR_NO_MATCH, Gate.check(null, "player", Gate.CMD_END_TURN))
	var state = _state()
	assert_eq(
		Gate.ERR_UNKNOWN_COMMAND,
		Gate.check(state, "player", "not_a_command"),
		"unknown command is rejected"
	)
