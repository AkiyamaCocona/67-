extends RefCounted

## 「画地为牢」保护罩表现控制器（纯表现层）：
## - 从权威/镜像状态读取公开护罩（ProtectionShieldRules.all_active_shields），把单格罩
##   挂在被保护棋子视图下（跟随悬停放大/抬层/阵亡），从公开护罩字段刷新剩余回合刻度珠；
## - 消费 state.shield_seq / state.shield_events（本地/热座/房主）与客机
##   OnlineTurnFlow.shield_visual_requested(events)（镜像状态里同一份公开事件）；
## - 结束（到期/走出/三合/出售/死亡/移除）播收拢淡出：旧格独立播放、不跟随移动；
##   目标阵亡且视图仍在播阵亡动画时挂在视图上一起走；重赛/新局静默清空。
## 不执行规则、不改状态、不读隐藏信息（护罩全字段公开）。

const ProtectionShieldRulesScript := preload("res://core/rules/protection_shield_rules.gd")
const ShieldViewScript := preload("res://scripts/board/protection_shield_view.gd")
const ShieldArt := preload("res://scripts/art/protection_shield_art.gd")

## 与 board_unit_layer.unit_rect 的填充比例一致（独立收拢节点按原视图矩形对齐）。
const HERO_CELL_FILL := 1.04
const PIECE_CELL_FILL := 0.96

var _m = null
var _bound_state = null
var _last_seq := 0
## target_id -> {node, cell, remaining, max_beads, is_hero}
var _views: Dictionary = {}
## 独立收拢淡出节点（播完自动释放）。
var _collapses: Array = []


## main 是 main.gd 实例；棋盘/状态都借用它。
func setup(main) -> void:
	_m = main


## 重赛/返回大厅：清空挂接罩与收拢特效、重置事件序号，不播任何动画。
func reset() -> void:
	_clear_views()
	_clear_collapses()
	_bound_state = null
	_last_seq = 0


## 客机：OnlineTurnFlow.shield_visual_requested(events) 到达（镜像快照已应用）。
## 以镜像状态的 shield_seq/公开护罩为准同步一次，避免与后续 _sync_all 重复播事件。
func on_client_visual(events: Array) -> void:
	if _m == null or events.is_empty():
		return
	if bool(_m.get("_rematch_in_progress")):
		return
	var flow = _m.get("_online_turn_flow")
	if is_instance_valid(flow) and bool(flow.get("_suppress_rematch_visual")):
		return
	var state = _m._current_match_state()
	if state == null:
		return
	sync(state)


## 本地/房主移动成功后（unit_moved 信号）：立即同步，让旧格罩在棋子开始移动前收拢。
func on_unit_moved(_unit_id: String, _from_cell: Vector2i, _to_cell: Vector2i) -> void:
	if _m == null:
		return
	sync(_m._current_match_state())


## 同步护罩表现：处理事件（施放/结束）并对账公开活跃护罩。
func sync(state) -> void:
	if _m == null:
		return
	var board = _m.get("_board")
	if state == null or not is_instance_valid(board):
		return
	_prune_collapses()
	var seq := int(state.shield_seq)
	if state != _bound_state:
		_clear_views()
		_bound_state = state
		_last_seq = 0
	if seq < _last_seq:
		# 重赛/新局：序号回落，静默清空（不播收拢）。
		_clear_views()
		_clear_collapses()
		_last_seq = 0
	var events: Array = []
	if seq > _last_seq:
		var raw_events = state.shield_events
		events = (raw_events as Array).duplicate(true) if typeof(raw_events) == TYPE_ARRAY else []
		_last_seq = seq

	var active: Array = ProtectionShieldRulesScript.all_active_shields(state)
	var active_by_id: Dictionary = {}
	for info in active:
		if typeof(info) != TYPE_DICTIONARY:
			continue
		var target_id := str((info as Dictionary).get("target_id", ""))
		if target_id == "":
			continue
		active_by_id[target_id] = info

	for event in events:
		if typeof(event) != TYPE_DICTIONARY:
			continue
		if str((event as Dictionary).get("type", "")) == "shield_ended":
			_handle_ended_event(board, event)

	# 活跃罩：新建（施放入场动画）/ 更新剩余回合（刻度珠）。
	for target_id in active_by_id.keys():
		var info: Dictionary = active_by_id[target_id]
		var target_view = board.unit_view(str(target_id))
		if not is_instance_valid(target_view):
			continue
		var remaining := maxi(1, int(info.get("remaining_turns", 1)))
		var max_turns := maxi(0, int(info.get("max_turns", 0)))
		var is_hero := bool(info.get("is_hero_shield", false))
		var beads := ShieldArt.bead_count(is_hero, max_turns)
		var cell_raw = info.get("cell", Vector2i(-1, -1))
		var cell: Vector2i = cell_raw if typeof(cell_raw) == TYPE_VECTOR2I else Vector2i(-1, -1)
		var desc = _views.get(str(target_id), null)
		var valid_desc: bool = desc != null \
			and is_instance_valid((desc as Dictionary).get("node", null)) \
			and ((desc as Dictionary)["node"].get_parent() == target_view)
		if not valid_desc:
			if desc != null:
				_detach_view(str(target_id))
			var node = ShieldViewScript.new()
			node.name = "ProtectionShield"
			node.attached = true
			node.configure(remaining, beads, is_hero)
			target_view.add_child(node)
			node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			node.play_appear()
			_views[str(target_id)] = {
				"node": node,
				"cell": cell,
				"remaining": remaining,
				"max_beads": beads,
				"is_hero": is_hero,
			}
			continue
		desc["cell"] = cell
		var node = desc["node"]
		if int(desc.get("max_beads", 0)) != beads \
			or bool(desc.get("is_hero", false)) != is_hero:
			desc["max_beads"] = beads
			desc["is_hero"] = is_hero
			node.configure(node.remaining_turns, beads, is_hero)
		if remaining != int(desc.get("remaining", remaining)):
			desc["remaining"] = remaining
			node.set_remaining(remaining)

	# 已无活跃罩且未由结束事件处理的挂接罩：从记录格收拢淡出。
	for target_id in _views.keys():
		if active_by_id.has(target_id):
			continue
		var desc: Dictionary = _views[target_id]
		_views.erase(target_id)
		var node = desc.get("node", null)
		if is_instance_valid(node):
			node.queue_free()
		var cell_raw = desc.get("cell", Vector2i(-1, -1))
		var cell: Vector2i = cell_raw if typeof(cell_raw) == TYPE_VECTOR2I else Vector2i(-1, -1)
		if cell != Vector2i(-1, -1):
			_spawn_collapse(
				board, cell, bool(desc.get("is_hero", false)),
				int(desc.get("max_beads", 5)), int(desc.get("remaining", 0))
			)


## 结束事件：摘除挂接罩；阵亡且视图保留（阵亡动画中）时挂在视图上一起收拢淡出，
## 其余（走出/三合/出售/到期/移除）在事件格独立收拢淡出。
func _handle_ended_event(board, event: Dictionary) -> void:
	var target_id := str(event.get("target_id", event.get("unit_id", "")))
	var reason := str(event.get("reason", ""))
	var desc = _views.get(target_id, null) if target_id != "" else null
	if desc != null:
		var node = (desc as Dictionary).get("node", null)
		var target_view = board.unit_view(target_id)
		if reason == "target_died" and is_instance_valid(node) \
			and is_instance_valid(target_view) and node.get_parent() == target_view \
			and _view_kept_for_death(board, target_id):
			_views.erase(target_id)
			node.play_collapse()
			return
		_detach_view(target_id)
	_spawn_collapse_from_event(board, event)


func _view_kept_for_death(board, unit_id: String) -> bool:
	if board.has_method("is_unit_dying") and bool(board.is_unit_dying(unit_id)):
		return true
	var held = board.get("_held_units")
	if typeof(held) == TYPE_DICTIONARY and (held as Dictionary).has(unit_id):
		return true
	return false


func _spawn_collapse_from_event(board, event: Dictionary) -> void:
	var cell_raw = event.get("cell", Vector2i(-1, -1))
	if typeof(cell_raw) != TYPE_VECTOR2I:
		return
	var cell: Vector2i = cell_raw
	if cell == Vector2i(-1, -1):
		return
	var is_hero := bool(event.get("is_hero_shield", false))
	var max_turns := maxi(0, int(event.get("max_turns", 0)))
	var remaining := maxi(0, int(event.get("remaining_turns", 0)))
	_spawn_collapse(
		board, cell, is_hero, ShieldArt.bead_count(is_hero, max_turns), remaining
	)


func _spawn_collapse(
	board, cell: Vector2i, is_hero: bool, beads: int, remaining: int
) -> void:
	if not is_instance_valid(board):
		return
	var tile_global: Rect2 = board.cell_global_rect(cell)
	if tile_global.size.x <= 1.0 or tile_global.size.y <= 1.0:
		return
	var factor := HERO_CELL_FILL if is_hero else PIECE_CELL_FILL
	var view_size := tile_global.size * factor
	var global_pos := tile_global.position + (tile_global.size - view_size) * 0.5
	var fx = ShieldViewScript.new()
	fx.name = "ProtectionShieldCollapse"
	fx.attached = false
	fx.position = board.get_global_transform().affine_inverse() * global_pos
	fx.size = view_size
	fx.setup_standalone(remaining, maxi(1, beads), is_hero)
	# 独立收拢放在贴地层（低于棋子 880/900、高于地块）：旧格罩收拢淡出时不盖住
	# 落点（如三合结果放回原格）的棋子或其徽记；缺省退回特效层。
	var layer = board.get("_ground_fx_layer")
	if not is_instance_valid(layer):
		layer = board.get("_fx_layer")
	if not is_instance_valid(layer):
		layer = board
	layer.add_child(fx)
	_collapses.append(fx)


## 免疫伤害反馈（反伤打到罩内攻击者等）：罩面淡金涟漪 + 刻度珠轻亮。
func play_immune(unit_id: String) -> void:
	var node = _shield_node(unit_id)
	if is_instance_valid(node):
		node.play_immune()


## 玩家试图选中被罩棋子：罩框亮一下（约 0.3 秒）。
func flash_blocked(unit_id: String) -> bool:
	var node = _shield_node(unit_id)
	if not is_instance_valid(node):
		return false
	node.play_blocked_flash()
	return true


func has_shield_view(unit_id: String) -> bool:
	return is_instance_valid(_shield_node(unit_id))


func shield_view(unit_id: String):
	return _shield_node(unit_id)


func active_view_count() -> int:
	return _views.size()


func collapse_count() -> int:
	var count := 0
	for node in _collapses:
		if is_instance_valid(node):
			count += 1
	return count


func _shield_node(unit_id: String):
	if unit_id == "" or not _views.has(unit_id):
		return null
	var desc = _views[unit_id]
	var node = desc.get("node", null) if typeof(desc) == TYPE_DICTIONARY else null
	return node if is_instance_valid(node) else null


func _detach_view(target_id: String) -> void:
	if not _views.has(target_id):
		return
	var desc = _views[target_id]
	_views.erase(target_id)
	var node = desc.get("node", null) if typeof(desc) == TYPE_DICTIONARY else null
	if is_instance_valid(node):
		node.queue_free()


func _clear_views() -> void:
	for target_id in _views.keys():
		var desc = _views[target_id]
		var node = desc.get("node", null) if typeof(desc) == TYPE_DICTIONARY else null
		if is_instance_valid(node):
			node.queue_free()
	_views.clear()


func _clear_collapses() -> void:
	for node in _collapses:
		if is_instance_valid(node):
			node.queue_free()
	_collapses.clear()


func _prune_collapses() -> void:
	var alive: Array = []
	for node in _collapses:
		if is_instance_valid(node):
			alive.append(node)
	_collapses = alive
