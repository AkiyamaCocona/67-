extends RefCounted

## 棋盘地面宝器视图层：按权威状态里的 ground_treasures 同步令牌立绘。
## 立绘与普通棋子令牌一样限制在一格内（不伸出格子）。纯表现，不执行规则、不改状态。

const VIEW_SCRIPT := preload("res://scripts/board/ground_treasure_view.gd")
const GROUND_TREASURE_Z := 875
## 视图与普通棋子令牌一样居中留边，且所有绘制收在视图内（≤ 一格）。
const VIEW_FILL_RATIO := 0.98

var _b = null
var _views: Dictionary = {}


## board 是 board.gd 实例；格子布局与节点层都借用它。
func setup(board) -> void:
	_b = board


## entries: Vector2i -> {treasure_id, enhancements}；缺失的视图会被移除。
func sync(entries: Dictionary) -> void:
	if _b == null or not is_instance_valid(_b._ground_treasure_layer):
		return
	var seen: Dictionary = {}
	for key in entries:
		if typeof(key) != TYPE_VECTOR2I:
			continue
		var cell: Vector2i = key
		var raw = entries[key]
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw
		var treasure_id := str(entry.get("treasure_id", ""))
		if treasure_id == "":
			continue
		seen[cell] = true
		var view = _views.get(cell, null)
		if view == null or not is_instance_valid(view):
			view = VIEW_SCRIPT.new()
			view.name = "GroundTreasure_%d_%d" % [cell.x, cell.y]
			view.z_index = GROUND_TREASURE_Z
			_b._ground_treasure_layer.add_child(view)
			_views[cell] = view
		view.set_content(treasure_id, entry.get("enhancements", []))
		layout_view(cell, view)
	for cell in _views.keys():
		if seen.has(cell):
			continue
		var stale = _views[cell]
		if is_instance_valid(stale):
			stale.queue_free()
		_views.erase(cell)
		# 条目消失（例如被猴哥拾取）：该格悬停介绍栏应按悬停结束收起，
		# 避免捡起后格子被单位占据导致 mouse_exited 不再转发宝器结束事件而滞留。
		if _b.has_signal("ground_treasure_hover_ended"):
			_b.ground_treasure_hover_ended.emit(cell)


## 盘面尺寸/样式变化时重新摆放；始终居中且不超出一格。
func layout_views() -> void:
	for cell in _views:
		var view = _views[cell]
		if is_instance_valid(view):
			layout_view(cell, view)


func layout_view(cell: Vector2i, view) -> void:
	if _b == null or not is_instance_valid(view):
		return
	var index: int = _b._cell_index(cell)
	if index < 0 or index >= _b._tiles.size():
		return
	var tile = _b._tiles[index]
	var tile_size: float = tile.size.x
	if tile_size <= 1.0:
		return
	var side := tile_size * VIEW_FILL_RATIO
	var inset := (tile_size - side) * 0.5
	view.size = Vector2(side, side)
	view.pivot_offset = Vector2(side * 0.5, side)
	view.position = tile.position + Vector2(inset, inset)


func clear() -> void:
	for cell in _views:
		var view = _views[cell]
		if is_instance_valid(view):
			view.queue_free()
	_views.clear()


func view_at(cell: Vector2i):
	return _views.get(cell, null)


func view_count() -> int:
	return _views.size()
