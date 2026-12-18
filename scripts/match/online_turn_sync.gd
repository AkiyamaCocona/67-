extends RefCounted

## 联机回合的视图同步：HUD 状态、可行动高亮、单位坐标与结束回合提交。
## 由 online_turn_flow.gd 持有；借用它的 director / net / hud / board。

const ActionGateRulesScript = preload("res://core/rules/action_gate_rules.gd")

var _f = null


## flow 是 online_turn_flow.gd 实例。
func setup(flow) -> void:
	_f = flow


func refresh(announce := true) -> void:
	if _f.director == null or _f.director.state == null:
		return
	var state = _f.director.state
	var over: bool = state.is_match_over()
	var local_turn: bool = not over and state.active_side == _f._local_side

	_f.hud.set_turn(state.active_side, state.round)
	_f.hud.set_enabled(
		not _f._pending
		and ActionGateRulesScript.check(
			state, _f._local_side, ActionGateRulesScript.CMD_END_TURN
		) == ""
	)
	if state.is_pending_merge() and str(state.pending_merge.get("side", "")) == _f._local_side:
		_f.hud.set_status("请 选 择 合 成 棋 子 落 点")
	elif state.is_pending_chest() and state.pending_chest_side() == _f._local_side:
		_f.hud.set_status("请 选 择 宝 箱 奖 励")
	if is_instance_valid(_f._board):
		_f._board.sync_unit_cells(unit_cells(state))
		_f._board.sync_ground_treasures(state.board.ground_treasures())
		_f._board.set_actionable_units(
			_f.director.actionable_unit_ids(), _f.director.highlightable_unit_ids()
		)
	# 房主收到客机命令或本地操作后刷新：按公开护罩状态/事件同步护罩表现
	# （客机走 shield_visual_requested → 同一个控制器；不新增命令/快照字段）。
	var owner = _f.get_parent()
	if owner != null and owner.has_method("_sync_all") \
		and owner.get("_shield_visuals") != null:
		owner._shield_visuals.sync(state)
	# 定身术黄框/朱印不在此处接线：客机镜像的公开 immobilized_turns 由
	# main_state_sync.sync_all() 的 board.sync_units() 驱动；施放/到期动画走
	# immobilize_visual_requested（见 main_signal_wiring.gd 幂等兜底接线）。

	if over:
		_f.hud.show_result(state.winner)
	elif announce and local_turn and not _f._was_local_turn:
		_f.hud.show_banner("你 的 回 合")

	_f._was_local_turn = local_turn


## 供 main 在状态同步后统一刷新“现在能做什么”（A7 总开关）。
func refresh_action_state() -> void:
	if _f.director == null or _f.director.state == null or not is_instance_valid(_f.hud):
		return
	var state = _f.director.state
	_f.hud.set_enabled(
		not _f._pending
		and ActionGateRulesScript.check(
			state, _f._local_side, ActionGateRulesScript.CMD_END_TURN
		) == ""
	)
	if is_instance_valid(_f._board):
		_f._board.set_actionable_units(
			_f.director.actionable_unit_ids(), _f.director.highlightable_unit_ids()
		)


## 供 main 在宝箱飞行动画结束后恢复 HUD。
func refresh_hud() -> void:
	refresh()


func unit_cells(state) -> Dictionary:
	var cells: Dictionary = {}
	for unit in state.get_units():
		if unit != null:
			cells[unit.battle_unit_id] = unit.pos
	return cells


func on_end_turn_pressed() -> void:
	if not _f._can_request(ActionGateRulesScript.CMD_END_TURN):
		return
	_f._clear_selection()

	if _f._host:
		_f.director.end_turn()
		return

	if _f._net.send_match_command(_f.COMMAND_END_TURN):
		_f._pending = true
		_f.hud.set_enabled(false)
		_f.hud.set_status("已提交 · 等待房主")
