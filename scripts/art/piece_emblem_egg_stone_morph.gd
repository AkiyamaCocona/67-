extends RefCounted

## 卵神 `egg_stone` 令牌抛硬币形变绘制（纯表现「方案 A 蛋裂金 / 石凝灰」）。
## 由 piece_emblems.draw_with_morph 按 motif 分发；不按棋子 id 硬编码；t∈[0,1]，t<=0 走原徽记。
## - grow（num>den 放大态）：蛋壳 3 条金缝 + 中缝裂 0.06r + 壳片外偏 0.03r + 2 碎片外弹 0.10r，
##   灰岩描边转金 #d9b660 + 1 条金脉；
## - shrink（num<den 缩小态）：蛋壳灰化（纸色→#d5d2c8 峰值 0.55、受光 0.55→0.15）+
##   壳纹/裂纹→#6f7671 + 3 条灰纹下蔓 + 徽记整体绕 center 收 r×(1−0.035t) + 灰雾 α≤0.22，
##   灰岩加深 #7d7f78 + 石纹 +0.02r；
## - 形变只改徽记像素，不动控件 scale/position，不改语义边框 / 星级 / 印章 / 徽记层。
## 基础蛋+灰岩绘制与共用几何辅助在 piece_emblem_egg_stone.gd（BASE）。

const BASE := preload("res://scripts/art/piece_emblem_egg_stone.gd")

const GOLD_CRACK := Color("#f2dfa0")
const GOLD_CRACK_EDGE := Color("#7a5526")
const GOLD_ROCK_EDGE := Color("#d9b660")
const GROW_MULT := Color("#f2c659")
const SHRINK_PAPER := Color("#d5d2c8")
const SHRINK_LINE := Color("#6f7671")
const SHRINK_ROCK := Color("#7d7f78")
const SHRINK_MULT := Color("#9fb0ab")

const CRACK_WIDTH_RATIO := 0.060
const CRACK_MIN_WIDTH := 1.2
const CRACK_EDGE_EXTRA_RATIO := 0.030
const GROW_SEAM_WIDTH_RATIO := 0.06
const GROW_SHELL_SHIFT_RATIO := 0.03
const GROW_SHARD_FLY_RATIO := 0.10
const GROW_VEIN_WIDTH_RATIO := 0.035
const GROW_LINE_ALPHA_RAMP := 2.0
const GROW_SHARD_FADE_START := 0.55
const SHRINK_RADIUS_RATE := 0.035
const SHRINK_PAPER_MIX := 0.55
const SHRINK_HIGHLIGHT_FROM := 0.55
const SHRINK_HIGHLIGHT_TO := 0.15
const SHRINK_FOG_MAX_ALPHA := 0.22
const SHRINK_ROCK_LINE_GROW := 0.02
const SHRINK_CRACK_WIDTH_RATIO := 0.040

## 形变局部坐标（相对 egg_c，单位 r）。
const MAIN_SEAM := [
	Vector2(0.0, -0.62), Vector2(-0.08, -0.30), Vector2(0.06, -0.02),
	Vector2(-0.06, 0.26), Vector2(0.0, 0.56),
]
const BRANCH_LEFT := [Vector2(-0.08, -0.30), Vector2(-0.32, -0.22), Vector2(-0.54, -0.32)]
const BRANCH_RIGHT := [Vector2(0.06, -0.02), Vector2(0.32, 0.10), Vector2(0.56, 0.0)]
const ROCK_VEIN := [
	Vector2(-0.64, 0.34), Vector2(-0.22, 0.50), Vector2(0.20, 0.38), Vector2(0.62, 0.54),
]
const GROW_SHARDS := [
	{"origin": Vector2(-0.26, -0.44), "dir": Vector2(-0.90, -0.45), "size": 0.105},
	{"origin": Vector2(0.28, 0.16), "dir": Vector2(0.92, 0.38), "size": 0.085},
]
const SHRINK_CRACKS := [
	[
		Vector2(0.10, -0.46), Vector2(-0.06, -0.18), Vector2(0.05, 0.12), Vector2(-0.10, 0.36),
	],
	[Vector2(-0.34, -0.30), Vector2(-0.22, -0.02), Vector2(-0.40, 0.28)],
	[Vector2(0.38, -0.22), Vector2(0.28, 0.08), Vector2(0.44, 0.30)],
]


## 形变分发：morph = {"kind": "grow"/"shrink", "t": 0..1}；t<=0 / 未知 kind 走原徽记。
static func draw_with_morph(
	canvas: CanvasItem,
	center: Vector2,
	r: float,
	pal: Dictionary,
	morph: Dictionary
) -> void:
	var kind := str(morph.get("kind", ""))
	var t := clampf(float(morph.get("t", 0.0)), 0.0, 1.0)
	if kind == "grow" and t > 0.0:
		draw_grow(canvas, center, r, pal, t)
		return
	if kind == "shrink" and t > 0.0:
		draw_shrink(canvas, center, r, pal, t)
		return
	BASE.draw(canvas, center, r, pal)


## 缩小态徽记有效半径：绕 center 整体向内收 r×(1−0.035·t)，不改控件。
static func emblem_radius(r: float, kind: String, t: float) -> float:
	if kind != "shrink":
		return r
	return r * (1.0 - SHRINK_RADIUS_RATE * clampf(t, 0.0, 1.0))


## 放大态（×N）：蛋裂金 —— 3 条金缝、壳片外偏、碎片外弹、灰岩转金 + 金脉。
static func draw_grow(
	canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary, t: float
) -> void:
	if r < 2.0:
		return
	var k := clampf(t, 0.0, 1.0)
	var ink := Color(pal["ink"], 0.90)
	var soft := Color(pal["ink"], 0.34)
	var line_alpha := clampf(k * GROW_LINE_ALPHA_RAMP, 0.0, 1.0)
	BASE._draw_rock(
		canvas, center, r, ink.lerp(Color(GOLD_ROCK_EDGE, 1.0), k),
		soft, BASE.ROCK_FILL, 0.0
	)
	if k > 0.0:
		canvas.draw_polyline(
			BASE._ring_points(center, r, ROCK_VEIN),
			Color(GOLD_ROCK_EDGE, 0.88 * k), maxf(1.0, r * GROW_VEIN_WIDTH_RATIO), true
		)
	var egg_c := center + Vector2(0.0, -r * 0.18)
	canvas.draw_circle(egg_c, r * 1.02, Color(pal["rim"], 0.14))
	var shift := r * GROW_SHELL_SHIFT_RATIO * k
	_draw_grow_seam_backdrop(canvas, egg_c, r, k, line_alpha)
	_draw_shell_halves(canvas, egg_c, r, pal, shift)
	canvas.draw_circle(egg_c + Vector2(-r * 0.24, -r * 0.18), r * 0.16, Color(1, 1, 1, 0.55))
	canvas.draw_arc(
		egg_c, r * 0.52, PI * 0.15, PI * 0.85, 12,
		soft, maxf(1.0, r * 0.030), true
	)
	_draw_grow_cracks(canvas, egg_c, r, shift, line_alpha)
	_draw_grow_shards(canvas, egg_c, r, k, pal)
	BASE._draw_outer_marks(canvas, center, r, pal)


## 放大态中缝金底（画在两片壳之下，填充壳片外偏露出的 0.06r 中缝）。
static func _draw_grow_seam_backdrop(
	canvas: CanvasItem, egg_c: Vector2, r: float, k: float, line_alpha: float
) -> void:
	if k <= 0.0:
		return
	var seam_w := maxf(1.0, r * GROW_SEAM_WIDTH_RATIO * k)
	_draw_gold_stroke(
		canvas, BASE._ring_points(egg_c, r, MAIN_SEAM), seam_w, line_alpha,
		maxf(1.0, r * CRACK_EDGE_EXTRA_RATIO * 0.6)
	)


## 放大态 3 条金缝（壳面之上）：中缝不偏、左/右分支随各自壳片外偏。
static func _draw_grow_cracks(
	canvas: CanvasItem, egg_c: Vector2, r: float, shift: float, line_alpha: float
) -> void:
	if line_alpha <= 0.001:
		return
	var crack_w := maxf(CRACK_MIN_WIDTH, r * CRACK_WIDTH_RATIO)
	var edge_extra := maxf(1.0, r * CRACK_EDGE_EXTRA_RATIO)
	_draw_gold_stroke(
		canvas, BASE._ring_points(egg_c, r, MAIN_SEAM), crack_w, line_alpha, edge_extra
	)
	_draw_gold_stroke(
		canvas, BASE._ring_points(egg_c + Vector2(-shift, 0.0), r, BRANCH_LEFT),
		crack_w, line_alpha, edge_extra
	)
	_draw_gold_stroke(
		canvas, BASE._ring_points(egg_c + Vector2(shift, 0.0), r, BRANCH_RIGHT),
		crack_w, line_alpha, edge_extra
	)


## 缩小态（÷N）：石凝灰 —— 蛋壳灰化、3 条灰纹下蔓、整体内收、灰雾、灰岩加深。
static func draw_shrink(
	canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary, t: float
) -> void:
	if r < 2.0:
		return
	var k := clampf(t, 0.0, 1.0)
	var re := emblem_radius(r, "shrink", k)
	var ink := Color(pal["ink"], 0.90)
	var soft := Color(pal["ink"], 0.34)
	BASE._draw_rock(
		canvas, center, re, ink, soft, BASE.ROCK_FILL.lerp(SHRINK_ROCK, k),
		SHRINK_ROCK_LINE_GROW * k
	)
	var egg_c := center + Vector2(0.0, -re * 0.18)
	canvas.draw_circle(egg_c, re * 1.02, Color(pal["rim"], 0.14))
	var egg := BASE._combine_egg(BASE._egg_sides(egg_c, re))
	canvas.draw_colored_polygon(egg, Color(pal["paper"]).lerp(SHRINK_PAPER, SHRINK_PAPER_MIX * k))
	var egg_edge := PackedVector2Array(egg)
	egg_edge.append(egg[0])
	canvas.draw_polyline(egg_edge, ink, maxf(1.0, re * 0.042), true)
	var highlight_a := lerpf(SHRINK_HIGHLIGHT_FROM, SHRINK_HIGHLIGHT_TO, k)
	canvas.draw_circle(
		egg_c + Vector2(-re * 0.24, -re * 0.18), re * 0.16, Color(1, 1, 1, highlight_a)
	)
	var shell_col := soft.lerp(Color(SHRINK_LINE, 0.80), k)
	canvas.draw_arc(
		egg_c, re * 0.52, PI * 0.15, PI * 0.85, 12,
		shell_col, maxf(1.0, re * 0.030), true
	)
	canvas.draw_polyline(
		BASE._ring_points(egg_c, re, BASE.BASE_CRACK), ink.lerp(Color(SHRINK_LINE, 0.90), k),
		maxf(1.0, re * 0.028), true
	)
	# 灰雾（α ≤ 0.22）压在蛋壳上、灰纹下，保证灰纹可读。
	canvas.draw_circle(egg_c, re * 1.02, Color(SHRINK_PAPER, SHRINK_FOG_MAX_ALPHA * k))
	if k > 0.0:
		var w := maxf(1.0, re * SHRINK_CRACK_WIDTH_RATIO)
		for path in SHRINK_CRACKS:
			canvas.draw_polyline(
				BASE._ring_points(egg_c, re, path), Color(SHRINK_LINE, 0.85 * k), w, true
			)
	BASE._draw_outer_marks(canvas, center, re, pal)


## 蛋壳左右两片（沿中缝切开）：左片含左弧 + 中缝、右片含中缝 + 右弧，各外偏 shift。
static func _draw_shell_halves(
	canvas: CanvasItem, egg_c: Vector2, r: float, pal: Dictionary, shift: float
) -> void:
	var sides := BASE._egg_sides(egg_c, r)
	var left_side: PackedVector2Array = sides[0]
	var right_side: PackedVector2Array = sides[1]
	var seam := BASE._ring_points(egg_c, r, MAIN_SEAM)
	var left_shift := Vector2(-shift, 0.0)
	var right_shift := Vector2(shift, 0.0)
	var left_poly := PackedVector2Array()
	for point in left_side:
		left_poly.append(point + left_shift)
	for i in range(seam.size() - 1, 0, -1):
		left_poly.append(seam[i] + left_shift)
	var right_poly := PackedVector2Array()
	for i in range(0, seam.size() - 1):
		right_poly.append(seam[i] + right_shift)
	for i in range(0, right_side.size() - 1):
		right_poly.append(right_side[i] + right_shift)
	var edge := Color(pal["ink"], 0.90)
	var width := maxf(1.0, r * 0.042)
	for poly in [left_poly, right_poly]:
		canvas.draw_colored_polygon(poly, pal["paper"])
		var outline := PackedVector2Array(poly)
		outline.append(poly[0])
		canvas.draw_polyline(outline, edge, width, true)


## 金裂描边：外衬深边 #7a5526 + 上层金裂 #f2dfa0。
static func _draw_gold_stroke(
	canvas: CanvasItem, points: PackedVector2Array, width: float, alpha: float, edge_extra: float
) -> void:
	if points.size() < 2 or alpha <= 0.001 or width <= 0.0:
		return
	canvas.draw_polyline(
		points, Color(GOLD_CRACK_EDGE, 0.90 * alpha), width + edge_extra, true
	)
	canvas.draw_polyline(points, Color(GOLD_CRACK, alpha), width, true)


## 2 枚小碎片：沿各自方向外弹 0.10r（ease-out），后段淡出。
static func _draw_grow_shards(
	canvas: CanvasItem, egg_c: Vector2, r: float, k: float, pal: Dictionary
) -> void:
	var fade := clampf(
		1.0 - maxf(0.0, k - GROW_SHARD_FADE_START) / (1.0 - GROW_SHARD_FADE_START),
		0.0, 1.0
	)
	if fade <= 0.001:
		return
	var eased := _ease_out(k)
	for spec in GROW_SHARDS:
		var dir: Vector2 = (spec["dir"] as Vector2).normalized()
		var size := r * float(spec["size"])
		var pos: Vector2 = egg_c + (spec["origin"] as Vector2) * r \
			+ dir * (r * GROW_SHARD_FLY_RATIO * eased)
		var side := Vector2(-dir.y, dir.x)
		var tri := PackedVector2Array([
			pos + dir * size,
			pos - dir * size * 0.55 + side * size * 0.72,
			pos - dir * size * 0.55 - side * size * 0.72,
		])
		canvas.draw_colored_polygon(tri, Color(pal["paper"], fade))
		var edge := PackedVector2Array(tri)
		edge.append(tri[0])
		canvas.draw_polyline(edge, Color(pal["ink"], 0.85 * fade), maxf(1.0, r * 0.028), true)


static func _ease_out(k: float) -> float:
	var value := clampf(k, 0.0, 1.0)
	return 1.0 - (1.0 - value) * (1.0 - value)
