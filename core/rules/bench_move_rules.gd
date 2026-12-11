class_name BenchMoveRules
extends RefCounted

## 备战席内部移动（纯逻辑）：把一个占用格（普通棋子或宝箱）拖到另一个空格。
##
## 已确认（2026-12-10 用户）：
## - 只允许拖到**空格**；不做交换/换位/排序。
## - 棋子与宝箱都算占用物，都可以移动。
## - 不消耗行动、不扣金币、不触发三合/死亡/出售。
##
## 只校验并改状态，不碰视图/输入/网络。联机房主与单机共用。

const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const MergeRulesScript := preload("res://core/rules/merge_rules.gd")
const ChestRulesScript := preload("res://core/rules/chest_rules.gd")

const ERR_NO_MATCH := "ERR_NO_MATCH"
const ERR_PHASE := "ERR_PHASE"
const ERR_NOT_YOUR_TURN := "ERR_NOT_YOUR_TURN"
const ERR_INVALID_SLOT := "ERR_INVALID_SLOT"
const ERR_SAME_SLOT := "ERR_SAME_SLOT"
const ERR_BENCH_EMPTY := "ERR_BENCH_EMPTY"
const ERR_BENCH_FULL := "ERR_BENCH_FULL"
const ERR_BENCH_LOCKED := "ERR_BENCH_LOCKED"


## 把 from_index 上的棋子/宝箱移到空的 to_index；成功返回 ok + 内容摘要。
static func move(state, side: String, from_index: int, to_index: int) -> Dictionary:
	var gate := _check_turn(state, side)
	if not gate.ok:
		return gate
	var player = state.get_player(side)
	if player == null:
		return _fail(ERR_NO_MATCH)
	player.ensure_bench()

	if not player.is_valid_bench_index(from_index) \
		or not player.is_valid_bench_index(to_index):
		return _fail(ERR_INVALID_SLOT)
	if from_index == to_index:
		return _fail(ERR_SAME_SLOT)
	if player.is_bench_locked(from_index) or player.is_bench_locked(to_index):
		return _fail(ERR_BENCH_LOCKED)
	if player.is_bench_empty(from_index):
		return _fail(ERR_BENCH_EMPTY)
	if not player.is_bench_empty(to_index):
		return _fail(ERR_BENCH_FULL)

	var is_chest: bool = player.bench_is_chest(from_index)
	player.bench[to_index] = player.bench[from_index].duplicate(true)
	player.bench[from_index] = {}
	return {
		"ok": true,
		"error_code": "",
		"from": from_index,
		"to": to_index,
		"kind": "chest" if is_chest else "piece",
		"piece_id": "" if is_chest else player.bench_piece(to_index),
	}


## 交换两个备战格的占用物（棋子/宝箱皆可）；不触发三合、不扣金、不消耗行动。
static func swap(state, side: String, from_index: int, to_index: int) -> Dictionary:
	var gate := _check_turn(state, side)
	if not gate.ok:
		return gate
	var player = state.get_player(side)
	if player == null:
		return _fail(ERR_NO_MATCH)
	player.ensure_bench()

	if not player.is_valid_bench_index(from_index) \
		or not player.is_valid_bench_index(to_index):
		return _fail(ERR_INVALID_SLOT)
	if from_index == to_index:
		return _fail(ERR_SAME_SLOT)
	if player.is_bench_locked(from_index) or player.is_bench_locked(to_index):
		return _fail(ERR_BENCH_LOCKED)
	if player.is_bench_empty(from_index) or player.is_bench_empty(to_index):
		return _fail(ERR_BENCH_EMPTY)

	var first: Dictionary = player.bench[from_index].duplicate(true)
	var second: Dictionary = player.bench[to_index].duplicate(true)
	player.bench[from_index] = second
	player.bench[to_index] = first
	return {
		"ok": true,
		"error_code": "",
		"from": from_index,
		"to": to_index,
		"kind": "swap",
		"from_kind": "chest" if str(first.get("kind", "")) == "chest" else "piece",
		"to_kind": "chest" if str(second.get("kind", "")) == "chest" else "piece",
		"piece_id": "",
	}


static func _check_turn(state, side: String) -> Dictionary:
	if state == null:
		return _fail(ERR_NO_MATCH)
	if state.is_match_over() or state.phase != MatchFlowScript.PHASE_TURN_ACTIONS:
		return _fail(ERR_PHASE)
	if state.is_pending_merge():
		return _fail(MergeRulesScript.ERR_PENDING_MERGE)
	if state.is_pending_chest():
		return _fail(ChestRulesScript.ERR_PENDING_CHEST)
	if side != state.active_side:
		return _fail(ERR_NOT_YOUR_TURN)
	return {"ok": true, "error_code": ""}


static func _fail(error_code: String) -> Dictionary:
	return {
		"ok": false,
		"error_code": error_code,
		"from": -1,
		"to": -1,
		"kind": "",
		"piece_id": "",
	}
