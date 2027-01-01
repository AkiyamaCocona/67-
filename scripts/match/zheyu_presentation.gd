extends RefCounted

## 哲宇·炎之男 / 通用冻结客机表现调度（纯表现层，状态驱动；format 37）：
## 只读权威快照镜像公开的 three_point_seq / three_point_events[]（17 字段）与
## freeze_seq / freeze_events[]（9 字段），按 [before:after] 新切片回放一次；
## 与战斗表现队列串行（入队 kind="three_point" / "freeze"），不重播不双播、
## seq 回退（重赛 / 新局）reset；无新命令 / 无新同步 signal / 无新隐藏信息，
## 客机不本地掷骰 / 不预测 / 不回滚。180° 只翻格位坐标、不旋转文字与图案。

const ZHEYU_FORMAT := preload("res://core/net/match_snapshot_format_zheyu.gd")
const ThreePointFx := preload("res://scripts/board/three_point_fx.gd")
const FreezeFx := preload("res://scripts/board/freeze_fx.gd")

## 让位路径虽不入队，估算取统一篮架最长分支（空心入网 1.50s > 打铁 ≈1.1548s），保证全锁口径一致。
const THREE_POINT_ESTIMATE := ThreePointFx.DURATION
const FREEZE_ESTIMATE := 0.50
const BOARD_MAX := 7

var _m = null
var _three_point_seq := 0
var _freeze_seq := 0
var _three_point_seen: Dictionary = {}
var _freeze_seen: Dictionary = {}


func setup(main) -> void:
	_m = main


func reset() -> void:
	_three_point_seq = 0
	_freeze_seq = 0
	_three_point_seen.clear()
	_freeze_seen.clear()


## 重赛 / 新局首帧：只把游标推到当前 seq，不回放旧事件（避免后续快照重播）。
func sync_without_play(state) -> void:
	reset()
	if state == null:
		return
	_three_point_seq = ZHEYU_FORMAT.three_point_seq_of(state)
	_freeze_seq = ZHEYU_FORMAT.freeze_seq_of(state)


## 客机快照应用后统一检查两组公开事件；seq 未增长即返回。
func check(state) -> void:
	if state == null:
		return
	_check_three_point(state)
	_check_freeze(state)


func _check_three_point(state) -> void:
	var seq := ZHEYU_FORMAT.three_point_seq_of(state)
	if seq < _three_point_seq:
		_three_point_seq = 0
		_three_point_seen.clear()
	if seq <= _three_point_seq:
		return
	var events := ZHEYU_FORMAT.three_point_events_of(state)
	var start := maxi(0, _three_point_seq)
	var end := mini(seq, events.size())
	_three_point_seq = seq
	for i in range(start, end):
		var raw = events[i]
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var event: Dictionary = raw
		if not ZHEYU_FORMAT.THREE_POINT_EVENT_TYPES.has(str(event.get("type", ""))):
			continue
		var key := three_point_event_key(i, event)
		if _three_point_seen.has(key):
			continue
		_three_point_seen[key] = true
		on_three_point_event(event)


func _check_freeze(state) -> void:
	var seq := ZHEYU_FORMAT.freeze_seq_of(state)
	if seq < _freeze_seq:
		_freeze_seq = 0
		_freeze_seen.clear()
	if seq <= _freeze_seq:
		return
	var events := ZHEYU_FORMAT.freeze_events_of(state)
	var start := maxi(0, _freeze_seq)
	var end := mini(seq, events.size())
	_freeze_seq = seq
	for i in range(start, end):
		var raw = events[i]
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var event: Dictionary = raw
		if not ZHEYU_FORMAT.FREEZE_EVENT_TYPES.has(str(event.get("type", ""))):
			continue
		var key := freeze_event_key(i, event)
		if _freeze_seen.has(key):
			continue
		_freeze_seen[key] = true
		on_freeze_event(event)


## cast 是无目标施法光效（cell = 施法者格）；shot 命中 / 打铁由 caster→target_cell 弧线呈现。
func on_three_point_event(event: Dictionary) -> void:
	var board = _board()
	if not is_instance_valid(board) or not board.has_method("cell_global_center") \
		or not board.has_method("cell_global_rect"):
		return
	var from := public_cell(event.get("cell"))
	if not _valid_cell(from):
		return
	var to := public_cell(event.get("target_cell"))
	if not _valid_cell(to):
		to = from
	var rect: Rect2 = board.cell_global_rect(to)
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var from_center: Vector2 = board.cell_global_center(from)
	var to_center: Vector2 = board.cell_global_center(to)
	var hit := str(event.get("type", "")) == "three_point_shot" and bool(event.get("hit", false))
	var cast := str(event.get("type", "")) == "three_point_cast"
	var cell_size := minf(rect.size.x, rect.size.y)
	var visual_seed := ThreePointFx.bounce_seed(event)
	var play := func() -> float:
		return _play_three_point(board, from_center, to_center, cell_size, hit, cast, visual_seed)
	_enqueue("three_point", play, THREE_POINT_ESTIMATE)


func _play_three_point(board, from_center: Vector2, to_center: Vector2,
		cell_size: float, hit: bool, cast: bool, visual_seed: int = 0) -> float:
	if not is_instance_valid(board) or not board.has_method("add_fx"):
		return 0.0
	var fx = ThreePointFx.new()
	board.add_fx(fx)
	if cast:
		fx.play(board, to_center, to_center, cell_size, true)
	else:
		fx.play(board, from_center, to_center, cell_size, hit, visual_seed)
	return fx.duration()


## freeze_applied 亮冰封霜环；expired / cleared 播淡出霜纹（均不入规则、不改状态）。
func on_freeze_event(event: Dictionary) -> void:
	var board = _board()
	if not is_instance_valid(board) or not board.has_method("cell_global_center") \
		or not board.has_method("cell_global_rect"):
		return
	var cell := public_cell(event.get("cell"))
	if not _valid_cell(cell):
		return
	var rect: Rect2 = board.cell_global_rect(cell)
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var center: Vector2 = board.cell_global_center(cell)
	var cell_size := minf(rect.size.x, rect.size.y)
	var applied := str(event.get("type", "")) == "freeze_applied"
	var play := func() -> float:
		return _play_freeze(board, center, cell_size, applied)
	_enqueue("freeze", play, FREEZE_ESTIMATE)


func _play_freeze(board, center: Vector2, cell_size: float, applied: bool) -> float:
	if not is_instance_valid(board) or not board.has_method("add_fx"):
		return 0.0
	var fx = FreezeFx.new()
	board.add_fx(fx)
	fx.play(board, center, cell_size, applied)
	return fx.duration()


func _enqueue(kind: String, play: Callable, estimate: float) -> void:
	var visuals = _combat_visuals()
	if visuals != null:
		# 主场景已由 sync_all → main_combat_visuals.check_three_point / check_freeze
		# 统一驱动表现时让位，避免同一公开事件双播（本调度仍记录游标，幂等）。
		if (kind == "three_point" and visuals.has_method("check_three_point")) \
			or (kind == "freeze" and visuals.has_method("check_freeze")):
			return
		if visuals.has_method("_enqueue"):
			visuals.call("_enqueue", kind, play, estimate)
			return
	if play.is_valid():
		play.call()


func _combat_visuals():
	return _m.get("_combat_visuals") if _m != null else null


func _board():
	return _m._board if _m != null else null


func _valid_cell(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.x <= BOARD_MAX and cell.y >= 0 and cell.y <= BOARD_MAX


static func public_cell(raw) -> Vector2i:
	if typeof(raw) == TYPE_VECTOR2I:
		return raw
	if raw is Array and (raw as Array).size() >= 2:
		return Vector2i(int(raw[0]), int(raw[1]))
	if typeof(raw) == TYPE_DICTIONARY:
		return Vector2i(int(raw.get("col", -1)), int(raw.get("row", -1)))
	return Vector2i(-1, -1)


## 去重键含索引与事件完整字段内容、不含 seq：全量累积快照重投不重播。
static func three_point_event_key(index: int, event: Dictionary) -> String:
	var key := str(index)
	for field in ZHEYU_FORMAT.THREE_POINT_EVENT_FIELDS:
		key += "|" + str(event.get(field, ""))
	return key


static func freeze_event_key(index: int, event: Dictionary) -> String:
	var key := str(index)
	for field in ZHEYU_FORMAT.FREEZE_EVENT_FIELDS:
		key += "|" + str(event.get(field, ""))
	return key
