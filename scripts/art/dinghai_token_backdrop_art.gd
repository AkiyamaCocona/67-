extends RefCounted

## 定海神针地面令牌的牌面背景（v0.61）：暖金云海 + 下方青绿海浪（参考图二氛围）。
## 纯绘制工具，不改规则/状态；全部收在令牌内框圆角矩形内。

const VSA := preload("res://scripts/art/vector_shape_art.gd")

const SKY_TOP := Color("#ecd8aa")
const SKY_MID := Color("#dcbd82")
const SEA_HORIZON_RATIO := 0.635
const SEA_DEEP := Color("#123f4b")
const SEA_MID := Color("#1c5a64")
const SEA_LIGHT := Color("#3a8c8c")
const FOAM := Color("#f3ead2")
const CLOUD_LIGHT := Color("#fbf3dc")
const CLOUD_SHADE := Color("#cfb07c")


static func draw(canvas: CanvasItem, origin: Vector2, s: float, inner: Rect2, inner_radius: float) -> void:
	if canvas == null or s <= 6.0:
		return
	var horizon := inner.position.y + inner.size.y * SEA_HORIZON_RATIO
	# 1) 天光/盖后暖光（留在内框安全区）。
	VSA.fill_ellipse(canvas, origin + Vector2(0.49, 0.29) * s, 0.38 * s, 0.24 * s, Color(1.0, 0.93, 0.72, 0.42), 40)
	VSA.fill_ellipse(canvas, origin + Vector2(0.31, 0.17) * s, 0.17 * s, 0.085 * s, Color(1.0, 0.97, 0.84, 0.35), 32)
	# 2) 青绿海面（底角跟随内框圆角）。
	var sea := _rounded_bottom_rect(inner, horizon, inner_radius)
	canvas.draw_colored_polygon(sea, SEA_MID)
	VSA.fill_ellipse(canvas, Vector2(inner.position.x + inner.size.x * 0.5, horizon + 0.055 * s), inner.size.x * 0.46, 0.085 * s, Color(SEA_LIGHT.r, SEA_LIGHT.g, SEA_LIGHT.b, 0.40), 36)
	VSA.fill_ellipse(canvas, Vector2(inner.position.x + inner.size.x * 0.5, inner.end.y - 0.065 * s), inner.size.x * 0.38, 0.035 * s, Color(SEA_DEEP.r, SEA_DEEP.g, SEA_DEEP.b, 0.62), 32)
	_draw_horizon_islands(canvas, origin, s, inner, horizon)
	_draw_waves(canvas, origin, s, inner, horizon)
	# 3) 海平线云团（都收在内框里，不压白框）。
	_draw_cloud_bank(canvas, origin + Vector2(0.208, 0.598) * s, 0.048 * s, 1.0)
	_draw_cloud_bank(canvas, origin + Vector2(0.792, 0.588) * s, 0.050 * s, -1.0)
	_draw_cloud_bank(canvas, origin + Vector2(0.700, 0.655) * s, 0.036 * s, -1.0)


static func _rounded_bottom_rect(inner: Rect2, top_y: float, r: float) -> PackedVector2Array:
	var radius := clampf(r, 0.0, minf(inner.size.x, inner.size.y) * 0.5)
	var pts := PackedVector2Array()
	pts.append(Vector2(inner.position.x, top_y))
	pts.append(Vector2(inner.end.x, top_y))
	pts.append(Vector2(inner.end.x, inner.end.y - radius))
	for pt in VSA.ellipse_points(Vector2(inner.end.x - radius, inner.end.y - radius), radius, radius, 6, 0.0, 0.0, PI * 0.5):
		pts.append(pt)
	pts.append(Vector2(inner.position.x + radius, inner.end.y))
	for pt in VSA.ellipse_points(Vector2(inner.position.x + radius, inner.end.y - radius), radius, radius, 6, 0.0, PI * 0.5, PI):
		pts.append(pt)
	pts.append(Vector2(inner.position.x, top_y))
	return pts


static func _draw_horizon_islands(canvas: CanvasItem, origin: Vector2, s: float, inner: Rect2, horizon: float) -> void:
	# 两侧远山/礁石剪影，衬出海天层次。
	VSA.fill_ellipse(canvas, Vector2(inner.position.x + inner.size.x * 0.5, horizon + 0.006 * s), inner.size.x * 0.42, 0.010 * s, Color(0.96, 0.88, 0.70, 0.35), 28)
	_draw_island(canvas, origin + Vector2(0.195, 0.598) * s, 0.068 * s, 0.062 * s, 1.0)
	_draw_island(canvas, origin + Vector2(0.800, 0.590) * s, 0.060 * s, 0.068 * s, -1.0)
	_draw_island(canvas, origin + Vector2(0.690, 0.645) * s, 0.030 * s, 0.024 * s, 1.0)


static func _draw_island(canvas: CanvasItem, base: Vector2, half_w: float, height: float, flip: float) -> void:
	var peaks := [
		[-0.95, 0.0], [-0.62, -0.36], [-0.42, -0.22], [-0.16, -0.88],
		[0.06, -0.44], [0.28, -0.68], [0.50, -0.26], [0.78, -0.42], [0.98, 0.0],
	]
	var pts := PackedVector2Array()
	for pk in peaks:
		pts.append(base + Vector2(float(pk[0]) * half_w * flip, float(pk[1]) * height))
	canvas.draw_colored_polygon(pts, Color(0.09, 0.27, 0.30, 0.88))
	var sun_pts := PackedVector2Array([
		base + Vector2(0.28 * half_w * flip, -0.68 * height),
		base + Vector2(0.50 * half_w * flip, -0.26 * height),
		base + Vector2(0.34 * half_w * flip, -0.16 * height),
		base + Vector2(0.16 * half_w * flip, -0.52 * height),
	])
	canvas.draw_colored_polygon(sun_pts, Color(0.55, 0.68, 0.52, 0.55))


static func _draw_waves(canvas: CanvasItem, origin: Vector2, s: float, inner: Rect2, horizon: float) -> void:
	# 海面浅色浪带（都留在海面与内框安全区内）。
	var band_specs := [
		[0.700, 0.40, 0.030, Color(0.55, 0.80, 0.78, 0.22)],
		[0.790, 0.41, 0.034, Color(0.08, 0.24, 0.29, 0.32)],
		[0.845, 0.42, 0.022, Color(0.42, 0.74, 0.72, 0.18)],
	]
	for spec in band_specs:
		var y := origin.y + float(spec[0]) * s
		VSA.fill_ellipse(canvas, Vector2(inner.position.x + inner.size.x * 0.5, y), float(spec[1]) * inner.size.x, float(spec[2]) * s, spec[3], 30)
	# 海面浪花卷（避开中央底座与底角圆角）。
	var curls := [
		[0.200, 0.772, 0.040, 1.0, 0.85],
		[0.300, 0.832, 0.034, -1.0, 0.75],
		[0.815, 0.772, 0.040, -1.0, 0.85],
		[0.715, 0.834, 0.033, 1.0, 0.72],
		[0.240, 0.848, 0.028, 1.0, 0.62],
		[0.760, 0.850, 0.028, -1.0, 0.62],
		[0.355, 0.866, 0.026, 1.0, 0.55],
		[0.645, 0.866, 0.026, -1.0, 0.55],
	]
	for item in curls:
		_draw_wave_curl(canvas, origin + Vector2(float(item[0]), float(item[1])) * s, float(item[2]) * s, float(item[3]), float(item[4]))
	# 海平线细高光。
	canvas.draw_line(
		Vector2(inner.position.x + 0.035 * s, horizon + 0.004 * s),
		Vector2(inner.end.x - 0.035 * s, horizon + 0.004 * s),
		Color(0.98, 0.90, 0.70, 0.50), maxf(1.0, 0.006 * s), true
	)


static func _wave_arc_points(c: Vector2, rx: float, ry: float, flip: float, a0: float, a1: float, segments: int = 14) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(segments + 1):
		var ang := lerpf(a0, a1, float(i) / float(segments))
		pts.append(c + Vector2(cos(ang) * rx * flip, sin(ang) * ry))
	return pts


static func _draw_wave_curl(canvas: CanvasItem, c: Vector2, r: float, flip: float, alpha: float) -> void:
	# 浪头：深色浪背 + 米白卷沫。
	VSA.fill_ellipse(canvas, c + Vector2(-0.25 * r * flip, 0.32 * r), r * 1.25, r * 0.55, Color(0.06, 0.22, 0.27, 0.55 * alpha), 18)
	VSA.fill_ellipse(canvas, c + Vector2(0.20 * r * flip, 0.40 * r), r * 0.95, r * 0.42, Color(0.36, 0.68, 0.68, 0.45 * alpha), 16)
	canvas.draw_polyline(
		_wave_arc_points(c, r, r * 0.78, flip, 0.10 * PI, 1.05 * PI),
		Color(0.20, 0.48, 0.52, 0.85 * alpha), maxf(1.0, r * 0.30), true
	)
	canvas.draw_polyline(
		_wave_arc_points(c + Vector2(0.08 * r * flip, -0.12 * r), r * 0.68, r * 0.52, flip, 1.05 * PI, 2.05 * PI),
		Color(FOAM.r, FOAM.g, FOAM.b, 0.90 * alpha), maxf(1.0, r * 0.32), true
	)
	VSA.fill_ellipse(canvas, c + Vector2(0.32 * r * flip, -0.34 * r), r * 0.18, r * 0.14, Color(FOAM.r, FOAM.g, FOAM.b, 0.85 * alpha), 12)


static func _draw_cloud_bank(canvas: CanvasItem, c: Vector2, unit: float, flip: float) -> void:
	var puffs := [
		[-0.95, 0.10, 0.44], [-0.48, -0.10, 0.62], [0.02, -0.30, 0.76],
		[0.52, -0.12, 0.62], [0.98, 0.08, 0.42],
	]
	for p in puffs:
		var pc := c + Vector2(float(p[0]) * unit * flip, float(p[1]) * unit)
		VSA.fill_ellipse(canvas, pc + Vector2(0.05, 0.10) * unit, float(p[2]) * unit, float(p[2]) * unit * 0.72, Color(CLOUD_SHADE.r, CLOUD_SHADE.g, CLOUD_SHADE.b, 0.75), 20)
	for p in puffs:
		var pc := c + Vector2(float(p[0]) * unit * flip, float(p[1]) * unit)
		VSA.fill_ellipse(canvas, pc, float(p[2]) * unit, float(p[2]) * unit * 0.66, Color(CLOUD_LIGHT.r, CLOUD_LIGHT.g, CLOUD_LIGHT.b, 0.96), 20)
	for p in puffs:
		var pc := c + Vector2(float(p[0]) * unit * flip, float(p[1]) * unit)
		VSA.fill_ellipse(canvas, pc + Vector2(-0.10, -0.16) * float(p[2]) * unit, float(p[2]) * unit * 0.55, float(p[2]) * unit * 0.34, Color(1.0, 0.99, 0.93, 0.65), 16)
