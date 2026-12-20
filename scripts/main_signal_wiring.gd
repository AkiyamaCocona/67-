extends RefCounted

## 状态信号接线：建立本地回合流程，把导演/联机流程的信号接到各表现模块。
## 由 main.gd 持有；客机快照到达后的待处理状态也在这里收尾。

var _m = null


## main 是 main.gd 实例。
func setup(main) -> void:
	_m = main


## 建立本地（单机/热座）回合流程，并接好状态信号。
func build_local_turn_flow() -> void:
	_m._local_turn_flow = _m.LOCAL_TURN_FLOW_SCRIPT.new()
	_m._local_turn_flow.name = "LocalTurnFlow"
	_m.add_child(_m._local_turn_flow)
	if not _m._local_turn_flow.setup(_m._board, _m._sandbox_mode):
		push_warning("[main] local turn flow setup failed; board stays display-only")
	wire_state_updates()


func wire_state_updates() -> void:
	if is_instance_valid(_m._local_turn_flow) and _m._local_turn_flow.director != null:
		var local_director = _m._local_turn_flow.director
		local_director.turn_started.connect(on_turn_started)
		local_director.match_ended.connect(on_match_ended)
		local_director.unit_attacked.connect(_m._combat_visuals.on_unit_attacked)
		local_director.unit_moved.connect(_m._shield_visuals.on_unit_moved)
		# 法天象地：本地/热座移动成功后立刻对账九宫/法相视图（不必等结束回合全量 sync）。
		if _m._fatian_visuals != null:
			local_director.unit_moved.connect(_m._fatian_visuals.on_unit_moved)
		# 身外化身：本地/热座分身自动移动/攻击后刷新最近格位（seq 幂等，不重播）。
		if _m._shenwai_visuals != null:
			local_director.unit_moved.connect(_m._shenwai_visuals.on_unit_moved)
		local_director.unit_skill_used.connect(_m._combat_visuals.on_unit_skill_used)
		local_director.units_merged.connect(_m._combat_visuals.on_merge_events)
		local_director.cloud_used.connect(_m._cloud_wiring.on_used)
		local_director.huoyan_used.connect(_m._combat_visuals.on_huoyan_used)
		local_director.transform_used.connect(_m._combat_visuals.on_transform_used)
		local_director.transform_ended.connect(_m._combat_visuals.on_transform_ended)
	if is_instance_valid(_m._online_turn_flow) and _m._online_turn_flow.director != null:
		var online_director = _m._online_turn_flow.director
		online_director.turn_started.connect(on_turn_started)
		online_director.match_ended.connect(on_match_ended)
		online_director.unit_attacked.connect(_m._combat_visuals.on_unit_attacked)
		online_director.unit_moved.connect(_m._shield_visuals.on_unit_moved)
		# 法天象地：房主（本地操作或收到客机 move_unit）执行移动后立刻对账九宫/法相视图；
		# 客机不本地提交移动、无 unit_moved，仍走 fatian_visual_requested → on_client_visual。
		if _m._fatian_visuals != null:
			online_director.unit_moved.connect(_m._fatian_visuals.on_unit_moved)
		# 身外化身：房主执行分身自动行为后刷新最近格位。
		if _m._shenwai_visuals != null:
			online_director.unit_moved.connect(_m._shenwai_visuals.on_unit_moved)
		online_director.unit_skill_used.connect(_m._combat_visuals.on_unit_skill_used)
		online_director.units_merged.connect(_m._combat_visuals.on_merge_events)
		online_director.cloud_used.connect(_m._cloud_wiring.on_used)
		online_director.huoyan_used.connect(_m._combat_visuals.on_huoyan_used)
		online_director.transform_used.connect(_m._combat_visuals.on_transform_used)
		online_director.transform_ended.connect(_m._combat_visuals.on_transform_ended)
		_m._online_turn_flow.attack_visual_requested.connect(_m._combat_visuals.on_client_attack_visual)
		_m._online_turn_flow.merge_visual_requested.connect(_m._combat_visuals.on_merge_events)
		_m._online_turn_flow.skill_visual_requested.connect(_m._combat_visuals.on_client_skill_visual)
		_m._online_turn_flow.cloud_visual_requested.connect(_m._cloud_wiring.on_client_visual)
		_m._online_turn_flow.huoyan_visual_requested.connect(_m._combat_visuals.on_client_huoyan_visual)
		_m._online_turn_flow.transform_visual_requested.connect(_m._combat_visuals.on_client_transform_events)
		_m._online_turn_flow.shield_visual_requested.connect(_m._shield_visuals.on_client_visual)
		# 法天象地：客机按公开 fatian_events 回放整块法相表现（不本地执行规则）。
		if _m._fatian_visuals != null:
			_m._online_turn_flow.fatian_visual_requested.connect(_m._fatian_visuals.on_client_visual)
		# 身外化身：客机按公开 shenwai_events 回放召唤/移动/攻击/消散（不本地执行规则）。
		# coder-net 尚未落地该信号时安全跳过，避免本地/单机流程构建失败。
		if _m._shenwai_visuals != null \
			and _m._online_turn_flow.has_signal("shenwai_visual_requested") \
			and not _m._online_turn_flow.shenwai_visual_requested.is_connected(
				_m._shenwai_visuals.on_client_visual
			):
			_m._online_turn_flow.shenwai_visual_requested.connect(
				_m._shenwai_visuals.on_client_visual
			)
		# 定身术：客机按公开 immobilize_events 回放结印/墨绳/黄框表现（不本地执行规则）。
		# UI 侧 _combat_visuals.bind_immobilize_signals() 已接线；这里做幂等兜底，
		# 避免流程构建顺序导致漏接（is_connected 防重复，缺控制器时安全跳过）。
		var immobilize_visuals = _m._combat_visuals
		if immobilize_visuals != null \
			and immobilize_visuals.has_method("on_client_visual") \
			and not _m._online_turn_flow.immobilize_visual_requested.is_connected(
				immobilize_visuals.on_client_visual
			):
			_m._online_turn_flow.immobilize_visual_requested.connect(
				immobilize_visuals.on_client_visual
			)
		_m._online_turn_flow.rematch_status_changed.connect(_m._result_flow.on_rematch_status_changed)
		_m._online_turn_flow.rematch_started.connect(_m._result_flow.on_rematch_started)
		if _m._net != null and not bool(_m._net.is_host()):
			_m._net.match_snapshot_received.connect(on_snapshot)
	if is_instance_valid(_m._board) and _m._shield_visuals != null:
		if not _m._board.shield_immune_pulse.is_connected(_m._shield_visuals.play_immune):
			_m._board.shield_immune_pulse.connect(_m._shield_visuals.play_immune)
	# 法天象地释放当回合尝试移动：只弹「本回合已行动」（0040），不改规则。
	if is_instance_valid(_m._board) \
		and not _m._board.fatian_press_blocked.is_connected(_on_fatian_press_blocked):
		_m._board.fatian_press_blocked.connect(_on_fatian_press_blocked)
	_m._combat_visuals.setup_attack_gesture()
	_m._skill_targeting.setup_skill_target_gesture()
	_m._sync_all()


func _on_fatian_press_blocked(_unit_id: String) -> void:
	_m._show_toast("本 回 合 已 行 动")


func on_turn_started(_side: String, _round: int) -> void:
	_m._sync_all()


func on_match_ended(_winner: String) -> void:
	_m._sync_all()


func on_snapshot(_snapshot: Dictionary) -> void:
	var swap_info: Dictionary = _m._bench_actions.take_pending_bench_swap()
	if not _m._pending_chest_choice.is_empty():
		var info: Dictionary = _m._pending_chest_choice
		_m._pending_chest_choice = {}
		var state = _m._current_match_state()
		if state != null and not state.is_pending_chest():
			# 房主已确认选择：先播飞行动画，结束后再刷新备战席。
			_m._start_chest_reward_flight(info, {})
			return
		# 房主拒绝/仍在等待：重新同步，浮层会按 pending_chest 再显示。
	_m._sync_all()
	if not swap_info.is_empty():
		_m._bench_actions.start_bench_swap_animation(swap_info)
	if _m._chest_online_open_pending:
		_m._chest_online_open_pending = false
		var state = _m._current_match_state()
		if state != null and not state.is_pending_chest():
			_m._show_toast("池 中 暂 无 可 选 · 稍 后 再 开")
