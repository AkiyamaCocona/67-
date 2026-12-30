extends RefCounted

## 贝宁（beining）徽记：水墨扇贝 + 珍珠（visual.motif = "shell"，theme earth）。
## 纯程序矢量，复用 piece_art 的 palette；棋盘令牌 / 商店圆牌 / 介绍框预览共用同一路径。
## 构图：上宽下窄的七瓣扇贝（宣纸/赭金扇面 + 金色放射肋 + 墨线勾边）+ 底部金色贝壳铰链，
## 扇心托一枚纸白珍珠（金环 + 高光），扇外点缀几粒沙泡；只画在约 1.06r 内；
## 不旋转、不随 180° 视角翻转（只翻格位）。

const SAMPLES := 56
const LOBES := 7
const FAN_RADIUS := 0.98
const FAN_INNER := 0.86
## 扇面从左侧略低于水平（-1.05π）经正上方（-0.5π）扫到右侧略低于水平（+0.05π）；
## 两端低于铰链上方，避免侧边连线交叉导致多边形退化。
const ANGLE_START := -PI * 1.05
const ANGLE_END := PI * 0.05
const HINGE_Y := 0.58
const HINGE_HALF := 0.24
const HINGE_BOTTOM_Y := 0.78
const HINGE_BOTTOM_HALF := 0.17
const PEARL_CENTER := Vector2(0.0, -0.08)
const PEARL_RADIUS := 0.26
const BUBBLES := [
	[Vector2(-0.72, 0.46), 0.070],
	[Vector2(-0.56, 0.62), 0.045],
	[Vector2(0.70, 0.50), 0.058],
]


static func draw(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	if r < 1.0:
		return
	_draw_backdrop(canvas, center, r, pal)
	_draw_fan(canvas, center, r, pal)
	_draw_ribs(canvas, center, r, pal)
	_draw_hinge(canvas, center, r, pal)
	_draw_pearl(canvas, center, r, pal)
	_draw_bubbles(canvas, center, r, pal)


static func _draw_backdrop(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	canvas.draw_circle(center, r * 1.06, Color(pal["rim"], 0.16))
	canvas.draw_circle(center + Vector2(0.0, r * 0.04), r * 0.86, Color(pal["rim"], 0.08))


## 扇贝外轮廓：从左上扇角沿七瓣波浪弧扫到右上扇角（瓣峰外鼓、瓣谷内收）。
static func outline_points(center: Vector2, r: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in SAMPLES + 1:
		var t := float(i) / float(SAMPLES)
		var angle := lerpf(ANGLE_START, ANGLE_END, t)
		var bulge := absf(sin(PI * float(LOBES) * t))
		var radius := FAN_RADIUS * (FAN_INNER + (1.0 - FAN_INNER) * bulge)
		points.append(center + Vector2(cos(angle), sin(angle)) * radius * r)
	return points


## 完整贝壳多边形：外轮廓（左 → 顶 → 右）+ 底部两铰链角（右 → 左，闭合回左端；供填充与描边）。
static func body_points(center: Vector2, r: float) -> PackedVector2Array:
	var points := outline_points(center, r)
	points.append(center + Vector2(HINGE_HALF, HINGE_Y) * r)
	points.append(center + Vector2(-HINGE_HALF, HINGE_Y) * r)
	return points


static func _draw_fan(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	var body := body_points(center, r)
	var shadow := body_points(center + Vector2(r * 0.04, r * 0.05), r)
	canvas.draw_colored_polygon(shadow, Color(pal["ink"], 0.30))
	var shell := Color(pal["paper"], 0.94).lerp(Color(pal["accent"]), 0.18)
	canvas.draw_colored_polygon(body, Color(shell, 0.97))
	# 上缘受光弧 + 扇面下部暖色阴影，给贝壳一点弧度体积。
	canvas.draw_arc(
		center + Vector2(0.0, r * 0.05), r * 0.68, PI * 1.15, PI * 1.85, 18,
		Color(pal["paper"], 0.48), maxf(1.0, r * 0.055), true
	)
	canvas.draw_arc(
		center + Vector2(0.0, -r * 0.10), r * 0.72, PI * 0.20, PI * 0.80, 16,
		Color(pal["accent"], 0.30), maxf(1.0, r * 0.06), true
	)
	_closed_polyline(canvas, body, Color(pal["ink"], 0.95), maxf(1.4, r * 0.085))
	_closed_polyline(canvas, body, pal["gold"], maxf(1.0, r * 0.040))


## 放射肋：从铰链上方指向每瓣峰心（金色）与瓣谷（淡墨），只画到扇缘内侧。
static func _draw_ribs(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	var origin := center + Vector2(0.0, HINGE_Y * 0.92) * r
	for k in LOBES:
		var peak_t := (float(k) + 0.5) / float(LOBES)
		var peak := _fan_point(center, r, peak_t, 0.90)
		canvas.draw_line(
			origin, peak, Color(pal["gold"], 0.72), maxf(1.0, r * 0.042), true
		)
		if k > 0:
			var valley_t := float(k) / float(LOBES)
			var valley := _fan_point(center, r, valley_t, 0.88)
			canvas.draw_line(
				origin, valley, Color(pal["ink"], 0.30), maxf(1.0, r * 0.032), true
			)


static func _fan_point(center: Vector2, r: float, t: float, scale: float) -> Vector2:
	var angle := lerpf(ANGLE_START, ANGLE_END, t)
	var bulge := absf(sin(PI * float(LOBES) * t))
	var radius := FAN_RADIUS * (FAN_INNER + (1.0 - FAN_INNER) * bulge) * scale
	return center + Vector2(cos(angle), sin(angle)) * radius * r


static func _draw_hinge(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	var hinge := PackedVector2Array([
		center + Vector2(-HINGE_HALF, HINGE_Y) * r,
		center + Vector2(HINGE_HALF, HINGE_Y) * r,
		center + Vector2(HINGE_BOTTOM_HALF, HINGE_BOTTOM_Y) * r,
		center + Vector2(-HINGE_BOTTOM_HALF, HINGE_BOTTOM_Y) * r,
	])
	canvas.draw_colored_polygon(hinge, pal["gold"])
	canvas.draw_line(
		center + Vector2(-HINGE_BOTTOM_HALF * 0.7, HINGE_Y + 0.07) * r,
		center + Vector2(HINGE_BOTTOM_HALF * 0.7, HINGE_Y + 0.07) * r,
		Color(pal["gold_light"], 0.85), maxf(1.0, r * 0.040), true
	)
	_closed_polyline(canvas, hinge, Color(pal["ink"], 0.92), maxf(1.2, r * 0.065))


static func _draw_pearl(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	var c := center + PEARL_CENTER * r
	var pr := r * PEARL_RADIUS
	canvas.draw_circle(c + Vector2(r * 0.03, r * 0.04), pr * 1.08, Color(pal["ink"], 0.30))
	canvas.draw_circle(c, pr, Color(pal["paper"], 0.98))
	canvas.draw_circle(c + Vector2(0.0, r * 0.02), pr * 0.80, Color(pal["paper_deep"], 0.55))
	canvas.draw_circle(c + Vector2(r * 0.03, r * 0.05), pr * 0.86,
		Color(pal["paper"], 0.94))
	canvas.draw_arc(c, pr, 0.0, TAU, 24, Color(pal["gold"], 0.92),
		maxf(1.0, r * 0.045), true)
	canvas.draw_arc(c, pr * 0.78, PI * 0.10, PI * 0.52, 12,
		Color(pal["gold_light"], 0.55), maxf(1.0, r * 0.028), true)
	canvas.draw_circle(c + Vector2(-r * 0.085, -r * 0.095), r * 0.062,
		Color(1.0, 1.0, 1.0, 0.85))


static func _draw_bubbles(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	for item in BUBBLES:
		var pos: Vector2 = item[0]
		var sz: float = float(item[1])
		var p := center + pos * r
		canvas.draw_circle(p, r * sz, Color(pal["rim"], 0.38))
		canvas.draw_arc(p, r * sz, 0.0, TAU, 14, Color(pal["gold_light"], 0.72),
			maxf(1.0, r * 0.022), true)
	canvas.draw_arc(
		center, r * 1.00, PI * 1.04, PI * 1.52, 18,
		Color(pal["gold"], 0.42), maxf(1.0, r * 0.032), true
	)


static func _closed_polyline(
	canvas: CanvasItem, points: PackedVector2Array, color: Color, width: float
) -> void:
	if points.size() < 2:
		return
	var line := PackedVector2Array(points)
	line.append(points[0])
	canvas.draw_polyline(line, color, width, true)
