extends RefCounted

## 本地/热座命令封装：统一走行动守卫矩阵，再交给 MatchDirector。
## 由 local_turn_flow.gd 持有并转发；不碰场景树、不自行改状态。

const ActionGateRulesScript := preload("res://core/rules/action_gate_rules.gd")

var _director = null
var _gate: Callable = Callable()


## gate 是 local_turn_flow 的守卫函数：gate(command, arg) -> 错误码（空串 = 可执行）。
func setup(director, gate: Callable) -> void:
	_director = director
	_gate = gate


func _gate_error(command: String, arg := -1) -> String:
	if not _gate.is_valid():
		return ActionGateRulesScript.ERR_NO_MATCH
	return str(_gate.call(command, arg))


## 当前行动方按顺序解锁下一格备战席。
func unlock_bench_slot(index: int) -> Dictionary:
	var err := _gate_error(ActionGateRulesScript.CMD_UNLOCK_BENCH)
	if err != "":
		return {"ok": false, "error_code": err}
	return _director.unlock_bench_slot(index)


## 当前行动方升级商店；扣费与星级由 MatchDirector → ShopRules 校验。
func upgrade_shop() -> Dictionary:
	var err := _gate_error(ActionGateRulesScript.CMD_UPGRADE)
	if err != "":
		return {"ok": false, "error_code": err}
	return _director.upgrade_shop()


## 当前行动方手动刷新商店（1 金，清锁）。
func refresh_shop() -> Dictionary:
	var err := _gate_error(ActionGateRulesScript.CMD_REFRESH)
	if err != "":
		return {"ok": false, "error_code": err}
	return _director.refresh_shop()


## 当前行动方切换整店锁定。
func set_shop_lock(locked: bool) -> Dictionary:
	var err := _gate_error(ActionGateRulesScript.CMD_LOCK)
	if err != "":
		return {"ok": false, "error_code": err}
	return _director.set_shop_lock(str(_director.state.active_side), locked)


## 当前行动方购买棋子并放到棋盘友方区域或备战席。
func buy_piece(slot_index: int, target: Dictionary) -> Dictionary:
	var err := _gate_error(ActionGateRulesScript.CMD_BUY)
	if err != "":
		return {"ok": false, "error_code": err}
	return _director.buy_piece(slot_index, target)


## 当前行动方把备战席棋子部署到友方区域。
func deploy_from_bench(bench_index: int, cell: Vector2i) -> Dictionary:
	var err := _gate_error(ActionGateRulesScript.CMD_DEPLOY)
	if err != "":
		return {"ok": false, "error_code": err}
	return _director.deploy_from_bench(bench_index, cell)


## 当前行动方把备战席上的棋子/宝箱拖到另一个空格。
func move_bench(from_index: int, to_index: int) -> Dictionary:
	var err := _gate_error(ActionGateRulesScript.CMD_MOVE_BENCH)
	if err != "":
		return {"ok": false, "error_code": err}
	return _director.move_bench(from_index, to_index)


## 当前行动方交换备战席上的两个占用物。
func swap_bench(from_index: int, to_index: int) -> Dictionary:
	var err := _gate_error(ActionGateRulesScript.CMD_SWAP_BENCH)
	if err != "":
		return {"ok": false, "error_code": err}
	return _director.swap_bench(from_index, to_index)


## 当前行动方出售棋盘上的己方普通棋子。
func sell_unit(unit_id: String) -> Dictionary:
	var err := _gate_error(ActionGateRulesScript.CMD_SELL_UNIT)
	if err != "":
		return {"ok": false, "error_code": err}
	return _director.sell_unit(unit_id)


## 当前行动方出售备战席上的己方普通棋子。
func sell_bench(bench_index: int) -> Dictionary:
	var err := _gate_error(ActionGateRulesScript.CMD_SELL_BENCH)
	if err != "":
		return {"ok": false, "error_code": err}
	return _director.sell_bench(bench_index)


## 当前行动方为三合一待放置棋子选落点。
func place_merged_piece(cell: Vector2i) -> Dictionary:
	var err := _gate_error(ActionGateRulesScript.CMD_PLACE_MERGED)
	if err != "":
		return {"ok": false, "error_code": err}
	return _director.place_merged_piece(str(_director.state.active_side), cell)


## 当前行动方打开宝箱。
func open_chest(index: int) -> Dictionary:
	var err := _gate_error(ActionGateRulesScript.CMD_OPEN_CHEST, index)
	if err != "":
		return {"ok": false, "error_code": err}
	return _director.open_chest(index)


## 当前行动方从宝箱候选里选一张。
func choose_chest_reward(index: int, choice_index: int) -> Dictionary:
	var err := _gate_error(ActionGateRulesScript.CMD_CHOOSE_CHEST, index)
	if err != "" or choice_index < 0:
		return {"ok": false, "error_code": err if err != "" else ActionGateRulesScript.ERR_PENDING_CHEST}
	return _director.choose_chest_reward(index, choice_index)


## 当前行动方任意单位攻击合法目标；本地/热座直接由导演执行。
## target_cell = 玩家悬停/点击的那枚 footprint 格；哨兵回退单位中心格。
func attack_unit(
	attacker_id: String, target_id: String, target_cell := Vector2i(-1, -1)
) -> Dictionary:
	var err := _gate_error(ActionGateRulesScript.CMD_ATTACK)
	if err != "":
		return {"ok": false, "error_code": err, "events": []}
	return _director.attack_unit(attacker_id, target_id, target_cell)


## 当前行动方普通攻击安检墙；本地/热座直接由导演执行（target_cell 哨兵回退墙中间格）。
func attack_wall(
	attacker_id: String, wall_id: String, target_cell := Vector2i(-1, -1)
) -> Dictionary:
	var err := _gate_error(ActionGateRulesScript.CMD_ATTACK_WALL)
	if err != "":
		return {"ok": false, "error_code": err, "events": []}
	return _director.attack_wall(attacker_id, wall_id, target_cell)


## 当前行动方释放主动技能（英雄技能 / 普通棋子主动技能如「安检」）；
## target_id 允许空串（选格技能），target_cell 透传（缺省哨兵）。本地/热座直接由导演执行。
func use_ability(
	caster_id: String, ability_id: String, target_id: String,
	target_cell := Vector2i(-1, -1)
) -> Dictionary:
	var err := _gate_error(ActionGateRulesScript.CMD_USE_ABILITY)
	if err != "":
		return {"ok": false, "error_code": err, "events": []}
	return _director.use_ability(caster_id, ability_id, target_id, target_cell)


## 猴哥筋斗云：本地/热座直接由导演执行。
func use_cloud(caster_id: String, cell: Vector2i) -> Dictionary:
	var err := _gate_error(ActionGateRulesScript.CMD_USE_CLOUD)
	if err != "":
		return {"ok": false, "error_code": err, "events": []}
	return _director.use_cloud(caster_id, cell)


## 猴哥强化：隐身法不带目标；火眼金睛带 target。本地/热座直接由导演执行。
func use_enhancement(
	unit_id: String, enhancement_id: String, target_id := ""
) -> Dictionary:
	var err := _gate_error(ActionGateRulesScript.CMD_USE_ENHANCEMENT)
	if err != "":
		return {"ok": false, "error_code": err, "events": []}
	return _director.use_enhancement(unit_id, enhancement_id, target_id)
