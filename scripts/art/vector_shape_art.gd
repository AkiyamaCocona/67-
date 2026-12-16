extends RefCounted

## 通用矢量绘制工具：椭圆/弧线、渐变采样、明暗缩放、圆角多边形。
## 纯绘制工具，不读规则/状态、不改节点；供宝器令牌等立绘复用。


static func ellipse_points(
	center: Vector2,
	rx: float,
	ry: float,
	segments: int = 40,
	rotation: float = 0.0,
	start_angle: float = 0.0,
	end_angle: float = TAU
) -> PackedVector2Array:
	var full := absf(end_angle - start_angle) >= TAU - 0.0001
	var count := segments if full else segments + 1
	var pts := PackedVector2Array()
	var cos_r := cos(rotation)
	var sin_r := sin(rotation)
	for i in count:
		var ang := start_angle + (end_angle - start_angle) * (float(i) / float(segments))
		var v := Vector2(cos(ang) * rx, sin(ang) * ry)
		pts.append(center + Vector2(v.x * cos_r - v.y * sin_r, v.x * sin_r + v.y * cos_r))
	return pts


static func fill_ellipse(
	canvas: CanvasItem,
	center: Vector2,
	rx: float,
	ry: float,
	color: Color,
	segments: int = 40,
	rotation: float = 0.0
) -> void:
	if canvas == null or rx <= 0.05 or ry <= 0.05:
		return
	canvas.draw_colored_polygon(ellipse_points(center, rx, ry, segments, rotation), color)


static func stroke_ellipse(
	canvas: CanvasItem,
	center: Vector2,
	rx: float,
	ry: float,
	color: Color,
	width: float,
	segments: int = 48,
	rotation: float = 0.0,
	start_angle: float = 0.0,
	end_angle: float = TAU
) -> void:
	if canvas == null or rx <= 0.05 or ry <= 0.05 or width <= 0.02:
		return
	var pts := ellipse_points(center, rx, ry, segments, rotation, start_angle, end_angle)
	canvas.draw_polyline(pts, color, width, true)


## stops 形如 [[position, Color], ...]（position 升序），返回 positions 区间内线性插值颜色。
static func sample_gradient(stops: Array, t: float) -> Color:
	var first_pos := float(stops[0][0])
	var last_pos := float(stops[stops.size() - 1][0])
	var clamped := clampf(t, first_pos, last_pos)
	for i in range(stops.size() - 1):
		var a = stops[i]
		var b = stops[i + 1]
		if clamped > float(b[0]):
			continue
		var span: float = maxf(0.0001, float(b[0]) - float(a[0]))
		var k := (clamped - float(a[0])) / span
		var ca: Color = a[1]
		var cb: Color = b[1]
		return Color(
			lerpf(ca.r, cb.r, k), lerpf(ca.g, cb.g, k),
			lerpf(ca.b, cb.b, k), lerpf(ca.a, cb.a, k)
		)
	return stops[stops.size() - 1][1]


static func shade(color: Color, factor: float) -> Color:
	return Color(
		clampf(color.r * factor, 0.0, 1.0),
		clampf(color.g * factor, 0.0, 1.0),
		clampf(color.b * factor, 0.0, 1.0),
		color.a
	)


static func rounded_rect_points(
	center: Vector2,
	half_w: float,
	half_h: float,
	radius: float,
	rotation: float = 0.0,
	corner_segments: int = 4
) -> PackedVector2Array:
	var r := clampf(radius, 0.0, minf(half_w, half_h))
	var corners := [
		[Vector2(half_w - r, -half_h + r), -PI * 0.5],
		[Vector2(half_w - r, half_h - r), 0.0],
		[Vector2(-half_w + r, half_h - r), PI * 0.5],
		[Vector2(-half_w + r, -half_h + r), PI],
	]
	var pts := PackedVector2Array()
	var cos_r := cos(rotation)
	var sin_r := sin(rotation)
	for corner in corners:
		var c: Vector2 = corner[0]
		var a0: float = corner[1]
		for i in range(corner_segments + 1):
			var ang := a0 + PI * 0.5 * float(i) / float(corner_segments)
			var v := c + Vector2(cos(ang), sin(ang)) * r
			pts.append(center + Vector2(v.x * cos_r - v.y * sin_r, v.x * sin_r + v.y * cos_r))
	return pts
