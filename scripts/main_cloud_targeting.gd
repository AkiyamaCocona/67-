extends RefCounted

## 筋斗云选格：猴哥在敌方区域激活，点己方两行空格腾云。
## 由 main.gd 持有；借用它的棋盘/回合流程/技能手势，只做选格与表现转发。

const CloudRulesScript := preload("res://core/rules/cloud_rules.gd")
const MatchFlowScript := preload("res://core/rules/match_flow.gd")

var _m = null


## main 是 main.gd 实例；手势节点与各系统状态都借用它。
func setup(main) -> void:
	_m = main


func is_active() -> bool:
	return is_instance_valid(_m._cloud_target_gesture) \
		and _m._cloud_target_gesture.is_active()


func cancel() -> void:
	if is_instance_valid(_m._cloud_target_gesture):
		_m._cloud_target_gesture.cancel()


func begin(caster_id: String, ability_id: String) -> bool:
	var state = _m._current_match_state()
	if state == null:
		return false
	var config = _m.get_node_or_null("/root/ConfigDB")
	if config == null:
		return false
	var caster = state.find_unit(caster_id)
	if caster == null:
		return false
	var ability: Dictionary = config.get_ability(ability_id)
	var code: String = CloudRulesScript.check(state, caster, ability)
	if code != "":
		_m._show_toast(error_text(code))
		return false
	var cells: Array = CloudRulesScript.target_cells(state, caster, ability)
	if cells.is_empty():
		_m._show_toast("没 有 可 落 的 位 置")
		return false
	_m._setup_cloud_target_gesture()
	if not is_instance_valid(_m._cloud_target_gesture):
		return false
	_m._clear_board_selection()
	_m._cancel_attack_gesture()
	_m._hide_piece_info()
	_m._hide_wall_info(true)
	_m._hide_ground_treasure_info(true)
	if is_instance_valid(_m._drag_layer) and _m._drag_layer.dragging:
		_m._drag_layer.cancel()
	if is_instance_valid(_m._sell_shovel) and _m._sell_shovel.is_dragging():
		_m._sell_shovel.cancel()
	return _m._cloud_target_gesture.begin(caster_id, ability, cells)


func on_targeted(caster_id: String, ability_id: String, cell: Vector2i) -> void:
	var state = _m._current_match_state()
	if state == null:
		return
	var config = _m.get_node_or_null("/root/ConfigDB")
	var caster = state.find_unit(caster_id)
	var ability: Dictionary = config.get_ability(ability_id) if config != null else {}
	if caster == null or not CloudRulesScript.can_target_cell(state, caster, cell, ability):
		_m._show_toast("目 标 不 合 法")
		return
	if _m._online:
		if is_instance_valid(_m._online_turn_flow) \
			and not _m._online_turn_flow.request_use_cloud(caster_id, cell):
			_m._show_toast("无 法 使 用 筋 斗 云")
		else:
			_m._sync_all()
		return
	if is_instance_valid(_m._local_turn_flow):
		var result: Dictionary = _m._local_turn_flow.use_cloud(caster_id, cell)
		if not bool(result.get("ok", false)):
			_m._show_toast(error_text(str(result.get("error_code", ""))))
		_m._sync_all()


## 本地/房主/客机共用：先锁住棋子视图并播放腾云移动，再同步权威状态。
## treasure_equipped_id 非空时额外提示「获得宝器 · XXX」（房主结果 / 客机事件）。
func on_used(
	caster_id: String,
	from_cell: Vector2i,
	to_cell: Vector2i,
	enhancement_id: String,
	treasure_equipped_id: String = ""
) -> void:
	cancel()
	var learned_text := ""
	if enhancement_id != "":
		var config = _m.get_node_or_null("/root/ConfigDB")
		var ability: Dictionary = config.get_ability(enhancement_id) if config != null else {}
		var name = _m._piece_display_name(ability, enhancement_id) \
			if not ability.is_empty() else enhancement_id
		learned_text = "习得 · %s" % name
	var treasure_text := ""
	if treasure_equipped_id != "":
		var treasure_name: String = treasure_equipped_id
		if _m._treasure_entries != null:
			treasure_name = _m._treasure_entries.treasure_display_name(treasure_equipped_id)
		# 与同批次「习得 · XXX」同一格式（两字动词 · 名称），在棋子旁同批飘出。
		treasure_text = "获得 · %s" % treasure_name
	if is_instance_valid(_m._board):
		_m._board.play_cloud_move(
			caster_id, from_cell, to_cell, 0.46, learned_text, treasure_text
		)
	else:
		if learned_text != "":
			_m._show_toast(learned_text)
		if treasure_text != "":
			_m._show_toast(treasure_text)
	_m._sync_all()


func on_client_visual(events: Array) -> void:
	for event in events:
		if typeof(event) != TYPE_DICTIONARY:
			continue
		var treasure_id := ""
		if bool(event.get("treasure_equipped", false)):
			treasure_id = str(event.get("treasure_id", ""))
		on_used(
			str(event.get("caster_id", "")),
			event.get("from_cell", Vector2i.ZERO),
			event.get("to_cell", Vector2i.ZERO),
			str(event.get("enhancement_id", "")),
			treasure_id
		)


## 目标/回合状态变化后校验选格是否仍然有效，失效则取消。
func sync() -> void:
	if not is_active():
		return
	var state = _m._current_match_state()
	if state == null or _m._settings.is_open() or state.is_match_over() \
		or state.is_pending_merge() or state.is_pending_chest() \
		or state.phase != MatchFlowScript.PHASE_TURN_ACTIONS \
		or _m._display_side() != str(state.active_side):
		cancel()
		return
	var caster = state.find_unit(_m._cloud_target_gesture.caster_id())
	if caster == null or not caster.is_alive():
		cancel()


func error_text(code: String) -> String:
	match code:
		CloudRulesScript.ERR_NOT_ACTIVATED:
			return "需 在 敌 方 区 域 才 能 腾 云"
		CloudRulesScript.ERR_ALREADY_USED:
			return "本 回 合 已 用 过 筋 斗 云"
		CloudRulesScript.ERR_SUMMONING_SICK:
			return "召 唤 失 调 · 本 回 合 不 能 行 动"
		CloudRulesScript.ERR_NOT_ENOUGH_GOLD:
			return "金 币 不 足"
		CloudRulesScript.ERR_PENDING_MERGE, CloudRulesScript.ERR_PENDING_CHEST:
			return "请 先 处 理 当 前 选 择"
		CloudRulesScript.ERR_NOT_YOUR_TURN, CloudRulesScript.ERR_PHASE:
			return "现 在 不 是 你 的 回 合"
		CloudRulesScript.ERR_INVALID_CELL, CloudRulesScript.ERR_OCCUPIED:
			return "目 标 格 不 可 落"
		_:
			return "无 法 使 用 筋 斗 云"
