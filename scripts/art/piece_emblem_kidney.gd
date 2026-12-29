extends RefCounted

## 肾王（shen_wang）徽记：水墨豆形肾 + 金色方孔钱（visual.motif = "kidney"）。
## 纯程序矢量，复用 piece_art 的 palette；棋盘令牌 / 商店圆牌 / 介绍框预览共用同一路径。
## 构图：右侧带肾门凹陷的豆形肾（朱红 / 赭色肾身 + 墨边 + 金线包边 + 纸白高光），
## 右下叠一枚金色方孔钱，点出「金币上限」主题；只画在约 1.06r 内；
## 不旋转、不随 180° 视角翻转（只翻格位）。

const BODY_SAMPLES := 48
const BODY_RX := 0.80
const BODY_RY := 0.92
const BODY_SHIFT := Vector2(-0.04, -0.02)
const NOTCH_DEPTH := 0.34
const NOTCH_WIDTH := 0.62
const TILT := -0.18
const COIN_CENTER := Vector2(0.46, 0.46)
const COIN_RADIUS := 0.30
const COIN_HOLE := 0.115
const COIN_TILT := 0.16


static func draw(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	if r < 1.0:
		return
	_draw_backdrop(canvas, center, r, pal)
	_draw_kidney(canvas, center, r, pal)
	_draw_coin(canvas, center, r, pal)
	_draw_outer_marks(canvas, center, r, pal)


static func _draw_backdrop(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	canvas.draw_circle(center, r * 1.06, Color(pal["rim"], 0.16))
	canvas.draw_circle(center + Vector2(0.0, r * 0.04), r * 0.86, Color(pal["rim"], 0.08))


static func _draw_kidney(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	var body := body_points(center, r)
	var shadow := body_points(center + Vector2(r * 0.045, r * 0.055), r)
	canvas.draw_colored_polygon(shadow, Color(pal["ink"], 0.30))
	var flesh := Color(pal["seal"]).lerp(Color(pal["accent"]).darkened(0.12), 0.38)
	canvas.draw_colored_polygon(body, Color(flesh, 0.97))
	# 左上受光弧 + 椭圆高光；右下压暗，给出豆形肾的圆润体积。
	canvas.draw_arc(
		center + BODY_SHIFT * r, r * 0.56, PI * 1.04, PI * 1.56, 16,
		Color(pal["paper"], 0.42), maxf(1.0, r * 0.065), true
	)
	canvas.draw_circle(
		center + Vector2(-0.30, -0.34) * r, r * 0.115, Color(pal["paper"], 0.26)
	)
	canvas.draw_arc(
		center + Vector2(0.06, 0.08) * r, r * 0.70, PI * 0.12, PI * 0.52, 14,
		Color(pal["ink"], 0.22), maxf(1.0, r * 0.07), true
	)
	# 肾门（右侧凹陷）内侧淡墨弧，强调豆形轮廓。
	var notch := _rotate(Vector2(0.24, 0.0), TILT)
	canvas.draw_arc(
		center + notch * r, r * 0.26, TILT - 0.75, TILT + 0.75, 12,
		Color(pal["ink"], 0.42), maxf(1.0, r * 0.045), true
	)
	_closed_polyline(canvas, body, Color(pal["ink"], 0.95), maxf(1.4, r * 0.09))
	_closed_polyline(canvas, body, pal["gold"], maxf(1.0, r * 0.045))


static func _draw_coin(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	var c := center + COIN_CENTER * r
	var cr := r * COIN_RADIUS
	canvas.draw_circle(c + Vector2(r * 0.035, r * 0.045), cr * 1.06, Color(pal["ink"], 0.30))
	canvas.draw_circle(c, cr, pal["gold"])
	canvas.draw_circle(c, cr * 0.82, pal["gold_light"])
	canvas.draw_arc(c, cr, 0.0, TAU, 28, Color(pal["ink"], 0.62), maxf(1.0, r * 0.05), true)
	canvas.draw_arc(
		c, cr * 0.82, PI * 0.95, PI * 1.55, 14,
		Color(pal["paper"], 0.55), maxf(1.0, r * 0.035), true
	)
	# 方孔（轻转一点角度，方孔钱纹）。
	var hole := r * COIN_HOLE
	var corners := PackedVector2Array()
	for raw in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var v: Vector2 = raw
		corners.append(c + _rotate(v * hole, COIN_TILT))
	canvas.draw_colored_polygon(corners, Color(pal["ink"], 0.80))
	_closed_polyline(canvas, corners, Color(pal["gold_light"], 0.62), maxf(1.0, r * 0.025))


static func _draw_outer_marks(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	var gold: Color = pal["gold"]
	canvas.draw_arc(
		center, r * 1.02, PI * 1.04, PI * 1.54, 18,
		Color(gold.r, gold.g, gold.b, 0.42), maxf(1.0, r * 0.032), true
	)
	# 两枚金色小星点，呼应金币主题。
	for item in [[Vector2(-0.60, -0.52), 0.050], [Vector2(-0.76, -0.34), 0.032]]:
		var p: Vector2 = item[0]
		var s: float = float(item[1])
		canvas.draw_circle(center + p * r, r * s, Color(pal["gold_light"], 0.90))
		canvas.draw_arc(
			center + p * r, r * s, 0.0, TAU, 12,
			Color(pal["gold"], 0.70), maxf(1.0, r * 0.020), true
		)


## 豆形肾轮廓（默认朝右凹）：极坐标基础椭圆 + 右侧高斯凹陷 + 整体轻斜。
static func body_points(center: Vector2, r: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in BODY_SAMPLES:
		var theta := TAU * float(i) / float(BODY_SAMPLES)
		var d := minf(theta, TAU - theta)
		var dip := exp(-pow(d / NOTCH_WIDTH, 2.0))
		var base := 1.0 - NOTCH_DEPTH * dip
		var local := Vector2(cos(theta) * BODY_RX * base, sin(theta) * BODY_RY * base)
		points.append(center + _rotate(BODY_SHIFT + local, TILT) * r)
	return points


static func _rotate(v: Vector2, angle: float) -> Vector2:
	var c := cos(angle)
	var s := sin(angle)
	return Vector2(v.x * c - v.y * s, v.x * s + v.y * c)


static func _closed_polyline(
	canvas: CanvasItem, points: PackedVector2Array, color: Color, width: float
) -> void:
	if points.size() < 2:
		return
	var line := PackedVector2Array(points)
	line.append(points[0])
	canvas.draw_polyline(line, color, width, true)
