extends RefCounted

## 小雪（xiaoxue）徽记：水墨小企鹅（visual.motif = "penguin"）。
## 纯程序矢量，复用 piece_art 的 palette；棋盘令牌 / 商店圆牌 / 介绍框预览共用同一路径。
## 构图：圆润墨色身体 + 纸白肚皮与面颊 + 橙金喙/脚蹼 + 朱砂围巾 + 飘雪点；
## 只画在约 1.06r 内；不旋转、不随 180° 视角翻转（只翻格位）。

const SNOW_DOTS := [
	Vector2(-0.72, -0.62), Vector2(0.76, 0.40), Vector2(-0.66, 0.52), Vector2(0.64, -0.72),
]
const SNOW_RADII := [0.085, 0.065, 0.055, 0.050]


static func draw(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	if r < 1.0:
		return
	_draw_backdrop(canvas, center, r, pal)
	_draw_flippers(canvas, center, r, pal)
	_draw_feet(canvas, center, r, pal)
	_draw_body(canvas, center, r, pal)
	_draw_belly(canvas, center, r, pal)
	_draw_face(canvas, center, r, pal)
	_draw_scarf(canvas, center, r, pal)
	_draw_beak(canvas, center, r, pal)
	_draw_snow(canvas, center, r, pal)
	_draw_outer_marks(canvas, center, r, pal)


static func _draw_backdrop(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	canvas.draw_circle(center, r * 1.04, Color(pal["rim"], 0.16))
	canvas.draw_circle(center + Vector2(0.0, r * 0.05), r * 0.88, Color(pal["rim"], 0.08))


static func _draw_flippers(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	var ink := Color(pal["ink"], 0.95)
	for side in [-1.0, 1.0]:
		var pivot := center + Vector2(float(side) * r * 0.54, -r * 0.02)
		var wing := _ellipse_points(pivot, r * 0.16, r * 0.36, float(side) * 0.42, 22)
		canvas.draw_colored_polygon(wing, ink)
		canvas.draw_polyline(_closed(wing), Color(pal["gold_light"], 0.28),
			maxf(1.0, r * 0.022), true)


static func _draw_feet(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	var amber := Color(pal["gold_light"]).lerp(Color("#f0a03c"), 0.50)
	for side in [-1.0, 1.0]:
		var c := center + Vector2(float(side) * r * 0.27, r * 0.78)
		var foot := _ellipse_points(c, r * 0.20, r * 0.085, float(side) * 0.16, 18)
		canvas.draw_colored_polygon(foot, amber)
		canvas.draw_polyline(_closed(foot), Color(pal["ink"], 0.55),
			maxf(1.0, r * 0.030), true)


static func _draw_body(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	# 墨影压底 + 圆润墨色身体。
	var shadow := _ellipse_points(center + Vector2(r * 0.035, r * 0.07), r * 0.61, r * 0.72, 0.0, 30)
	canvas.draw_colored_polygon(shadow, Color(pal["ink"], 0.30))
	var body := _ellipse_points(center + Vector2(0.0, r * 0.02), r * 0.60, r * 0.72, 0.0, 30)
	canvas.draw_colored_polygon(body, Color(pal["ink"], 0.96))
	# 顶部受光弧 + 金线勾边（淡）。
	canvas.draw_arc(
		center + Vector2(0.0, r * 0.02), r * 0.52, PI * 1.12, PI * 1.52, 16,
		Color(pal["rim"], 0.34), maxf(1.0, r * 0.05), true
	)
	canvas.draw_polyline(_closed(body), Color(pal["gold"], 0.42),
		maxf(1.0, r * 0.026), true)


static func _draw_belly(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	var belly := _ellipse_points(center + Vector2(0.0, r * 0.22), r * 0.40, r * 0.50, 0.0, 26)
	canvas.draw_colored_polygon(belly, Color(pal["paper"], 0.96))
	canvas.draw_arc(
		center + Vector2(0.0, r * 0.22), r * 0.40, PI * 0.12, PI * 0.88, 16,
		Color(pal["ink"], 0.16), maxf(1.0, r * 0.035), true
	)


static func _draw_face(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	# 纸白面颊两块（连成心形脸），墨瞳 + 高光。
	for side in [-1.0, 1.0]:
		var cheek := center + Vector2(float(side) * r * 0.20, -r * 0.22)
		var mask := _ellipse_points(cheek, r * 0.23, r * 0.23, 0.0, 20)
		canvas.draw_colored_polygon(mask, Color(pal["paper"], 0.96))
		var eye := cheek + Vector2(float(side) * r * 0.02, -r * 0.01)
		canvas.draw_circle(eye, r * 0.072, Color(pal["ink"], 0.96))
		canvas.draw_circle(eye + Vector2(-r * 0.024, -r * 0.028), r * 0.026,
			Color(pal["paper"], 0.92))
	var chin := _ellipse_points(center + Vector2(0.0, -r * 0.08), r * 0.26, r * 0.20, 0.0, 20)
	canvas.draw_colored_polygon(chin, Color(pal["paper"], 0.94))


static func _draw_scarf(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	var red: Color = pal["seal"]
	var band := PackedVector2Array()
	for i in range(11):
		var t := float(i) / 10.0
		var x := lerpf(-0.48, 0.48, t) * r
		var lift := -sin(t * PI) * r * 0.055
		band.append(center + Vector2(x, r * 0.075 + lift))
	for i in range(11):
		var t := 1.0 - float(i) / 10.0
		var x := lerpf(-0.48, 0.46, t) * r
		var lift := -sin(t * PI) * r * 0.035
		band.append(center + Vector2(x, r * 0.195 + lift))
	canvas.draw_colored_polygon(band, Color(red, 0.95))
	canvas.draw_polyline(_closed(band), Color(pal["ink"], 0.50),
		maxf(1.0, r * 0.026), true)
	# 垂下的一截围巾尾（右侧）。
	var tail := PackedVector2Array([
		center + Vector2(r * 0.27, r * 0.14),
		center + Vector2(r * 0.41, r * 0.14),
		center + Vector2(r * 0.45, r * 0.44),
		center + Vector2(r * 0.31, r * 0.46),
	])
	canvas.draw_colored_polygon(tail, Color(red, 0.92))
	canvas.draw_polyline(_closed(tail), Color(pal["ink"], 0.45),
		maxf(1.0, r * 0.024), true)
	canvas.draw_line(
		center + Vector2(r * 0.32, r * 0.16), center + Vector2(r * 0.33, r * 0.40),
		Color(red.lightened(0.28), 0.55), maxf(1.0, r * 0.030), true
	)


static func _draw_beak(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	var amber := Color(pal["gold_light"]).lerp(Color("#f0a03c"), 0.55)
	var beak := PackedVector2Array([
		center + Vector2(0.0, -r * 0.17),
		center + Vector2(-r * 0.135, -r * 0.065),
		center + Vector2(0.0, r * 0.055),
		center + Vector2(r * 0.135, -r * 0.065),
	])
	canvas.draw_colored_polygon(beak, amber)
	canvas.draw_polyline(_closed(beak), Color(pal["ink"], 0.52),
		maxf(1.0, r * 0.028), true)
	canvas.draw_line(
		center + Vector2(-r * 0.085, -r * 0.070), center + Vector2(0.0, -r * 0.030),
		Color(pal["paper"], 0.50), maxf(1.0, r * 0.026), true
	)


static func _draw_snow(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	for i in SNOW_DOTS.size():
		var point: Vector2 = SNOW_DOTS[i]
		var s: float = float(SNOW_RADII[i])
		canvas.draw_circle(center + point * r, r * s, Color(pal["paper"], 0.78))
		canvas.draw_arc(center + point * r, r * s, 0.0, TAU, 14,
			Color(pal["rim"], 0.42), maxf(1.0, r * 0.020), true)


static func _draw_outer_marks(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	var gold: Color = pal["gold"]
	canvas.draw_arc(
		center, r * 1.00, PI * 1.02, PI * 1.52, 18,
		Color(gold.r, gold.g, gold.b, 0.42), maxf(1.0, r * 0.032), true
	)


## 椭圆采样（含旋转）：中心 center、半轴 rx/ry、旋转 rotation 弧度。
static func _ellipse_points(
	center: Vector2, rx: float, ry: float, rotation: float, steps: int
) -> PackedVector2Array:
	var points := PackedVector2Array()
	var safe := maxi(8, steps)
	var cos_r := cos(rotation)
	var sin_r := sin(rotation)
	for i in safe:
		var angle := TAU * float(i) / float(safe)
		var local := Vector2(cos(angle) * rx, sin(angle) * ry)
		points.append(center + Vector2(
			local.x * cos_r - local.y * sin_r,
			local.x * sin_r + local.y * cos_r
		))
	return points


static func _closed(points: PackedVector2Array) -> PackedVector2Array:
	var line := PackedVector2Array(points)
	if not line.is_empty():
		line.append(line[0])
	return line
