extends RefCounted

## 安检墙表现控制器（纯表现层，状态驱动，无新 signal / 无隐藏信息）：
## - 只读权威/镜像状态的公开 wall_events（全量累积，seq == size）与 board.all_walls()；
## - 记录已消费事件条数 _consumed：只回放新增切片，同长度不重播；数组变短 / 重赛 / 重置 →
##   清空墙视图与游标；旧 format 30 快照无事件不播；
## - spawn → 升起淡入 0.30s；damaged → 攻击者普攻（近战前冲 / 远程弹道）命中帧墙红闪 +
##   轻震 + 飘伤害数字 + HP 更新为事件 hp；destroyed → 淡出墨烟 0.32s 后释放视图；
## - 全部入 combat_presentation_queue 串行 + 全锁输入（设置/ESC 例外）+ 1s 超时兜底；
## - 本地/房主与客机共用同一路径（sync 在 main_state_sync.sync_all 中调用）；客机不预测。

const WALL_ATTACK_FX := preload("res://scripts/match/wall_attack_fx.gd")

const SPAWN_ESTIMATE := 0.35
const DAMAGED_ESTIMATE := 1.0
const DESTROYED_ESTIMATE := 0.35

var _m = null
var _bound_state = null
## 已消费的 wall_events 条数（= 上次同步时数组长度）。
var _consumed := 0
## 正在等待/播放销毁动画的墙：状态已无该墙，但视图保留到动画结束。
var _destroying: Dictionary = {}


func setup(main) -> void:
	_m = main


func reset() -> void:
	_consumed = 0
	_bound_state = null
	_destroying.clear()
	var board = _board()
	if is_instance_valid(board) and board.has_method("wall_manager"):
		var manager = board.wall_manager()
		if manager != null:
			manager.clear()


## 状态同步入口（本地 / 房主 / 客机同一路径）；任何一次 sync 后不漏播、不重播。
func sync(state) -> void:
	if _m == null:
		return
	var board = _board()
	if state == null or not is_instance_valid(board):
		if _bound_state != null:
			reset()
		return
	if state != _bound_state:
		reset()
		_bound_state = state
	var raw_events = state.get("wall_events")
	var all_events: Array = raw_events if typeof(raw_events) == TYPE_ARRAY else []
	var count := all_events.size()
	if count < _consumed:
		# 重赛/新局/事件清空：静默清空层与游标。
		reset()
		_bound_state = state
		all_events = []
		count = 0
	var events: Array = []
	if count > _consumed:
		events = all_events.slice(_consumed, count)
		_consumed = count
	_prune_destroying(board)
	var hp_touched: Dictionary = {}
	for event in events:
		if typeof(event) == TYPE_DICTIONARY:
			_play_event(event, hp_touched)
	if board.has_method("sync_walls"):
		board.sync_walls(_state_wall_entries(state), hp_touched, _destroying)


func _state_wall_entries(state) -> Array:
	if state == null or state.board == null:
		return []
	if state.board.has_method("all_walls"):
		return state.board.all_walls()
	return []


func _play_event(event: Dictionary, hp_touched: Dictionary) -> void:
	match str(event.get("type", "")):
		"spawn":
			_play_spawn(event)
		"damaged":
			_play_damaged(event, hp_touched)
		"destroyed":
			_play_destroyed(event)


func _play_spawn(event: Dictionary) -> void:
	var wall_id := str(event.get("wall_id", ""))
	if wall_id == "":
		return
	var cells := _cells_of(event.get("cells", []))
	var hp := maxi(0, int(event.get("hp", 0)))
	var max_hp := maxi(1, int(event.get("max_hp", hp)))
	var view = _ensure_event_view(
		wall_id, str(event.get("owner_side", "")), cells, hp, max_hp
	)
	var combat = _combat()
	if combat == null:
		return
	if is_instance_valid(view) and view.has_method("await_spawn"):
		view.await_spawn()
	combat.enqueue_presentation("wall_spawn", func() -> float:
		var v = _view_now(wall_id)
		if not is_instance_valid(v):
			return 0.0
		return float(v.play_appear())
	, SPAWN_ESTIMATE)


func _play_damaged(event: Dictionary, hp_touched: Dictionary) -> void:
	var wall_id := str(event.get("wall_id", ""))
	if wall_id == "":
		return
	hp_touched[wall_id] = true
	var cells := _cells_of(event.get("cells", []))
	var hp := maxi(0, int(event.get("hp", 0)))
	var max_hp := maxi(1, int(event.get("max_hp", 1)))
	var damage := maxi(0, int(event.get("damage", 0)))
	var target_cell := public_cell(event.get("target_cell"))
	var attacker_id := str(event.get("attacker_id", ""))
	var ranged := bool(event.get("ranged", false))
	# 事件回放新建视图时用受击前血量，命中帧再落到事件 hp。
	_ensure_event_view(
		wall_id, str(event.get("owner_side", "")), cells,
		mini(max_hp, hp + damage), max_hp
	)
	var combat = _combat()
	if combat == null:
		return
	combat.enqueue_presentation("wall_damaged", func() -> float:
		var v = _view_now(wall_id)
		if not is_instance_valid(v):
			return 0.0
		return WALL_ATTACK_FX.play_hit(
			_board(), attacker_id, v, target_cell, damage, hp, max_hp, ranged
		)
	, DAMAGED_ESTIMATE)


func _play_destroyed(event: Dictionary) -> void:
	var wall_id := str(event.get("wall_id", ""))
	if wall_id == "":
		return
	var cells := _cells_of(event.get("cells", []))
	# 正常路径下视图已由 spawn/damaged 事件或状态同步建好（ensure_event_view 不会覆盖已有视图）；
	# 仅当事件历史缺视图时兜底新建：不假定每格血量（数据驱动 hp_per_cell），max_hp 用 1。
	_ensure_event_view(wall_id, str(event.get("owner_side", "")), cells, 0, 1)
	_destroying[wall_id] = true
	var combat = _combat()
	if combat == null:
		var direct = _view_now(wall_id)
		if is_instance_valid(direct):
			if not direct.destroy_finished.is_connected(_on_destroy_finished):
				direct.destroy_finished.connect(_on_destroy_finished)
			direct.play_destroy()
		return
	combat.enqueue_presentation("wall_destroyed", func() -> float:
		var v = _view_now(wall_id)
		if not is_instance_valid(v):
			_destroying.erase(wall_id)
			return 0.0
		if not v.destroy_finished.is_connected(_on_destroy_finished):
			v.destroy_finished.connect(_on_destroy_finished)
		return float(v.play_destroy())
	, DESTROYED_ESTIMATE)


func _ensure_event_view(
	wall_id: String, owner_side: String, cells: Array, hp_value: int, max_hp_value: int
):
	var board = _board()
	if not is_instance_valid(board):
		return null
	var manager = board.wall_manager() if board.has_method("wall_manager") else null
	if manager == null:
		return null
	return manager.ensure_event_view(wall_id, owner_side, cells, hp_value, max_hp_value)


func _view_now(wall_id: String):
	var board = _board()
	if not is_instance_valid(board) or not board.has_method("wall_view"):
		return null
	var view = board.wall_view(wall_id)
	return view if is_instance_valid(view) else null


func _prune_destroying(board) -> void:
	if _destroying.is_empty():
		return
	for key in _destroying.keys():
		var wall_id := str(key)
		var view = null
		if is_instance_valid(board) and board.has_method("wall_view"):
			view = board.wall_view(wall_id)
		if not is_instance_valid(view):
			_destroying.erase(wall_id)


func _on_destroy_finished(wall_id: String) -> void:
	_destroying.erase(str(wall_id))


func _board():
	return _m._board if _m != null else null


func _combat():
	return _m.get("_combat_visuals") if _m != null else null


## 公开格子：内部 Vector2i / 快照 {col,row} / 数组 [col,row]；哨兵 (-1,-1)。
static func public_cell(raw) -> Vector2i:
	if typeof(raw) == TYPE_VECTOR2I:
		return raw
	if raw is Array and (raw as Array).size() >= 2:
		return Vector2i(int(raw[0]), int(raw[1]))
	if typeof(raw) == TYPE_DICTIONARY:
		return Vector2i(int(raw.get("col", -1)), int(raw.get("row", -1)))
	return Vector2i(-1, -1)


static func _cells_of(raw) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	for item in raw:
		var cell := public_cell(item)
		if cell == Vector2i(-1, -1) or out.has(cell):
			continue
		out.append(cell)
	return out
