extends RefCounted

## 图片令牌（token.png）上的卵神抛硬币形变叠加层：复用形变模块常量与色值，
## 在令牌插画之上叠加同口径的金裂/金缝/碎片/金脉/金化轮廓（grow）或
## 灰化/灰纹/灰雾（shrink）；不画不透明矢量蛋底、不遮角色插画。
## 由 piece_emblems / piece_art 按 motif 分发；形变仍落在令牌内部、低于星级/印章/徽记层。

const BASE := preload("res://scripts/art/piece_emblem_egg_stone.gd")
const MORPH := preload("res://scripts/art/piece_emblem_egg_stone_morph.gd")


## 图片令牌形变时的整体缩放（绕令牌中心；grow=1.0，shrink 收 r×(1−0.035·t)）。
static func token_scale(kind: String, t: float) -> float:
	return MORPH.emblem_radius(1.0, kind, t)


## 叠加绘制入口：kind = "grow"/"shrink"，t 0..1；t<=0 / 未知 kind 不画。
static func draw_overlay(
	canvas: CanvasItem,
	center: Vector2,
	r: float,
	pal: Dictionary,
	kind: String,
	t: float
) -> void:
	var k := clampf(t, 0.0, 1.0)
	if k <= 0.0 or r < 2.0:
		return
	if kind == "grow":
		_draw_grow(canvas, center, r, pal, k)
	elif kind == "shrink":
		_draw_shrink(canvas, center, r, pal, k)


## 放大态叠加：金化蛋形轮廓 + 1 条金脉 + 中缝金底 + 3 条金缝（同宽同色）+ 2 碎片外弹。
static func _draw_grow(
	canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary, k: float
) -> void:
	var egg_c := center + Vector2(0.0, -r * 0.18)
	var line_alpha := clampf(k * MORPH.GROW_LINE_ALPHA_RAMP, 0.0, 1.0)
	var shift := r * MORPH.GROW_SHELL_SHIFT_RATIO * k
	var egg := BASE._combine_egg(BASE._egg_sides(egg_c, r))
	var outline := PackedVector2Array(egg)
	outline.append(egg[0])
	canvas.draw_polyline(
		outline, Color(MORPH.GOLD_ROCK_EDGE, 0.60 * line_alpha),
		maxf(1.2, r * 0.040), true
	)
	canvas.draw_polyline(
		BASE._ring_points(center, r, MORPH.ROCK_VEIN),
		Color(MORPH.GOLD_ROCK_EDGE, 0.88 * k), maxf(1.0, r * MORPH.GROW_VEIN_WIDTH_RATIO), true
	)
	var seam_w := maxf(1.0, r * MORPH.GROW_SEAM_WIDTH_RATIO * k)
	MORPH._draw_gold_stroke(
		canvas, BASE._ring_points(egg_c, r, MORPH.MAIN_SEAM), seam_w, line_alpha,
		maxf(1.0, r * MORPH.CRACK_EDGE_EXTRA_RATIO * 0.6)
	)
	var crack_w := maxf(MORPH.CRACK_MIN_WIDTH, r * MORPH.CRACK_WIDTH_RATIO)
	var edge_extra := maxf(1.0, r * MORPH.CRACK_EDGE_EXTRA_RATIO)
	MORPH._draw_gold_stroke(
		canvas, BASE._ring_points(egg_c, r, MORPH.MAIN_SEAM), crack_w, line_alpha, edge_extra
	)
	MORPH._draw_gold_stroke(
		canvas, BASE._ring_points(egg_c + Vector2(-shift, 0.0), r, MORPH.BRANCH_LEFT),
		crack_w, line_alpha, edge_extra
	)
	MORPH._draw_gold_stroke(
		canvas, BASE._ring_points(egg_c + Vector2(shift, 0.0), r, MORPH.BRANCH_RIGHT),
		crack_w, line_alpha, edge_extra
	)
	MORPH._draw_grow_shards(canvas, egg_c, r, k, pal)


## 缩小态叠加：蛋形灰雾（α ≤0.22）+ 灰色轮廓 + 壳纹/裂纹→#6f7671 + 3 条灰纹下蔓。
static func _draw_shrink(
	canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary, k: float
) -> void:
	var re := MORPH.emblem_radius(r, "shrink", k)
	var egg_c := center + Vector2(0.0, -re * 0.18)
	var egg := BASE._combine_egg(BASE._egg_sides(egg_c, re))
	canvas.draw_colored_polygon(egg, Color(MORPH.SHRINK_PAPER, MORPH.SHRINK_FOG_MAX_ALPHA * k))
	var egg_edge := PackedVector2Array(egg)
	egg_edge.append(egg[0])
	canvas.draw_polyline(
		egg_edge, Color(MORPH.SHRINK_LINE, 0.55 * k), maxf(1.0, re * 0.035), true
	)
	canvas.draw_polyline(
		BASE._ring_points(egg_c, re, BASE.BASE_CRACK),
		Color(MORPH.SHRINK_LINE, 0.80 * k), maxf(1.0, re * 0.028), true
	)
	var w := maxf(1.0, re * MORPH.SHRINK_CRACK_WIDTH_RATIO)
	for path in MORPH.SHRINK_CRACKS:
		canvas.draw_polyline(
			BASE._ring_points(egg_c, re, path), Color(MORPH.SHRINK_LINE, 0.85 * k), w, true
		)
