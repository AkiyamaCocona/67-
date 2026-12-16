extends RefCounted

## 联机移动接线：选中棋子、显示可达格、提交移动。
## 由 online_turn_flow.gd 持有；借用它的 move_controller / director / net / hud。

const ActionGateRulesScript = preload("res://core/rules/action_gate_rules.gd")

var _f = null


## flow 是 online_turn_flow.gd 实例；move_controller 仍挂在 flow 上（测试会读它）。
func setup(flow) -> void:
	_f = flow


func select(unit_id: String) -> void:
	if _f._move_controller != null:
		_f._move_controller.select(unit_id)


func commit(cell: Vector2i) -> void:
	if _f._move_controller != null:
		_f._move_controller.commit(cell)


func on_selection_cancelled() -> void:
	_f._clear_selection()


func can_move() -> bool:
	return _f._can_request(ActionGateRulesScript.CMD_MOVE)


func commit_move(unit_id: String, cell: Vector2i) -> bool:
	if _f._host:
		var result: Dictionary = _f.director.move_unit(unit_id, cell)
		if not result.ok:
			return false
		if is_instance_valid(_f._board):
			_f._board.move_unit(unit_id, cell)
			_f._board.sync_ground_treasures(_f.director.state.board.ground_treasures())
		_f._broadcast_snapshot()
		_f._refresh()
		return true

	if not _f._net.send_match_command(_f.COMMAND_MOVE_UNIT, {
		"unit_id": unit_id,
		"to": {"col": cell.x, "row": cell.y},
	}):
		return false
	_f._pending = true
	_f.hud.set_enabled(false)
	_f.hud.set_status("已提交 · 等待房主")
	return true
