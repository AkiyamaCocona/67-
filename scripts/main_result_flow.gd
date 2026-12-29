extends RefCounted

## 结算流程：对局结束后延迟弹出结算层、重赛/返回大厅按钮与联机重赛状态。
## 由 main.gd 持有；结算层节点与回合流程都借用它。

var _m = null


## main 是 main.gd 实例。
func setup(main) -> void:
	_m = main


## 结算层只根据当前 MatchState 显示；新局开始时自动隐藏。
## 对局结束时不立刻弹窗：先等最后一击/英雄阵亡动画，再留一点余韵。
func sync_result_view() -> void:
	if not is_instance_valid(_m._result_view):
		return
	var state = _m._current_match_state()
	var over: bool = state != null and state.is_match_over()
	set_play_chrome_visible(not over)
	if state == null or not state.is_match_over():
		cancel_result_wait()
		_m._last_attack_duration = 0.0
		_m._rematch_in_progress = false
		_m._result_view.hide_result()
		return
	if _m._rematch_in_progress:
		cancel_result_wait()
		_m._result_view.hide_result()
		return
	if _m._result_view.is_showing() or _m._result_pending:
		return
	var delay: float = _m.RESULT_NO_ATTACK_DELAY
	if _m._last_attack_duration > 0.0:
		delay = maxf(delay, _m._last_attack_duration + _m.RESULT_HOLD)
	schedule_result(delay)


func set_play_chrome_visible(value: bool) -> void:
	if is_instance_valid(_m._hint_group):
		if value and not _m._hint_group.visible:
			_m._hint_group.visible = true
			_m._hint_group.modulate.a = 1.0
		elif not value:
			_m._hint_group.visible = false
			_m._hint_group.modulate.a = 0.0
	var hud = null
	if is_instance_valid(_m._local_turn_flow):
		hud = _m._local_turn_flow.hud
	elif is_instance_valid(_m._online_turn_flow):
		hud = _m._online_turn_flow.hud
	if is_instance_valid(hud):
		hud.visible = value


func schedule_result(delay: float) -> void:
	_m._result_pending = true
	_m._result_wait_token += 1
	var token: int = _m._result_wait_token
	if is_instance_valid(_m._result_tween) and _m._result_tween.is_valid():
		_m._result_tween.kill()
	_m._result_tween = _m.create_tween()
	_m._result_tween.tween_interval(maxf(0.01, delay))
	_m._result_tween.tween_callback(func() -> void: show_result_now(token))


func show_result_now(token: int) -> void:
	if token != _m._result_wait_token:
		return
	_m._result_pending = false
	var state = _m._current_match_state()
	if state == null or not state.is_match_over():
		return
	if _m._result_view.is_showing():
		return
	if _m.has_method("_hide_ground_treasure_info"):
		_m._hide_ground_treasure_info(true)
	_m._result_view.show_result(result_data(state))


func cancel_result_wait() -> void:
	_m._result_wait_token += 1
	_m._result_pending = false
	if is_instance_valid(_m._result_tween) and _m._result_tween.is_valid():
		_m._result_tween.kill()


func result_data(state) -> Dictionary:
	var local_side := "player"
	if _m._online and _m._net != null:
		local_side = str(_m._net.local_side)
	return {
		"winner": str(state.winner),
		"online": _m._online,
		"local_side": local_side,
		"round": int(state.round),
		"max_rounds": int(state.max_rounds),
	}


func on_rematch_pressed() -> void:
	var state = _m._current_match_state()
	if state == null or not state.is_match_over():
		return
	_m._cancel_attack_gesture()
	if is_instance_valid(_m._drag_layer):
		_m._drag_layer.cancel()
	_m._pending_merge_events.clear()
	_m._combat_visuals.reset()
	if _m._online:
		if is_instance_valid(_m._online_turn_flow) \
			and not _m._online_turn_flow.request_rematch():
			_m._result_view.set_rematch_status({"error": "无法提交重赛请求"})
		return
	if is_instance_valid(_m._local_turn_flow) and _m._local_turn_flow.restart():
		if is_instance_valid(_m._board):
			_m._board.clear_stat_gain_cache()
		_m._sync_all()
	else:
		_m._result_view.set_rematch_status({"error": "重赛失败"})


func on_return_pressed() -> void:
	_m._return_to_lobby()


func on_rematch_status_changed(status: Dictionary) -> void:
	if is_instance_valid(_m._result_view):
		_m._result_view.set_rematch_status(status)


func on_rematch_started() -> void:
	_m._rematch_in_progress = true
	cancel_result_wait()
	_m._last_attack_duration = 0.0
	_m._combat_visuals.reset()
	if is_instance_valid(_m._result_view):
		_m._result_view.hide_result()
	if is_instance_valid(_m._board):
		_m._board.clear_stat_gain_cache()
	_m._sync_all()
