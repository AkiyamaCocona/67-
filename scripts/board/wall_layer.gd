extends RefCounted

## 棋盘安检墙视图层管理（纯表现层；由 board.gd 持有）：
## - 把权威状态的墙条目 / 公开事件映射为单面墙视图（wall_view.gd），支持增量更新与移除；
## - 墙格用逻辑坐标（cells）登记，局部矩形由 board.cell_local_rect 派生：
##   180° 翻转 / 变样式 / 缩放只重算格位矩形，不旋转墙图与数字；
## - 节点挂在棋盘 "Walls" 层（z = WallArt.Z_LAYER = 878：高于地面特效 870 / 地面宝器 875，
##   低于法天象地 879 / 棋子 880/900）；不读规则、不改状态、不拦截输入；
## - 敌我边框配色只按本地视角 view_side（单机/热座固定 player，联机 local_side）判断：
##   owner_side == view_side → 金黄框，否则朱红框；180° 翻转只改格位矩形，不交换边框色。

const VIEW_SCRIPT := preload("res://scripts/board/wall_view.gd")
const ART := preload("res://scripts/art/wall_art.gd")

var _b = null
var _views: Dictionary = {}
var _cells: Dictionary = {}
var _font: Font
## 当前视角的己方（与 board._units.view_side 同源：单机/热座 player，联机 local_side）。
var view_side := "player"


## board 是 board.gd 实例（或单测假棋盘：需 _wall_layer 节点 + cell_local_rect）。
func setup(board) -> void:
	_b = board


func layer_node():
	if _b == null:
		return null
	var node = _b.get("_wall_layer")
	return node if is_instance_valid(node) else null


func font() -> Font:
	if _font == null:
		var made := SystemFont.new()
		made.font_names = PackedStringArray(["Arial", "Segoe UI", "Verdana"])
		made.font_weight = 700
		_font = made
	return _font


## 视角切换（联机客机 local_side=enemy / 回主菜单等）：只刷新已有墙的敌我边框色。
func set_view_side(side: String) -> void:
	var normalized := normalize_side(side)
	if view_side == normalized:
		return
	view_side = normalized
	for key in _views.keys():
		var node = _views[key]
		if is_instance_valid(node) and node.has_method("set_enemy"):
			node.set_enemy(wall_enemy(str(node.owner_side), view_side))


static func normalize_side(side: String) -> String:
	return side if side == "player" or side == "enemy" else "player"


## 相对本地视角是否敌方墙（空 owner_side 视为非敌方，沿用默认金框）。
static func wall_enemy(owner_side: String, local_side: String) -> bool:
	return owner_side != "" and owner_side != normalize_side(local_side)


## 与状态墙条目对账：新建 / 更新 cells·hp·owner / 移除消失的墙。
## skip_hp_ids：本批有 damaged 事件、血量由命中帧表现写入的墙（同步不提前覆盖）；
## keep_ids：正在等待/播放销毁动画的墙（状态已无它，但视图保留到动画结束）。
func sync_entries(
	entries: Array, skip_hp_ids: Dictionary = {}, keep_ids: Dictionary = {}
) -> void:
	var seen: Dictionary = {}
	for raw in entries:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = raw
		var wall_id := str(info.get("wall_id", ""))
		if wall_id == "":
			continue
		var cells := _cells_of(info.get("cells", []))
		if cells.is_empty():
			continue
		seen[wall_id] = true
		_upsert(wall_id, info, cells, not skip_hp_ids.has(wall_id))
	for key in _views.keys():
		var wall_id := str(key)
		if seen.has(wall_id) or keep_ids.has(wall_id):
			continue
		var node = _views[wall_id]
		if is_instance_valid(node) and node.has_method("is_destroying") and bool(node.is_destroying()):
			continue
		_remove(wall_id)


## 事件回放：按事件里的 cells / owner_side / 血量确保视图存在（不存在才新建，不覆盖旧视图）。
func ensure_event_view(
	wall_id: String, owner_side: String, cells: Array, hp_value: int, max_hp_value: int
):
	if wall_id == "":
		return null
	var existing = view(wall_id)
	if is_instance_valid(existing):
		return existing
	var clean_cells := _cells_of(cells)
	if clean_cells.is_empty():
		return null
	var info := {
		"wall_id": wall_id,
		"owner_side": owner_side,
		"cells": clean_cells,
		"hp": hp_value,
		"max_hp": max_hp_value,
	}
	return _upsert(wall_id, info, clean_cells, true)


func _upsert(wall_id: String, info: Dictionary, cells: Array, apply_hp: bool):
	var node = _views.get(wall_id, null)
	var fresh: bool = not is_instance_valid(node)
	if fresh:
		var layer = layer_node()
		if layer == null:
			return null
		node = VIEW_SCRIPT.new()
		node.name = "Wall_%s" % wall_id
		layer.add_child(node)
		_views[wall_id] = node
		if not node.destroy_finished.is_connected(_on_destroy_finished):
			node.destroy_finished.connect(_on_destroy_finished)
	var hp_value := int(info.get("hp", 0))
	if not apply_hp and not fresh:
		hp_value = int(node.hp)
	var max_hp_value := maxi(1, int(info.get("max_hp", 1)))
	var owner_side := str(info.get("owner_side", "" if fresh else str(node.owner_side)))
	var block := ART.block_rect(_cell_rects(cells))
	_erase_cells(wall_id)
	for cell in cells:
		_cells[cell] = wall_id
	node.configure(
		wall_id, cells, hp_value, max_hp_value, owner_side, block, font(),
		wall_enemy(owner_side, view_side)
	)
	return node


## 盘面重排（翻转/缩放/样式）：按逻辑格重算每个墙视图的局部块矩形。
func layout_views() -> void:
	for key in _views.keys():
		var node = _views[key]
		if not is_instance_valid(node):
			continue
		var block := ART.block_rect(_cell_rects(node.cells))
		node.set_block_rect(block)


func view(wall_id: String):
	var node = _views.get(wall_id, null)
	return node if is_instance_valid(node) else null


func view_at(cell: Vector2i):
	var wall_id := str(_cells.get(cell, ""))
	if wall_id == "":
		return null
	return view(wall_id)


func view_count() -> int:
	var count := 0
	for key in _views.keys():
		if is_instance_valid(_views[key]):
			count += 1
	return count


func clear() -> void:
	for key in _views.keys():
		var node = _views[key]
		if is_instance_valid(node):
			node.queue_free()
	_views.clear()
	_cells.clear()


func _remove(wall_id: String) -> void:
	_erase_cells(wall_id)
	var node = _views.get(wall_id, null)
	if is_instance_valid(node):
		node.queue_free()
	_views.erase(wall_id)


func _erase_cells(wall_id: String) -> void:
	var to_erase: Array = []
	for cell in _cells.keys():
		if str(_cells[cell]) == wall_id:
			to_erase.append(cell)
	for cell in to_erase:
		_cells.erase(cell)


func _on_destroy_finished(wall_id: String) -> void:
	_erase_cells(wall_id)
	_views.erase(wall_id)


func _cell_rects(cells: Array) -> Array:
	var rects: Array = []
	if _b == null or not _b.has_method("cell_local_rect"):
		return rects
	for cell in cells:
		var rect: Rect2 = _b.cell_local_rect(cell)
		if rect.size.x > 0.0 and rect.size.y > 0.0:
			rects.append(rect)
	return rects


## 支持内部 Array[Vector2i] 与快照 {col,row} / [col,row] 形态；去重保序。
static func _cells_of(raw) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	for item in raw:
		var cell := Vector2i(-1, -1)
		if item is Vector2i:
			cell = item
		elif typeof(item) == TYPE_DICTIONARY:
			cell = Vector2i(int((item as Dictionary).get("col", -1)), int((item as Dictionary).get("row", -1)))
		elif item is Array and (item as Array).size() >= 2:
			cell = Vector2i(int(item[0]), int(item[1]))
		if cell == Vector2i(-1, -1) or out.has(cell):
			continue
		out.append(cell)
	return out
