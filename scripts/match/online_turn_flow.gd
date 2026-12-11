extends Control

## 联机回合接线：房主执行 MatchFlow / MovementRules / ShopRules / AttackRules，
## 客机只发命令并应用快照。房主广播完整单位 + 玩家公开状态快照。

## 客机收到快照后，请求本地播放一次攻击动画（不参与规则）。
signal attack_visual_requested(
	attacker_id: String,
	target_id: String,
	damage: int,
	ranged: bool
)
## 客机收到新快照时，如果房主发生了三合，请求本地播放一次合成动画。
signal merge_visual_requested(events: Array)
## 客机收到新快照时，如果房主释放了主动技能，请求本地播放一次技能表现。
signal skill_visual_requested(events: Array)
## 客机收到新快照时，如果房主释放了筋斗云，请求本地播放腾云移动。
signal cloud_visual_requested(events: Array)
## 重赛意愿变化，main 用它刷新结算层按钮/状态。
signal rematch_status_changed(status: Dictionary)
## 新局已经开始（房主重建完成 / 客机收到 start），main 隐藏结算层并同步。
signal rematch_started()

const DIRECTOR_SCRIPT := preload("res://scripts/match/match_director.gd")
const HUD_SCRIPT := preload("res://scripts/match/turn_hud.gd")
const MOVE_CONTROLLER_SCRIPT := preload("res://scripts/match/move_controller.gd")
const SNAPSHOT_SCRIPT := preload("res://core/net/match_snapshot.gd")
const REMATCH_STATE_SCRIPT := preload("res://core/net/rematch_state.gd")
const NetUtils := preload("res://autoload/net/net_utils.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")
const TargetingRulesScript := preload("res://core/rules/targeting_rules.gd")
const ActionGateRulesScript := preload("res://core/rules/action_gate_rules.gd")

const RESERVED_WIDTH := 166.0
const COMMAND_END_TURN := "end_turn"
const COMMAND_MOVE_UNIT := "move_unit"
const COMMAND_UPGRADE_SHOP := "upgrade_shop"
const COMMAND_REFRESH_SHOP := "refresh_shop"
const COMMAND_SET_SHOP_LOCK := "set_shop_lock"
const COMMAND_BUY_PIECE := "buy_piece"
const COMMAND_DEPLOY_PIECE := "deploy_piece"
const COMMAND_MOVE_BENCH := "move_bench"
const COMMAND_SWAP_BENCH := "swap_bench"
const COMMAND_SELL_UNIT := "sell_unit"
const COMMAND_SELL_BENCH := "sell_bench"
const COMMAND_ATTACK_UNIT := "attack_unit"
const COMMAND_USE_ABILITY := "use_ability"
const COMMAND_USE_CLOUD := "use_cloud"
const COMMAND_PLACE_MERGED_PIECE := "place_merged_piece"
const COMMAND_OPEN_CHEST := "open_chest"
const COMMAND_CHOOSE_CHEST_REWARD := "choose_chest_reward"
const COMMAND_UNLOCK_BENCH := "unlock_bench_slot"

var director = null
var hud = null
var _board: Control = null
var _net = null
var _host := false
var _local_side := ""
var _was_local_turn := false
var _pending := false
var _move_controller = null
var _rematch = REMATCH_STATE_SCRIPT.new()
var _rematch_starting := false
var _suppress_rematch_visual := false


func setup(board: Control) -> bool:
	_board = board
	_net = get_node_or_null("/root/NetSession")
	if _net == null:
		return false
	_host = bool(_net.is_host())
	_local_side = str(_net.local_side)

	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	if is_instance_valid(_board):
		_board.unit_pressed.connect(_on_unit_pressed)
		_board.move_target_pressed.connect(_on_move_target_pressed)
		_board.selection_cancelled.connect(_on_selection_cancelled)

	director = DIRECTOR_SCRIPT.new()
	director.name = "MatchDirector"
	add_child(director)
	var seed_value := int(_net.match_seed) if _host else 0
	if not director.setup(seed_value, _host):
		director.queue_free()
		director = null
		return false

	_move_controller = MOVE_CONTROLLER_SCRIPT.new()
	_move_controller.setup(
		_board,
		director.state,
		Callable(self, "_can_move"),
		Callable(self, "_commit_move")
	)

	hud = HUD_SCRIPT.new()
	hud.name = "TurnHud"
	add_child(hud)
	hud.set_local_side(_local_side)
	hud.end_turn_pressed.connect(_on_end_turn_pressed)

	_net.rematch_message_received.connect(_on_rematch_message)

	if _host:
		_net.match_command_received.connect(_on_command_received)
		director.turn_started.connect(_on_host_turn_started)
		director.match_ended.connect(_on_host_match_ended)
		_broadcast_snapshot()
	else:
		_net.match_snapshot_received.connect(_on_snapshot_received)
		var cached: Dictionary = _net.last_match_snapshot
		if not cached.is_empty():
			SNAPSHOT_SCRIPT.apply(cached, director.state)

	_refresh(true)
	return true


func layout_for(screen_size: Vector2) -> void:
	if is_instance_valid(hud):
		hud.layout_for(screen_size)


func _refresh(announce := true) -> void:
	if director == null or director.state == null:
		return
	var state = director.state
	var over: bool = state.is_match_over()
	var local_turn: bool = not over and state.active_side == _local_side

	hud.set_turn(state.active_side, state.round)
	hud.set_enabled(
		not _pending
		and ActionGateRulesScript.check(
			state, _local_side, ActionGateRulesScript.CMD_END_TURN
		) == ""
	)
	if state.is_pending_merge() and str(state.pending_merge.get("side", "")) == _local_side:
		hud.set_status("请 选 择 合 成 棋 子 落 点")
	elif state.is_pending_chest() and state.pending_chest_side() == _local_side:
		hud.set_status("请 选 择 宝 箱 奖 励")
	if is_instance_valid(_board):
		_board.sync_unit_cells(_unit_cells(state))
		_board.set_actionable_units(director.actionable_unit_ids())

	if over:
		hud.show_result(state.winner)
	elif announce and local_turn and not _was_local_turn:
		hud.show_banner("你 的 回 合")

	_was_local_turn = local_turn


func _on_end_turn_pressed() -> void:
	if not _can_request(ActionGateRulesScript.CMD_END_TURN):
		return
	_clear_selection()

	if _host:
		director.end_turn()
		return

	if _net.send_match_command(COMMAND_END_TURN):
		_pending = true
		hud.set_enabled(false)
		hud.set_status("已提交 · 等待房主")


## 备战席解锁：房主直接执行并广播；客机只发 unlock_bench_slot 命令。
func request_unlock_bench_slot(index: int) -> bool:
	if index < 0 or not _can_request(ActionGateRulesScript.CMD_UNLOCK_BENCH):
		return false

	if _host:
		var result: Dictionary = director.unlock_bench_slot(index)
		if not bool(result.get("ok", false)):
			return false
		_broadcast_snapshot()
		_refresh()
		return true

	if not _net.send_match_command(COMMAND_UNLOCK_BENCH, {"index": index}):
		return false
	_pending = true
	hud.set_enabled(false)
	hud.set_status("已提交 · 等待房主")
	return true


## 商店升级：房主直接执行并广播；客机只发 upgrade_shop 命令。
func request_upgrade_shop() -> bool:
	if not _can_request(ActionGateRulesScript.CMD_UPGRADE):
		return false

	if _host:
		var result: Dictionary = director.upgrade_shop()
		if not result.ok:
			return false
		_broadcast_snapshot()
		_refresh()
		return true

	if not _net.send_match_command(COMMAND_UPGRADE_SHOP):
		return false
	_pending = true
	hud.set_enabled(false)
	hud.set_status("已提交 · 等待房主")
	return true


## 商店手动刷新：房主直接执行并广播；客机只发 refresh_shop 命令。
func request_refresh_shop() -> bool:
	if not _can_request(ActionGateRulesScript.CMD_REFRESH):
		return false

	if _host:
		var result: Dictionary = director.refresh_shop()
		if not result.ok:
			return false
		_broadcast_snapshot()
		_refresh()
		return true

	if not _net.send_match_command(COMMAND_REFRESH_SHOP):
		return false
	_pending = true
	hud.set_enabled(false)
	hud.set_status("已提交 · 等待房主")
	return true


## 整店锁定：房主直接执行并广播；客机只发 set_shop_lock 命令。
func request_set_shop_lock(locked: bool) -> bool:
	if not _can_request(ActionGateRulesScript.CMD_LOCK):
		return false
	var state = director.state

	if _host:
		var result: Dictionary = director.set_shop_lock(state.active_side, locked)
		if not result.ok:
			return false
		_broadcast_snapshot()
		_refresh()
		return true

	if not _net.send_match_command(COMMAND_SET_SHOP_LOCK, {"locked": locked}):
		return false
	_pending = true
	hud.set_enabled(false)
	hud.set_status("已提交 · 等待房主")
	return true


## 购买并放置：房主直接执行并广播；客机只发 buy_piece 命令。
## target = {"kind":"board","cell":Vector2i} 或 {"kind":"bench","index":int}
func request_buy_piece(slot_index: int, target: Dictionary) -> bool:
	if not _can_request(ActionGateRulesScript.CMD_BUY):
		return false

	if _host:
		var result: Dictionary = director.buy_piece(slot_index, target)
		if not result.ok:
			return false
		_broadcast_snapshot()
		_refresh()
		return true

	var payload := _encode_place_target(target)
	if payload.is_empty():
		return false
	payload["slot"] = slot_index
	if not _net.send_match_command(COMMAND_BUY_PIECE, payload):
		return false
	_pending = true
	hud.set_enabled(false)
	hud.set_status("已提交 · 等待房主")
	return true


## 备战席 → 友方区域：房主直接执行并广播；客机只发 deploy_piece 命令。
func request_deploy_piece(bench_index: int, cell: Vector2i) -> bool:
	if not _can_request(ActionGateRulesScript.CMD_DEPLOY):
		return false

	if _host:
		var result: Dictionary = director.deploy_from_bench(bench_index, cell)
		if not result.ok:
			return false
		_broadcast_snapshot()
		_refresh()
		return true

	if not _net.send_match_command(COMMAND_DEPLOY_PIECE, {
		"bench": bench_index,
		"col": cell.x,
		"row": cell.y,
	}):
		return false
	_pending = true
	hud.set_enabled(false)
	hud.set_status("已提交 · 等待房主")
	return true


## 备战席内部移动（棋子/宝箱 → 空格）：房主直接执行并广播；客机只发 move_bench。
func request_move_bench(from_index: int, to_index: int) -> bool:
	if from_index < 0 or to_index < 0 or from_index == to_index:
		return false
	if not _can_request(ActionGateRulesScript.CMD_MOVE_BENCH):
		return false

	if _host:
		var result: Dictionary = director.move_bench(from_index, to_index)
		if not bool(result.get("ok", false)):
			return false
		_broadcast_snapshot()
		_refresh()
		return true

	if not _net.send_match_command(COMMAND_MOVE_BENCH, {
		"from": from_index,
		"to": to_index,
	}):
		return false
	_pending = true
	hud.set_enabled(false)
	hud.set_status("已提交 · 等待房主")
	return true


## 备战席内交换（两个占用物互换）：房主直接执行并广播；客机只发 swap_bench。
func request_swap_bench(from_index: int, to_index: int) -> bool:
	if from_index < 0 or to_index < 0 or from_index == to_index:
		return false
	if not _can_request(ActionGateRulesScript.CMD_SWAP_BENCH):
		return false

	if _host:
		var result: Dictionary = director.swap_bench(from_index, to_index)
		if not bool(result.get("ok", false)):
			return false
		_broadcast_snapshot()
		_refresh()
		return true

	if not _net.send_match_command(COMMAND_SWAP_BENCH, {
		"from": from_index,
		"to": to_index,
	}):
		return false
	_pending = true
	hud.set_enabled(false)
	hud.set_status("已提交 · 等待房主")
	return true


## 出售棋盘上的己方普通棋子：房主直接执行并广播；客机只发 sell_unit 命令。
func request_sell_unit(unit_id: String) -> bool:
	if unit_id == "" or not _can_request(ActionGateRulesScript.CMD_SELL_UNIT):
		return false

	if _host:
		var result: Dictionary = director.sell_unit(unit_id)
		if not bool(result.get("ok", false)):
			return false
		_broadcast_snapshot()
		_refresh()
		return true

	if not _net.send_match_command(COMMAND_SELL_UNIT, {"unit_id": unit_id}):
		return false
	_pending = true
	hud.set_enabled(false)
	hud.set_status("已提交 · 等待房主")
	return true


## 出售备战席上的己方普通棋子：房主直接执行并广播；客机只发 sell_bench 命令。
func request_sell_bench(bench_index: int) -> bool:
	if bench_index < 0 or not _can_request(ActionGateRulesScript.CMD_SELL_BENCH):
		return false

	if _host:
		var result: Dictionary = director.sell_bench(bench_index)
		if not bool(result.get("ok", false)):
			return false
		_broadcast_snapshot()
		_refresh()
		return true

	if not _net.send_match_command(COMMAND_SELL_BENCH, {"index": bench_index}):
		return false
	_pending = true
	hud.set_enabled(false)
	hud.set_status("已提交 · 等待房主")
	return true


## 三合一待放置：当前行动方选择一个己方两行空格。
func request_place_merged_piece(cell: Vector2i) -> bool:
	if not _can_request(ActionGateRulesScript.CMD_PLACE_MERGED):
		return false
	if _host:
		var result: Dictionary = director.place_merged_piece(_local_side, cell)
		if not bool(result.get("ok", false)):
			return false
		_broadcast_snapshot()
		_refresh()
		return true

	if not _net.send_match_command(COMMAND_PLACE_MERGED_PIECE, {
		"col": int(cell.x),
		"row": int(cell.y),
	}):
		return false
	_pending = true
	hud.set_enabled(false)
	hud.set_status("已提交 · 等待房主")
	return true


## 打开宝箱：房主生成候选并占池；客机只发 open_chest 命令。
## 已处于强制选择时，再次打开同一宝箱只走本地浮层，不重复占池。
func request_open_chest(index: int) -> bool:
	if index < 0 or not _can_request(ActionGateRulesScript.CMD_OPEN_CHEST, index):
		return false
	var state = director.state
	# 已处于强制选择时，再次打开同一宝箱只走本地浮层，不重复占池、不发命令。
	if state.is_pending_chest():
		return true

	if _host:
		var result: Dictionary = director.open_chest(index)
		if not bool(result.get("ok", false)):
			return false
		_broadcast_snapshot()
		_refresh()
		return true

	if not _net.send_match_command(COMMAND_OPEN_CHEST, {"index": index}):
		return false
	_pending = true
	hud.set_enabled(false)
	hud.set_status("已提交 · 等待房主")
	return true


## 从宝箱候选里选一张：房主执行并广播；客机只发 choose_chest_reward 命令。
func request_choose_chest_reward(index: int, choice_index: int) -> bool:
	if index < 0 or choice_index < 0 \
		or not _can_request(ActionGateRulesScript.CMD_CHOOSE_CHEST, index):
		return false

	if _host:
		var result: Dictionary = director.choose_chest_reward(index, choice_index)
		if not bool(result.get("ok", false)):
			return false
		_broadcast_snapshot()
		_refresh()
		return true

	if _pending or not _net.send_match_command(COMMAND_CHOOSE_CHEST_REWARD, {
		"index": index,
		"choice": choice_index,
	}):
		return false
	_pending = true
	hud.set_enabled(false)
	hud.set_status("已提交 · 等待房主")
	return true


## 任意单位攻击：房主直接执行并广播；客机只发 attack_unit 命令。
func request_attack_unit(attacker_id: String, target_id: String) -> bool:
	if attacker_id == "" or target_id == "" or attacker_id == target_id:
		return false
	if not _can_request(ActionGateRulesScript.CMD_ATTACK):
		return false

	if _host:
		var result: Dictionary = director.attack_unit(attacker_id, target_id)
		if not bool(result.get("ok", false)):
			return false
		_broadcast_snapshot()
		_refresh()
		return true

	if not _net.send_match_command(COMMAND_ATTACK_UNIT, {
		"attacker": attacker_id,
		"target": target_id,
	}):
		return false
	_pending = true
	hud.set_enabled(false)
	hud.set_status("已提交 · 等待房主")
	return true


## 英雄主动技能：房主直接执行并广播；客机只发 use_ability 命令。
func request_use_ability(caster_id: String, ability_id: String, target_id: String) -> bool:
	if caster_id == "" or ability_id == "" or target_id == "":
		return false
	if not _can_request(ActionGateRulesScript.CMD_USE_ABILITY):
		return false

	if _host:
		var result: Dictionary = director.use_ability(caster_id, ability_id, target_id)
		if not bool(result.get("ok", false)):
			return false
		_broadcast_snapshot()
		_refresh()
		return true

	if not _net.send_match_command(COMMAND_USE_ABILITY, {
		"caster": caster_id,
		"ability": ability_id,
		"target": target_id,
	}):
		return false
	_pending = true
	hud.set_enabled(false)
	hud.set_status("已提交 · 等待房主")
	return true


## 猴哥筋斗云：房主直接执行并广播；客机只发 use_cloud 命令。
func request_use_cloud(caster_id: String, cell: Vector2i) -> bool:
	if caster_id == "":
		return false
	if not _can_request(ActionGateRulesScript.CMD_USE_CLOUD):
		return false

	if _host:
		var result: Dictionary = director.use_cloud(caster_id, cell)
		if not bool(result.get("ok", false)):
			return false
		_broadcast_snapshot()
		_refresh()
		return true

	if not _net.send_match_command(COMMAND_USE_CLOUD, {
		"caster": caster_id,
		"col": cell.x,
		"row": cell.y,
	}):
		return false
	_pending = true
	hud.set_enabled(false)
	hud.set_status("已提交 · 等待房主")
	return true


func _encode_place_target(target: Dictionary) -> Dictionary:
	var kind := str(target.get("kind", ""))
	if kind == "bench":
		var index = target.get("index", null)
		if not _is_number(index):
			return {}
		return {"kind": "bench", "index": int(index)}
	if kind == "board":
		var cell = target.get("cell", null)
		if typeof(cell) != TYPE_VECTOR2I:
			return {}
		return {"kind": "board", "col": int(cell.x), "row": int(cell.y)}
	return {}


# ---------------------------------------------------------------------------
# Generic movement
# ---------------------------------------------------------------------------

func _on_unit_pressed(unit_id: String) -> void:
	if _move_controller != null:
		_move_controller.select(unit_id)


func _on_move_target_pressed(cell: Vector2i) -> void:
	if _move_controller != null:
		_move_controller.commit(cell)


func _on_selection_cancelled() -> void:
	_clear_selection()


func _can_move() -> bool:
	return _can_request(ActionGateRulesScript.CMD_MOVE)


func _commit_move(unit_id: String, cell: Vector2i) -> bool:
	if _host:
		var result: Dictionary = director.move_unit(unit_id, cell)
		if not result.ok:
			return false
		if is_instance_valid(_board):
			_board.move_unit(unit_id, cell)
		_broadcast_snapshot()
		_refresh()
		return true

	if not _net.send_match_command(COMMAND_MOVE_UNIT, {
		"unit_id": unit_id,
		"to": {"col": cell.x, "row": cell.y},
	}):
		return false
	_pending = true
	hud.set_enabled(false)
	hud.set_status("已提交 · 等待房主")
	return true


func _clear_selection() -> void:
	if _move_controller != null:
		_move_controller.clear()
	elif is_instance_valid(_board):
		_board.clear_move_targets()


func clear_selection() -> void:
	_clear_selection()


func is_pending() -> bool:
	return _pending


## 统一入口检查：连接状态 + 操作守卫矩阵（回合/阶段/pending/命令级例外）。
## 只做提前拦截；房主执行时仍由 MatchDirector 最终校验。
func _can_request(command: String, arg := -1) -> bool:
	if _pending or director == null or director.state == null:
		return false
	return ActionGateRulesScript.check(director.state, _local_side, command, arg) == ""


## 供 main 在宝箱飞行动画结束后恢复 HUD。
func refresh_hud() -> void:
	_refresh()


func _unit_cells(state) -> Dictionary:
	var cells: Dictionary = {}
	for unit in state.get_units():
		if unit != null:
			cells[unit.battle_unit_id] = unit.pos
	return cells


# ---------------------------------------------------------------------------
# Rematch / return
# ---------------------------------------------------------------------------

func request_rematch() -> bool:
	if not _can_request(ActionGateRulesScript.CMD_REMATCH):
		return false
	if _rematch.local_want:
		return false

	_rematch.request_local()
	if _host:
		_emit_rematch_status()
		_net.send_rematch_status(_rematch.local_want, _rematch.remote_want)
		_maybe_start_rematch()
		return true

	if not _net.send_rematch_request():
		_rematch.reset()
		_emit_rematch_status()
		return false
	_emit_rematch_status()
	return true


func _on_rematch_message(body: Dictionary) -> void:
	if _net == null or director == null or director.state == null:
		return
	var action := str(body.get("action", ""))
	if _host:
		if action != "request":
			return
		if not director.state.is_match_over():
			return
		if _rematch.remote_want:
			return
		_rematch.set_remote(true)
		_emit_rematch_status()
		_net.send_rematch_status(_rematch.local_want, _rematch.remote_want)
		_maybe_start_rematch()
		return

	if action == "status":
		_rematch.set_remote(bool(body.get("host_want", false)))
		_emit_rematch_status()
	elif action == "start":
		_on_client_rematch_start(int(body.get("seed", 0)))


func _emit_rematch_status() -> void:
	rematch_status_changed.emit({
		"local_want": _rematch.local_want,
		"remote_want": _rematch.remote_want,
		"both_ready": _rematch.both_ready(),
	})


func _maybe_start_rematch() -> void:
	if not _host or _rematch_starting:
		return
	if not _rematch.both_ready():
		return
	if director == null or director.state == null or not director.state.is_match_over():
		return

	_rematch_starting = true
	var seed_value := NetUtils.new_seed()
	if not director.restart(seed_value):
		_rematch_starting = false
		_rematch.reset()
		_emit_rematch_status()
		_net.send_rematch_status(false, false)
		rematch_status_changed.emit({"error": "重赛失败"})
		return

	if _move_controller != null:
		_move_controller.bind_state(director.state)
	_pending = false
	_was_local_turn = false
	_clear_selection()
	_rematch.reset()
	_net.prepare_rematch(seed_value)
	_net.send_rematch_start(seed_value)
	_broadcast_snapshot()
	_refresh(true)
	_rematch_starting = false
	rematch_started.emit()


func _on_client_rematch_start(seed_value: int) -> void:
	if seed_value == 0:
		return
	_net.prepare_rematch(seed_value)
	_rematch.reset()
	_pending = false
	_was_local_turn = false
	_suppress_rematch_visual = true
	_clear_selection()
	if is_instance_valid(_board):
		_board.clear_move_targets()
	rematch_started.emit()


# ---------------------------------------------------------------------------
# Host: client commands
# ---------------------------------------------------------------------------

## 供 main 在状态同步后统一刷新“现在能做什么”（A7 总开关）。
func refresh_action_state() -> void:
	if director == null or director.state == null or not is_instance_valid(hud):
		return
	var state = director.state
	hud.set_enabled(
		not _pending
		and ActionGateRulesScript.check(
			state, _local_side, ActionGateRulesScript.CMD_END_TURN
		) == ""
	)
	if is_instance_valid(_board):
		_board.set_actionable_units(director.actionable_unit_ids())


## 房主：客机命令。任何非法/过期命令都用最新快照把客机拉回权威状态。
func _on_command_received(side: String, command: String, payload: Dictionary) -> void:
	if not _host or director == null or director.state == null:
		return
	var state = director.state
	if side != state.active_side or state.is_match_over():
		_resync_client()
		return

	if state.is_pending_merge():
		if command != COMMAND_PLACE_MERGED_PIECE or side != state.pending_merge_side():
			_resync_client()
			return
		var place_payload: Dictionary = _parse_place_merged_payload(payload)
		if place_payload.is_empty():
			_resync_client()
			return
		var place_result: Dictionary = director.place_merged_piece(side, place_payload["cell"])
		if not bool(place_result.get("ok", false)):
			_resync_client()
			return
		_clear_selection()
		_broadcast_snapshot()
		_refresh()
		return

	# 宝箱强制选择期间：只接受“选奖励”；重新打开同一宝箱只回快照。
	if state.is_pending_chest():
		if command == COMMAND_CHOOSE_CHEST_REWARD:
			var chest_pick: Dictionary = _parse_choose_chest_payload(payload)
			if chest_pick.is_empty() \
				or state.pending_chest_side() != side \
				or int(chest_pick["index"]) != state.pending_chest_index():
				_resync_client()
				return
			var chest_result: Dictionary = director.choose_chest_reward(
				int(chest_pick["index"]), int(chest_pick["choice"])
			)
			if not bool(chest_result.get("ok", false)):
				_resync_client()
				return
			_clear_selection()
			_broadcast_snapshot()
			_refresh()
			return
		if command == COMMAND_OPEN_CHEST:
			var reopen: Dictionary = _parse_open_chest_payload(payload)
			if not reopen.is_empty() and int(reopen["index"]) == state.pending_chest_index():
				_broadcast_snapshot()
				_refresh()
				return
		_resync_client()
		return

	if command == COMMAND_END_TURN:
		director.end_turn()
		return

	if command == COMMAND_OPEN_CHEST:
		var open_payload: Dictionary = _parse_open_chest_payload(payload)
		if open_payload.is_empty():
			_resync_client()
			return
		var open_result: Dictionary = director.open_chest(int(open_payload["index"]))
		if not bool(open_result.get("ok", false)):
			_resync_client()
			return
		_clear_selection()
		_broadcast_snapshot()
		_refresh()
		return

	if command == COMMAND_CHOOSE_CHEST_REWARD:
		# 没有 pending_chest 时选奖励一律拒绝。
		_resync_client()
		return

	if command == COMMAND_MOVE_UNIT:
		var parsed: Dictionary = _parse_move_payload(payload)
		if parsed.is_empty():
			_resync_client()
			return
		var result: Dictionary = director.move_unit(str(parsed["unit_id"]), parsed["cell"])
		if not result.ok:
			_resync_client()
			return
		_clear_selection()
		_broadcast_snapshot()
		_refresh()
		return

	if command == COMMAND_UNLOCK_BENCH:
		var bench_payload: Dictionary = _parse_unlock_bench_payload(payload)
		if bench_payload.is_empty():
			_resync_client()
			return
		var bench_result: Dictionary = director.unlock_bench_slot(int(bench_payload["index"]))
		if not bool(bench_result.get("ok", false)):
			_resync_client()
			return
		_broadcast_snapshot()
		_refresh()
		return

	if command == COMMAND_UPGRADE_SHOP:
		var upgrade_result: Dictionary = director.upgrade_shop()
		if not upgrade_result.ok:
			_resync_client()
			return
		_broadcast_snapshot()
		_refresh()
		return

	if command == COMMAND_REFRESH_SHOP:
		var refresh_result: Dictionary = director.refresh_shop()
		if not refresh_result.ok:
			_resync_client()
			return
		_broadcast_snapshot()
		_refresh()
		return

	if command == COMMAND_SET_SHOP_LOCK:
		var locked_value = payload.get("locked", null)
		if typeof(locked_value) != TYPE_BOOL:
			_resync_client()
			return
		var lock_result: Dictionary = director.set_shop_lock(side, bool(locked_value))
		if not lock_result.ok:
			_resync_client()
			return
		_broadcast_snapshot()
		_refresh()
		return

	if command == COMMAND_BUY_PIECE:
		var buy_payload: Dictionary = _parse_buy_payload(payload)
		if buy_payload.is_empty():
			_resync_client()
			return
		var buy_result: Dictionary = director.buy_piece(
			int(buy_payload["slot"]), buy_payload["target"]
		)
		if not buy_result.ok:
			_resync_client()
			return
		_clear_selection()
		_broadcast_snapshot()
		_refresh()
		return

	if command == COMMAND_DEPLOY_PIECE:
		var deploy_payload: Dictionary = _parse_deploy_payload(payload)
		if deploy_payload.is_empty():
			_resync_client()
			return
		var deploy_result: Dictionary = director.deploy_from_bench(
			int(deploy_payload["bench"]), deploy_payload["cell"]
		)
		if not deploy_result.ok:
			_resync_client()
			return
		_clear_selection()
		_broadcast_snapshot()
		_refresh()
		return

	if command == COMMAND_MOVE_BENCH:
		var bench_move_payload: Dictionary = _parse_move_bench_payload(payload)
		if bench_move_payload.is_empty():
			_resync_client()
			return
		var bench_move_result: Dictionary = director.move_bench(
			int(bench_move_payload["from"]), int(bench_move_payload["to"])
		)
		if not bool(bench_move_result.get("ok", false)):
			_resync_client()
			return
		_clear_selection()
		_broadcast_snapshot()
		_refresh()
		return

	if command == COMMAND_SWAP_BENCH:
		var bench_swap_payload: Dictionary = _parse_move_bench_payload(payload)
		if bench_swap_payload.is_empty():
			_resync_client()
			return
		var bench_swap_result: Dictionary = director.swap_bench(
			int(bench_swap_payload["from"]), int(bench_swap_payload["to"])
		)
		if not bool(bench_swap_result.get("ok", false)):
			_resync_client()
			return
		_clear_selection()
		_broadcast_snapshot()
		_refresh()
		return

	if command == COMMAND_SELL_UNIT:
		var sell_payload: Dictionary = _parse_sell_unit_payload(payload)
		if sell_payload.is_empty():
			_resync_client()
			return
		var sell_result: Dictionary = director.sell_unit(str(sell_payload["unit_id"]))
		if not bool(sell_result.get("ok", false)):
			_resync_client()
			return
		_clear_selection()
		_broadcast_snapshot()
		_refresh()
		return

	if command == COMMAND_SELL_BENCH:
		var sell_bench_payload: Dictionary = _parse_sell_bench_payload(payload)
		if sell_bench_payload.is_empty():
			_resync_client()
			return
		var sell_bench_result: Dictionary = director.sell_bench(int(sell_bench_payload["index"]))
		if not bool(sell_bench_result.get("ok", false)):
			_resync_client()
			return
		_clear_selection()
		_broadcast_snapshot()
		_refresh()
		return

	if command == COMMAND_USE_ABILITY:
		var ability_payload: Dictionary = _parse_ability_payload(payload)
		if ability_payload.is_empty():
			_resync_client()
			return
		var ability_result: Dictionary = director.use_ability(
			str(ability_payload["caster"]),
			str(ability_payload["ability"]),
			str(ability_payload["target"])
		)
		if not bool(ability_result.get("ok", false)):
			_resync_client()
			return
		_clear_selection()
		_broadcast_snapshot()
		_refresh()
		return

	if command == COMMAND_USE_CLOUD:
		var cloud_payload: Dictionary = _parse_cloud_payload(payload)
		if cloud_payload.is_empty():
			_resync_client()
			return
		var cloud_result: Dictionary = director.use_cloud(
			str(cloud_payload["caster"]), cloud_payload["cell"]
		)
		if not bool(cloud_result.get("ok", false)):
			_resync_client()
			return
		_clear_selection()
		_broadcast_snapshot()
		_refresh()
		return

	if command == COMMAND_ATTACK_UNIT:
		var attack_payload: Dictionary = _parse_attack_payload(payload)
		if attack_payload.is_empty():
			_resync_client()
			return
		var attack_result: Dictionary = director.attack_unit(
			str(attack_payload["attacker"]), str(attack_payload["target"])
		)
		if not bool(attack_result.get("ok", false)):
			_resync_client()
			return
		_clear_selection()
		_broadcast_snapshot()
		_refresh()
		return

	_resync_client()


func _parse_buy_payload(payload: Dictionary) -> Dictionary:
	var slot = payload.get("slot", null)
	if not _is_number(slot):
		return {}
	var kind := str(payload.get("kind", ""))
	if kind == "bench":
		var bench_index = payload.get("index", null)
		if not _is_number(bench_index):
			return {}
		return {
			"slot": int(slot),
			"target": {"kind": "bench", "index": int(bench_index)},
		}
	if kind == "board":
		var col = payload.get("col", null)
		var row = payload.get("row", null)
		if not _is_number(col) or not _is_number(row):
			return {}
		return {
			"slot": int(slot),
			"target": {"kind": "board", "cell": Vector2i(int(col), int(row))},
		}
	return {}


func _parse_deploy_payload(payload: Dictionary) -> Dictionary:
	var bench_index = payload.get("bench", null)
	var col = payload.get("col", null)
	var row = payload.get("row", null)
	if not _is_number(bench_index) or not _is_number(col) or not _is_number(row):
		return {}
	return {
		"bench": int(bench_index),
		"cell": Vector2i(int(col), int(row)),
	}


func _parse_cloud_payload(payload: Dictionary) -> Dictionary:
	var caster := str(payload.get("caster", ""))
	var col = payload.get("col", null)
	var row = payload.get("row", null)
	if caster == "" or not _is_number(col) or not _is_number(row):
		return {}
	return {
		"caster": caster,
		"cell": Vector2i(int(col), int(row)),
	}


func _parse_move_bench_payload(payload: Dictionary) -> Dictionary:
	var from_value = payload.get("from", null)
	var to_value = payload.get("to", null)
	if not _is_number(from_value) or not _is_number(to_value):
		return {}
	var from_index := int(from_value)
	var to_index := int(to_value)
	if from_index < 0 or from_index >= 8 or to_index < 0 or to_index >= 8:
		return {}
	if from_index == to_index:
		return {}
	return {"from": from_index, "to": to_index}


func _parse_unlock_bench_payload(payload: Dictionary) -> Dictionary:
	var index = payload.get("index", null)
	if not _is_number(index) or int(index) < 0 or int(index) >= 8:
		return {}
	return {"index": int(index)}


func _parse_open_chest_payload(payload: Dictionary) -> Dictionary:
	var index = payload.get("index", null)
	if not _is_number(index) or int(index) < 0:
		return {}
	return {"index": int(index)}


func _parse_choose_chest_payload(payload: Dictionary) -> Dictionary:
	var index = payload.get("index", null)
	var choice = payload.get("choice", null)
	if not _is_number(index) or int(index) < 0:
		return {}
	if not _is_number(choice) or int(choice) < 0:
		return {}
	return {"index": int(index), "choice": int(choice)}


func _parse_place_merged_payload(payload: Dictionary) -> Dictionary:
	var col = payload.get("col", null)
	var row = payload.get("row", null)
	if not _is_number(col) or not _is_number(row):
		return {}
	return {"cell": Vector2i(int(col), int(row))}


func _parse_sell_unit_payload(payload: Dictionary) -> Dictionary:
	var unit_id := str(payload.get("unit_id", ""))
	if unit_id == "":
		return {}
	return {"unit_id": unit_id}


func _parse_sell_bench_payload(payload: Dictionary) -> Dictionary:
	var index = payload.get("index", null)
	if not _is_number(index) or int(index) < 0:
		return {}
	return {"index": int(index)}


func _parse_attack_payload(payload: Dictionary) -> Dictionary:
	var attacker_id := str(payload.get("attacker", ""))
	var target_id := str(payload.get("target", ""))
	if attacker_id == "" or target_id == "" or attacker_id == target_id:
		return {}
	return {"attacker": attacker_id, "target": target_id}


func _parse_ability_payload(payload: Dictionary) -> Dictionary:
	var caster_id := str(payload.get("caster", ""))
	var ability_id := str(payload.get("ability", ""))
	var target_id := str(payload.get("target", ""))
	if caster_id == "" or ability_id == "" or target_id == "" or caster_id == target_id:
		return {}
	return {"caster": caster_id, "ability": ability_id, "target": target_id}


func _parse_move_payload(payload: Dictionary) -> Dictionary:
	var unit_id := str(payload.get("unit_id", ""))
	var to = payload.get("to", null)
	if unit_id == "" or typeof(to) != TYPE_DICTIONARY:
		return {}
	var col = to.get("col", null)
	var row = to.get("row", null)
	if not _is_number(col) or not _is_number(row):
		return {}
	return {
		"unit_id": unit_id,
		"cell": Vector2i(int(col), int(row)),
	}


func _resync_client() -> void:
	if _net != null and director != null and director.state != null:
		_broadcast_snapshot()


## 房主：每次换方/结束都广播快照。
func _on_host_turn_started(_side: String, _round: int) -> void:
	_clear_selection()
	_broadcast_snapshot()
	_refresh()


func _on_host_match_ended(_winner: String) -> void:
	_clear_selection()
	_broadcast_snapshot()
	_refresh()


## 房主按接收方裁剪私有商店格；客机只拿自己的 5 格。
func _broadcast_snapshot() -> void:
	if not _host or _net == null or director == null or director.state == null:
		return
	var viewer := str(_net.remote_side)
	if viewer == "":
		# 阵营未知时不发货位，避免把双方商店泄露给客机。
		_net.broadcast_match_snapshot(SNAPSHOT_SCRIPT.capture(director.state, "__none__"))
		return
	_net.send_match_snapshot_to(viewer, SNAPSHOT_SCRIPT.capture(director.state, viewer))


## 客机：应用房主快照。
func _on_snapshot_received(snapshot: Dictionary) -> void:
	if _host or director == null or director.state == null:
		return

	# 快照前保存全部单位引用与 acted 标记；死亡单位会在 apply 时被移除，
	# 但仍可用这些引用反推它被谁攻击、伤害是多少。
	var units_before: Dictionary = {}
	var acted_before: Dictionary = {}
	for unit in director.state.get_units():
		if unit == null:
			continue
		units_before[unit.battle_unit_id] = {
			"side": str(unit.side),
			"is_hero": bool(unit.is_hero),
			"pos": unit.pos,
			"hp": int(unit.hp),
		}
		acted_before[unit.battle_unit_id] = bool(unit.has_acted_this_turn)

	var merge_seq_before := int(director.state.merge_seq)
	var ability_seq_before := int(director.state.ability_seq)
	var cloud_seq_before := int(director.state.cloud_seq)
	if not SNAPSHOT_SCRIPT.apply(snapshot, director.state):
		return
	_pending = false
	_clear_selection()

	var suppress_visual := _suppress_rematch_visual
	_suppress_rematch_visual = false
	if not suppress_visual \
		and int(director.state.merge_seq) > merge_seq_before \
		and not director.state.merge_events.is_empty():
		merge_visual_requested.emit(director.state.merge_events.duplicate(true))

	# 技能事件优先：技能也消耗行动并扣 HP，不能让攻击反推把它误判成普攻。
	var ability_played := false
	if not suppress_visual \
		and int(director.state.ability_seq) > ability_seq_before \
		and not director.state.ability_events.is_empty():
		ability_played = true
		skill_visual_requested.emit(director.state.ability_events.duplicate(true))

	if not suppress_visual \
		and int(director.state.cloud_seq) > cloud_seq_before \
		and not director.state.cloud_events.is_empty():
		cloud_visual_requested.emit(director.state.cloud_events.duplicate(true))

	# 先反推并播放攻击动画，再 _refresh()；否则死亡普通棋子的视图会先被移除，
	# 弹道/伤害数字就找不到命中位置。
	if not suppress_visual and not ability_played:
		var inferred := _infer_attack_visual(director.state, units_before, acted_before)
		if not inferred.is_empty():
			attack_visual_requested.emit(
				str(inferred.get("attacker", "")),
				str(inferred.get("target", "")),
				int(inferred.get("damage", 0)),
				bool(inferred.get("ranged", false))
			)
	_refresh()


func _infer_attack_visual(state, units_before: Dictionary, acted_before: Dictionary) -> Dictionary:
	for attacker in state.get_units():
		if attacker == null or not attacker.has_acted_this_turn:
			continue
		var attacker_id := str(attacker.battle_unit_id)
		if bool(acted_before.get(attacker_id, false)):
			continue
		for target_id in units_before:
			var target_info: Dictionary = units_before[target_id]
			if str(target_info.get("side", "")) == attacker.side:
				continue
			var after = state.find_unit(str(target_id))
			var before_hp := int(target_info.get("hp", 0))
			var after_hp := int(after.hp) if after != null else 0
			if after != null and after_hp >= before_hp:
				continue
			var target_pos: Vector2i = target_info.get("pos", Vector2i.ZERO)
			if not TargetingRulesScript.is_in_attack_range_to_cell(attacker, target_pos):
				continue
			var damage := maxi(0, before_hp - maxi(0, after_hp))
			if damage <= 0:
				continue
			return {
				"attacker": attacker_id,
				"target": str(target_id),
				"damage": damage,
				"ranged": attacker.rng > 1,
			}
	return {}


func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT
