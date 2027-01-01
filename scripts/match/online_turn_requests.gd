extends RefCounted

## 联机操作请求：房主直接执行并广播快照，客机只发送命令。
## 由 online_turn_flow.gd 持有；借用它的 director / net / hud 与 pending 状态。

const ActionGateRulesScript := preload("res://core/rules/action_gate_rules.gd")
const PARSERS := preload("res://scripts/match/online_command_parsers.gd")

var _f = null


## flow 是 online_turn_flow.gd 实例。
func setup(flow) -> void:
	_f = flow


## 客机命令已发出：锁住 HUD 并提示等待房主。
func _mark_pending() -> bool:
	_f._pending = true
	_f.hud.set_enabled(false)
	_f.hud.set_status("已提交 · 等待房主")
	return true


## 无负载命令（end_turn）。
func _send(command: String) -> bool:
	if not _f._net.send_match_command(command):
		return false
	return _mark_pending()


func _send_with(command: String, payload: Dictionary) -> bool:
	if not _f._net.send_match_command(command, payload):
		return false
	return _mark_pending()


## 房主执行成功后的统一收尾：广播权威快照并刷新本地。
func _after_host_action() -> bool:
	_f._broadcast_snapshot()
	_f._refresh()
	return true


## 备战席解锁：房主直接执行并广播；客机只发 unlock_bench_slot 命令。
func request_unlock_bench_slot(index: int) -> bool:
	if index < 0 or not _f._can_request(ActionGateRulesScript.CMD_UNLOCK_BENCH):
		return false
	if _f._host:
		var result: Dictionary = _f.director.unlock_bench_slot(index)
		if not bool(result.get("ok", false)):
			return false
		return _after_host_action()
	return _send_with(_f.COMMAND_UNLOCK_BENCH, {"index": index})


## 商店升级：房主直接执行并广播；客机只发 upgrade_shop 命令。
func request_upgrade_shop() -> bool:
	if not _f._can_request(ActionGateRulesScript.CMD_UPGRADE):
		return false
	if _f._host:
		var result: Dictionary = _f.director.upgrade_shop()
		if not result.ok:
			return false
		return _after_host_action()
	return _send(_f.COMMAND_UPGRADE_SHOP)


## 商店手动刷新：房主直接执行并广播；客机只发 refresh_shop 命令。
func request_refresh_shop() -> bool:
	if not _f._can_request(ActionGateRulesScript.CMD_REFRESH):
		return false
	if _f._host:
		var result: Dictionary = _f.director.refresh_shop()
		if not result.ok:
			return false
		return _after_host_action()
	return _send(_f.COMMAND_REFRESH_SHOP)


## 整店锁定：房主直接执行并广播；客机只发 set_shop_lock 命令。
func request_set_shop_lock(locked: bool) -> bool:
	if not _f._can_request(ActionGateRulesScript.CMD_LOCK):
		return false
	var state = _f.director.state
	if _f._host:
		var result: Dictionary = _f.director.set_shop_lock(state.active_side, locked)
		if not result.ok:
			return false
		return _after_host_action()
	return _send_with(_f.COMMAND_SET_SHOP_LOCK, {"locked": locked})


## 购买并放置：房主直接执行并广播；客机只发 buy_piece 命令。
## target = {"kind":"board","cell":Vector2i} 或 {"kind":"bench","index":int}
func request_buy_piece(slot_index: int, target: Dictionary) -> bool:
	if not _f._can_request(ActionGateRulesScript.CMD_BUY):
		return false
	if _f._host:
		var result: Dictionary = _f.director.buy_piece(slot_index, target)
		if not result.ok:
			return false
		return _after_host_action()
	var payload := _encode_place_target(target)
	if payload.is_empty():
		return false
	payload["slot"] = slot_index
	return _send_with(_f.COMMAND_BUY_PIECE, payload)


## 备战席 → 友方区域：房主直接执行并广播；客机只发 deploy_piece 命令。
func request_deploy_piece(bench_index: int, cell: Vector2i) -> bool:
	if not _f._can_request(ActionGateRulesScript.CMD_DEPLOY):
		return false
	if _f._host:
		var result: Dictionary = _f.director.deploy_from_bench(bench_index, cell)
		if not result.ok:
			return false
		return _after_host_action()
	return _send_with(_f.COMMAND_DEPLOY_PIECE, {
		"bench": bench_index,
		"col": cell.x,
		"row": cell.y,
	})


## 备战席内部移动（棋子/宝箱 → 空格）：房主直接执行并广播；客机只发 move_bench。
func request_move_bench(from_index: int, to_index: int) -> bool:
	if from_index < 0 or to_index < 0 or from_index == to_index:
		return false
	if not _f._can_request(ActionGateRulesScript.CMD_MOVE_BENCH):
		return false
	if _f._host:
		var result: Dictionary = _f.director.move_bench(from_index, to_index)
		if not bool(result.get("ok", false)):
			return false
		return _after_host_action()
	return _send_with(_f.COMMAND_MOVE_BENCH, {
		"from": from_index,
		"to": to_index,
	})


## 备战席内交换（两个占用物互换）：房主直接执行并广播；客机只发 swap_bench。
func request_swap_bench(from_index: int, to_index: int) -> bool:
	if from_index < 0 or to_index < 0 or from_index == to_index:
		return false
	if not _f._can_request(ActionGateRulesScript.CMD_SWAP_BENCH):
		return false
	if _f._host:
		var result: Dictionary = _f.director.swap_bench(from_index, to_index)
		if not bool(result.get("ok", false)):
			return false
		return _after_host_action()
	return _send_with(_f.COMMAND_SWAP_BENCH, {
		"from": from_index,
		"to": to_index,
	})


## 出售棋盘上的己方普通棋子：房主直接执行并广播；客机只发 sell_unit 命令。
func request_sell_unit(unit_id: String) -> bool:
	if unit_id == "" or not _f._can_request(ActionGateRulesScript.CMD_SELL_UNIT):
		return false
	if _f._host:
		var result: Dictionary = _f.director.sell_unit(unit_id)
		if not bool(result.get("ok", false)):
			return false
		return _after_host_action()
	return _send_with(_f.COMMAND_SELL_UNIT, {"unit_id": unit_id})


## 出售备战席上的己方普通棋子：房主直接执行并广播；客机只发 sell_bench 命令。
func request_sell_bench(bench_index: int) -> bool:
	if bench_index < 0 or not _f._can_request(ActionGateRulesScript.CMD_SELL_BENCH):
		return false
	if _f._host:
		var result: Dictionary = _f.director.sell_bench(bench_index)
		if not bool(result.get("ok", false)):
			return false
		return _after_host_action()
	return _send_with(_f.COMMAND_SELL_BENCH, {"index": bench_index})


## 三合一待放置：当前行动方选择一个己方两行空格。
func request_place_merged_piece(cell: Vector2i) -> bool:
	if not _f._can_request(ActionGateRulesScript.CMD_PLACE_MERGED):
		return false
	if _f._host:
		var result: Dictionary = _f.director.place_merged_piece(_f._local_side, cell)
		if not bool(result.get("ok", false)):
			return false
		return _after_host_action()
	return _send_with(_f.COMMAND_PLACE_MERGED_PIECE, {
		"col": int(cell.x),
		"row": int(cell.y),
	})


## 打开宝箱：房主生成候选并占池；客机只发 open_chest 命令。
## 已处于强制选择时，再次打开同一宝箱只走本地浮层，不重复占池。
func request_open_chest(index: int) -> bool:
	if index < 0 or not _f._can_request(ActionGateRulesScript.CMD_OPEN_CHEST, index):
		return false
	var state = _f.director.state
	# 已处于强制选择时，再次打开同一宝箱只走本地浮层，不重复占池、不发命令。
	if state.is_pending_chest():
		return true
	if _f._host:
		var result: Dictionary = _f.director.open_chest(index)
		if not bool(result.get("ok", false)):
			return false
		return _after_host_action()
	return _send_with(_f.COMMAND_OPEN_CHEST, {"index": index})


## 从宝箱候选里选一张：房主执行并广播；客机只发 choose_chest_reward 命令。
func request_choose_chest_reward(index: int, choice_index: int) -> bool:
	if index < 0 or choice_index < 0 \
		or not _f._can_request(ActionGateRulesScript.CMD_CHOOSE_CHEST, index):
		return false
	if _f._host:
		var result: Dictionary = _f.director.choose_chest_reward(index, choice_index)
		if not bool(result.get("ok", false)):
			return false
		return _after_host_action()
	if _f._pending:
		return false
	return _send_with(_f.COMMAND_CHOOSE_CHEST_REWARD, {
		"index": index,
		"choice": choice_index,
	})


## 任意单位攻击：房主直接执行并广播；客机只发 attack_unit 命令。
## target_cell = 玩家悬停/点击的那枚 footprint 格（Vector2i）；哨兵 Vector2i(-1,-1)
## 表示未指定 → 房主按单位中心格回退旧行为。载荷里编码为 {"col","row"} 字典。
func request_attack_unit(
	attacker_id: String, target_id: String, target_cell := Vector2i(-1, -1)
) -> bool:
	if attacker_id == "" or target_id == "" or attacker_id == target_id:
		return false
	if not _f._can_request(ActionGateRulesScript.CMD_ATTACK):
		return false
	if _f._host:
		var result: Dictionary = _f.director.attack_unit(attacker_id, target_id, target_cell)
		if not bool(result.get("ok", false)):
			return false
		return _after_host_action()
	var payload := {
		"attacker": attacker_id,
		"target": target_id,
	}
	# 未指定时省略字段：兼容旧客户端/旧房主，房主 parse_attack 回退哨兵。
	if target_cell != Vector2i(-1, -1):
		payload["target_cell"] = {"col": int(target_cell.x), "row": int(target_cell.y)}
	return _send_with(_f.COMMAND_ATTACK_UNIT, payload)


## 普通攻击安检墙：房主直接执行并广播；客机只发 attack_wall 命令。
## target_cell = 玩家点的墙格；哨兵回退墙中间格（由房主 core 解析），载荷统一编码 {col,row}。
func request_attack_wall(
	attacker_id: String, wall_id: String, target_cell := Vector2i(-1, -1)
) -> bool:
	if attacker_id == "" or wall_id == "":
		return false
	if not _f._can_request(ActionGateRulesScript.CMD_ATTACK_WALL):
		return false
	if _f._host:
		var result: Dictionary = _f.director.attack_wall(attacker_id, wall_id, target_cell)
		if not bool(result.get("ok", false)):
			return false
		return _after_host_action()
	return _send_with(_f.COMMAND_ATTACK_WALL, {
		"attacker": attacker_id,
		"wall": wall_id,
		"target_cell": {"col": int(target_cell.x), "row": int(target_cell.y)},
	})


## 主动技能（英雄技能 / 普通棋子主动技能如「安检」）：房主直接执行并广播；
## 客机只发 use_ability 命令。target_id 允许为空串（安检等选格技能）；
## target_cell 非哨兵时随载荷带 {"col","row"}（缺省不带，兼容旧客户端 / 英雄技能）。
func request_use_ability(
	caster_id: String, ability_id: String, target_id: String,
	target_cell := Vector2i(-1, -1)
) -> bool:
	if caster_id == "" or ability_id == "":
		return false
	if not _f._can_request(ActionGateRulesScript.CMD_USE_ABILITY):
		return false
	if _f._host:
		var result: Dictionary = _f.director.use_ability(
			caster_id, ability_id, target_id, target_cell
		)
		if not bool(result.get("ok", false)):
			return false
		return _after_host_action()
	var payload := {
		"caster": caster_id,
		"ability": ability_id,
		"target": String(target_id),
	}
	if target_cell != Vector2i(-1, -1):
		payload["target_cell"] = {"col": int(target_cell.x), "row": int(target_cell.y)}
	return _send_with(_f.COMMAND_USE_ABILITY, payload)


## 猴哥筋斗云：房主直接执行并广播；客机只发 use_cloud 命令。
func request_use_cloud(caster_id: String, cell: Vector2i) -> bool:
	if caster_id == "":
		return false
	if not _f._can_request(ActionGateRulesScript.CMD_USE_CLOUD):
		return false
	if _f._host:
		var result: Dictionary = _f.director.use_cloud(caster_id, cell)
		if not bool(result.get("ok", false)):
			return false
		return _after_host_action()
	return _send_with(_f.COMMAND_USE_CLOUD, {
		"caster": caster_id,
		"col": cell.x,
		"row": cell.y,
	})


## 猴哥强化：隐身法不带目标；火眼金睛带 target。
## 房主直接执行并广播；客机只发 use_enhancement 命令。
func request_use_enhancement(
	unit_id: String, enhancement_id: String, target_id := ""
) -> bool:
	if unit_id == "" or enhancement_id == "":
		return false
	if not _f._can_request(ActionGateRulesScript.CMD_USE_ENHANCEMENT):
		return false
	if _f._host:
		var result: Dictionary = _f.director.use_enhancement(
			unit_id, enhancement_id, target_id
		)
		if not bool(result.get("ok", false)):
			return false
		return _after_host_action()
	var payload := {
		"caster": unit_id,
		"enhancement": enhancement_id,
	}
	if target_id != "":
		payload["target"] = target_id
	return _send_with(_f.COMMAND_USE_ENHANCEMENT, payload)


func _encode_place_target(target: Dictionary) -> Dictionary:
	var kind := str(target.get("kind", ""))
	if kind == "bench":
		var index = target.get("index", null)
		# _is_number 是 online_command_parsers.gd 的静态方法；_f 是 OnlineTurnFlow(Control)，
		# 拆分后 flow 上不再有该方法（客机商店→备战席拖拽曾因此报错中断）。
		if not PARSERS._is_number(index):
			return {}
		return {"kind": "bench", "index": int(index)}
	if kind == "board":
		var cell = target.get("cell", null)
		if typeof(cell) != TYPE_VECTOR2I:
			return {}
		return {"kind": "board", "col": int(cell.x), "row": int(cell.y)}
	return {}
