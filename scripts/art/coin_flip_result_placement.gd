extends RefCounted

## 卵神抛硬币「结果牌」避让摆放（纯几何、确定性、无场景依赖；调用方给同一坐标系即可）：
## 牌尺寸固定 w = 1.5×cell、h = 0.40w = 0.60×cell（不缩窄，文字仍居中）；遮挡矩形为棋子令牌视图外接矩形。
## 优先级：
##   1) 贴近落点格的 8 方位：下 → 上 → 右 → 左 → 右下 → 左下 → 右上 → 左上；
##      牌最近边距落点格心 0.54×cell（比格边多 0.04×cell 缝）；牌外扩 0.02×cell 安全边后
##      不与任何 blocked 矩形相交、且完整落在 board_rect 内即选；
##   2) 8 方位都不可用时，在落点格周围按 0.25×cell 步长网格（±4×cell）由近到远 + 方位优先
##      找第一个 free 且在棋盘内的位置；
##   3) 仍无（棋子围满 / 棋盘很小）则兜底：在所有候选（8 方位 + 网格）中取「与棋子重叠面积最小」者
##      （同分：棋盘内优先 → 离落点格心近优先 → 候选枚举序先，完全确定）。
## 返回 {"rect", "direction", "fallback", "overlap_area", "within_board"}；方向名为视图/全局坐标（下=+y）。

const PLATE_WIDTH_RATIO := 1.5
const PLATE_HEIGHT_RATIO := 0.6
const PLATE_EDGE_GAP_RATIO := 0.54
const PLATE_MARGIN_RATIO := 0.02
const GRID_STEP_RATIO := 0.25
const GRID_MAX_STEPS := 16
const DIR_WORDS := [
	"down", "up", "right", "left", "down_right", "down_left", "up_right", "up_left",
]


static func place_result_plate(
	center: Vector2, cell: float, blocked: Array, board_rect := Rect2()
) -> Dictionary:
	var size := Vector2(cell * PLATE_WIDTH_RATIO, cell * PLATE_HEIGHT_RATIO)
	var margin := cell * PLATE_MARGIN_RATIO
	var primary := _primary_candidates(center, cell, size)
	var free_outside := {}
	for item in primary:
		var rect: Rect2 = item["rect"]
		var sc := _score(rect, blocked, board_rect, margin)
		var entry := _entry(rect, str(item["direction"]), sc, false)
		if float(sc["overlap"]) <= 0.0001:
			if bool(sc["within"]):
				return entry
			if free_outside.is_empty():
				free_outside = entry
	var grid := _grid_candidates(center, cell, size)
	for item in grid:
		var rect: Rect2 = item["rect"]
		var sc := _score(rect, blocked, board_rect, margin)
		if float(sc["overlap"]) <= 0.0001 and bool(sc["within"]):
			return _entry(rect, "grid", sc, false)
	if not free_outside.is_empty():
		free_outside["fallback"] = true
		return free_outside
	return _min_overlap_fallback(center, primary, grid, blocked, board_rect, margin)


static func _entry(rect: Rect2, direction: String, sc: Dictionary, fallback: bool) -> Dictionary:
	return {
		"rect": rect,
		"direction": direction,
		"fallback": fallback,
		"overlap_area": float(sc["overlap"]),
		"within_board": bool(sc["within"]),
	}


## 8 个贴近落点格的候选方位（按优先级排序）。
static func _primary_candidates(center: Vector2, cell: float, size: Vector2) -> Array:
	var w := size.x
	var h := size.y
	var gap := cell * PLATE_EDGE_GAP_RATIO
	var x0 := center.x - w * 0.5
	var y0 := center.y - h * 0.5
	var rects := [
		Rect2(x0, center.y + gap, w, h),
		Rect2(x0, center.y - gap - h, w, h),
		Rect2(center.x + gap, y0, w, h),
		Rect2(center.x - gap - w, y0, w, h),
		Rect2(center.x + gap, center.y + gap, w, h),
		Rect2(center.x - gap - w, center.y + gap, w, h),
		Rect2(center.x + gap, center.y - gap - h, w, h),
		Rect2(center.x - gap - w, center.y - gap - h, w, h),
	]
	var out: Array = []
	for i in rects.size():
		out.append({"rect": rects[i], "direction": DIR_WORDS[i]})
	return out


## 网格候选：跳过中心半径（8 方位已覆盖），按距离 → 方位序 → 坐标序确定性排序。
static func _grid_candidates(center: Vector2, cell: float, size: Vector2) -> Array:
	var step := cell * GRID_STEP_RATIO
	var items: Array = []
	for iy in range(-GRID_MAX_STEPS, GRID_MAX_STEPS + 1):
		for ix in range(-GRID_MAX_STEPS, GRID_MAX_STEPS + 1):
			if maxi(absi(ix), absi(iy)) < 3:
				continue
			var offset := Vector2(float(ix), float(iy)) * step
			items.append({
				"rect": Rect2(center + offset - size * 0.5, size),
				"direction": "grid",
				"dist2": offset.length_squared(),
				"rank": _direction_rank(ix, iy),
				"ix": ix,
				"iy": iy,
			})
	items.sort_custom(func(a, b) -> bool:
		var da := float(a["dist2"])
		var db := float(b["dist2"])
		if absf(da - db) > 1e-6:
			return da < db
		if int(a["rank"]) != int(b["rank"]):
			return int(a["rank"]) < int(b["rank"])
		if int(a["ix"]) != int(b["ix"]):
			return int(a["ix"]) < int(b["ix"])
		return int(a["iy"]) < int(b["iy"])
	)
	return items


static func _direction_rank(dx: int, dy: int) -> int:
	var ax := absi(dx)
	var ay := absi(dy)
	if ax > ay:
		return 2 if dx > 0 else 3
	if ay > ax:
		return 0 if dy > 0 else 1
	if dx > 0 and dy > 0:
		return 4
	if dx < 0 and dy > 0:
		return 5
	if dx > 0 and dy < 0:
		return 6
	return 7


static func _score(
	rect: Rect2, blocked: Array, board_rect: Rect2, margin: float
) -> Dictionary:
	var grown := rect.grow(margin)
	var overlap := 0.0
	for b in blocked:
		if typeof(b) != TYPE_RECT2:
			continue
		var br: Rect2 = b
		if not grown.intersects(br):
			continue
		overlap += grown.intersection(br).get_area()
	var within := true
	if board_rect.size.x > 0.0 and board_rect.size.y > 0.0:
		within = board_rect.encloses(rect)
	return {"overlap": overlap, "within": within}


static func _min_overlap_fallback(
	center: Vector2, primary: Array, grid: Array, blocked: Array, board_rect: Rect2, margin: float
) -> Dictionary:
	var all: Array = []
	all.append_array(primary)
	all.append_array(grid)
	var best := {}
	var best_metric: Array = []
	for item in all:
		var rect: Rect2 = item["rect"]
		var sc := _score(rect, blocked, board_rect, margin)
		var metric := [
			float(sc["overlap"]),
			0.0 if bool(sc["within"]) else 1.0,
			rect.get_center().distance_squared_to(center),
		]
		if best.is_empty() or _metric_less(metric, best_metric):
			best = _entry(rect, str(item["direction"]), sc, true)
			best_metric = metric
	return best


static func _metric_less(a: Array, b: Array) -> bool:
	if absf(float(a[0]) - float(b[0])) > 1e-4:
		return float(a[0]) < float(b[0])
	if not is_equal_approx(float(a[1]), float(b[1])):
		return float(a[1]) < float(b[1])
	return float(a[2]) < float(b[2]) - 1e-6


## ---------- 棋盘遮挡快照采集（只读公开视图，纯表现层；全局 → FX 局部坐标） ----------

## 全局矩形 → FX 局部矩形（用 affine_inverse 变换两角并规范化；兼容 180° 翻转后的全局格位）。
static func local_rect_from_global(inv: Transform2D, global_rect: Rect2) -> Rect2:
	var a: Vector2 = inv * global_rect.position
	var b: Vector2 = inv * global_rect.end
	return Rect2(
		Vector2(minf(a.x, b.x), minf(a.y, b.y)),
		Vector2(absf(b.x - a.x), absf(b.y - a.y))
	)


## 采集棋盘上所有存活棋子的遮挡矩形（单位视图全局外接矩形 → FX 局部）；无视图时回退 ±0.46 cell。
static func collect_blocked_local(board, inv: Transform2D, cell: float) -> Array:
	var out: Array = []
	if board == null:
		return out
	var views = board.get("_unit_views")
	if typeof(views) != TYPE_DICTIONARY:
		return out
	var half := Vector2(cell, cell) * 0.46
	for unit_id in views:
		var view = views[unit_id]
		if not is_instance_valid(view):
			continue
		if view.has_method("is_visible_in_tree") and not view.is_visible_in_tree():
			continue
		var grect := Rect2()
		if view.has_method("get_global_rect"):
			grect = view.get_global_rect()
		if grect.size.x <= 0.0 or grect.size.y <= 0.0:
			if board.has_method("unit_global_center"):
				var c: Vector2 = board.unit_global_center(str(unit_id))
				if c == Vector2.ZERO:
					continue
				grect = Rect2(c - half, half * 2.0)
		if grect.size.x <= 0.0 or grect.size.y <= 0.0:
			continue
		out.append(local_rect_from_global(inv, grect))
	return out


## 棋盘外接矩形（局部坐标；取四角格 0,0 与 7,7 的全局矩形并集，翻转后仍正确）。
static func collect_board_rect_local(board, inv: Transform2D) -> Rect2:
	if board == null or not board.has_method("cell_global_rect"):
		return Rect2()
	var r0: Rect2 = board.cell_global_rect(Vector2i(0, 0))
	var r1: Rect2 = board.cell_global_rect(Vector2i(7, 7))
	if r0.size.x <= 0.0 or r0.size.y <= 0.0 or r1.size.x <= 0.0 or r1.size.y <= 0.0:
		return Rect2()
	return local_rect_from_global(inv, r0.merge(r1))
