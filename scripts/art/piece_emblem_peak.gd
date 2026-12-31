extends RefCounted

## 峰哥（feng_ge）徽记：墨峰 + 金线 + 圣盾意象（visual.motif = "peak"，theme earth）。
## 纯程序矢量，复用 piece_art 的 palette；棋盘令牌 / 商店圆牌 / 介绍框预览共用同一路径。
## 构图：水墨三峰（中峰高耸、左右侧峰呼应）＋ 淡墨远山与云气，前方一层金线盾形轮廓
## 与盾心金线纹（「援盾」意象）；只画在约 1.04r 内，不旋转、不随 180° 视角翻转（只翻格位）。

const PEAK_SPECS := [
	{"cx": -0.46, "peak_y": -0.12, "base_y": 0.54, "half_w": 0.36, "tone": 0.30},
	{"cx": 0.46, "peak_y": -0.04, "base_y": 0.54, "half_w": 0.34, "tone": 0.32},
	{"cx": 0.0, "peak_y": -0.78, "base_y": 0.56, "half_w": 0.52, "tone": 0.16},
]
const SHIELD_TOP := -0.34
const SHIELD_TIP := 0.78
const SHIELD_HALF_W := 0.66
const SHIELD_SAMPLES := 18
const RIDGE_COUNT := 3


static func draw(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	if r < 1.0:
		return
	_draw_backdrop(canvas, center, r, pal)
	_draw_ridges(canvas, center, r, pal)
	_draw_peaks(canvas, center, r, pal)
	_draw_shield(canvas, center, r, pal)
	_draw_cloud(canvas, center, r, pal)


static func _draw_backdrop(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	canvas.draw_circle(center, r * 1.05, Color(pal["rim"], 0.14))
	canvas.draw_circle(center + Vector2(0.0, r * 0.08), r * 0.84, Color(pal["paper"], 0.14))
	canvas.draw_arc(center, r * 1.00, PI * 1.02, PI * 1.50, 18,
		Color(pal["gold"], 0.40), maxf(1.0, r * 0.032), true)


## 远山墨线：三道细弧，铺出层叠山势。
static func _draw_ridges(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	for i in RIDGE_COUNT:
		var y := (-0.40 + float(i) * 0.18) * r
		var span := (0.86 - float(i) * 0.06) * r
		canvas.draw_arc(
			center + Vector2(0.0, y + span * 0.72), span,
			PI * 1.18, PI * 1.82, 16,
			Color(pal["rim"], 0.24 - float(i) * 0.04),
			maxf(1.0, r * 0.026), true
		)


## 三峰轮廓点（供绘制与几何自检）：左右侧峰先画，中峰最后压在最上层。
static func peak_points(center: Vector2, r: float, index: int) -> PackedVector2Array:
	var spec: Dictionary = PEAK_SPECS[clampi(index, 0, PEAK_SPECS.size() - 1)]
	var cx := float(spec["cx"])
	var peak_y := float(spec["peak_y"])
	var base_y := float(spec["base_y"])
	var half_w := float(spec["half_w"])
	var left := PackedVector2Array([
		center + Vector2(cx - half_w, base_y) * r,
		center + Vector2(cx - half_w * 0.44, peak_y + (base_y - peak_y) * 0.56) * r,
		center + Vector2(cx, peak_y) * r,
		center + Vector2(cx + half_w * 0.46, peak_y + (base_y - peak_y) * 0.62) * r,
		center + Vector2(cx + half_w, base_y) * r,
	])
	return left


static func _draw_peaks(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	for i in PEAK_SPECS.size():
		var spec: Dictionary = PEAK_SPECS[i]
		var points := peak_points(center, r, i)
		var fill := Color(pal["ink"]).lerp(Color(pal["face"]), float(spec["tone"]))
		canvas.draw_colored_polygon(points, Color(fill.r, fill.g, fill.b, 0.92))
		_closed_polyline(canvas, points, Color(pal["ink"], 0.90), maxf(1.1, r * 0.052))
		# 峰脊金线：从峰顶向两侧微斜，勾勒山骨。
		var top: Vector2 = points[2]
		canvas.draw_line(
			top, top + Vector2(-r * 0.10, r * 0.26),
			Color(pal["gold_light"], 0.78), maxf(1.0, r * 0.030), true
		)
		canvas.draw_line(
			top, top + Vector2(r * 0.08, r * 0.28),
			Color(pal["gold"], 0.65), maxf(1.0, r * 0.026), true
		)


## 圣盾意象：金线盾形轮廓压在山峰前方，盾心一道金线十字与弧纹。
static func shield_points(center: Vector2, r: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var half_top := SHIELD_SAMPLES / 2
	for i in half_top + 1:
		var t := float(i) / float(half_top)
		var x := (-1.0 + 2.0 * t) * SHIELD_HALF_W
		var y := SHIELD_TOP - 0.06 * sin(PI * t)
		points.append(center + Vector2(x, y) * r)
	var side_steps := 8
	for i in range(1, side_steps + 1):
		var t := float(i) / float(side_steps)
		var x := SHIELD_HALF_W * pow(1.0 - t, 0.75)
		var y := SHIELD_TOP + (SHIELD_TIP - SHIELD_TOP) * t
		points.append(center + Vector2(x, y) * r)
	for i in range(side_steps - 1, -1, -1):
		var t2 := float(i) / float(side_steps)
		var x2 := -SHIELD_HALF_W * pow(1.0 - t2, 0.75)
		var y2 := SHIELD_TOP + (SHIELD_TIP - SHIELD_TOP) * t2
		points.append(center + Vector2(x2, y2) * r)
	return points


static func _draw_shield(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	var outline := shield_points(center, r)
	_closed_polyline(canvas, outline, Color(pal["ink"], 0.45), maxf(1.2, r * 0.058))
	_closed_polyline(canvas, outline, Color(pal["gold"], 0.88), maxf(1.0, r * 0.036))
	canvas.draw_line(
		center + Vector2(0.0, SHIELD_TOP + 0.14) * r,
		center + Vector2(0.0, SHIELD_TIP - 0.22) * r,
		Color(pal["gold_light"], 0.58), maxf(1.0, r * 0.026), true
	)
	canvas.draw_line(
		center + Vector2(-0.26, 0.06) * r,
		center + Vector2(0.26, 0.06) * r,
		Color(pal["gold_light"], 0.58), maxf(1.0, r * 0.026), true
	)
	canvas.draw_arc(
		center + Vector2(0.0, 0.06) * r, r * 0.30,
		PI * 0.12, PI * 0.88, 14,
		Color(pal["gold"], 0.72), maxf(1.0, r * 0.028), true
	)


## 山脚云气：两道淡纸色弧，托住墨峰而不超出轮廓。
static func _draw_cloud(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	for i in 2:
		var offset := Vector2((-0.24 if i == 0 else 0.24) * r, 0.56 * r)
		canvas.draw_arc(
			center + offset, r * 0.22,
			PI * 0.05, PI * 0.95, 12,
			Color(pal["paper"], 0.52 - float(i) * 0.12),
			maxf(1.0, r * 0.032), true
		)


static func _closed_polyline(
	canvas: CanvasItem, points: PackedVector2Array, color: Color, width: float
) -> void:
	var outline := PackedVector2Array(points)
	outline.append(points[0])
	canvas.draw_polyline(outline, color, width, true)
