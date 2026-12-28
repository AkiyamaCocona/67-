extends RefCounted

## 铜钱两面美术区分（方案 A「卵阳 / 石阴」，纯程序绘制，无外部图片）：
## 正面「卵阳」：亮铜 + 左上月牙高光 + 闭合双金环 + 正放方孔 + 4 颗阳文大圆珠；
## 反面「石阴」：无高光 + 残石外轮廓（8 处等距缺口）+ 断成 4 段的外环 + 旋转 45° 的菱形孔
## + 4 块阴刻碎三角 + 3 段主裂纹与 2 条支裂。明暗 + 外轮廓 + 外环 + 方孔形状 + 面纹 + 裂纹
## 6 条线索同时区分；不加朱砂、不用倍率语义色 #f2c659 / #9fb0ab。反面配色经
## coin_flip_tails_palette.gd 可切换变体（默认 stone 灰，几何不变）；调度 / 文字 / FX 在
## coin_flip_art.gd。180° 视角只翻格位：全部在本地点正向绘制，不旋转。

const PALETTE := preload("res://scripts/art/coin_flip_tails_palette.gd")

const COPPER := PALETTE.COPPER
const COPPER_LIGHT := PALETTE.COPPER_LIGHT
const COPPER_DARK := PALETTE.COPPER_DARK
const COPPER_TAILS := PALETTE.COPPER_TAILS
const GOLD := PALETTE.GOLD
const IVORY := PALETTE.IVORY
const INK := PALETTE.INK

## 面纹对角位半径（4 个 45° 方向）与正面正放方孔半宽。
const FACE_MARK_RADIUS := 0.58
const HEADS_HOLE_HALF := 0.30
const HEADS_RING_OUTER := 0.80
const HEADS_RING_INNER := 0.64
const HEADS_RING_INNER_WIDTH := 0.08
const HEADS_RING_OUTER_WIDTH := 0.04
const HEADS_RING_SHADOW_OFFSET := 0.02
const HEADS_BEAD_RADIUS := 0.13
const HEADS_BEAD_SHADOW_OFFSET := 0.025
const HEADS_BEAD_HIGHLIGHT_RADIUS := 0.045
const HEADS_HIGHLIGHT_ALPHA := 0.35
const HEADS_HIGHLIGHT_ANGLE := -PI * 0.75
const HEADS_HIGHLIGHT_RADIUS := 0.74
const HEADS_HIGHLIGHT_SPAN := 0.60
const HEADS_HIGHLIGHT_WIDTH := 0.09
## 反面：菱形孔半对角 / 残石外轮廓缺口 / 断环 / 阴刻碎三角 / 裂纹。
const TAILS_HOLE_HALF_DIAG := 0.34
const TAILS_NOTCH_COUNT := 8
const TAILS_NOTCH_DEPTH := 0.10
const TAILS_NOTCH_HALF_ANGLE := 0.10
const TAILS_OUTLINE_SEGMENTS := 96
const TAILS_RING_GAP_COUNT := 4
const TAILS_RING_ARC_DEG := 70.0
const TAILS_RING_OUTER_WIDTH := 0.04
const TAILS_RING_INNER_WIDTH := 0.08
const TAILS_INNER_SHADOW_ALPHA := 0.42
const TAILS_CHIP_SIZE := 0.19
const TAILS_CHIP_EDGE := 0.02
const TAILS_CRACK_WIDTH := 0.09
const TAILS_CRACK_EDGE_WIDTH := 0.045
const TAILS_BRANCH_WIDTH := 0.055
const TAILS_BRANCH_LENGTH := 0.30
const TAILS_CRACK_TOP := [Vector2(0.12, -1.00), Vector2(0.26, -0.62), Vector2(-0.10, -0.10)]
const TAILS_CRACK_BOTTOM := [Vector2(0.10, 0.10), Vector2(-0.18, 0.58), Vector2(-0.04, 1.00)]
const TAILS_BRANCHES := [
	[Vector2(0.24, -0.60), Vector2(0.53, -0.71)],
	[Vector2(-0.18, 0.58), Vector2(-0.50, 0.70)],
]
## 4 块阴刻碎三角（以 TAILS_CHIP_SIZE 为单位的局部坐标，4 块形状各不相同）。
const TAILS_CHIP_SHAPES := [
	[Vector2(-0.52, -0.24), Vector2(0.42, -0.50), Vector2(0.18, 0.48)],
	[Vector2(-0.48, 0.30), Vector2(0.50, 0.10), Vector2(-0.10, -0.48)],
	[Vector2(-0.42, -0.42), Vector2(0.50, 0.18), Vector2(-0.20, 0.46)],
	[Vector2(-0.50, 0.12), Vector2(0.36, -0.45), Vector2(0.46, 0.36)],
]
## 铜钱内「正 / 反」字：放大到 max(11, r×0.42) + ≈0.05r 深墨描边（辅助识别，不作主要识别）。
const GLYPH_SIZE_RATIO := 0.42
const GLYPH_MIN_SIZE := 11.0
const GLYPH_OUTLINE_RATIO := 0.05


## 铜钱内字字号：max(11, r×0.42)。
static func glyph_size(r: float) -> float:
	return maxf(GLYPH_MIN_SIZE, r * GLYPH_SIZE_RATIO)


## 铜钱内字描边宽（默认 ≈0.05r，至少 1px；反面 stone 灰变体用 0.06r 更深墨描边 #0b0f12）。
static func glyph_outline(r: float, ratio := GLYPH_OUTLINE_RATIO) -> int:
	return maxi(1, int(round(r * ratio)))


## 感知明度（Rec.601 近似，0..255）：供明暗对比断言与选色。
static func luma(color: Color) -> float:
	return (color.r * 0.299 + color.g * 0.587 + color.b * 0.114) * 255.0

## 正面方孔：正放正方形，半宽 HEADS_HOLE_HALF×r。
static func heads_hole_points(r: float) -> PackedVector2Array:
	var h := r * HEADS_HOLE_HALF
	return PackedVector2Array([
		Vector2(-h, -h), Vector2(h, -h), Vector2(h, h), Vector2(-h, h),
	])


## 反面方孔：旋转 45° 的菱形孔，半对角 TAILS_HOLE_HALF_DIAG×r，四顶点落在坐标轴上。
static func tails_hole_points(r: float) -> PackedVector2Array:
	var d := r * TAILS_HOLE_HALF_DIAG
	return PackedVector2Array([
		Vector2(0.0, -d), Vector2(d, 0.0), Vector2(0.0, d), Vector2(-d, 0.0),
	])


## 反面残石外轮廓：圆周等距 TAILS_NOTCH_COUNT 处小缺口（深 TAILS_NOTCH_DEPTH×r，V 形）。
static func tails_outline(r: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var step := TAU / float(TAILS_OUTLINE_SEGMENTS)
	for i in range(TAILS_OUTLINE_SEGMENTS):
		var angle := step * float(i)
		points.append(Vector2(cos(angle), sin(angle)) * _tails_radius(angle, r))
	return points


static func _tails_radius(angle: float, r: float) -> float:
	var radius := r
	for k in range(TAILS_NOTCH_COUNT):
		var center := TAU * float(k) / float(TAILS_NOTCH_COUNT)
		var delta := absf(wrapf(angle - center, -PI, PI))
		if delta < TAILS_NOTCH_HALF_ANGLE:
			var depth := 1.0 - delta / TAILS_NOTCH_HALF_ANGLE
			radius = minf(radius, r * (1.0 - TAILS_NOTCH_DEPTH * depth))
	return radius


## 画铜钱的一面（原点 = 铜钱中心，调用方已设置 squash 变换）；alpha 为整体淡出。
static func draw_face(
	canvas: CanvasItem,
	r: float,
	heads: bool,
	glyph: String,
	font: Font = null,
	alpha := 1.0
) -> void:
	if r < 2.0 or alpha <= 0.001:
		return
	var a := clampf(alpha, 0.0, 1.0)
	if heads:
		_draw_heads(canvas, r, a)
		_draw_glyph(canvas, r, glyph, font, a, IVORY, INK)
		return
	var pal := PALETTE.palette()
	_draw_tails(canvas, r, a, pal)
	_draw_glyph(
		canvas, r, glyph, font, a, pal["glyph"], pal["glyph_outline"],
		float(pal.get("glyph_outline_ratio", GLYPH_OUTLINE_RATIO))
	)


static func _draw_heads(canvas: CanvasItem, r: float, a: float) -> void:
	canvas.draw_circle(Vector2.ZERO, r, _c(COPPER_DARK, a))
	canvas.draw_circle(Vector2.ZERO, r * 0.955, _c(COPPER, a))
	canvas.draw_arc(
		Vector2.ZERO, r * HEADS_HIGHLIGHT_RADIUS,
		HEADS_HIGHLIGHT_ANGLE - HEADS_HIGHLIGHT_SPAN * 0.5,
		HEADS_HIGHLIGHT_ANGLE + HEADS_HIGHLIGHT_SPAN * 0.5,
		14, _c(Color(COPPER_LIGHT, HEADS_HIGHLIGHT_ALPHA), a),
		maxf(1.0, r * HEADS_HIGHLIGHT_WIDTH), true
	)
	_draw_heads_rings(canvas, r, a)
	_draw_polygon_hole(canvas, heads_hole_points(r), r, a, GOLD)
	_draw_heads_beads(canvas, r, a)


## 正面：完整闭合双环（0.80r 细金 + 0.64r 粗阳文金环，右下深影模拟凸起）。
static func _draw_heads_rings(canvas: CanvasItem, r: float, a: float) -> void:
	canvas.draw_arc(
		Vector2.ZERO, r * HEADS_RING_OUTER, 0.0, TAU, 48, _c(GOLD, a),
		maxf(1.0, r * HEADS_RING_OUTER_WIDTH), true
	)
	var shadow := Vector2(r, r) * HEADS_RING_SHADOW_OFFSET
	var width := maxf(1.5, r * HEADS_RING_INNER_WIDTH)
	canvas.draw_arc(shadow, r * HEADS_RING_INNER, 0.0, TAU, 40, _c(COPPER_DARK, a), width, true)
	canvas.draw_arc(Vector2.ZERO, r * HEADS_RING_INNER, 0.0, TAU, 40, _c(GOLD, a), width, true)


## 正面：4 颗阳文大圆珠（底影 → 珠面 → 高光）。
static func _draw_heads_beads(canvas: CanvasItem, r: float, a: float) -> void:
	var shadow := Vector2(r, r) * HEADS_BEAD_SHADOW_OFFSET
	for i in range(4):
		var angle := TAU * float(i) / 4.0 + PI * 0.25
		var mark := Vector2(cos(angle), sin(angle)) * r * FACE_MARK_RADIUS
		canvas.draw_circle(mark + shadow, r * HEADS_BEAD_RADIUS, _c(COPPER_DARK, a))
		canvas.draw_circle(mark, r * HEADS_BEAD_RADIUS, _c(COPPER_LIGHT, a))
		canvas.draw_circle(mark, r * HEADS_BEAD_HIGHLIGHT_RADIUS, _c(GOLD, a))


static func _draw_tails(canvas: CanvasItem, r: float, a: float, pal: Dictionary) -> void:
	var outline := tails_outline(r)
	canvas.draw_colored_polygon(outline, _c(pal["rim"], a))
	canvas.draw_colored_polygon(_scaled(outline, 0.955), _c(pal["base"], a))
	var shadow: Color = pal["inner_shadow"]
	canvas.draw_arc(
		Vector2.ZERO, r * 0.855, 0.0, TAU, 40,
		_c(Color(shadow, TAILS_INNER_SHADOW_ALPHA), a), maxf(1.5, r * 0.16), true
	)
	_draw_tails_chips(canvas, r, a, pal)
	_draw_tails_cracks(canvas, r, a, pal)
	_draw_tails_rings(canvas, r, a, pal)
	_draw_polygon_hole(canvas, tails_hole_points(r), r, a, pal["hole_edge"])


## 反面：4 块阴刻碎三角（深填 + ≈0.02r 细亮边）。
static func _draw_tails_chips(canvas: CanvasItem, r: float, a: float, pal: Dictionary) -> void:
	var unit := r * TAILS_CHIP_SIZE
	var edge_w := maxf(1.0, r * TAILS_CHIP_EDGE)
	for i in range(4):
		var angle := TAU * float(i) / 4.0 + PI * 0.25
		var mark := Vector2(cos(angle), sin(angle)) * r * FACE_MARK_RADIUS
		var shape: Array = TAILS_CHIP_SHAPES[i % TAILS_CHIP_SHAPES.size()]
		var poly := PackedVector2Array()
		for v in shape:
			poly.append(mark + (v as Vector2) * unit)
		canvas.draw_colored_polygon(poly, _c(pal["chip"], a))
		canvas.draw_polyline(
			PackedVector2Array([poly[0], poly[1]]), _c(pal["edge"], a * 0.55), edge_w, true
		)


## 反面：主裂纹 3 段折线（宽 ≈0.09r 暗色 + 右侧亮边）+ 2 条短支裂（宽 ≈0.055r）。
static func _draw_tails_cracks(canvas: CanvasItem, r: float, a: float, pal: Dictionary) -> void:
	var main_w := maxf(1.2, r * TAILS_CRACK_WIDTH)
	var edge_w := maxf(1.0, r * TAILS_CRACK_EDGE_WIDTH)
	for rel in [TAILS_CRACK_TOP, TAILS_CRACK_BOTTOM]:
		_draw_crack(canvas, r, rel, main_w, edge_w, a, pal)
	var branch_w := maxf(1.0, r * TAILS_BRANCH_WIDTH)
	var branch_edge := maxf(1.0, edge_w * 0.7)
	for rel in TAILS_BRANCHES:
		_draw_crack(canvas, r, rel, branch_w, branch_edge, a, pal)


static func _draw_crack(
	canvas: CanvasItem, r: float, rel: Array, ink_w: float, edge_w: float, a: float, pal: Dictionary
) -> void:
	var offset := Vector2(ink_w * 0.5 + edge_w * 0.5, 0.0)
	canvas.draw_polyline(_ring_points(rel, r, offset), _c(pal["edge"], a * 0.5), edge_w, true)
	canvas.draw_polyline(_ring_points(rel, r), _c(pal["crack"], a), ink_w, true)


## 反面：外环断成 4 段弧（缺口对正上下左右，每段 70°）+ 缺口深色内沿。
static func _draw_tails_rings(canvas: CanvasItem, r: float, a: float, pal: Dictionary) -> void:
	var gap := TAU / float(TAILS_RING_GAP_COUNT)
	var arc := deg_to_rad(TAILS_RING_ARC_DEG)
	var pad := (gap - arc) * 0.5
	var outer_w := maxf(1.0, r * TAILS_RING_OUTER_WIDTH)
	var inner_w := maxf(1.5, r * TAILS_RING_INNER_WIDTH)
	for i in range(TAILS_RING_GAP_COUNT):
		var from := gap * float(i) + pad
		canvas.draw_arc(Vector2.ZERO, r * HEADS_RING_OUTER, from, from + arc, 24, _c(pal["ring"], a), outer_w, true)
		canvas.draw_arc(Vector2.ZERO, r * HEADS_RING_INNER, from, from + arc, 24, _c(pal["ring"], a), inner_w, true)
		var gap_center := gap * float(i)
		canvas.draw_arc(
			Vector2.ZERO, r * HEADS_RING_OUTER * 0.96,
			gap_center - pad * 0.8, gap_center + pad * 0.8,
			8, _c(pal["ring_lip"], a), inner_w, true
		)


static func _draw_polygon_hole(
	canvas: CanvasItem, points: PackedVector2Array, r: float, a: float, edge_color: Color
) -> void:
	canvas.draw_colored_polygon(points, _c(INK, a))
	var edge := PackedVector2Array(points)
	edge.append(points[0])
	canvas.draw_polyline(edge, _c(edge_color, a), maxf(1.0, r * 0.045), true)


## 铜钱内字样（位置 / 宽度保持原布局，字号放大 + ≈0.05r 描边；填色 / 描边按面传入，
## 反面「反」在灰底用深墨字 #12171b + 更深墨描边 #0b0f12（0.06r）、正面「正」保持象牙白字 + 深墨描边）。
static func _draw_glyph(canvas: CanvasItem, r: float, glyph: String, font: Font, a: float,
		fill: Color, outline: Color, outline_ratio := GLYPH_OUTLINE_RATIO) -> void:
	if font == null or r < 14.0 or glyph == "":
		return
	var fs_int := int(round(glyph_size(r)))
	# 字号放大到 0.42r 后原 0.40r 文本盒会截断字形：文本盒宽放宽到字形自然宽，左缘位置不变。
	var box_w := maxf(r * 0.40, glyph_size(r) * 1.3)
	var pos := Vector2(-r * 0.18, r * 0.66)
	var ow := glyph_outline(r, outline_ratio)
	canvas.draw_string_outline(
		font, pos, glyph, HORIZONTAL_ALIGNMENT_LEFT, box_w, fs_int, ow, _c(outline, a)
	)
	canvas.draw_string(font, pos, glyph, HORIZONTAL_ALIGNMENT_LEFT, box_w, fs_int, _c(fill, a))


static func _ring_points(
	rel: Array, r: float, offset := Vector2.ZERO
) -> PackedVector2Array:
	var points := PackedVector2Array()
	for item in rel:
		points.append((item as Vector2) * r + offset)
	return points


static func _scaled(points: PackedVector2Array, k: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points:
		out.append(p * k)
	return out


static func _c(color: Color, a: float) -> Color:
	return Color(color.r, color.g, color.b, color.a * a)
