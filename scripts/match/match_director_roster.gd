extends RefCounted

## 导演的棋子/备战席域：购买、部署、备战席移动/交换、出售、三合落点、宝箱。
## 由 match_director.gd 持有并转发；规则与扣费全部在 core/rules。

const DeploymentRulesScript := preload("res://core/rules/deployment_rules.gd")
const BenchMoveRulesScript := preload("res://core/rules/bench_move_rules.gd")
const BenchUnlockRulesScript := preload("res://core/rules/bench_unlock_rules.gd")
const SellRulesScript := preload("res://core/rules/sell_rules.gd")
const MergeRulesScript := preload("res://core/rules/merge_rules.gd")
const ChestRulesScript := preload("res://core/rules/chest_rules.gd")

var _d = null


## director 是 match_director.gd 实例；只借用它的 state / pieces / chest_reward / shop_pool / shop_rng。
func setup(director) -> void:
	_d = director


## 当前行动方从商店购买棋子并放到棋盘友方区域或备战席。
func buy_piece(slot_index: int, target: Dictionary) -> Dictionary:
	var state = _d.state
	if state == null:
		return {"ok": false, "error_code": DeploymentRulesScript.ERR_NO_MATCH}
	if state.is_pending_merge():
		return {"ok": false, "error_code": MergeRulesScript.ERR_PENDING_MERGE}
	if state.is_pending_chest():
		return {"ok": false, "error_code": ChestRulesScript.ERR_PENDING_CHEST}
	var result: Dictionary = DeploymentRulesScript.buy_from_shop(
		state, state.active_side, slot_index, target, _d.pieces, _d.chest_reward,
		_d.abilities
	)
	if bool(result.get("ok", false)):
		_d.emit_merge_if_any()
	return result


## 当前行动方把备战席棋子部署到友方区域。
func deploy_from_bench(bench_index: int, cell: Vector2i) -> Dictionary:
	var state = _d.state
	if state == null:
		return {"ok": false, "error_code": DeploymentRulesScript.ERR_NO_MATCH}
	if state.is_pending_merge():
		return {"ok": false, "error_code": MergeRulesScript.ERR_PENDING_MERGE}
	if state.is_pending_chest():
		return {"ok": false, "error_code": ChestRulesScript.ERR_PENDING_CHEST}
	var result: Dictionary = DeploymentRulesScript.deploy_from_bench(
		state, state.active_side, bench_index, cell, _d.pieces, _d.chest_reward,
		_d.abilities
	)
	if bool(result.get("ok", false)):
		_d.emit_merge_if_any()
	return result


## 当前行动方按顺序解锁下一格备战席；扣金与上限增长由 BenchUnlockRules 校验。
func unlock_bench_slot(index: int) -> Dictionary:
	var state = _d.state
	if state == null:
		return {"ok": false, "error_code": BenchUnlockRulesScript.ERR_NO_MATCH}
	return BenchUnlockRulesScript.unlock(state, state.active_side, index)


## 当前行动方把备战席上的棋子/宝箱拖到另一个空格（不交换）。
func move_bench(from_index: int, to_index: int) -> Dictionary:
	var state = _d.state
	if state == null:
		return {"ok": false, "error_code": BenchMoveRulesScript.ERR_NO_MATCH}
	if state.is_pending_merge():
		return {"ok": false, "error_code": MergeRulesScript.ERR_PENDING_MERGE}
	if state.is_pending_chest():
		return {"ok": false, "error_code": ChestRulesScript.ERR_PENDING_CHEST}
	return BenchMoveRulesScript.move(state, state.active_side, from_index, to_index)


## 当前行动方交换备战席上的两个占用物（棋子/宝箱皆可）。
func swap_bench(from_index: int, to_index: int) -> Dictionary:
	var state = _d.state
	if state == null:
		return {"ok": false, "error_code": BenchMoveRulesScript.ERR_NO_MATCH}
	if state.is_pending_merge():
		return {"ok": false, "error_code": MergeRulesScript.ERR_PENDING_MERGE}
	if state.is_pending_chest():
		return {"ok": false, "error_code": ChestRulesScript.ERR_PENDING_CHEST}
	return BenchMoveRulesScript.swap(state, state.active_side, from_index, to_index)


## 当前行动方出售棋盘上的己方普通棋子。
func sell_unit(unit_id: String) -> Dictionary:
	var state = _d.state
	if state == null:
		return {"ok": false, "error_code": SellRulesScript.ERR_NO_MATCH}
	if state.is_pending_merge():
		return {"ok": false, "error_code": MergeRulesScript.ERR_PENDING_MERGE}
	if state.is_pending_chest():
		return {"ok": false, "error_code": ChestRulesScript.ERR_PENDING_CHEST}
	return SellRulesScript.sell_unit(
		state, state.active_side, unit_id, _d.pieces, _sell_gold()
	)


## 当前行动方出售备战席上的己方普通棋子。
func sell_bench(bench_index: int) -> Dictionary:
	var state = _d.state
	if state == null:
		return {"ok": false, "error_code": SellRulesScript.ERR_NO_MATCH}
	if state.is_pending_merge():
		return {"ok": false, "error_code": MergeRulesScript.ERR_PENDING_MERGE}
	if state.is_pending_chest():
		return {"ok": false, "error_code": ChestRulesScript.ERR_PENDING_CHEST}
	return SellRulesScript.sell_bench(
		state, state.active_side, bench_index, _d.pieces, _sell_gold()
	)


func _sell_gold() -> int:
	return maxi(0, int(_d.shop_pool.get("sell_gold", 1)))


## 玩家为待放置的合成棋子选一个己方两行空格。
func place_merged_piece(side: String, cell: Vector2i) -> Dictionary:
	var state = _d.state
	if state == null:
		return {"ok": false, "error_code": MergeRulesScript.ERR_NO_MATCH}
	if state.is_pending_chest():
		return {"ok": false, "error_code": ChestRulesScript.ERR_PENDING_CHEST}
	if side != state.active_side:
		return {"ok": false, "error_code": MergeRulesScript.ERR_NOT_YOUR_TURN}
	var result: Dictionary = MergeRulesScript.place_pending(
		state, side, cell, _d.pieces, _d.abilities
	)
	if bool(result.get("ok", false)):
		# 待放置的 2★/3★ 落盘后同样给宝箱；三合结算后仍无空格则丢失。
		var chest := ChestRulesScript.grant(
			state, side, int(result.get("star", 1)), -1, _d.chest_reward
		)
		result["chest"] = chest
		_d.emit_merge_if_any()
	return result


## 当前行动方打开一个宝箱；候选由房主生成并占池。
func open_chest(index: int) -> Dictionary:
	var state = _d.state
	if state == null:
		return {"ok": false, "error_code": ChestRulesScript.ERR_NO_MATCH}
	return ChestRulesScript.open(
		state, state.active_side, index, _d.pieces, _d.shop_rng, _d.chest_reward
	)


## 当前行动方从宝箱候选里选一张；选中份保留，其余退回池。
func choose_chest_reward(index: int, choice_index: int) -> Dictionary:
	var state = _d.state
	if state == null:
		return {"ok": false, "error_code": ChestRulesScript.ERR_NO_MATCH}
	var result: Dictionary = ChestRulesScript.choose(
		state, state.active_side, index, choice_index, _d.pieces, _d.chest_reward
	)
	if bool(result.get("ok", false)):
		_d.emit_merge_if_any()
	return result
