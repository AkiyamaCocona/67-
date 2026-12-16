extends RefCounted

## 定海神针令牌柱身：一条连续平滑收窄的巨柱（金铜上段 → 过渡金箍 → 朱红锥段 → 金足），
## 参照图二构图；半宽只随高度按单一幂曲线变化，保证交界处没有台阶/钉脖。
## 纯绘制工具，不读规则/状态；输出位置由调用方给出归一化坐标。

const VSA := preload("res://scripts/art/vector_shape_art.gd")

const C_X := 0.488
const BODY_TOP_Y := 0.360
const BODY_BASE_Y := 0.856
const BODY_W_TOP := 0.355
const BODY_W_BASE := 0.052
const BODY_PROFILE_EXP := 0.95
const GOLD_END_Y := 0.668
const FOOT_TOP_Y := 0.844
const FOOT_BOTTOM_Y := 0.876
const FOOT_W_TOP := 0.070
const FOOT_W_BOTTOM := 0.056
const FOOT_CENTER := Vector2(0.488, 0.876)
const GEMS_YS := [0.578, 0.630]

const GOLD_BODY_STOPS := [
	[-1.0, Color("#2a190b")], [-0.82, Color("#5f3f1c")],
	[-0.62, Color("#9a6c2f")], [-0.46, Color("#cfa054")],
	[-0.34, Color("#efcd82")], [-0.24, Color("#d8ab58")],
	[-0.10, Color("#b5853c")], [0.15, Color("#86602c")],
	[0.50, Color("#52371b")], [0.78, Color("#2f1f0f")],
	[0.92, Color("#5e351c")], [1.0, Color("#1b1109")],
]
const RED_BODY_STOPS := [
	[-1.0, Color("#2c0b08")], [-0.78, Color("#701b12")],
	[-0.50, Color("#b53b22")], [-0.28, Color("#e0633a")],
	[-0.14, Color("#f58a58")], [0.08, Color("#bb3a24")],
	[0.42, Color("#7a2015")], [0.76, Color("#43100c")],
	[0.90, Color("#6b2618")], [1.0, Color("#1f0806")],
]
const GOLD_TRIM_STOPS := [
	[-1.0, Color("#3b260e")], [-0.60, Color("#7a5324")],
	[-0.34, Color("#cfa253")], [-0.16, Color("#e8c476")],
	[0.14, Color("#b9873a")], [0.48, Color("#7d5626")],
	[0.78, Color("#402812")], [0.92, Color("#6b3d1c")],
	[1.0, Color("#22140a")],
]


static func half_width_at(y: float) -> float:
	var t := clampf((BODY_BASE_Y - y) / (BODY_BASE_Y - BODY_TOP_Y), 0.0, 1.0)
	return lerpf(BODY_W_BASE, BODY_W_TOP, pow(t, BODY_PROFILE_EXP))


static func draw_body(canvas: CanvasItem, origin: Vector2, s: float) -> void:
	var cx := origin.x + C_X * s
	# 海面/足下接触阴影。
	VSA.fill_ellipse(canvas, origin + Vector2(C_X, 0.876) * s, 0.130 * s, 0.025 * s, Color(0.03, 0.10, 0.12, 0.36), 28)
	VSA.fill_ellipse(canvas, origin + Vector2(C_X, 0.872) * s, 0.078 * s, 0.016 * s, Color(0.02, 0.07, 0.08, 0.48), 24)
	# 剪影底色。
	var silhouette := PackedVector2Array()
	var edge_samples := 18
	for i in range(edge_samples + 1):
		var y := lerpf(BODY_TOP_Y, BODY_BASE_Y, float(i) / float(edge_samples))
		silhouette.append(Vector2(cx - half_width_at(y) * s, origin.y + y * s))
	for i in range(edge_samples, -1, -1):
		var y := lerpf(BODY_TOP_Y, BODY_BASE_Y, float(i) / float(edge_samples))
		silhouette.append(Vector2(cx + half_width_at(y) * s, origin.y + y * s))
	canvas.draw_colored_polygon(silhouette, Color("#26160c"))
	# 连续锥柱：按高度逐行、横向逐列填色；上半金铜、下半朱漆，共用同一外轮廓。
	var rows := 28
	var cols := 14
	for r in rows:
		var y0n := lerpf(BODY_TOP_Y, BODY_BASE_Y, float(r) / float(rows))
		var y1n := lerpf(BODY_TOP_Y, BODY_BASE_Y, float(r + 1) / float(rows))
		var ymn := (y0n + y1n) * 0.5
		var w0 := half_width_at(y0n) * s
		var w1 := half_width_at(y1n) * s
		var py0 := origin.y + y0n * s
		var py1 := origin.y + y1n * s
		var vf := (0.56 + 0.44 * smoothstep(0.455, 0.640, ymn)) * lerpf(1.0, 0.82, smoothstep(0.800, 0.856, ymn))
		var stops: Array = GOLD_BODY_STOPS if ymn < GOLD_END_Y else RED_BODY_STOPS
		for c in cols:
			var u0 := -1.0 + 2.0 * float(c) / float(cols)
			var u1 := -1.0 + 2.0 * float(c + 1) / float(cols)
			var col := VSA.shade(VSA.sample_gradient(stops, (u0 + u1) * 0.5), vf)
			canvas.draw_colored_polygon(PackedVector2Array([
				Vector2(cx + w0 * u0, py0), Vector2(cx + w0 * u1, py0),
				Vector2(cx + w1 * u1, py1), Vector2(cx + w1 * u0, py1),
			]), col)
	_draw_edges(canvas, origin, s, cx)
	_draw_transition_ring(canvas, origin, s, cx)
	_draw_gems(canvas, origin, s, cx)
	_draw_foot(canvas, origin, s, cx)


static func _draw_edges(canvas: CanvasItem, origin: Vector2, s: float, cx: float) -> void:
	# 两侧细暗边，强化剪影（不改变轮廓）。
	for side in [-1.0, 1.0]:
		var pts := PackedVector2Array()
		for i in range(17):
			var y := lerpf(BODY_TOP_Y, BODY_BASE_Y, float(i) / 16.0)
			pts.append(Vector2(cx + float(side) * half_width_at(y) * s, origin.y + y * s))
		canvas.draw_polyline(pts, Color(0.10, 0.05, 0.02, 0.55), maxf(1.0, 0.007 * s), true)


static func _draw_transition_ring(canvas: CanvasItem, origin: Vector2, s: float, cx: float) -> void:
	# 金铜段与朱红段之间的窄金唇边（细、克制，不做宽亮腰带），随柱面弯曲。
	var half_w := half_width_at(GOLD_END_Y) * 1.02 * s
	var ring_y := origin.y + GOLD_END_Y * s
	var half_thick := 0.0065 * s
	var bow := half_w * 0.09
	var cols := 16
	for pass_idx in 2:
		var thickness := half_thick if pass_idx == 0 else 0.010 * s
		var y_top := -thickness if pass_idx == 0 else half_thick
		var y_bot := thickness if pass_idx == 0 else half_thick + 0.010 * s
		for c in cols:
			var u0 := -1.0 + 2.0 * float(c) / float(cols)
			var u1 := -1.0 + 2.0 * float(c + 1) / float(cols)
			var um := (u0 + u1) * 0.5
			var sag0 := bow * sqrt(maxf(0.0, 1.0 - u0 * u0))
			var sag1 := bow * sqrt(maxf(0.0, 1.0 - u1 * u1))
			var col: Color
			if pass_idx == 0:
				col = VSA.sample_gradient(GOLD_TRIM_STOPS, um)
			else:
				col = Color(0.08, 0.04, 0.02, 0.42)
			canvas.draw_colored_polygon(PackedVector2Array([
				Vector2(cx + half_w * u0, ring_y + y_top + sag0),
				Vector2(cx + half_w * u1, ring_y + y_top + sag1),
				Vector2(cx + half_w * u1, ring_y + y_bot + sag1),
				Vector2(cx + half_w * u0, ring_y + y_bot + sag0),
			]), col)
	# 金唇上缘一条很细的受光边。
	var hl := PackedVector2Array()
	for i in range(13):
		var u := -0.92 + 1.84 * float(i) / 12.0
		hl.append(Vector2(cx + half_w * u, ring_y - half_thick * 0.45 + bow * sqrt(maxf(0.0, 1.0 - u * u))))
	canvas.draw_polyline(hl, Color(1.0, 0.94, 0.72, 0.42), maxf(1.0, 0.004 * s), true)


static func _draw_gems(canvas: CanvasItem, origin: Vector2, s: float, cx: float) -> void:
	# 两颗青绿宝石嵌钉（图二绿玉点缀）。
	for i in GEMS_YS.size():
		var gy: float = float(GEMS_YS[i])
		var c := Vector2(cx, origin.y + gy * s)
		var r := (0.0115 if i == 0 else 0.0100) * s
		VSA.fill_ellipse(canvas, c + Vector2(0.002, 0.003) * s, r * 1.45, r * 1.32, Color(0.06, 0.03, 0.01, 0.60), 18)
		VSA.fill_ellipse(canvas, c, r * 1.30, r * 1.18, Color("#7a5324"), 18)
		VSA.fill_ellipse(canvas, c + Vector2(-0.001, -0.001) * s, r * 1.05, r * 0.95, Color("#2fae9c"), 16)
		VSA.fill_ellipse(canvas, c + Vector2(-0.002, 0.002) * s, r * 0.58, r * 0.50, Color("#17685f"), 14)
		VSA.fill_ellipse(canvas, c + Vector2(-0.0035, -0.004) * s, r * 0.30, r * 0.24, Color(0.92, 1.0, 0.96, 0.85), 10)


static func _draw_foot(canvas: CanvasItem, origin: Vector2, s: float, cx: float) -> void:
	# 底部金色足环：短圆台 + 底部椭圆端面。
	var top_y := origin.y + FOOT_TOP_Y * s
	var bottom_y := origin.y + FOOT_BOTTOM_Y * s
	var w_top := FOOT_W_TOP * s
	var w_bottom := FOOT_W_BOTTOM * s
	VSA.fill_ellipse(canvas, Vector2(cx, bottom_y + 0.006 * s), w_bottom * 1.16, 0.017 * s, Color("#1e1108"), 24)
	var cols := 14
	for c in cols:
		var u0 := -1.0 + 2.0 * float(c) / float(cols)
		var u1 := -1.0 + 2.0 * float(c + 1) / float(cols)
		var col := VSA.sample_gradient(GOLD_TRIM_STOPS, (u0 + u1) * 0.5)
		canvas.draw_colored_polygon(PackedVector2Array([
			Vector2(cx + w_top * u0, top_y), Vector2(cx + w_top * u1, top_y),
			Vector2(cx + w_bottom * u1, bottom_y), Vector2(cx + w_bottom * u0, bottom_y),
		]), col)
	canvas.draw_line(Vector2(cx - w_top, top_y), Vector2(cx + w_top, top_y), Color(0.08, 0.04, 0.02, 0.55), maxf(1.0, 0.007 * s), true)
	canvas.draw_line(Vector2(cx - w_top * 0.86, top_y + 0.004 * s), Vector2(cx + w_top * 0.10, top_y + 0.004 * s), Color(1.0, 0.94, 0.72, 0.55), maxf(1.0, 0.004 * s), true)
	VSA.fill_ellipse(canvas, Vector2(cx, bottom_y - 0.004 * s), w_bottom * 0.98, 0.013 * s, Color("#5a3a18"), 24)
	VSA.fill_ellipse(canvas, Vector2(cx, bottom_y - 0.004 * s), w_bottom * 0.78, 0.010 * s, Color("#c7963f"), 22)
	VSA.fill_ellipse(canvas, Vector2(cx - 0.004 * s, bottom_y - 0.007 * s), w_bottom * 0.46, 0.006 * s, Color("#f4d487"), 18)
