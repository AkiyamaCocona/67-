extends RefCounted

## 法天象地表现控制器（纯表现层，2026-12-19）：
## - 从权威/镜像状态的公开字段 units[].fatian / fatian_seq / fatian_events 对账整块法相视图；
## - 复用 combat_presentation_queue 串行播放 2.4s 切换 / 0.9s 变回；落定帧解锁输入由队列负责；
## - 绿格（加粗描边+柔光呼吸+淡填充）与攻击范围红框准星（宝器射程 R：40/72）只做显示；
## - 3×3 整圈外边框按棋盘单位视图公开显示标记着色（可行动绿/敌方红/其余金）；
## - 客机按公开事件镜像，不本地执行规则、不预测；重赛/返回大厅静默清空。

const FatianDataScript := preload("res://core/rules/fatian_rules_data.gd")
const FormViewScript := preload("res://scripts/board/fatian_form_view.gd")
const BadgeViewScript := preload("res://scripts/board/fatian_badge_view.gd")
const FrameViewScript := preload("res://scripts/board/fatian_frame_view.gd")
const ArtScript := preload("res://scripts/art/fatian_art.gd")
const PIECE_ART_ASSETS := preload("res://scripts/art/piece_art_assets.gd")
const PIECE_ART := preload("res://scripts/art/piece_art.gd")
const STATUS_SEAL_VIEW := preload("res://scripts/art/status_seal_view.gd")
const IMMOBILIZE_RULES := preload("res://core/rules/immobilize_rules.gd")

## cast estimate 2.5s（超时 3s 由队列 TIMEOUT_PAD=1.0 兜底）；revert estimate 1.0s。
const CAST_ESTIMATE := 2.5
const REVERT_ESTIMATE := 1.0

var _m = null
var _bound_state = null
var _last_seq := 0
## unit_id -> {node, center}
var _views: Dictionary = {}
## 已收到变回事件、动画尚未播完的单位（避免队列排队期间视图被提前回收）。
var _reverting: Dictionary = {}
## 当前由法天象地单位驱动的绿格/攻击格（逻辑坐标数组）。
var _green_cells: Array = []
var _attack_cells: Array = []


func setup(main) -> void:
	_m = main


func reset() -> void:
	_clear_views()
	_bound_state = null
	_last_seq = 0
	_reverting.clear()
	_green_cells = []
	_attack_cells = []


func on_client_visual(events: Array) -> void:
	# 客机镜像：公开事件已随快照应用到状态，这里只触发一次对账播放（幂等靠 seq）。
	if _m == null or events.is_empty():
		return
	if bool(_m.get("_rematch_in_progress")):
		return
	var flow = _m.get("_online_turn_flow")
	if is_instance_valid(flow) and bool(flow.get("_suppress_rematch_visual")):
		return
	sync(_m._current_match_state())


## 本地/热座、联机房主移动成功后的增量对账：与客机 on_client_visual 走同一 sync 路径。
## unit_moved 只由本地/房主执行规则时发出（客机只发命令、不本地提交移动），故不会双播；
## 这里立刻按公开 units[].fatian.center / footprint 重定位九宫与整块法相视图，
## 不再等结束回合（turn_started → _sync_all）才刷新，与对手端实时一致。
## fatian_move 事件由 _play_event 忽略（只刷新位置），不重播 cast/revert、不破坏 I1 输入锁/队列。
func on_unit_moved(_unit_id: String, _from: Vector2i, _to: Vector2i) -> void:
	if _m == null:
		return
	if bool(_m.get("_rematch_in_progress")):
		return
	var flow = _m.get("_online_turn_flow")
	if is_instance_valid(flow) and bool(flow.get("_suppress_rematch_visual")):
		return
	sync(_m._current_match_state())


func sync(state) -> void:
	if _m == null:
		return
	var board = _m.get("_board")
	if state == null or not is_instance_valid(board):
		return
	if state != _bound_state:
		_clear_views()
		_reverting.clear()
		_bound_state = state
		_last_seq = 0

	var seq := int(state.fatian_seq)
	var events: Array = []
	if seq > _last_seq:
		var raw = state.fatian_events
		events = (raw as Array).duplicate(true) if typeof(raw) == TYPE_ARRAY else []
		_last_seq = seq
	elif seq < _last_seq:
		_clear_views()
		_last_seq = 0

	# 先建好视图（_ensure_view 只创建/定位），再按公开事件入队播放：cast/revert 都走
	# combat_presentation_queue，展开期队列 busy、输入锁生效，两者不双播。
	var active_ids: Dictionary = {}
	for unit in state.get_units():
		if unit == null or not FatianDataScript.is_active(unit):
			continue
		var unit_id := str(unit.battle_unit_id)
		active_ids[unit_id] = true
		var view = _ensure_view(board, unit, unit_id)
		_refresh_view(view, unit, board)

	# 事件驱动动画：cast 入队切换，revert 入队变回；move 只刷新位置。
	for event in events:
		if typeof(event) != TYPE_DICTIONARY:
			continue
		_play_event(event, board)

	# 视图对账：只保留仍 active 的单位与变回动画尚未落定的单位。
	# 一旦 phase=done，立即在本轮回收三视图（大图/徽记/边框），
	# 不再等下一轮 sync——否则变回 1×1 后边框/HP/ATK/关键词会残留（用户 2026-12-20 反馈）。
	for unit_id in _views.keys():
		if active_ids.has(unit_id):
			continue
		var desc := _views[unit_id] as Dictionary
		var node = desc.get("node", null)
		var animating: bool = is_instance_valid(node) and node.has_method("is_animating") \
			and bool(node.is_animating())
		var revert_pending: bool = _reverting.has(unit_id) \
			and is_instance_valid(node) and str(node.get("phase")) != "done"
		if animating or revert_pending:
			continue
		for view_key in ["node", "badge", "frame"]:
			var view = desc.get(view_key, null)
			if is_instance_valid(view):
				view.queue_free()
		_views.erase(unit_id)
		_reverting.erase(unit_id)

	_refresh_highlights(board, state)


func _play_event(event: Dictionary, board) -> void:
	var kind := str(event.get("type", ""))
	var unit_id := str(event.get("caster_id", event.get("unit_id", "")))
	var view_desc = _views.get(unit_id, null)
	var node = view_desc.get("node", null) if view_desc != null else null
	if not is_instance_valid(node):
		return
	var combat = _m.get("_combat_visuals")
	if combat == null:
		return
	if kind == "fatian_cast":
		combat.enqueue_presentation("fatian_cast", func() -> float:
			if not is_instance_valid(node):
				return 0.0
			return node.play_cast()
		, CAST_ESTIMATE)
	elif kind == "fatian_revert":
		# 记录待播变回，动画排队期间视图不被回收；播完在 done 时清理。
		_reverting[unit_id] = true
		combat.enqueue_presentation("fatian_revert", func() -> float:
			if not is_instance_valid(node):
				_reverting.erase(unit_id)
				return 0.0
			return node.play_revert()
		, REVERT_ESTIMATE)


func _ensure_view(board, unit, unit_id: String):
	var desc = _views.get(unit_id, null)
	if desc != null and is_instance_valid((desc as Dictionary).get("node", null)):
		return desc["node"]
	var node = FormViewScript.new()
	node.name = "FatianForm"
	node.z_index = ArtScript.Z_FORM
	var badge = BadgeViewScript.new()
	badge.name = "FatianBadges"
	badge.z_index = ArtScript.Z_BADGES
	badge.bind_form(node)
	# 3×3 整圈外边框：按状态着色；z 与绿格同为 Z_HIGHLIGHT，低于徽记层。
	var frame = FrameViewScript.new()
	frame.name = "FatianFrame"
	frame.z_index = ArtScript.Z_HIGHLIGHT
	# 变回 1×1 时由 FormView 统一隐藏/恢复徽记层与外边框，避免残留。
	node.bind_overlays(badge, frame)
	var layer = board.get("_fatian_layer")
	if not is_instance_valid(layer):
		layer = board
	layer.add_child(node)
	# 徽记层在绿格高亮（board.gd 内 z=Z_HIGHLIGHT）之上、整块法相大图之上。
	layer.add_child(badge)
	layer.add_child(frame)
	# 三视图按 3×3 包围盒定位（configure 内），用默认左上锚点，不能 FULL_RECT。
	_views[unit_id] = {"node": node, "badge": badge, "frame": frame, "center": Vector2i(-1, -1)}
	# 不在这里直接 play_cast()：cast 动画统一由 sync 的公开事件入队，走表现队列并锁输入。
	return node


func _refresh_view(view, unit, board) -> void:
	if not is_instance_valid(view) or not board.has_method("cell_local_rect"):
		return
	var center := FatianDataScript.center_of(unit)
	var cells: Array = []
	for cell in FatianDataScript.footprint_cells_for(unit):
		cells.append(board.cell_local_rect(cell))
	if cells.is_empty():
		return
	var config = _m.get_node_or_null("/root/ConfigDB")
	var piece: Dictionary = config.get_piece(str(unit.def_id)) if config != null else {}
	var texture := PIECE_ART_ASSETS.fatian_texture(piece)
	var font = _m._kai_font
	var faction_color := Color("#3f493f")
	if _m != null and _m.has_method("_faction_color"):
		faction_color = _m._faction_color(piece)
	var pal: Dictionary = PIECE_ART.palette(piece, faction_color)
	var desc: Dictionary = _views.get(str(unit.battle_unit_id), {})
	var center_index := 0
	for i in FatianDataScript.footprint_cells_for(unit):
		if i == center:
			center_index = cells.find(board.cell_local_rect(i))
			break
	desc["center"] = center
	_views[str(unit.battle_unit_id)] = desc
	view.configure(
		cells, center_index, texture, font,
		int(unit.hp), int(unit.atk), -1, -1, int(unit.max_hp)
	)
	# 中心徽记层：公开 hp/max_hp/atk + 状态印章顺序 + 关键词层数（decisions/0040）。
	# max_hp 用于 HP 角标满血白 / 受伤红；base_hp/base_atk 仍 -1、不显加成绿字。
	var badge = desc.get("badge", null)
	if is_instance_valid(badge):
		badge.configure(cells, center_index, font, pal)
		badge.set_stats(int(unit.hp), int(unit.atk), -1, -1, int(unit.max_hp))
		badge.set_seals(_status_keys_for(unit))
		var raw_kw: Variant = unit.get("keyword_stacks")
		badge.set_keywords(
			raw_kw if typeof(raw_kw) == TYPE_DICTIONARY else {},
			bool(unit.get("entered_board_this_turn"))
		)
	# 3×3 外边框按棋盘单位视图的公开显示标记实时着色（敌方红/可行动绿/其余金）。
	var frame = desc.get("frame", null)
	if is_instance_valid(frame):
		frame.configure(cells, board, str(unit.battle_unit_id))


## 状态印章键（定身 / 金刚不坏）：只读公开字段与 unit 状态，与棋盘令牌同口径。
static func _status_keys_for(unit) -> Array:
	if unit == null:
		return []
	return STATUS_SEAL_VIEW.resolved_keys(
		IMMOBILIZE_RULES.is_immobilized(unit),
		STATUS_SEAL_VIEW.has_jingang(unit),
		STATUS_SEAL_VIEW.status_order(unit)
	)


## 从多个法天象地单位里选出当前应高亮的一个：
## - 联机按 local_side（客机操作己方），本地/热座按 active_side（当前行动方）；
## - 没有该侧单位时回退到任一存活形态单位，兼容「只有一个形态单位且属于对方」的场景。
## 纯函数（只读公开单位 side），供单测直接验证双方共存时的选择。
static func actionable_fatian_id(unit_ids: Array, state, control_side: String) -> String:
	var fallback := ""
	for raw_id in unit_ids:
		var unit_id := str(raw_id)
		var unit = state.find_unit(unit_id) if state != null else null
		if unit == null:
			continue
		if str(unit.side) == control_side:
			return unit_id
		if fallback == "":
			fallback = unit_id
	return fallback


## 绿格/攻击格：只对当前可操作方的形态单位生效；半透明金描边不填充、层级令牌之上徽记之下。
func _refresh_highlights(board, state) -> void:
	var control_side := str(state.active_side) if state != null else ""
	if _m != null and bool(_m.get("_online")) and _m._net != null:
		control_side = str(_m._net.local_side)
	# 变回中的单位已不是法天象地：不能继续驱动绿格/攻击格，否则 1×1 时仍残留高亮。
	var active_view_ids: Array = []
	for unit_id in _views.keys():
		var unit = state.find_unit(unit_id) if state != null else null
		if unit != null and FatianDataScript.is_active(unit):
			active_view_ids.append(unit_id)
	var caster_id := actionable_fatian_id(active_view_ids, state, control_side)
	# 高亮层按棋盘公开目标字典直接绘制（绿格/攻击格由移动/攻击手势维护并刷新）。
	if board.has_method("set_fatian_active_id"):
		board.set_fatian_active_id(caster_id)
	_green_cells = []
	var move = board.get("_move_targets")
	if caster_id != "" and typeof(move) == TYPE_DICTIONARY and not (move as Dictionary).is_empty():
		_green_cells = (move as Dictionary).keys()
	_attack_cells = []
	var range = board.get("_attack_range_cells")
	if caster_id != "" and typeof(range) == TYPE_DICTIONARY and not (range as Dictionary).is_empty():
		_attack_cells = (range as Dictionary).keys()
	board.refresh_fatian_highlight()


func _clear_views() -> void:
	for key in _views.keys():
		var desc := _views[key] as Dictionary
		for view_key in ["node", "badge", "frame"]:
			var node = desc.get(view_key, null)
			if is_instance_valid(node):
				node.queue_free()
	_views.clear()
