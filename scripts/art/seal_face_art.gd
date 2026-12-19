extends RefCounted

## 状态印章的印面：朱砂圆底 + 金弧描边 + 纸白字（定身术小朱印「定」的原始样式）。
## 金刚不坏「金」印完全复用本印面，只换字与字体；不读规则、不改状态、不加外部美术。
## 亮字表现：金色辉光增强 + 字放大（scale），只影响绘制，180° 翻转不旋转文字。

const SEAL_RED := Color("#a64230")
const GOLD_LIGHT := Color("#f2dfa0")
const SEAL_PAPER := Color("#f0e4c8")
const GOLD_GLOW := Color("#f2dfa0")


## 以 center 为圆心画一枚印面。
## alpha: 整体不透明度（定身解除时淡出）；scale: 字的放大倍率（亮字 1.15×）；
## glow: 0..1 的额外金色辉光强度（亮字峰值 1）。
static func draw(
	canvas: CanvasItem,
	center: Vector2,
	radius: float,
	font: Font,
	text: String,
	alpha := 1.0,
	scale := 1.0,
	glow := 0.0
) -> void:
	var a := clampf(alpha, 0.0, 1.0)
	if a <= 0.001 or radius <= 0.5 or font == null:
		return
	# 亮字辉光压在印面背后，单层描边不叠多层柔光。
	var g := clampf(glow, 0.0, 1.0)
	if g > 0.001:
		canvas.draw_circle(
			center, radius * (1.30 + 0.10 * g),
			Color(GOLD_GLOW.r, GOLD_GLOW.g, GOLD_GLOW.b, 0.18 * g * a)
		)
		canvas.draw_arc(
			center, radius * 1.12, 0.0, TAU, 24,
			Color(GOLD_GLOW.r, GOLD_GLOW.g, GOLD_GLOW.b, 0.55 * g * a),
			maxf(1.0, radius * 0.20), true
		)
	canvas.draw_circle(center, radius, Color(SEAL_RED.r, SEAL_RED.g, SEAL_RED.b, a * 0.92))
	canvas.draw_arc(
		center, radius, 0.0, TAU, 24,
		Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, a * 0.88),
		maxf(1.0, radius * 0.16), true
	)
	var fs := maxi(8, int(round(radius * 1.12 * maxf(0.5, scale))))
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var baseline := center.y + (font.get_ascent(fs) - font.get_descent(fs)) * 0.5
	canvas.draw_string(
		font, Vector2(center.x - tw * 0.5, baseline), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
		Color(SEAL_PAPER.r, SEAL_PAPER.g, SEAL_PAPER.b, a)
	)
