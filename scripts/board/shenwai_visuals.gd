extends RefCounted

## 身外化身表现控制器（纯表现层，共享契约 format 28）：
## - 从公开 units[].shenwai_caster_id / 顶层 shenwai_events 对账；
## - shenwai_events 是本局全量累积数组、shenwai_seq == events.size()；
##   _last_seq 语义 =「已消费事件条数」，sync 只播 events[_last_seq:count] 新增切片，
##   绝不在本地/房主/客机重播历史事件；
## - 客机 on_client_visual 由 online_turn_flow.shenwai_visual_requested 驱动，只作触发，
##   事件一律以 state 为准（信号带的数组与 state 同源，不另播一次）；
## - 本地/房主走 main_state_sync.sync_all() → sync(state)，三条路径都靠 sync 幂等；
## - 召唤 / 移动 / 攻击 / 消散全部入 combat_presentation_queue 串行 + 输入锁；
## - 客机只按公开事件回放，不本地掷骰 / 不算伤害 / 不预测 / 不回滚。

const ART := preload("res://scripts/art/shenwai_art.gd")
const FX_SCRIPT := preload("res://scripts/match/shenwai_fx.gd")

var _m = null
var _bound_state = null
## 已消费事件条数（= 上次同步时 state.shenwai_events.size()）。
var _last_seq := 0
## 分身 unit_id -> 最近已知逻辑格（消散事件没有 cell，用它定位金屑特效）。
var _clone_cells: Dictionary = {}


func setup(main) -> void:
	_m = main


func reset() -> void:
	_bound_state = null
	_last_seq = 0
	_clone_cells.clear()


## 客机：公开事件已随快照应用，信号只作触发；事件以 state 为准，sync 按已消费条数切片。
## 信号到达与随后的 _sync_all() 都调 sync(state)，同一条数只消费一次，不双播。
func on_client_visual(_events: Array) -> void:
	if _skip():
		return
	sync(_m._current_match_state())


## 本地/房主执行规则后的增量对账：条数未增长不会重播事件，只刷新分身格位。
func on_unit_moved(_unit_id: String, _from: Vector2i, _to: Vector2i) -> void:
	if _skip():
		return
	sync(_m._current_match_state())


func _skip() -> bool:
	if _m == null:
		return true
	if bool(_m.get("_rematch_in_progress")):
		return true
	var flow = _m.get("_online_turn_flow")
	if is_instance_valid(flow) and bool(flow.get("_suppress_rematch_visual")):
		return true
	return false


func sync(state) -> void:
	if _m == null or state == null:
		return
	if state != _bound_state:
		reset()
		_bound_state = state
	# 核心契约：shenwai_events 全量累积、shenwai_seq == size()。以条数为准消费新增切片。
	var raw = state.get("shenwai_events")
	var all_events: Array = (raw as Array) if typeof(raw) == TYPE_ARRAY else []
	var count := all_events.size()
	if count < _last_seq:
		# 重赛 / 新局归零：清掉上一局残留，等下一批事件再播。
		reset()
		return
	var events: Array = []
	if count > _last_seq:
		events = all_events.slice(_last_seq, count)
		_last_seq = count
	_remember_clone_cells(state)
	for event in events:
		if typeof(event) == TYPE_DICTIONARY:
			_play_event(event)


func _remember_clone_cells(state) -> void:
	if not state.has_method("get_units"):
		return
	for unit in state.get_units():
		if unit == null or not ART.is_clone(unit):
			continue
		var cell: Vector2i = unit.pos
		if cell != Vector2i(-1, -1):
			_clone_cells[str(unit.battle_unit_id)] = cell


func _play_event(event: Dictionary) -> void:
	if _skip() or not is_instance_valid(_m._board):
		return
	match str(event.get("type", "")):
		"shenwai_summon":
			_play_summon(event)
		"shenwai_move":
			_play_move(event)
		"shenwai_attack":
			_play_attack(event)
		"shenwai_dispel":
			_play_dispel(event)


## 召唤：施法者结印 → 金光散出 → 落格回弹（0.9s / estimate 1.0）。
func _play_summon(event: Dictionary) -> void:
	var caster_id := str(event.get("caster_id", ""))
	var raw_clones = event.get("clones", [])
	if caster_id == "" or typeof(raw_clones) != TYPE_ARRAY:
		return
	var clones: Array = []
	for item in raw_clones:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var local := _cell_local(_public_cell(item.get("cell")))
		if local != Vector2(-1.0, -1.0):
			clones.append(local)
	if clones.is_empty():
		return
	var caster := _cell_local(_caster_cell(caster_id))
	if caster == Vector2(-1.0, -1.0):
		caster = clones[0]
	_enqueue_fx("shenwai_summon", "shenwai_cast", caster, clones, ART.SUMMON_ESTIMATE)


## 移动：淡金残影滑步一格 + 落点轻尘（0.3s / estimate 0.4）。
func _play_move(event: Dictionary) -> void:
	var from := _cell_local(_public_cell(event.get("from")))
	var to := _cell_local(_public_cell(event.get("to")))
	if from == Vector2(-1.0, -1.0) or to == Vector2(-1.0, -1.0):
		return
	_enqueue_fx("shenwai_move", "shenwai_move", Vector2.ZERO, [from, to], ART.MOVE_ESTIMATE)


## 攻击：复用普攻前冲 / 红色弹道（0.4s / estimate 0.5），伤害数字在命中帧更新。
func _play_attack(event: Dictionary) -> void:
	var clone_id := str(event.get("clone_id", ""))
	var target_id := str(event.get("target_id", ""))
	var damage := int(event.get("damage", 0))
	if clone_id == "" or target_id == "" or damage <= 0:
		return
	var combat = _m.get("_combat_visuals")
	if combat == null:
		return
	var ranged := _is_ranged(clone_id)
	combat.enqueue_presentation("shenwai_attack", func() -> float:
		if not is_instance_valid(_m._board):
			return 0.0
		return _m._board.play_attack(
			clone_id, target_id, damage, ranged, -1, 0, false, ""
		)
	, ART.ATTACK_ESTIMATE)


func _is_ranged(clone_id: String) -> bool:
	var state = _m._current_match_state()
	if state == null or not state.has_method("find_unit"):
		return false
	var unit = state.find_unit(clone_id)
	return unit != null and int(unit.rng) > 1


## 消散：金屑淡出（0.25s / estimate 0.35）；分身已被移除时用最近已知格。
func _play_dispel(event: Dictionary) -> void:
	var clone_id := str(event.get("clone_id", ""))
	if clone_id == "":
		return
	var cell: Vector2i = _clone_cells.get(clone_id, Vector2i(-1, -1))
	if cell == Vector2i(-1, -1):
		return
	var center := _cell_local(cell)
	_enqueue_fx("shenwai_dispel", "shenwai_dispel", Vector2.ZERO, [center], ART.DISPEL_ESTIMATE)


func _enqueue_fx(
	kind: String, name: String, caster: Vector2, points: Array, estimate: float
) -> void:
	var combat = _m.get("_combat_visuals")
	if combat == null:
		return
	var font = _m._kai_font
	combat.enqueue_presentation(name, func() -> float:
		if not is_instance_valid(_m._board):
			return 0.0
		var fx = FX_SCRIPT.new()
		fx.name = name
		_m._board.add_fx(fx)
		fx.configure(kind, caster, points, font)
		return fx.play()
	, estimate)


## 公开事件的格子：本地 Vector2i / 快照 {col,row} / 数组 [col,row]。
static func _public_cell(raw) -> Vector2i:
	if typeof(raw) == TYPE_VECTOR2I:
		return raw
	if raw is Array and (raw as Array).size() >= 2:
		return Vector2i(int(raw[0]), int(raw[1]))
	if typeof(raw) == TYPE_DICTIONARY:
		return Vector2i(int(raw.get("col", -1)), int(raw.get("row", -1)))
	return Vector2i(-1, -1)


func _cell_local(cell: Vector2i) -> Vector2:
	if cell == Vector2i(-1, -1) or not is_instance_valid(_m._board):
		return Vector2(-1.0, -1.0)
	if not _m._board.has_method("cell_global_rect"):
		return Vector2(-1.0, -1.0)
	var global_pos: Vector2 = _m._board.cell_global_rect(cell).get_center()
	return _m._board.get_global_transform().affine_inverse() * global_pos


func _caster_cell(caster_id: String) -> Vector2i:
	var state = _m._current_match_state()
	if state != null and state.has_method("find_unit"):
		var unit = state.find_unit(caster_id)
		if unit != null:
			return unit.pos
	if is_instance_valid(_m._board) and _m._board.has_method("unit_cell"):
		return _m._board.unit_cell(caster_id)
	return Vector2i(-1, -1)
