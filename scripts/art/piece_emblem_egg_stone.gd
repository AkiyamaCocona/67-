extends RefCounted

## 卵神徽记：水墨蛋 + 灰岩（visual.motif = "egg_stone"）。
## 纯程序绘制，复用 piece_art 的 palette；棋盘令牌 / 商店圆牌 / 介绍框预览共用同一路径。
## 蛋壳米白 + 淡墨晕 + 细裂纹，下承一块灰岩（石纹/阴影），点睛朱砂。
## 只画在约 1.06r 内；不旋转、不随 180° 视角翻转（只翻格位）。
## 抛硬币令牌形变（蛋裂金 / 石凝灰）在 piece_emblem_egg_stone_morph.gd，
## 由 piece_emblems.draw_with_morph 按 motif 分发；本文件保留原徽记与共用几何辅助。

const ROCK_FILL := Color("#9a9b93")
## 原徽记裂纹局部坐标（相对 egg_c，单位 r）。
const BASE_CRACK := [Vector2(0.10, -0.44), Vector2(0.02, -0.12), Vector2(0.18, 0.08)]


static func draw(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	if r < 2.0:
		return
	var ink := Color(pal["ink"], 0.90)
	var soft := Color(pal["ink"], 0.34)
	_draw_rock(canvas, center, r, ink, soft, ROCK_FILL, 0.0)

	# 蛋：上尖下圆的蛋形轮廓（两段圆弧拼合），米白填充 + 淡墨底晕。
	var egg_c := center + Vector2(0.0, -r * 0.18)
	canvas.draw_circle(egg_c, r * 1.02, Color(pal["rim"], 0.14))
	var egg := _combine_egg(_egg_sides(egg_c, r))
	canvas.draw_colored_polygon(egg, pal["paper"])
	var egg_edge := PackedVector2Array(egg)
	egg_edge.append(egg[0])
	canvas.draw_polyline(egg_edge, ink, maxf(1.0, r * 0.042), true)
	# 受光高光 + 淡墨壳纹 + 一道裂纹（以卵击石）。
	canvas.draw_circle(egg_c + Vector2(-r * 0.24, -r * 0.18), r * 0.16, Color(1, 1, 1, 0.55))
	canvas.draw_arc(
		egg_c, r * 0.52, PI * 0.15, PI * 0.85, 12,
		soft, maxf(1.0, r * 0.030), true
	)
	canvas.draw_polyline(
		_ring_points(egg_c, r, BASE_CRACK), ink, maxf(1.0, r * 0.028), true
	)
	_draw_outer_marks(canvas, center, r, pal)


## 底部灰岩：不规则多边形 + 描边 + 石纹（line_grow_ratio 加粗石纹，用于缩小态 +0.02r）。
static func _draw_rock(
	canvas: CanvasItem,
	center: Vector2,
	r: float,
	edge: Color,
	soft: Color,
	fill: Color,
	line_grow_ratio: float
) -> void:
	var rock := PackedVector2Array([
		center + Vector2(-r * 0.90, r * 0.34),
		center + Vector2(-r * 0.62, r * 0.06),
		center + Vector2(-r * 0.20, r * 0.18),
		center + Vector2(r * 0.28, r * 0.02),
		center + Vector2(r * 0.78, r * 0.20),
		center + Vector2(r * 0.92, r * 0.52),
		center + Vector2(r * 0.40, r * 0.76),
		center + Vector2(-r * 0.36, r * 0.74),
		center + Vector2(-r * 0.88, r * 0.58),
	])
	canvas.draw_colored_polygon(rock, fill)
	var rock_edge := PackedVector2Array(rock)
	rock_edge.append(rock[0])
	canvas.draw_polyline(rock_edge, edge, maxf(1.0, r * 0.045), true)
	canvas.draw_line(
		center + Vector2(-r * 0.34, r * 0.30),
		center + Vector2(r * 0.10, r * 0.46),
		soft, maxf(1.0, r * (0.035 + line_grow_ratio)), true
	)
	canvas.draw_line(
		center + Vector2(r * 0.30, r * 0.26),
		center + Vector2(r * 0.48, r * 0.58),
		soft, maxf(1.0, r * (0.030 + line_grow_ratio)), true
	)


## 金线外弧 + 朱砂点睛（原徽记 / 形变共用）。
static func _draw_outer_marks(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	var gold: Color = pal["gold"]
	canvas.draw_arc(
		center, r * 1.00, PI * 1.02, PI * 1.52, 18,
		Color(gold.r, gold.g, gold.b, 0.42), maxf(1.0, r * 0.032), true
	)
	canvas.draw_circle(
		center + Vector2(r * 0.58, -r * 0.56), r * 0.075, Color(pal["seal"], 0.92)
	)


## 蛋形左右两段弧（上尖下圆）：[top→bottom 左弧, bottom→top 右弧（不含重复 top）]。
static func _egg_sides(egg_c: Vector2, r: float) -> Array:
	var top := egg_c + Vector2(0.0, -r * 0.62)
	var bottom := egg_c + Vector2(0.0, r * 0.56)
	var left_ctrl := egg_c + Vector2(-r * 0.72, -r * 0.10)
	var right_ctrl := egg_c + Vector2(r * 0.72, -r * 0.10)
	var left := PackedVector2Array()
	for i in range(13):
		left.append(_quad(top, left_ctrl, bottom, float(i) / 12.0))
	var right := PackedVector2Array()
	for i in range(1, 13):
		right.append(_quad(bottom, right_ctrl, top, float(i) / 12.0))
	return [left, right]


## 拼合完整蛋形（左弧 + 右弧，末点回 top，与原轮廓一致）。
static func _combine_egg(sides: Array) -> PackedVector2Array:
	var egg := PackedVector2Array()
	egg.append_array(sides[0])
	egg.append_array(sides[1])
	return egg


## 局部坐标列表 → 世界坐标（origin + rel × r）。
static func _ring_points(origin: Vector2, r: float, rel: Array) -> PackedVector2Array:
	var points := PackedVector2Array()
	for item in rel:
		points.append(origin + (item as Vector2) * r)
	return points


## 二次贝塞尔采样（p0 / 控制点 / p2）。
static func _quad(p0: Vector2, ctrl: Vector2, p2: Vector2, t: float) -> Vector2:
	var u := 1.0 - t
	return p0 * u * u + ctrl * 2.0 * t * u + p2 * t * t
