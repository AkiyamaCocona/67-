extends RefCounted

## 定海神针地面令牌主视觉（v0.61）：参考图二构图——
## 巨大的金铜圆盖压在上方并略越白框，下接连续收窄的金铜/朱红巨柱与金足，
## 两侧祥云与海面浪花衬出高大纵深。不做细密浮雕，只保留大色块、金属明暗与高光。
## 纯绘制工具，不读规则/不改状态；所有坐标按令牌边长 s 归一化。

const VSA := preload("res://scripts/art/vector_shape_art.gd")
const SHAFT_ART := preload("res://scripts/art/dinghai_token_shaft_art.gd")

# 顶盖归一化几何（由 ground_treasure_view 转像素；底部/柱身几何见 SHAFT_ART）。
const CAP_C := Vector2(0.488, 0.245)
const CAP_RX := 0.445
const CAP_RY := 0.225
const RIM_C := Vector2(0.488, 0.355)
const RIM_RX := 0.400
const RIM_RY := 0.175

const GOLD_SHELL_STOPS := [
	[-1.0, Color("#2b190a")], [-0.86, Color("#7b5120")],
	[-0.62, Color("#c89440")], [-0.42, Color("#f3ce78")],
	[-0.30, Color("#fff0bd")], [-0.14, Color("#e0ad52")],
	[0.08, Color("#b07a32")], [0.42, Color("#7a5023")],
	[0.72, Color("#402812")], [0.88, Color("#8a4b21")],
	[1.0, Color("#1e1308")],
]


static func draw(canvas: CanvasItem, origin: Vector2, s: float) -> void:
	if canvas == null or s <= 6.0:
		return
	_draw_lid_glow(canvas, origin, s)
	SHAFT_ART.draw_body(canvas, origin, s)
	_draw_shell(canvas, origin, s)
	_draw_face(canvas, origin, s)
	_draw_mist(canvas, origin, s)
	_draw_foreground_clouds(canvas, origin, s)


static func _p(origin: Vector2, s: float, x: float, y: float) -> Vector2:
	return origin + Vector2(x, y) * s


static func _arc_y(x: float, cx: float, cy: float, rx: float, ry: float) -> float:
	var u := clampf((x - cx) / maxf(0.001, rx), -1.0, 1.0)
	return cy + ry * sqrt(maxf(0.0, 1.0 - u * u))


static func _draw_lid_glow(canvas: CanvasItem, origin: Vector2, s: float) -> void:
	# 盖后暖金光晕：略溢到白框上但仍在视图内，形成弹起感。
	for i in range(3):
		var k := float(i)
		VSA.fill_ellipse(
			canvas, _p(origin, s, 0.488, 0.278),
			(0.436 - k * 0.036) * s, (0.252 - k * 0.032) * s,
			Color(1.0, 0.86, 0.56, 0.07 + k * 0.04), 44
		)
	# 盖沿投在右下方的软影。
	for i in range(2):
		var k := float(i)
		VSA.fill_ellipse(
			canvas, _p(origin, s, 0.518 + k * 0.010, 0.360 + k * 0.010),
			(0.390 - k * 0.040) * s, (0.195 - k * 0.030) * s,
			Color(0.08, 0.04, 0.02, 0.10 + k * 0.07), 36
		)


static func _draw_shell(canvas: CanvasItem, origin: Vector2, s: float) -> void:
	var cx := origin.x + RIM_C.x * s
	var cy1 := origin.y + CAP_C.y * s
	var cy2 := origin.y + RIM_C.y * s
	var rx1 := CAP_RX * s
	var ry1 := CAP_RY * s
	var rx2 := RIM_RX * s
	var ry2 := RIM_RY * s
	var cols := 40
	var base_poly := PackedVector2Array()
	for i in range(cols + 1):
		var x := lerpf(cx - rx2, cx + rx2, float(i) / float(cols))
		base_poly.append(Vector2(x, _arc_y(x, cx, cy1, rx1, ry1)))
	for i in range(cols, -1, -1):
		var x := lerpf(cx - rx2, cx + rx2, float(i) / float(cols))
		base_poly.append(Vector2(x, _arc_y(x, cx, cy2, rx2, ry2)))
	canvas.draw_colored_polygon(base_poly, Color("#6f481e"))
	# 金箍侧壁：横向圆柱受光 + 上/下压暗。
	var factors := [0.60, 1.0, 0.86]
	for i in cols:
		var x0 := lerpf(cx - rx2, cx + rx2, float(i) / float(cols))
		var x1 := lerpf(cx - rx2, cx + rx2, float(i + 1) / float(cols))
		var u := clampf(((x0 + x1) * 0.5 - cx) / rx2, -1.0, 1.0)
		var col := VSA.sample_gradient(GOLD_SHELL_STOPS, u)
		var yt0 := _arc_y(x0, cx, cy1, rx1, ry1)
		var yt1 := _arc_y(x1, cx, cy1, rx1, ry1)
		var yb0 := _arc_y(x0, cx, cy2, rx2, ry2)
		var yb1 := _arc_y(x1, cx, cy2, rx2, ry2)
		for r in range(3):
			var f0 := float(r) / 3.0
			var f1 := float(r + 1) / 3.0
			canvas.draw_colored_polygon(PackedVector2Array([
				Vector2(x0, lerpf(yt0, yb0, f0)), Vector2(x1, lerpf(yt1, yb1, f0)),
				Vector2(x1, lerpf(yt1, yb1, f1)), Vector2(x0, lerpf(yt0, yb0, f1)),
			]), VSA.shade(col, float(factors[r])))
	# 箍壁中段一道浅凹线（简单金属层次）。
	for i in cols:
		var x0 := lerpf(cx - rx2, cx + rx2, float(i) / float(cols))
		var x1 := lerpf(cx - rx2, cx + rx2, float(i + 1) / float(cols))
		var u := clampf(((x0 + x1) * 0.5 - cx) / rx2, -1.0, 1.0)
		var col := VSA.sample_gradient(GOLD_SHELL_STOPS, u)
		var y0 := lerpf(_arc_y(x0, cx, cy1, rx1, ry1), _arc_y(x0, cx, cy2, rx2, ry2), 0.62)
		var y1 := lerpf(_arc_y(x1, cx, cy1, rx1, ry1), _arc_y(x1, cx, cy2, rx2, ry2), 0.62)
		canvas.draw_line(Vector2(x0, y0), Vector2(x1, y1), Color(0.16, 0.09, 0.04, 0.38), maxf(1.0, 0.0055 * s), true)
		canvas.draw_line(Vector2(x0, y0 + 0.006 * s), Vector2(x1, y1 + 0.006 * s), Color(col.r, col.g, col.b, 0.32), maxf(1.0, 0.004 * s), true)
	# 盖沿压在侧壁上的接触阴影（两层渐淡）。
	for layer in 2:
		var band_h := (0.050 - 0.022 * float(layer)) * s
		var pts := PackedVector2Array()
		for i in range(cols + 1):
			var x := lerpf(cx - rx2, cx + rx2, float(i) / float(cols))
			pts.append(Vector2(x, _arc_y(x, cx, cy1, rx1, ry1)))
		for i in range(cols, -1, -1):
			var x := lerpf(cx - rx2, cx + rx2, float(i) / float(cols))
			var u := clampf((x - cx) / rx2, -1.0, 1.0)
			pts.append(Vector2(x, _arc_y(x, cx, cy1, rx1, ry1) + band_h * (0.25 + 0.75 * sqrt(1.0 - u * u))))
		canvas.draw_colored_polygon(pts, Color(0.07, 0.03, 0.01, 0.42 - 0.18 * float(layer)))
	# 底沿：暗轮廓 + 亮金包边 + 最外缘暗影。
	VSA.stroke_ellipse(canvas, Vector2(cx, cy2 + 0.010 * s), rx2 * 0.985, ry2 * 0.985, Color(0.08, 0.04, 0.02, 0.42), maxf(1.2, 0.014 * s), 26, 0.0, 0.04 * PI, 0.96 * PI)
	VSA.stroke_ellipse(canvas, Vector2(cx, cy2), rx2, ry2, Color("#231408"), maxf(1.2, 0.012 * s), 26, 0.0, 0.03 * PI, 0.97 * PI)
	VSA.stroke_ellipse(canvas, Vector2(cx, cy2 - 0.005 * s), rx2 * 0.965, ry2 * 0.965, Color(1.0, 0.89, 0.60, 0.80), maxf(1.0, 0.007 * s), 24, 0.0, 0.22 * PI, 0.66 * PI)


static func _draw_face(canvas: CanvasItem, origin: Vector2, s: float) -> void:
	var c := _p(origin, s, CAP_C.x, CAP_C.y)
	var rx := CAP_RX * s
	var ry := CAP_RY * s
	# 1) 宽金铜外箍：多层偏心椭圆模拟左上受光、右下暗部（古金色，非亮黄）。
	VSA.fill_ellipse(canvas, c, rx, ry, Color("#2a170a"), 56)
	var ring_layers := [
		[0.988, Vector2(-0.003, -0.004), Color("#6b431b")],
		[0.964, Vector2(-0.008, -0.011), Color("#9b6c2f")],
		[0.938, Vector2(-0.014, -0.019), Color("#c99a4a")],
		[0.912, Vector2(-0.019, -0.024), Color("#e5c177")],
		[0.884, Vector2(-0.016, -0.020), Color("#b68138")],
		[0.854, Vector2(-0.010, -0.013), Color("#8a5f2b")],
	]
	for layer in ring_layers:
		var scale: float = layer[0]
		var offset: Vector2 = layer[1] * s
		VSA.fill_ellipse(canvas, c + offset, rx * scale, ry * scale, layer[2], 56)
	VSA.stroke_ellipse(canvas, c + Vector2(-0.012, -0.015) * s, rx * 0.946, ry * 0.946, Color(1.0, 0.95, 0.78, 0.86), maxf(1.2, 0.010 * s), 20, 0.0, 1.03 * PI, 1.38 * PI)
	VSA.stroke_ellipse(canvas, c + Vector2(-0.014, -0.017) * s, rx * 0.914, ry * 0.914, Color(1.0, 0.97, 0.86, 0.50), maxf(1.0, 0.006 * s), 12, 0.0, 1.46 * PI, 1.60 * PI)
	# 2) 内凹古金盘面（金色主体，仅暗部带一点朱褐底）。
	VSA.stroke_ellipse(canvas, c, rx * 0.806, ry * 0.806, Color("#2b190b"), maxf(1.2, 0.012 * s), 48)
	VSA.fill_ellipse(canvas, c, rx * 0.790, ry * 0.790, Color("#2a140b"), 56)
	var disc_layers := [
		[0.768, Vector2(-0.004, -0.005), Color("#4a2113")],
		[0.720, Vector2(-0.010, -0.013), Color("#6e3418")],
		[0.640, Vector2(-0.018, -0.022), Color("#8f5526")],
		[0.540, Vector2(-0.026, -0.030), Color("#b07e35")],
		[0.415, Vector2(-0.031, -0.035), Color("#c99a44")],
	]
	for layer in disc_layers:
		var scale: float = layer[0]
		var offset: Vector2 = layer[1] * s
		VSA.fill_ellipse(canvas, c + offset, rx * scale, ry * scale, layer[2], 52)
	# 3) 盘面粗线浮雕层：单圈金线 + 四组大云纹卷（只做大形，不做细碎鳞片）。
	VSA.stroke_ellipse(canvas, c, rx * 0.585, ry * 0.585, Color(0.96, 0.80, 0.46, 0.45), maxf(1.0, 0.006 * s), 44)
	_draw_relief_curls(canvas, origin, s)
	# 4) 冷白斜向大高光 + 右侧暖橙环境反光。
	var hl_c := _p(origin, s, CAP_C.x - 0.090, CAP_C.y - 0.074)
	var spec_layers := [
		[1.45, 0.64, Color(0.55, 0.65, 0.60, 0.20)],
		[1.10, 0.56, Color(0.68, 0.76, 0.70, 0.28)],
		[0.75, 0.47, Color(0.86, 0.91, 0.83, 0.34)],
		[0.44, 0.33, Color(1.0, 0.98, 0.90, 0.34)],
	]
	for layer in spec_layers:
		VSA.fill_ellipse(canvas, hl_c, rx * 0.36 * float(layer[0]), ry * 0.24 * float(layer[1]), layer[2], 32, 0.32)
	VSA.fill_ellipse(canvas, hl_c + Vector2(-0.012, -0.010) * s, rx * 0.10, ry * 0.075, Color(1.0, 0.99, 0.94, 0.58), 24, 0.32)
	VSA.stroke_ellipse(canvas, c + Vector2(0.014, 0.005) * s, rx * 0.735, ry * 0.735, Color(1.0, 0.55, 0.28, 0.40), maxf(1.2, 0.014 * s), 20, 0.0, 0.10 * PI, 0.56 * PI)
	VSA.stroke_ellipse(canvas, c + Vector2(0.010, 0.002) * s, rx * 0.680, ry * 0.680, Color(1.0, 0.72, 0.42, 0.26), maxf(1.0, 0.008 * s), 14, 0.0, 0.18 * PI, 0.46 * PI)
	_draw_center_boss(canvas, _p(origin, s, CAP_C.x - 0.004, CAP_C.y - 0.007), rx, ry, s)


static func _draw_relief_curls(canvas: CanvasItem, origin: Vector2, s: float) -> void:
	# 四组粗云纹卷：每侧用短弧 + 圆头卷成，带暗影和金色亮面。
	var placements := [
		[0.378, 0.212, 1.0, 0.86], [0.596, 0.210, -1.0, 0.86],
		[0.392, 0.305, -1.0, 0.72], [0.584, 0.303, 1.0, 0.72],
	]
	for item in placements:
		var c := _p(origin, s, float(item[0]), float(item[1]))
		var flip := float(item[2])
		var alpha := float(item[3])
		var w := maxf(1.2, 0.010 * s)
		VSA.stroke_ellipse(canvas, c + Vector2(0.004, 0.006) * s, 0.036 * s, 0.024 * s, Color(0.12, 0.06, 0.02, 0.55), w * 1.5, 16, 0.0, 0.15 * PI, 1.70 * PI)
		VSA.stroke_ellipse(canvas, c, 0.036 * s, 0.024 * s, Color(0.96, 0.82, 0.50, 0.62 * alpha), w, 16, 0.0, 0.15 * PI, 1.70 * PI)
		var c2 := c + Vector2(0.034 * flip, 0.016) * s
		VSA.stroke_ellipse(canvas, c2 + Vector2(0.003, 0.005) * s, 0.022 * s, 0.016 * s, Color(0.12, 0.06, 0.02, 0.45), w * 1.3, 14, 0.0, 0.55 * PI, 2.0 * PI)
		VSA.stroke_ellipse(canvas, c2, 0.022 * s, 0.016 * s, Color(0.94, 0.78, 0.44, 0.58 * alpha), w * 0.85, 14, 0.0, 0.55 * PI, 2.0 * PI)


static func _draw_center_boss(canvas: CanvasItem, c: Vector2, rx: float, ry: float, s: float) -> void:
	# 中央金珠：更大更立体，古金球面。
	VSA.fill_ellipse(canvas, c + Vector2(0.008, 0.010) * s, rx * 0.240, ry * 0.240, Color(0.04, 0.02, 0.01, 0.55), 30)
	VSA.fill_ellipse(canvas, c, rx * 0.222, ry * 0.222, Color("#3a2410"), 32)
	var layers := [
		[0.198, Vector2(-0.004, -0.006), Color("#8a5b24")],
		[0.170, Vector2(-0.009, -0.012), Color("#c59442")],
		[0.132, Vector2(-0.014, -0.017), Color("#f0cf7e")],
		[0.082, Vector2(-0.016, -0.019), Color("#fff0b4")],
		[0.036, Vector2(-0.017, -0.020), Color(1.0, 0.99, 0.92, 0.85)],
	]
	for layer in layers:
		var scale: float = layer[0]
		var offset: Vector2 = layer[1] * s
		VSA.fill_ellipse(canvas, c + offset, rx * scale, ry * scale, layer[2], 28)


static func _draw_mist(canvas: CanvasItem, origin: Vector2, s: float) -> void:
	# 横掠朱红锥身的薄雾带，增加纵深与仙气。
	for item in [[0.735, 0.070, 0.013, 0.26], [0.790, 0.090, 0.015, 0.20], [0.835, 0.060, 0.011, 0.18]]:
		VSA.fill_ellipse(canvas, _p(origin, s, 0.490, float(item[0])), float(item[1]) * s, float(item[2]) * s, Color(0.98, 0.94, 0.82, float(item[3])), 24)


static func _draw_foreground_clouds(canvas: CanvasItem, origin: Vector2, s: float) -> void:
	var clouds := [
		[0.220, 0.690, 0.068, 1.0, 1.0],
		[0.790, 0.632, 0.068, -1.0, 1.0],
		[0.330, 0.800, 0.040, 1.0, 0.78],
		[0.660, 0.786, 0.040, -1.0, 0.68],
	]
	for item in clouds:
		_draw_cloud(canvas, _p(origin, s, float(item[0]), float(item[1])), float(item[2]) * s, float(item[3]), float(item[4]))


static func _draw_cloud(canvas: CanvasItem, c: Vector2, unit: float, flip: float, alpha: float) -> void:
	var puffs := [
		[-0.95, 0.10, 0.44], [-0.48, -0.10, 0.62], [0.02, -0.30, 0.76],
		[0.52, -0.12, 0.62], [0.98, 0.08, 0.42],
	]
	# 底部暖影 + 拖尾云雾。
	VSA.fill_ellipse(canvas, c + Vector2(-0.55 * flip * unit, 0.42 * unit), unit * 1.15, unit * 0.24, Color(0.74, 0.58, 0.36, 0.35 * alpha), 22)
	for p in puffs:
		var pc := c + Vector2(float(p[0]) * unit * flip, float(p[1]) * unit + 0.10 * unit)
		VSA.fill_ellipse(canvas, pc, float(p[2]) * unit, float(p[2]) * unit * 0.72, Color(0.66, 0.50, 0.30, 0.55 * alpha), 20)
	for p in puffs:
		var pc := c + Vector2(float(p[0]) * unit * flip, float(p[1]) * unit)
		VSA.fill_ellipse(canvas, pc, float(p[2]) * unit, float(p[2]) * unit * 0.66, Color(0.98, 0.94, 0.83, 0.94 * alpha), 20)
	for p in puffs:
		var pc := c + Vector2(float(p[0]) * unit * flip, float(p[1]) * unit)
		VSA.fill_ellipse(canvas, pc + Vector2(-0.10, -0.16) * float(p[2]) * unit, float(p[2]) * unit * 0.55, float(p[2]) * unit * 0.34, Color(1.0, 0.99, 0.94, 0.66 * alpha), 16)
	# 卷云小勾。
	VSA.stroke_ellipse(canvas, c + Vector2(0.55 * flip * unit, 0.12 * unit), unit * 0.34, unit * 0.24, Color(0.62, 0.45, 0.26, 0.55 * alpha), maxf(1.0, unit * 0.10), 12, 0.0, 0.1 * PI, 1.5 * PI)
