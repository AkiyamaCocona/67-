extends RefCounted

## 宝箱浮层：候选展示、开箱/选奖励、奖励飞行动画与 HUD 锁定。
## 由 main.gd 持有；浮层/动画节点与对局状态都借用它，规则仍由核心结算。

const ChestRulesScript := preload("res://core/rules/chest_rules.gd")

var _m = null


## main 是 main.gd 实例。
func setup(main) -> void:
	_m = main


## 按权威状态决定浮层显示：候选、常驻「打开」按钮、或者关闭。
func sync_overlay() -> void:
	if not is_instance_valid(_m._chest_reward):
		return
	var state = _m._current_match_state()
	sync_local_hud_chest(state)
	if state == null:
		_m._chest_pending_key = ""
		_m._chest_display_key = ""
		_m._chest_overlay_dismissed = false
		_m._chest_prompt_index = -1
		if _m._chest_reward.is_showing():
			_m._chest_reward.hide_overlay()
		return
	if not state.is_pending_chest():
		_m._chest_pending_key = ""
		_m._chest_display_key = ""
		_m._chest_overlay_dismissed = false
		# 「打开」提示可以留着；已打开候选/常驻打开按钮需要随状态关闭。
		if _m._chest_reward.is_showing() \
			and (_m._chest_reward.mode() == "choices" or _m._chest_reward.mode() == "reopen"):
			_m._chest_reward.hide_overlay()
		if state.is_match_over() and _m._chest_reward.is_showing():
			_m._chest_prompt_index = -1
			_m._chest_reward.hide_overlay()
		return

	var side: String = state.pending_chest_side()
	var local_view = not _m._online
	if _m._online and _m._net != null:
		local_view = side == str(_m._net.local_side)
	if not local_view:
		if _m._chest_reward.is_showing():
			_m._chest_reward.hide_overlay()
		return

	var index: int = state.pending_chest_index()
	var key := "%s:%d" % [side, index]
	if key != _m._chest_pending_key:
		_m._chest_pending_key = key
		_m._chest_display_key = ""
		_m._chest_overlay_dismissed = false
	if _m._chest_overlay_dismissed:
		if not _m._chest_reward.is_showing() or _m._chest_reward.mode() != "reopen":
			_m._chest_reward.show_reopen()
		return
	if _m._chest_display_key == key and _m._chest_reward.is_showing() \
		and _m._chest_reward.mode() == "choices":
		return

	var player = state.get_player(side)
	if player == null or not player.bench_is_chest(index):
		return
	var config = _m.get_node_or_null("/root/ConfigDB")
	var pieces: Dictionary = config.pieces if config != null else {}
	_m._chest_display_key = key
	_m._chest_prompt_index = -1
	_m._chest_reward.show_choices(
		player.bench_chest_rarity(index), player.bench_chest_choices(index), pieces
	)


## 本地/热座：宝箱强制选择期间锁住「结束回合」，并在 HUD 小字提示。
func sync_local_hud_chest(state) -> void:
	if _m._online or not is_instance_valid(_m._local_turn_flow):
		return
	var hud = _m._local_turn_flow.hud
	if not is_instance_valid(hud):
		return
	var blocking: bool = state != null and state.is_pending_chest()
	if blocking:
		hud.set_enabled(false)
		hud.set_status("请 选 择 宝 箱 奖 励")
	elif _m._chest_hud_blocking and state != null:
		hud.set_enabled(true)
		hud.set_turn(state.active_side, state.round)
	_m._chest_hud_blocking = blocking


func on_pressed(index: int) -> void:
	var state = _m._current_match_state()
	if state == null or state.is_match_over():
		return
	# 宝箱提示是主动浮层：先收技能栏，避免两个操作层叠在一起。
	_m._dismiss_skill_menu(false)
	_m._clear_board_selection()
	_m._cancel_attack_gesture()
	if is_instance_valid(_m._drag_layer) and _m._drag_layer.dragging:
		_m._drag_layer.cancel()
	if state.is_pending_chest():
		# 不再用右键重新打开：提示玩家点右下角常驻的「打开」按钮。
		show_required_hint()
		return

	var player = state.get_player(_m._display_side())
	if player == null or not player.bench_is_chest(index):
		return
	if not _m._can_place_now():
		_m._show_toast("现 在 不 能 打 开 宝 箱")
		return
	_m._chest_prompt_index = index
	_m._chest_reward.show_prompt(player.bench_chest_rarity(index))
	_m._sync_sell_shovel()


func on_spawned(index: int) -> void:
	if not is_instance_valid(_m._chest_animation) or not is_instance_valid(_m._bench):
		return
	if _m._bench.size.x < 8.0:
		return
	var state = _m._current_match_state()
	if state == null:
		return
	var player = state.get_player(_m._display_side())
	if player == null or not player.bench_is_chest(index):
		return
	_m._chest_animation.play_spawn(
		_m._bench.slot_global_center(index),
		_m._piece_token_size() * 0.94,
		player.bench_chest_rarity(index)
	)


func on_left_pressed(_index: int) -> void:
	var state = _m._current_match_state()
	if state != null and state.is_pending_chest():
		show_required_hint()
		return
	_m._show_toast("右 键 打 开 宝 箱")


func on_reopen_pressed() -> void:
	var state = _m._current_match_state()
	if state == null or not state.is_pending_chest():
		return
	_m._chest_overlay_dismissed = false
	_m._chest_display_key = ""
	sync_overlay()
	_m._sync_sell_shovel()


func show_required_hint() -> void:
	_m._show_toast("请 先 选 择 宝 箱 中 的 奖 励", Color("#df5a48"))
	if is_instance_valid(_m._chest_reward):
		_m._chest_reward.pulse_reopen()


func on_open_pressed() -> void:
	var index: int = _m._chest_prompt_index
	var state = _m._current_match_state()
	if index < 0 or state == null or state.is_match_over():
		return
	if not state.is_pending_chest() and not _m._can_place_now():
		_m._show_toast("现 在 不 能 打 开 宝 箱")
		return

	if _m._online:
		if not is_instance_valid(_m._online_turn_flow):
			return
		if not _m._online_turn_flow.request_open_chest(index):
			_m._show_toast("宝 箱 暂 不 能 打 开")
			return
		if _m._net != null and not bool(_m._net.is_host()):
			_m._chest_online_open_pending = true
		_m._chest_overlay_dismissed = false
		_m._chest_display_key = ""
		_m._sync_all()
		return

	if not is_instance_valid(_m._local_turn_flow):
		return
	var result: Dictionary = _m._local_turn_flow.open_chest(index)
	if not bool(result.get("ok", false)):
		_m._show_toast(error_text(str(result.get("error_code", ""))))
		return
	_m._chest_prompt_index = -1
	_m._chest_overlay_dismissed = false
	_m._chest_display_key = ""
	_m._sync_all()


func on_choice_pressed(choice_index: int) -> void:
	var state = _m._current_match_state()
	if state == null or not state.is_pending_chest():
		return
	var index: int = state.pending_chest_index()
	var player = state.get_player(_m._display_side())
	if player == null:
		return
	var choices: Array = player.bench_chest_choices(index)
	if choice_index < 0 or choice_index >= choices.size():
		return
	var piece_id := str(choices[choice_index])
	var config = _m.get_node_or_null("/root/ConfigDB")
	var piece: Dictionary = config.get_piece(piece_id) if config != null else {}
	var stats = _m.StarRulesScript.stats_for(piece, 1, state.star_scaling)
	var info := {
		"index": index,
		"choice": choice_index,
		"piece_id": piece_id,
		"piece": piece,
		"color": _m._faction_color(piece),
		"hp": int(stats.get("hp", 0)),
		"atk": int(stats.get("atk", 0)),
		"from_global": _m._chest_reward.choice_global_center(choice_index),
		"from_size": maxf(
			_m._piece_token_size() * 1.2,
			_m._chest_reward.choice_card_size(choice_index).y * 0.78
		),
	}

	# 玩家已选：先让卡片消失，再用飞行动画把奖励送到宝箱格。
	_m._chest_reward.hide_overlay()
	_m._chest_display_key = ""
	_m._chest_overlay_dismissed = false
	_m._sync_sell_shovel()

	var online_host = _m._online and _m._net != null and bool(_m._net.is_host())
	if _m._online and not online_host:
		if not is_instance_valid(_m._online_turn_flow):
			return
		if not _m._online_turn_flow.request_choose_chest_reward(index, choice_index):
			_m._show_toast("现 在 不 能 选 择")
			sync_overlay()
			return
		# 等房主快照确认后再播飞行动画。
		_m._pending_chest_choice = info
		return

	if _m._online:
		if not is_instance_valid(_m._online_turn_flow) \
			or not _m._online_turn_flow.request_choose_chest_reward(index, choice_index):
			_m._show_toast("现 在 不 能 选 择")
			sync_overlay()
			return
		start_reward_flight(info, {})
		return

	if not is_instance_valid(_m._local_turn_flow):
		return
	var result: Dictionary = _m._local_turn_flow.choose_chest_reward(index, choice_index)
	if not bool(result.get("ok", false)):
		_m._show_toast(error_text(str(result.get("error_code", ""))))
		sync_overlay()
		return
	start_reward_flight(info, result)


## 奖励棋子从卡片中心飞到宝箱格；实现在 main_chest_flight.gd。
func start_reward_flight(info: Dictionary, result: Dictionary) -> void:
	_m._chest_flight.start(info, result)


func on_close_pressed() -> void:
	if not is_instance_valid(_m._chest_reward):
		return
	var state = _m._current_match_state()
	if state != null and state.is_pending_chest():
		# 不真正隐藏：留下「打开」按钮 + 光环，玩家必须先选奖励。
		_m._chest_overlay_dismissed = true
		_m._chest_reward.show_reopen()
		_m._show_toast("点 击 「打 开」继 续 选 择 奖 励")
	else:
		_m._chest_reward.hide_overlay()
		_m._chest_prompt_index = -1
	_m._sync_sell_shovel()


func error_text(code: String) -> String:
	match code:
		ChestRulesScript.ERR_NO_CHOICE:
			return "池 中 暂 无 可 选 · 稍 后 再 开"
		ChestRulesScript.ERR_PENDING_CHEST:
			return "请 先 完 成 当 前 宝 箱"
		ChestRulesScript.ERR_NO_CHEST:
			return "宝 箱 不 存 在"
		ChestRulesScript.ERR_PENDING_MERGE:
			return "请 先 放 置 合 成 棋 子"
		ChestRulesScript.ERR_PHASE, ChestRulesScript.ERR_NOT_YOUR_TURN:
			return "现 在 不 是 你 的 回 合"
		_:
			return "宝 箱 暂 不 能 打 开"
