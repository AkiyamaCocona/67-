extends RefCounted

## 铜钱翻面侧壁（D4）：铜钱过边立时盖在铜钱中央的竖直胶囊（圆角宽条，宽 r×0.22、高 2r）。
## 颜色只用模块固定铜色常量（PALETTE.COPPER_DARK / COPPER / COPPER_LIGHT / INK），不随 stone/copper/verdigris 反面色板变体切换；不新增色值 / 图片 / 外部资产。
## 只在 squash 进入 RIM_FADE_FROM..RIM_FADE_TO 区间淡入，完全边立（squash ≤ RIM_FADE_TO）时 α = 1；
## 不水平镜像（胶囊 / 亮竖条 / 横向齿纹均左右对称）。

const PALETTE := preload("res://scripts/art/coin_flip_tails_palette.gd")

const RIM_FADE_FROM := 0.45
const RIM_FADE_TO := 0.20
const RIM_WIDTH_RATIO := 0.22
const RIM_TICKS := 5
const RIM_OUTLINE_WIDTH_RATIO := 0.045
const RIM_STRIPE_WIDTH_RATIO := 0.05
const RIM_TICK_WIDTH_RATIO := 0.03
const RIM_CAP_SEGMENTS := 8
const RIM_TICK_SPAN := 0.56


## squash → 侧壁 alpha：≥0.45 → 0；≤0.20 → 1；中间线性。
static func rim_alpha(squash: float) -> float:
	if squash >= RIM_FADE_FROM:
		return 0.0
	if squash <= RIM_FADE_TO:
		return 1.0
	return clampf((RIM_FADE_FROM - squash) / (RIM_FADE_FROM - RIM_FADE_TO), 0.0, 1.0)


## 画侧壁（在最上层）：深墨描边 + 铜底 + 中间亮竖条 + RIM_TICKS 条横向齿纹。
## alpha 为整体淡出（再乘 rim_alpha(squash)）；squash 只决定渐显，不改胶囊尺寸。
static func draw_rim(
	canvas: CanvasItem, center: Vector2, r: float, squash: float, alpha := 1.0
) -> void:
	var a := rim_alpha(squash) * clampf(alpha, 0.0, 1.0)
	if r < 4.0 or a <= 0.001:
		return
	var half_w := r * RIM_WIDTH_RATIO * 0.5
	var outline := _capsule(center, half_w, r)
	canvas.draw_colored_polygon(outline, _c(PALETTE.COPPER_DARK, a))
	var inner := _capsule(center, half_w * 0.68, r * 0.955)
	canvas.draw_colored_polygon(inner, _c(PALETTE.COPPER, a))
	var edge := PackedVector2Array(outline)
	edge.append(outline[0])
	canvas.draw_polyline(edge, _c(PALETTE.INK, a), maxf(1.0, r * RIM_OUTLINE_WIDTH_RATIO), true)
	canvas.draw_line(
		center + Vector2(0.0, -r * 0.86), center + Vector2(0.0, r * 0.86),
		_c(PALETTE.COPPER_LIGHT, a), maxf(1.0, r * RIM_STRIPE_WIDTH_RATIO), true
	)
	var tick_w := maxf(1.0, r * RIM_TICK_WIDTH_RATIO)
	var tick_half := half_w * 0.78
	for i in range(RIM_TICKS):
		var k := float(i) / float(RIM_TICKS - 1)
		var y := lerpf(-r * RIM_TICK_SPAN, r * RIM_TICK_SPAN, k)
		canvas.draw_line(
			center + Vector2(-tick_half, y), center + Vector2(tick_half, y),
			_c(PALETTE.INK, a * 0.85), tick_w, true
		)


## 竖直胶囊轮廓（上下半圆 + 左右直边，绕中心一周，与 squash 无关）。
static func _capsule(center: Vector2, half_w: float, half_h: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var cap_c := maxf(0.0, half_h - half_w)
	for i in range(RIM_CAP_SEGMENTS + 1):
		var angle := PI + PI * float(i) / float(RIM_CAP_SEGMENTS)
		points.append(center + Vector2(cos(angle) * half_w, -cap_c + sin(angle) * half_w))
	for i in range(RIM_CAP_SEGMENTS + 1):
		var angle := PI * float(i) / float(RIM_CAP_SEGMENTS)
		points.append(center + Vector2(cos(angle) * half_w, cap_c + sin(angle) * half_w))
	return points


static func _c(color: Color, a: float) -> Color:
	return Color(color.r, color.g, color.b, color.a * a)
