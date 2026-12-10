class_name BenchUnlockRules
extends RefCounted

## 备战席解锁（纯逻辑）：对局开始右侧 4 格上锁，按顺序花金币解锁。
##
## 已确认（2026-12-10 用户）：
## - 解锁顺序：从下到上、从左到右 = 备战席索引 6 → 2 → 7 → 3。
## - 费用依次 2 / 4 / 8 / 16 金；必须先解锁前一个。
## - 每解锁 1 格，棋盘普通棋子（不含英雄）上限 +1。
##
## 本规则只校验并改状态，不碰视图/输入/网络。

const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const ChestRulesScript := preload("res://core/rules/chest_rules.gd")

const ERR_NO_MATCH := "ERR_NO_MATCH"
const ERR_PHASE := "ERR_PHASE"
const ERR_NOT_YOUR_TURN := "ERR_NOT_YOUR_TURN"
const ERR_INVALID_SLOT := "ERR_INVALID_SLOT"
const ERR_ALL_UNLOCKED := "ERR_ALL_UNLOCKED"
const ERR_ALREADY_UNLOCKED := "ERR_ALREADY_UNLOCKED"
const ERR_OUT_OF_ORDER := "ERR_BENCH_UNLOCK_ORDER"
const ERR_NOT_ENOUGH_GOLD := "ERR_NOT_ENOUGH_GOLD"
const ERR_PENDING_MERGE := "ERR_PENDING_MERGE"


## 尝试解锁当前行动方的下一格备战席。
## 返回 {ok, error_code, index, cost, bench_unlocked, board_cap}。
static func unlock(state, side: String, index: int) -> Dictionary:
	if state == null or state.get_player(side) == null:
		return _fail(ERR_NO_MATCH)
	if state.is_match_over() or state.phase != MatchFlowScript.PHASE_TURN_ACTIONS:
		return _fail(ERR_PHASE)
	if state.is_pending_merge():
		return _fail(ERR_PENDING_MERGE)
	if state.is_pending_chest():
		return _fail(ChestRulesScript.ERR_PENDING_CHEST)
	if side != state.active_side:
		return _fail(ERR_NOT_YOUR_TURN)

	var player = state.get_player(side)
	if not player.is_valid_bench_index(index):
		return _fail(ERR_INVALID_SLOT)
	var next_index: int = player.next_bench_unlock_index()
	if next_index < 0:
		return _fail(ERR_ALL_UNLOCKED)
	if index != next_index:
		if not player.is_bench_locked(index):
			return _fail(ERR_ALREADY_UNLOCKED)
		return _fail(ERR_OUT_OF_ORDER)

	var cost: int = player.next_bench_unlock_cost()
	if int(player.gold) < cost:
		return _fail(ERR_NOT_ENOUGH_GOLD)

	player.gold -= cost
	player.bench_unlocked_count += 1
	return {
		"ok": true,
		"error_code": "",
		"index": index,
		"cost": cost,
		"bench_unlocked": player.bench_unlocked_count,
		"board_cap": player.board_piece_cap(),
	}


static func _fail(error_code: String) -> Dictionary:
	return {
		"ok": false,
		"error_code": error_code,
		"index": -1,
		"cost": 0,
		"bench_unlocked": 0,
		"board_cap": 0,
	}
