extends Control

## 备战席（2 行 × 4 列，共 8 格）：贴在商店面板下沿。
##
## 只看图与转发输入：格子复用棋盘的 jade_tile 材质，尺寸/间隙/是否有边框都
## 跟随当前盘面样式。空格接受商店拖拽；有棋子的格子按下即开始拖到友方区域。

signal slot_pressed(index: int)
signal locked_slot_pressed(index: int)
signal drag_started(index: int, piece_id: String)
signal chest_drag_started(index: int)
signal chest_pressed(index: int)
signal chest_left_pressed(index: int)
signal chest_spawned(index: int)
## 指针进入/离开某个备战格：介绍框等被动提示层用。
signal slot_hovered(index: int)
signal slot_unhovered(index: int)

const TILE_SCRIPT := preload("res://scripts/jade_tile.gd")
const BOARD_SCRIPT := preload("res://scripts/board.gd")
const BENCH_LAYOUT := preload("res://scripts/bench/bench_layout.gd")
const BENCH_FRAME := preload("res://scripts/bench/bench_frame.gd")
const BENCH_ART := preload("res://scripts/bench/bench_art.gd")
const BENCH_BUILD := preload("res://scripts/bench/bench_build.gd")
const BENCH_INPUT := preload("res://scripts/bench/bench_input.gd")
const PIECE_VIEW_SCRIPT := preload("res://scripts/art/piece_view.gd")
const CHEST_VIEW_SCRIPT := preload("res://scripts/art/chest_view.gd")
const LOCK_VIEW_SCRIPT := preload("res://scripts/art/bench_lock_view.gd")
const UiLayers := preload("res://scripts/ui/ui_layers.gd")

const ENTRANCE_DELAY := 0.40

var _frame: ColorRect
var _tiles: Array = []
var _piece_views: Array = []
var _chest_views: Array = []
var _lock_views: Array = []
var _hits: Array = []
var _pieces: Array[String] = []
var _chest_flags: Array[bool] = []
var _locked_flags: Array[bool] = []
var _lock_costs: Array[int] = []
var _hidden_flags: Array[bool] = []
var _suppress_spawn := false
var _dimmed_index := -1
var _metrics: Dictionary = {}
var _style := 0
var _has_frame := false
var _entrance_tween: Tween
var _frame_layout = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = UiLayers.BENCH
	_build()
	_frame_layout = BENCH_FRAME.new()
	_frame_layout.setup(self)
	play_entrance()


func _build() -> void:
	BENCH_BUILD.build(self)


func _on_slot_input(event: InputEvent, index: int) -> void:
	BENCH_INPUT.on_slot_input(self, event, index)


## 备战席几何（未缩放）：外框尺寸与内边带宽度。main 用它计算对齐/兜底缩放。
static func metrics_for(board_size: float, style_value: int) -> Dictionary:
	var board_metrics: Dictionary = BOARD_SCRIPT.tile_metrics(style_value, board_size)
	var has_frame: bool = BOARD_SCRIPT.has_frame_for_style(style_value)
	var pad_ratio: float = BOARD_SCRIPT.frame_pad_ratio_for_style(style_value)
	var metrics: Dictionary = BENCH_LAYOUT.metrics_for(board_metrics, has_frame, pad_ratio)
	metrics["has_frame"] = has_frame
	return metrics


## 备战席外框尺寸（未缩放）。main 用它计算是否需要在窄屏上等比缩小。
static func size_for(board_size: float, style_value: int) -> Vector2:
	return metrics_for(board_size, style_value)["size"]


## 以左上角为锚点重排：格子仍保持与棋盘相同的格距与瓷砖尺寸。
func layout_for(origin: Vector2, board_size: float, style_value: int) -> void:
	_frame_layout.layout_for(origin, board_size, style_value)


# ---------------------------------------------------------------------------
# Contents
# ---------------------------------------------------------------------------

## entries: 8 个 {empty, piece, color, star, hp, atk}（piece 为 ConfigDB 棋子字典）。
func set_slots(entries: Array) -> void:
	for i in _piece_views.size():
		var view = _piece_views[i]
		var chest = _chest_views[i]
		var entry = entries[i] if i < entries.size() else {}
		var was_chest := _chest_flags[i]
		var is_chest: bool = typeof(entry) == TYPE_DICTIONARY \
			and str(entry.get("kind", "")) == "chest"
		if is_chest:
			_pieces[i] = ""
			_chest_flags[i] = true
			view.visible = false
			view.modulate = Color.WHITE
			chest.visible = not _hidden_flags[i]
			chest.set_rarity(int(entry.get("rarity", 1)))
			_apply_chest_dim(i, chest)
			var hint := "右键打开宝箱 · 稀有度 %s" % _rarity_text(int(entry.get("rarity", 1)))
			if bool(entry.get("opened", false)):
				hint = "请先选择宝箱中的奖励"
			_hits[i].tooltip_text = hint
			if not was_chest and not _suppress_spawn:
				chest.play_spawn()
				chest_spawned.emit(i)
			continue
		_chest_flags[i] = false
		chest.visible = false
		_hits[i].tooltip_text = ""
		var piece: Dictionary = entry.get("piece", {}) if typeof(entry) == TYPE_DICTIONARY else {}
		var piece_id := str(entry.get("piece_id", "")) if typeof(entry) == TYPE_DICTIONARY else ""
		if piece.is_empty() or piece_id == "":
			_pieces[i] = ""
			view.visible = false
			view.modulate = Color.WHITE
			continue
		_pieces[i] = piece_id
		view.setup(piece, entry.get("color", Color("#3f493f")), "", PIECE_VIEW_SCRIPT.Mode.TOKEN)
		view.set_star(int(entry.get("star", 1)))
		if entry.has("base_hp") or entry.has("base_atk"):
			view.set_stat_baseline(
				int(entry.get("base_hp", -1)), int(entry.get("base_atk", -1))
			)
		if entry.has("hp"):
			view.set_hp(int(entry.get("hp", 0)), int(entry.get("max_hp", entry.get("hp", 0))))
		if entry.has("atk"):
			view.set_atk(int(entry.get("atk", 0)))
		view.set_sick(bool(entry.get("sick", false)))
		view.set_keywords(entry.get("keywords", {}))
		if view.has_method("set_jingang"):
			view.set_jingang(bool(entry.get("jingang", false)))
			view.set_status_seal_order({})
		view.visible = not _hidden_flags[i]
		_apply_piece_dim(i, view)


## 拖动中的源棋子/宝箱虚化：保留原格位置，避免看起来像复制了一份。
func set_occupant_dimmed(index: int, value: bool) -> void:
	if value:
		_dimmed_index = index
	elif _dimmed_index == index:
		_dimmed_index = -1
	if index >= 0 and index < _piece_views.size():
		_apply_piece_dim(index, _piece_views[index])
		_apply_chest_dim(index, _chest_views[index])


func _apply_piece_dim(index: int, view) -> void:
	if not is_instance_valid(view):
		return
	view.modulate = Color(0.78, 0.78, 0.78, 0.30) if index == _dimmed_index else Color.WHITE


func _apply_chest_dim(index: int, view) -> void:
	if not is_instance_valid(view):
		return
	view.modulate = Color(0.78, 0.78, 0.78, 0.30) if index == _dimmed_index else Color.WHITE


## 交换动画期间临时隐藏两个落点上的占用物；结束后恢复。
func set_occupant_hidden(index: int, hidden: bool) -> void:
	if index < 0 or index >= _hidden_flags.size():
		return
	_hidden_flags[index] = hidden
	var piece_visible := not hidden and str(_pieces[index]) != ""
	var chest_visible := not hidden and bool(_chest_flags[index])
	_piece_views[index].visible = piece_visible
	_chest_views[index].visible = chest_visible


## 交换动画期间禁止宝箱“新生成”弹环，避免箱子换格时误播生成动画。
func set_spawn_suppressed(value: bool) -> void:
	_suppress_spawn = value


func bench_piece(index: int) -> String:
	if index < 0 or index >= _pieces.size() or _locked_flags[index]:
		return ""
	return str(_pieces[index])


func bench_is_chest(index: int) -> bool:
	return index >= 0 and index < _chest_flags.size() \
		and not _locked_flags[index] and bool(_chest_flags[index])


func bench_is_locked(index: int) -> bool:
	return index >= 0 and index < _locked_flags.size() and bool(_locked_flags[index])


## 锁格 -> 解锁费用；未锁的格子不显示锁。每次状态同步后调用。
func set_slot_locks(locks: Dictionary) -> void:
	for i in _lock_views.size():
		var is_locked := locks.has(i)
		_locked_flags[i] = is_locked
		_lock_costs[i] = int(locks.get(i, 0)) if is_locked else 0
		var lock = _lock_views[i]
		lock.set_lock(is_locked, _lock_costs[i])
		if is_locked:
			_hits[i].tooltip_text = "花费 %d 金解锁 · 棋盘上限 +1" % _lock_costs[i]
			_hits[i].mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		else:
			_hits[i].mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _rarity_text(rarity: int) -> String:
	var names := ["", "壹", "贰", "叁", "肆", "伍"]
	return names[clampi(rarity, 1, 5)]


func piece_view_at(index: int):
	if index < 0 or index >= _piece_views.size():
		return null
	return _piece_views[index]


## 某格中心的全局坐标；三合动画用来把棋子吸向目标格。
func slot_global_center(index: int) -> Vector2:
	if index < 0 or index >= _tiles.size():
		return get_global_transform() * (size * 0.5)
	var tile: Control = _tiles[index]
	return get_global_transform() * (tile.position + tile.size * 0.5)


func slot_at_global(global_pos: Vector2) -> int:
	var local := get_global_transform().affine_inverse() * global_pos
	for i in _hits.size():
		var hit: Control = _hits[i]
		if Rect2(hit.position, hit.size).has_point(local):
			return i
	return -1


## 某格在屏幕上的矩形（介绍框定位用）；未布局时返回空矩形。
func slot_global_rect(index: int) -> Rect2:
	if index < 0 or index >= _tiles.size():
		return Rect2()
	var tile: Control = _tiles[index]
	var xform := get_global_transform()
	var origin: Vector2 = xform * tile.position
	return Rect2(origin, tile.size * xform.get_scale())


## 拖拽时更新备战席高亮：空格金边、可交换占用格朱砂边。
func set_drag_highlights(drop_indices: Array, swap_indices: Array) -> void:
	var drops: Dictionary = {}
	for index in drop_indices:
		drops[int(index)] = true
	var swaps: Dictionary = {}
	for index in swap_indices:
		swaps[int(index)] = true
	for i in _tiles.size():
		var unlocked := not _locked_flags[i]
		_tiles[i].set_place_highlight(unlocked and drops.has(i))
		_tiles[i].set_swap_highlight(unlocked and swaps.has(i))


func clear_drop_highlights() -> void:
	for tile in _tiles:
		tile.set_place_highlight(false)
		tile.set_swap_highlight(false)


func play_entrance() -> void:
	if _tiles.is_empty():
		return
	modulate.a = 0.0
	if is_instance_valid(_entrance_tween) and _entrance_tween.is_valid():
		_entrance_tween.kill()
	_entrance_tween = create_tween()
	_entrance_tween.tween_property(self, "modulate:a", 1.0, 0.42) \
		.set_delay(ENTRANCE_DELAY).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func finish_entrance() -> void:
	if is_instance_valid(_entrance_tween) and _entrance_tween.is_valid():
		_entrance_tween.kill()
	modulate.a = 1.0


func _draw() -> void:
	BENCH_ART.draw(self)
