extends RefCounted

## 犀玉（xiyu）徽记：水墨玉璧 + 犀角（visual.motif = "rhino_jade"，theme jade）。
## 纯程序矢量，复用 piece_art 的 palette；棋盘令牌 / 商店圆牌 / 介绍框预览共用同一路径。
## 构图：下方一枚青玉玉璧（厚环 + 中央圆孔 + 金线包边 + 四枚金钉），上方斜出一只
## 纸白/青玉渐变的犀角（金箍根环 + 墨线勾边 + 角身弧纹），点出「犀玉」二字；
## 只画在约 1.06r 内；不旋转、不随 180° 视角翻转（只翻格位）。

const RING_CENTER := Vector2(0.0, 0.16)
const RING_OUTER := 0.80
const RING_INNER := 0.27
const HOLE_COLOR_DARKEN := 0.22
const HORN_BASE_LEFT := Vector2(-0.20, 0.14)
const HORN_BASE_RIGHT := Vector2(0.22, 0.20)
const HORN_CTRL_LEFT := Vector2(-0.30, -0.36)
const HORN_CTRL_RIGHT := Vector2(0.40, -0.44)
const HORN_TIP := Vector2(0.16, -0.96)
const HORN_SAMPLES := 18
const STUDS := [
	Vector2(0.0, 0.16 - 0.535), Vector2(0.0, 0.16 + 0.535),
	Vector2(-0.535, 0.16), Vector2(0.535, 0.16),
]


static func draw(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	if r < 1.0:
		return
	_draw_backdrop(canvas, center, r, pal)
	_draw_ring(canvas, center, r, pal)
	_draw_horn(canvas, center, r, pal)
	_draw_outer_marks(canvas, center, r, pal)


static func _draw_backdrop(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	canvas.draw_circle(center, r * 1.06, Color(pal["rim"], 0.16))
	canvas.draw_circle(center + Vector2(0.0, r * 0.06), r * 0.86, Color(pal["rim"], 0.08))


## 玉璧：青玉厚环（外缘 0.80r、内孔 0.27r）+ 墨边金线 + 中央圆孔 + 四枚金钉。
static func _draw_ring(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	var c := center + RING_CENTER * r
	var outer := RING_OUTER * r
	var inner := RING_INNER * r
	var mid := (outer + inner) * 0.5
	var jade := Color(pal["accent"], 0.94)
	var jade_deep := Color(pal["rim"], 0.94).lerp(Color(pal["accent"]), 0.45)
	# 投影 + 玉环主体（粗弧环带）。
	canvas.draw_circle(c + Vector2(r * 0.045, r * 0.055), outer * 1.02, Color(pal["ink"], 0.26))
	canvas.draw_arc(c, mid, 0.0, TAU, 48, jade_deep, outer - inner, true)
	canvas.draw_arc(c, mid + r * 0.035, 0.0, TAU, 48, jade, (outer - inner) * 0.66, true)
	# 左上受光弧 + 右下压暗弧。
	canvas.draw_arc(c, mid + r * 0.06, PI * 1.06, PI * 1.56, 18,
		Color(pal["paper"], 0.42), maxf(1.0, r * 0.060), true)
	canvas.draw_arc(c, mid - r * 0.04, PI * 0.10, PI * 0.56, 16,
		Color(pal["ink"], 0.22), maxf(1.0, r * 0.060), true)
	# 内外墨线 + 金线包边。
	canvas.draw_arc(c, outer, 0.0, TAU, 48, Color(pal["ink"], 0.95), maxf(1.4, r * 0.085), true)
	canvas.draw_arc(c, outer, 0.0, TAU, 48, pal["gold"], maxf(1.0, r * 0.040), true)
	canvas.draw_arc(c, inner, 0.0, TAU, 32, Color(pal["ink"], 0.92), maxf(1.2, r * 0.070), true)
	canvas.draw_arc(c, inner, 0.0, TAU, 32, Color(pal["gold_light"], 0.72), maxf(1.0, r * 0.032), true)
	# 中央圆孔：透出令牌底色（压暗 + 内缘阴影）。
	var hole_fill := Color(pal["face"], 0.70).darkened(HOLE_COLOR_DARKEN)
	canvas.draw_circle(c, inner, hole_fill)
	canvas.draw_arc(c, inner * 0.86, PI * 0.15, PI * 0.85, 14,
		Color(pal["ink"], 0.34), maxf(1.0, r * 0.045), true)
	# 四枚金钉（玉璧四正位）+ 环面谷纹短弧。
	for raw in STUDS:
		var p: Vector2 = raw
		var stud := center + p * r
		canvas.draw_circle(stud, r * 0.062, pal["gold"])
		canvas.draw_circle(stud + Vector2(-r * 0.015, -r * 0.018), r * 0.030, pal["gold_light"])
		canvas.draw_arc(stud, r * 0.062, 0.0, TAU, 12, Color(pal["ink"], 0.55),
			maxf(1.0, r * 0.020), true)
	for i in range(4):
		var a := PI * 0.25 + float(i) * PI * 0.5
		var gp := c + Vector2(cos(a), sin(a)) * mid
		canvas.draw_arc(gp, r * 0.11, a + PI * 0.55, a + PI * 1.45, 10,
			Color(pal["gold_light"], 0.55), maxf(1.0, r * 0.028), true)


## 犀角轮廓：左侧内弧 + 尖端 + 右侧外弧（两条二次贝塞尔拼成闭合角形）。
static func horn_points(center: Vector2, r: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var left := _bezier(HORN_BASE_LEFT, HORN_CTRL_LEFT, HORN_TIP)
	var right := _bezier(HORN_BASE_RIGHT, HORN_CTRL_RIGHT, HORN_TIP)
	for p in left:
		points.append(center + p * r)
	for i in range(right.size() - 2, -1, -1):
		var v: Vector2 = right[i]
		points.append(center + v * r)
	return points


static func _bezier(a: Vector2, ctrl: Vector2, b: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in HORN_SAMPLES + 1:
		var t := float(i) / float(HORN_SAMPLES)
		var u := 1.0 - t
		points.append(a * (u * u) + ctrl * (2.0 * u * t) + b * (t * t))
	return points


static func _draw_horn(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	var horn := horn_points(center, r)
	var shadow := PackedVector2Array()
	for p in horn:
		shadow.append((p as Vector2) + Vector2(r * 0.035, r * 0.045))
	canvas.draw_colored_polygon(shadow, Color(pal["ink"], 0.28))
	var bone := Color(pal["paper"], 0.96).lerp(Color(pal["accent"]), 0.22)
	canvas.draw_colored_polygon(horn, bone)
	# 角根青玉渐变块 + 角身淡墨弧纹，表现犀角的生长纹。
	var base_left := center + HORN_BASE_LEFT * r
	var base_right := center + HORN_BASE_RIGHT * r
	var low := PackedVector2Array([
		base_left,
		center + Vector2(0.02, -0.26) * r,
		center + Vector2(0.20, -0.06) * r,
		base_right,
	])
	canvas.draw_colored_polygon(low, Color(pal["rim"], 0.36))
	for i in range(3):
		var ty := -0.26 - float(i) * 0.20
		var cx := lerpf(0.0, 0.16, float(i + 1) / 4.0)
		canvas.draw_arc(
			center + Vector2(cx - 0.04, ty) * r, r * (0.17 - float(i) * 0.02),
			PI * 0.12, PI * 0.88, 12,
			Color(pal["ink"], 0.26), maxf(1.0, r * 0.028), true
		)
	_closed_polyline(canvas, horn, Color(pal["ink"], 0.95), maxf(1.4, r * 0.080))
	_closed_polyline(canvas, horn, pal["gold"], maxf(1.0, r * 0.036))
	# 角根金箍（压在玉璧前沿）。
	canvas.draw_line(
		base_left.lerp(base_right, 0.06) + Vector2(0.0, r * 0.015),
		base_left.lerp(base_right, 0.94) + Vector2(0.0, r * 0.015),
		pal["gold"], maxf(1.4, r * 0.075), true
	)
	canvas.draw_line(
		base_left.lerp(base_right, 0.10) + Vector2(0.0, -r * 0.020),
		base_left.lerp(base_right, 0.90) + Vector2(0.0, -r * 0.020),
		Color(pal["gold_light"], 0.90), maxf(1.0, r * 0.036), true
	)


static func _draw_outer_marks(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	canvas.draw_arc(
		center, r * 1.02, PI * 1.04, PI * 1.50, 18,
		Color(pal["gold"], 0.42), maxf(1.0, r * 0.032), true
	)
	for item in [[Vector2(-0.66, -0.34), 0.052], [Vector2(-0.80, -0.16), 0.034]]:
		var p: Vector2 = item[0]
		var s: float = float(item[1])
		canvas.draw_circle(center + p * r, r * s, Color(pal["gold_light"], 0.90))
		canvas.draw_arc(
			center + p * r, r * s, 0.0, TAU, 12,
			Color(pal["gold"], 0.70), maxf(1.0, r * 0.020), true
		)


static func _closed_polyline(
	canvas: CanvasItem, points: PackedVector2Array, color: Color, width: float
) -> void:
	if points.size() < 2:
		return
	var line := PackedVector2Array(points)
	line.append(points[0])
	canvas.draw_polyline(line, color, width, true)
