extends RefCounted

## 操作守卫与界面杂项：能否放置/出售、HUD 与宝箱浮层查询、铲子显隐、
## 令牌尺寸、清选择、错误码文案与 toast。由 main.gd 持有，只读状态。

const DeploymentRulesScript := preload("res://core/rules/deployment_rules.gd")
const MergeRulesScript := preload("res://core/rules/merge_rules.gd")

var _m = null


## main 是 main.gd 实例。
func setup(main) -> void:
	_m = main


func can_place_now() -> bool:
	var state = _m._current_match_state()
	if state == null:
		return false
	if _m._settings.is_open():
		return false
	# 战斗表现期间全锁：队列播完（或超时/清空）后自动恢复。
	if _m._combat_visuals != null and _m._combat_visuals.is_busy():
		return false
	if is_instance_valid(_m._bench_swap_animation) and _m._bench_swap_animation.is_playing():
		return false
	var side = _m._display_side()
	if _m.ActionGateRulesScript.check(
		state, side, _m.ActionGateRulesScript.CMD_INTERACT
	) != "":
		return false
	if _m._chest_flight_active:
		return false
	if _m._online:
		if is_instance_valid(_m._online_turn_flow) and _m._online_turn_flow.is_pending():
			return false
	return true


func can_sell_now() -> bool:
	if _m._settings.is_open():
		return false
	if sell_shovel_blocked():
		return false
	return can_place_now()


func chest_overlay_is_showing() -> bool:
	return is_instance_valid(_m._chest_reward) and _m._chest_reward.is_showing()


func current_hud():
	if is_instance_valid(_m._local_turn_flow):
		return _m._local_turn_flow.hud
	if is_instance_valid(_m._online_turn_flow):
		return _m._online_turn_flow.hud
	return null


func sell_shovel_blocked() -> bool:
	if chest_overlay_is_showing():
		return true
	var state = _m._current_match_state()
	return state != null and state.is_pending_chest()


func sync_sell_shovel() -> void:
	if not is_instance_valid(_m._sell_shovel):
		return
	var blocked := sell_shovel_blocked()
	_m._sell_shovel.set_overlay_hidden(blocked)
	_m._sell_shovel.set_enabled(not blocked and can_sell_now())


func piece_token_size() -> float:
	if not is_instance_valid(_m._board):
		return 72.0
	var metrics: Dictionary = _m.BOARD_SCRIPT.tile_metrics(_m._style_index, _m._board.size.x)
	return maxf(28.0, float(metrics.get("tile_size", 72.0)))


func clear_board_selection() -> void:
	if is_instance_valid(_m._local_turn_flow):
		_m._local_turn_flow.clear_selection()
	elif is_instance_valid(_m._online_turn_flow):
		_m._online_turn_flow.clear_selection()


func error_text(code: String) -> String:
	match code:
		DeploymentRulesScript.ERR_NOT_ENOUGH_GOLD:
			return "金 币 不 足"
		DeploymentRulesScript.ERR_BENCH_FULL, DeploymentRulesScript.ERR_OCCUPIED:
			return "该 位 置 已 被 占 用"
		DeploymentRulesScript.ERR_BOARD_CAP:
			return "棋 盘 上 限 已 满"
		DeploymentRulesScript.ERR_BENCH_LOCKED:
			return "该 备 战 格 尚 未 解 锁"
		DeploymentRulesScript.ERR_PHASE, DeploymentRulesScript.ERR_NOT_YOUR_TURN:
			return "现 在 不 是 你 的 回 合"
		MergeRulesScript.ERR_PENDING_MERGE:
			return "请 先 放 置 合 成 棋 子"
		"ERR_PENDING_CHEST":
			return "请 先 选 择 宝 箱 奖 励"
		MergeRulesScript.ERR_INVALID_CELL, MergeRulesScript.ERR_OCCUPIED:
			return "请 选 择 己 方 空 格"
		_:
			return "此 处 不 能 放 置"


func show_toast(text: String, color := Color(0.96, 0.91, 0.78, 0.98)) -> void:
	show_toast_at(text, Vector2.INF, color)


## anchor 为 INF 时沿用棋盘底部；否则放在该点（目标格中心）旁边并夹在棋盘内。
func show_toast_at(
	text: String, anchor: Vector2, color := Color(0.96, 0.91, 0.78, 0.98)
) -> void:
	if not is_instance_valid(_m._toast) or text == "":
		return
	_m._toast.text = text
	_m._toast.add_theme_color_override("font_color", color)
	_m._toast.size = Vector2(420.0, 30.0)
	if is_instance_valid(_m._board):
		var board_rect := Rect2(_m._board.position, _m._board.size)
		if anchor == Vector2.INF:
			_m._toast.position = _m._board.position + Vector2(
				_m._board.size.x * 0.5 - _m._toast.size.x * 0.5,
				_m._board.size.y - 62.0
			)
		else:
			# 贴在目标旁边时用更窄的框，尽量以目标格为中心。
			_m._toast.size = Vector2(320.0, 30.0)
			var token := piece_token_size()
			var pos := Vector2(
				anchor.x - _m._toast.size.x * 0.5,
				anchor.y - _m._toast.size.y - token * 0.5 - 4.0
			)
			# 顶到棋盘上沿时改放目标下方。
			if pos.y < board_rect.position.y + 4.0:
				pos.y = anchor.y + token * 0.5 + 4.0
			var max_x: float = board_rect.end.x - _m._toast.size.x - 4.0
			pos.x = clampf(
				pos.x, board_rect.position.x + 4.0,
				maxf(board_rect.position.x + 4.0, max_x)
			)
			_m._toast.position = pos
	if is_instance_valid(_m._toast_tween) and _m._toast_tween.is_valid():
		_m._toast_tween.kill()
	_m._toast.modulate.a = 1.0
	_m._toast_tween = _m.create_tween()
	_m._toast_tween.tween_interval(0.85)
	_m._toast_tween.tween_property(_m._toast, "modulate:a", 0.0, 0.45)
