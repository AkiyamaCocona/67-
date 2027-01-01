extends RefCounted

## 哲宇·炎之男（zhe_yu）徽记：水墨朱砂篮球 + 炎之弧线（visual.motif = "basketball"，theme earth）。
## 纯程序矢量，复用 piece_art 的 palette；棋盘令牌 / 商店圆牌 / 介绍框预览共用同一路径。
## 构图：外围朱砂与金色火焰弧（炎之男意象）＋ 赭橙篮球球体与墨线球缝，
## 只画在约 1.04r 内，不旋转、不随 180° 视角翻转（只翻格位）。

const BALL_RADIUS := 0.64
const BALL_FILL := "#b86a37"
const BALL_LIGHT := "#d99558"
const FLAME_INK := "#a64230"
const FLAME_BRIGHT := "#d9763c"

static func draw(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	if r < 1.0:
		return
	_draw_backdrop(canvas, center, r, pal)
	_draw_flame_arcs(canvas, center, r, pal)
	_draw_ball(canvas, center, r, pal)
	_draw_seams(canvas, center, r, pal)
	_draw_sparks(canvas, center, r, pal)


static func _draw_backdrop(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	canvas.draw_circle(center, r * 1.04, Color(pal["rim"], 0.12))
	canvas.draw_circle(center + Vector2(0.0, r * 0.06), r * 0.82, Color(pal["paper"], 0.15))
	canvas.draw_arc(
		center, r * 0.98, PI * 1.04, PI * 1.52, 18,
		Color(pal["gold"], 0.38), maxf(1.0, r * 0.030), true
	)


## 火焰弧：左右两道朱砂弧 + 中央上扬火舌，全部绕球体不压球缝。
static func _draw_flame_arcs(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	for spec in [
		{"a0": PI * 0.94, "a1": PI * 1.52, "rad": 0.90, "color": FLAME_INK, "w": 0.062},
		{"a0": PI * 1.52, "a1": PI * 2.06, "rad": 0.90, "color": FLAME_INK, "w": 0.062},
		{"a0": PI * 1.06, "a1": PI * 1.46, "rad": 0.99, "color": FLAME_BRIGHT, "w": 0.032},
		{"a0": PI * 1.54, "a1": PI * 1.94, "rad": 0.99, "color": FLAME_BRIGHT, "w": 0.032},
	]:
		canvas.draw_arc(
			center, r * float(spec["rad"]),
			float(spec["a0"]), float(spec["a1"]), 20,
			Color(str(spec["color"]), 0.88),
			maxf(1.0, r * float(spec["w"])), true
		)
	# 顶部火舌：朱砂外焰 + 金线内焰，正立上扬。
	var tongue := PackedVector2Array([
		center + Vector2(-r * 0.20, -r * 0.74),
		center + Vector2(-r * 0.06, -r * 1.02),
		center + Vector2(r * 0.04, -r * 0.86),
		center + Vector2(r * 0.16, -r * 0.98),
		center + Vector2(r * 0.20, -r * 0.74),
	])
	canvas.draw_colored_polygon(tongue, Color(FLAME_INK, 0.86))
	var inner := PackedVector2Array([
		center + Vector2(-r * 0.07, -r * 0.75),
		center + Vector2(0.0, -r * 0.94),
		center + Vector2(r * 0.08, -r * 0.75),
	])
	canvas.draw_colored_polygon(inner, Color(pal["gold_light"], 0.84))


static func _draw_ball(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	var br := r * BALL_RADIUS
	canvas.draw_circle(center + Vector2(r * 0.03, r * 0.05), br * 1.06, Color(pal["ink"], 0.16))
	canvas.draw_circle(center, br, Color(BALL_FILL, 0.96))
	canvas.draw_circle(center + Vector2(-br * 0.16, -br * 0.18), br * 0.68, Color(BALL_LIGHT, 0.42))
	canvas.draw_arc(
		center, br, 0.0, TAU, 40,
		Color(pal["ink"], 0.90), maxf(1.2, r * 0.052), true
	)
	canvas.draw_arc(
		center, br * 0.92, PI * 1.10, PI * 1.62, 16,
		Color(pal["gold_light"], 0.55), maxf(1.0, r * 0.026), true
	)


## 篮球墨线球缝：竖中线 + 横中线 + 左右两道弧线，限制在球内。
static func _draw_seams(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	var br := r * BALL_RADIUS
	var w := maxf(1.0, r * 0.036)
	var ink := Color(pal["ink"], 0.82)
	canvas.draw_line(
		center + Vector2(0.0, -br * 0.96), center + Vector2(0.0, br * 0.96), ink, w, true
	)
	canvas.draw_line(
		center + Vector2(-br * 0.96, 0.0), center + Vector2(br * 0.96, 0.0), ink, w, true
	)
	canvas.draw_arc(
		center + Vector2(-br * 0.58, 0.0), br * 0.74,
		-PI * 0.42, PI * 0.42, 18, ink, w, true
	)
	canvas.draw_arc(
		center + Vector2(br * 0.58, 0.0), br * 0.74,
		PI * 0.58, PI * 1.42, 18, ink, w, true
	)


## 三四点飞溅墨金火星：都不出 1.04r。
static func _draw_sparks(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	for spec in [
		[-0.78, -0.58, 0.048, FLAME_BRIGHT],
		[0.80, -0.50, 0.040, pal["gold"]],
		[-0.84, 0.56, 0.034, pal["gold_light"]],
		[0.82, 0.54, 0.046, FLAME_INK],
	]:
		var pos := center + Vector2(float(spec[0]), float(spec[1])) * r
		var tint: Color = spec[3] if spec[3] is Color else Color(str(spec[3]))
		canvas.draw_circle(pos, r * float(spec[2]), Color(tint.r, tint.g, tint.b, 0.78))
