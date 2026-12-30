extends RefCounted

## 奶茶妹（nai_cha_mei）徽记：奶茶杯 + 吸管 + 珍珠 + 奶盖/杯套（visual.motif = "milk_tea"）。
## 纯程序矢量，复用 piece_art 的 palette；棋盘令牌 / 商店圆牌 / 介绍框预览共用同一路径。
## 构图：上宽下窄的奶茶杯（纸白 + 土金焦糖奶茶色 + 墨边 + 金线）、杯底墨色珍珠、
## 杯身朱砂杯套（金线 + 菱形扣）、杯顶蓬松奶盖与金色杯沿、斜插朱砂吸管（金白斜纹）、
## 杯面小眼睛与腮红点出「奶茶妹」；只画在约 1.04r 内；不旋转、不随 180° 视角翻转。

const CUP_TOP_Y := -0.44
const CUP_BOTTOM_Y := 0.66
const CUP_TOP_HALF := 0.42
const CUP_BOTTOM_HALF := 0.30
const CAP_CENTER := Vector2(0.0, -0.56)
const CAP_RX := 0.44
const CAP_RY := 0.15
const STRAW_TOP := Vector2(0.24, -0.78)
const STRAW_BOTTOM := Vector2(-0.08, 0.30)
const SLEEVE_TOP_Y := 0.10
const SLEEVE_BOTTOM_Y := 0.32
const PEARLS := [
	[Vector2(-0.17, 0.46), 0.075], [Vector2(-0.02, 0.52), 0.082],
	[Vector2(0.14, 0.47), 0.078], [Vector2(0.07, 0.38), 0.064], [Vector2(-0.13, 0.37), 0.060],
]
const BUBBLES := [[Vector2(-0.68, 0.42), 0.062], [Vector2(-0.56, 0.60), 0.036], [Vector2(0.66, 0.54), 0.048]]


static func draw(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	if r < 1.0:
		return
	_draw_backdrop(canvas, center, r, pal)
	_draw_straw(canvas, center, r, pal)
	_draw_cup(canvas, center, r, pal)
	_draw_pearls(canvas, center, r, pal)
	_draw_face(canvas, center, r, pal)
	_draw_sleeve(canvas, center, r, pal)
	_draw_cap(canvas, center, r, pal)
	_draw_bubbles(canvas, center, r, pal)


static func _draw_backdrop(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	canvas.draw_circle(center, r * 1.06, Color(pal["rim"], 0.16))
	canvas.draw_circle(center + Vector2(0.0, r * 0.04), r * 0.86, Color(pal["rim"], 0.08))


static func _draw_straw(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	var a := center + STRAW_TOP * r
	var b := center + STRAW_BOTTOM * r
	var dir := (b - a).normalized()
	var normal := Vector2(-dir.y, dir.x)
	canvas.draw_line(a, b, Color(pal["ink"], 0.92), maxf(2.0, r * 0.120), true)
	canvas.draw_line(a, b, pal["seal"], maxf(1.4, r * 0.078), true)
	for i in 3:
		var p := a.lerp(b, 0.14 + float(i) * 0.12)
		canvas.draw_line(p - normal * r * 0.048, p + normal * r * 0.048,
			Color(pal["gold_light"], 0.88), maxf(1.0, r * 0.042), true)


## 奶茶杯四角轮廓（上宽下窄梯形）。
static func cup_points(center: Vector2, r: float) -> PackedVector2Array:
	return PackedVector2Array([
		center + Vector2(-CUP_TOP_HALF, CUP_TOP_Y) * r,
		center + Vector2(CUP_TOP_HALF, CUP_TOP_Y) * r,
		center + Vector2(CUP_BOTTOM_HALF, CUP_BOTTOM_Y) * r,
		center + Vector2(-CUP_BOTTOM_HALF, CUP_BOTTOM_Y) * r,
	])


## 杯身在指定高度处的半宽（用于杯套/杯底对齐杯壁）。
static func half_width_at(y: float) -> float:
	var t := clampf((y - CUP_TOP_Y) / (CUP_BOTTOM_Y - CUP_TOP_Y), 0.0, 1.0)
	return lerpf(CUP_TOP_HALF, CUP_BOTTOM_HALF, t)


static func _draw_cup(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	var cup := cup_points(center, r)
	var shadow := PackedVector2Array()
	for point in cup:
		shadow.append(point + Vector2(r * 0.04, r * 0.05))
	canvas.draw_colored_polygon(shadow, Color(pal["ink"], 0.30))
	var tea := Color(pal["paper"], 0.95).lerp(Color(pal["accent"]), 0.62).lerp(Color(pal["seal"]), 0.14)
	canvas.draw_colored_polygon(cup, Color(tea, 0.98))
	# 下半段略深的焦糖色，给奶茶一点层次。
	var hw := half_width_at(0.14)
	var lower := PackedVector2Array([
		center + Vector2(-hw, 0.14) * r, center + Vector2(hw, 0.14) * r,
		center + Vector2(CUP_BOTTOM_HALF, CUP_BOTTOM_Y) * r,
		center + Vector2(-CUP_BOTTOM_HALF, CUP_BOTTOM_Y) * r,
	])
	canvas.draw_colored_polygon(lower, Color(pal["seal"], 0.16))
	canvas.draw_line(center + Vector2(-0.27, -0.24) * r, center + Vector2(-0.21, 0.04) * r,
		Color(pal["paper"], 0.50), maxf(1.0, r * 0.055), true)
	_closed_polyline(canvas, cup, Color(pal["ink"], 0.95), maxf(1.4, r * 0.085))
	_closed_polyline(canvas, cup, Color(pal["gold"], 0.90), maxf(1.0, r * 0.040))


static func _draw_pearls(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	for item in PEARLS:
		var pos: Vector2 = item[0]
		var p := center + pos * r
		var s := r * float(item[1])
		canvas.draw_circle(p, s, Color(pal["ink"], 0.90))
		canvas.draw_arc(p, s, 0.0, TAU, 12, Color(pal["gold_light"], 0.40), maxf(1.0, r * 0.022), true)
		canvas.draw_circle(p + Vector2(-s * 0.32, -s * 0.34), s * 0.30, Color(pal["paper"], 0.78))


static func _draw_face(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	for sx in [-1.0, 1.0]:
		canvas.draw_circle(center + Vector2(sx * 0.10, -0.10) * r, r * 0.040, Color(pal["ink"], 0.95))
		canvas.draw_circle(center + Vector2(sx * 0.10 - 0.012, -0.112) * r, r * 0.014, Color(pal["paper"], 0.85))
		canvas.draw_circle(center + Vector2(sx * 0.205, 0.02) * r, r * 0.052, Color(pal["seal"], 0.30))
	canvas.draw_arc(center + Vector2(0.0, 0.01) * r, r * 0.060, PI * 0.15, PI * 0.85, 10,
		Color(pal["ink"], 0.72), maxf(1.0, r * 0.030), true)


static func _draw_sleeve(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	var top_half := half_width_at(SLEEVE_TOP_Y) - 0.018
	var bottom_half := half_width_at(SLEEVE_BOTTOM_Y) - 0.018
	var band := PackedVector2Array([
		center + Vector2(-top_half, SLEEVE_TOP_Y) * r, center + Vector2(top_half, SLEEVE_TOP_Y) * r,
		center + Vector2(bottom_half, SLEEVE_BOTTOM_Y) * r,
		center + Vector2(-bottom_half, SLEEVE_BOTTOM_Y) * r,
	])
	canvas.draw_colored_polygon(band, Color(pal["seal"], 0.86))
	canvas.draw_line(center + Vector2(-top_half, SLEEVE_TOP_Y) * r,
		center + Vector2(top_half, SLEEVE_TOP_Y) * r, Color(pal["gold_light"], 0.85), maxf(1.0, r * 0.035), true)
	canvas.draw_line(center + Vector2(-bottom_half, SLEEVE_BOTTOM_Y) * r,
		center + Vector2(bottom_half, SLEEVE_BOTTOM_Y) * r, Color(pal["gold_light"], 0.85), maxf(1.0, r * 0.035), true)
	_closed_polyline(canvas, band, Color(pal["ink"], 0.78), maxf(1.2, r * 0.050))
	# 杯套中央金线小菱形扣。
	var c := center + Vector2(0.0, (SLEEVE_TOP_Y + SLEEVE_BOTTOM_Y) * 0.5) * r
	var d := r * 0.090
	var diamond := PackedVector2Array([
		c + Vector2(0.0, -d), c + Vector2(d * 0.78, 0.0),
		c + Vector2(0.0, d), c + Vector2(-d * 0.78, 0.0),
	])
	canvas.draw_colored_polygon(diamond, Color(pal["gold_light"], 0.92))
	_closed_polyline(canvas, diamond, Color(pal["ink"], 0.65), maxf(1.0, r * 0.025))


## 奶盖 + 金色杯沿：顶部蓬松奶白团、滴落小团与杯沿金线。
static func _draw_cap(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	var cap_color := Color(pal["paper"], 0.98)
	var cc := center + CAP_CENTER * r
	canvas.draw_circle(cc + Vector2(r * 0.03, r * 0.045), r * CAP_RX, Color(pal["ink"], 0.28))
	var pts := PackedVector2Array()
	for i in 28:
		var theta := TAU * float(i) / 28.0
		pts.append(center + (CAP_CENTER + Vector2(cos(theta) * CAP_RX, sin(theta) * CAP_RY)) * r)
	canvas.draw_colored_polygon(pts, cap_color)
	canvas.draw_circle(center + Vector2(-0.24, -0.62) * r, r * 0.150, cap_color)
	canvas.draw_circle(center + Vector2(0.18, -0.64) * r, r * 0.135, cap_color)
	canvas.draw_circle(center + Vector2(0.10, -0.42) * r, r * 0.085, cap_color)
	canvas.draw_circle(center + Vector2(-0.19, -0.43) * r, r * 0.065, cap_color)
	_closed_polyline(canvas, pts, Color(pal["ink"], 0.92), maxf(1.4, r * 0.075))
	_closed_polyline(canvas, pts, Color(pal["gold"], 0.80), maxf(1.0, r * 0.032))
	canvas.draw_arc(cc + Vector2(-0.06, -0.02) * r, r * 0.30, PI * 1.12, PI * 1.52, 12,
		Color(pal["paper"], 0.55), maxf(1.0, r * 0.040), true)
	canvas.draw_line(center + Vector2(-CUP_TOP_HALF, CUP_TOP_Y) * r,
		center + Vector2(CUP_TOP_HALF, CUP_TOP_Y) * r, Color(pal["ink"], 0.88), maxf(1.6, r * 0.080), true)
	canvas.draw_line(center + Vector2(-CUP_TOP_HALF * 0.92, CUP_TOP_Y) * r,
		center + Vector2(CUP_TOP_HALF * 0.92, CUP_TOP_Y) * r, pal["gold"], maxf(1.0, r * 0.045), true)


static func _draw_bubbles(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	for item in BUBBLES:
		var pos: Vector2 = item[0]
		var p := center + pos * r
		var s := r * float(item[1])
		canvas.draw_circle(p, s, Color(pal["paper"], 0.42))
		canvas.draw_arc(p, s, 0.0, TAU, 14, Color(pal["gold_light"], 0.72), maxf(1.0, r * 0.022), true)
	canvas.draw_arc(center, r * 1.02, PI * 1.04, PI * 1.52, 18,
		Color(pal["gold"], 0.42), maxf(1.0, r * 0.032), true)


static func _closed_polyline(
	canvas: CanvasItem, points: PackedVector2Array, color: Color, width: float
) -> void:
	if points.size() < 2:
		return
	var line := PackedVector2Array(points)
	line.append(points[0])
	canvas.draw_polyline(line, color, width, true)
