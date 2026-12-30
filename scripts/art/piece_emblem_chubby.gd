extends RefCounted

## 胖子（pang_zi）徽记：水墨圆胖身躯 + 肚腩弧线 + 软尺 + 方孔钱（visual.motif = "chubby"）。
## 纯程序矢量，复用 piece_art 的 palette；棋盘令牌 / 商店圆牌 / 介绍框预览共用同一路径。
## 构图：圆头圆身胖墩（纸白 + 土金赭色身躯 + 墨边 + 金线包边）、右下一枚金色方孔钱
## （「减肥换金币」）、腰腹一圈带刻度的软尺、肚腩弧线与肚脐、头侧两滴汗珠；
## 只画在约 1.04r 内；不旋转、不随 180° 视角翻转（只翻格位）。

const BODY_SAMPLES := 40
const HEAD_CENTER := Vector2(0.0, -0.44)
const HEAD_RADIUS := 0.25
const BODY_CENTER := Vector2(0.0, 0.16)
const BODY_RX := 0.62
const BODY_RY := 0.56
const COIN_CENTER := Vector2(0.47, 0.50)
const COIN_RADIUS := 0.24
const COIN_HOLE := 0.09
const COIN_TILT := 0.14
const TAPE_RX := 0.575
const TAPE_RY := 0.40
const TAPE_Y := 0.02
const TAPE_SAMPLES := 25
const TAPE_TICKS := 7
const SWEAT_DROPS := [[Vector2(0.50, -0.46), 0.070], [Vector2(0.64, -0.26), 0.048]]


static func draw(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	if r < 1.0:
		return
	_draw_backdrop(canvas, center, r, pal)
	_draw_body(canvas, center, r, pal)
	_draw_belly(canvas, center, r, pal)
	_draw_tape(canvas, center, r, pal)
	_draw_head(canvas, center, r, pal)
	_draw_coin(canvas, center, r, pal)
	_draw_sweat(canvas, center, r, pal)


static func _draw_backdrop(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	canvas.draw_circle(center, r * 1.06, Color(pal["rim"], 0.16))
	canvas.draw_circle(center + Vector2(0.0, r * 0.04), r * 0.86, Color(pal["rim"], 0.08))
	canvas.draw_arc(center, r * 1.02, PI * 1.04, PI * 1.54, 18,
		Color(pal["gold"], 0.42), maxf(1.0, r * 0.032), true)


## 圆肚主体轮廓（椭圆，采样成多边形供填充与描边）。
static func body_points(center: Vector2, r: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in BODY_SAMPLES:
		var theta := TAU * float(i) / float(BODY_SAMPLES)
		points.append(center + (BODY_CENTER + Vector2(cos(theta) * BODY_RX, sin(theta) * BODY_RY)) * r)
	return points


static func _draw_body(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	var body := body_points(center, r)
	var shadow := PackedVector2Array()
	for point in body:
		shadow.append(point + Vector2(r * 0.04, r * 0.055))
	canvas.draw_colored_polygon(shadow, Color(pal["ink"], 0.30))
	var skin := Color(pal["paper"], 0.95).lerp(Color(pal["accent"]), 0.42)
	canvas.draw_colored_polygon(body, skin)
	canvas.draw_arc(center + (BODY_CENTER + Vector2(-0.06, -0.10)) * r, r * 0.52,
		PI * 1.04, PI * 1.56, 16, Color(pal["paper"], 0.42), maxf(1.0, r * 0.060), true)
	canvas.draw_arc(center + Vector2(0.08, 0.30) * r, r * 0.44,
		PI * 0.12, PI * 0.52, 14, Color(pal["ink"], 0.20), maxf(1.0, r * 0.065), true)
	_closed_polyline(canvas, body, Color(pal["ink"], 0.95), maxf(1.4, r * 0.085))
	_closed_polyline(canvas, body, Color(pal["gold"], 0.92), maxf(1.0, r * 0.040))


## 肚腩弧线 + 肚脐：下腹浅色圆肚 + 一道墨弧强调圆滚肚腩。
static func _draw_belly(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	var belly := center + Vector2(0.0, 0.30) * r
	canvas.draw_circle(belly, r * 0.30, Color(pal["paper"], 0.30))
	canvas.draw_arc(belly, r * 0.30, PI * 0.10, PI * 0.90, 16,
		Color(pal["ink"], 0.28), maxf(1.0, r * 0.035), true)
	canvas.draw_arc(center + Vector2(0.0, 0.44) * r, r * 0.055, PI * 0.15, PI * 0.95, 10,
		Color(pal["ink"], 0.45), maxf(1.0, r * 0.030), true)


## 软尺弧线采样：腰腹上一道下垂的金色软尺（右 → 下 → 左）。
static func tape_points(center: Vector2, r: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in TAPE_SAMPLES:
		var t := float(i) / float(TAPE_SAMPLES - 1)
		var angle := lerpf(PI * 0.16, PI * 0.84, t)
		points.append(center + Vector2(cos(angle) * TAPE_RX, sin(angle) * TAPE_RY + TAPE_Y) * r)
	return points


static func _draw_tape(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	var points := tape_points(center, r)
	if points.size() < 2:
		return
	canvas.draw_polyline(points, Color(pal["ink"], 0.78), maxf(1.5, r * 0.105), true)
	canvas.draw_polyline(points, pal["gold"], maxf(1.2, r * 0.070), true)
	canvas.draw_polyline(points, Color(pal["paper"], 0.55), maxf(1.0, r * 0.020), true)
	# 软尺刻度：沿弧线法向画短墨线。
	for k in TAPE_TICKS:
		var idx := int(round(lerpf(3.0, float(TAPE_SAMPLES - 4), float(k) / float(TAPE_TICKS - 1))))
		var p := points[idx]
		var tangent := (points[mini(points.size() - 1, idx + 1)] - points[maxi(0, idx - 1)]).normalized()
		var normal := Vector2(-tangent.y, tangent.x)
		var tick := r * (0.058 if k % 2 == 0 else 0.038)
		canvas.draw_line(p - normal * tick * 0.15, p - normal * tick,
			Color(pal["ink"], 0.68), maxf(1.0, r * 0.020), true)


static func _draw_head(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	var hc := center + HEAD_CENTER * r
	var hr := r * HEAD_RADIUS
	canvas.draw_circle(hc + Vector2(r * 0.03, r * 0.04), hr * 1.06, Color(pal["ink"], 0.30))
	canvas.draw_circle(hc, hr + r * 0.035, Color(pal["ink"], 0.95))
	canvas.draw_circle(hc, hr, Color(pal["paper"], 0.98).lerp(Color(pal["accent"]), 0.30))
	canvas.draw_arc(hc, hr * 0.92, 0.0, TAU, 24, Color(pal["gold"], 0.90), maxf(1.0, r * 0.040), true)
	for sx in [-1.0, 1.0]:
		var ear := hc + Vector2(sx * hr * 1.02, -hr * 0.08)
		canvas.draw_circle(ear, r * 0.075, Color(pal["ink"], 0.90))
		canvas.draw_circle(ear, r * 0.048, Color(pal["paper"], 0.92))
		canvas.draw_circle(hc + Vector2(sx * r * 0.085, -r * 0.03), r * 0.036, Color(pal["ink"], 0.95))
		canvas.draw_circle(hc + Vector2(sx * r * 0.160, r * 0.075), r * 0.052, Color(pal["seal"], 0.30))
	canvas.draw_arc(hc + Vector2(0.0, r * 0.06), r * 0.060, PI * 0.15, PI * 0.85, 10,
		Color(pal["ink"], 0.70), maxf(1.0, r * 0.030), true)


static func _draw_coin(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	var c := center + COIN_CENTER * r
	var cr := r * COIN_RADIUS
	canvas.draw_circle(c + Vector2(r * 0.03, r * 0.04), cr * 1.06, Color(pal["ink"], 0.30))
	canvas.draw_circle(c, cr, pal["gold"])
	canvas.draw_circle(c, cr * 0.82, pal["gold_light"])
	canvas.draw_arc(c, cr, 0.0, TAU, 24, Color(pal["ink"], 0.62), maxf(1.0, r * 0.045), true)
	canvas.draw_arc(c, cr * 0.82, PI * 0.95, PI * 1.55, 12, Color(pal["paper"], 0.55), maxf(1.0, r * 0.030), true)
	var hole := r * COIN_HOLE
	var corners := PackedVector2Array()
	for raw in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var v: Vector2 = raw
		corners.append(c + _rotate(v * hole, COIN_TILT))
	canvas.draw_colored_polygon(corners, Color(pal["ink"], 0.80))
	_closed_polyline(canvas, corners, Color(pal["gold_light"], 0.62), maxf(1.0, r * 0.022))


static func _draw_sweat(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	var drop := Color(pal["paper"], 0.88).lerp(Color("#8fc7d6"), 0.55)
	for item in SWEAT_DROPS:
		var pos: Vector2 = item[0]
		var p := center + pos * r
		var s := r * float(item[1])
		canvas.draw_circle(p, s, drop)
		canvas.draw_arc(p, s, 0.0, TAU, 12, Color(pal["ink"], 0.35), maxf(1.0, r * 0.022), true)
		canvas.draw_circle(p + Vector2(-s * 0.28, -s * 0.28), s * 0.32, Color(1, 1, 1, 0.75))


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
