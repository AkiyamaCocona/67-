extends RefCounted

## 定海神针（如意金箍棒）普攻动画专用绘制：乌铁棍身 + 两端金箍。
## 用暗面/主色/随旋转偏移的高光条 + 黄金端盖模拟圆柱体的伪 3D 质感。
## 纯绘制工具，不读规则、不改状态；颜色与宝器栏小图 treasure_art.gd 保持一致。

const IRON := Color("#3b433c")
const IRON_DARK := Color("#171b18")
const IRON_LIGHT := Color("#8b9688")
const GOLD := Color("#c7a25c")
const GOLD_LIGHT := Color("#f2dda0")
const GOLD_DARK := Color("#7c602f")
const GOLD_GLOW := Color("#ffb45a")


## 绘制一根完整金箍棒：base/tip 为两端中心，w_base/w_tip 为两端半宽（远端可更粗）。
## glow 0–1.5 控制挥砸时的金色外发光；caps=false 用于残影。
static func draw_rod(
	canvas: CanvasItem,
	base: Vector2,
	tip: Vector2,
	w_base: float,
	w_tip: float,
	alpha: float,
	glow: float,
	caps := true
) -> void:
	if canvas == null or alpha <= 0.001:
		return
	var axis := tip - base
	var length := axis.length()
	if length < 0.5:
		return
	var dir := axis / length
	var normal := Vector2(-dir.y, dir.x)
	var light_side := normal if normal.dot(Vector2(-0.65, -0.76)) >= 0.0 else -normal

	# 1) 墨影底 + 挥砸外发光。
	_strip(canvas, base, tip, w_base + 3.0, w_tip + 4.0,
		Color(0.08, 0.09, 0.07, 0.22 * alpha))
	if glow > 0.001:
		var g := clampf(glow, 0.0, 1.5)
		_strip(canvas, base, tip, w_base + 9.0 * g, w_tip + 13.0 * g,
			Color(GOLD_GLOW.r, GOLD_GLOW.g, GOLD_GLOW.b, 0.14 * g * alpha))
		_strip(canvas, base, tip, w_base + 4.5 * g, w_tip + 6.5 * g,
			Color(1.0, 0.86, 0.58, 0.28 * g * alpha))
	# 2) 圆柱体：暗面 -> 主色 -> 受光高光 -> 中央金线。
	_strip(canvas, base, tip, w_base, w_tip,
		Color(IRON_DARK.r, IRON_DARK.g, IRON_DARK.b, alpha))
	_strip(canvas, base, tip, w_base * 0.80, w_tip * 0.80,
		Color(IRON.r, IRON.g, IRON.b, alpha))
	var hb := base + light_side * w_base * 0.34
	var ht := tip + light_side * w_tip * 0.34
	_strip(canvas, hb, ht, w_base * 0.32, w_tip * 0.32,
		Color(IRON_LIGHT.r, IRON_LIGHT.g, IRON_LIGHT.b, 0.82 * alpha))
	_strip(canvas, base, tip, maxf(0.7, w_base * 0.10), maxf(0.7, w_tip * 0.10),
		Color(GOLD.r, GOLD.g, GOLD.b, 0.35 * alpha))
	if not caps:
		return
	# 3) 两端金箍：手端矩形箍，远端用椭圆端盖强调「朝镜头/天上」的厚度。
	var base_len := clampf(w_base * 2.2, 4.0, 22.0)
	var tip_len := clampf(w_tip * 2.2, 4.0, 26.0)
	_draw_base_cap(canvas, base, dir, normal, w_base * 1.42, base_len, alpha)
	_draw_tip_cap(canvas, tip, dir, normal, w_tip * 1.42, tip_len, alpha)


static func _strip(
	canvas: CanvasItem, a: Vector2, b: Vector2, wa: float, wb: float, color: Color
) -> void:
	var axis := b - a
	var length := axis.length()
	if length < 0.01:
		return
	var normal := Vector2(-axis.y, axis.x) / length
	canvas.draw_colored_polygon(PackedVector2Array([
		a + normal * wa, b + normal * wb, b - normal * wb, a - normal * wa
	]), color)


static func _cap_quad(
	point: Vector2, dir: Vector2, normal: Vector2, half_w: float,
	cap_len: float, from_k: float, to_k: float
) -> PackedVector2Array:
	var p0 := point + dir * cap_len * from_k
	var p1 := point + dir * cap_len * to_k
	return PackedVector2Array([
		p0 + normal * half_w, p1 + normal * half_w,
		p1 - normal * half_w, p0 - normal * half_w
	])


## 握持端金箍：贴棍身的矩形箍，带上下暗边与亮面。
static func _draw_base_cap(
	canvas: CanvasItem, point: Vector2, dir: Vector2, normal: Vector2,
	half_w: float, cap_len: float, alpha: float
) -> void:
	canvas.draw_colored_polygon(
		_cap_quad(point, dir, normal, half_w, cap_len, -0.25, 0.75),
		Color(GOLD_DARK.r, GOLD_DARK.g, GOLD_DARK.b, alpha)
	)
	canvas.draw_colored_polygon(
		_cap_quad(point, dir, normal, half_w * 0.82, cap_len, -0.18, 0.68),
		Color(GOLD.r, GOLD.g, GOLD.b, alpha)
	)
	var hl_base := point - dir * cap_len * 0.10 + normal * (-half_w * 0.58)
	var hl_tip := point + dir * cap_len * 0.60 + normal * (-half_w * 0.58)
	_strip(canvas, hl_base, hl_tip, maxf(0.7, half_w * 0.16), maxf(0.7, half_w * 0.16),
		Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, 0.72 * alpha))


## 远端金箍：椭圆端盖（半长轴沿棍身）模拟圆柱朝镜头的一端。
static func _draw_tip_cap(
	canvas: CanvasItem, point: Vector2, dir: Vector2, normal: Vector2,
	half_w: float, cap_len: float, alpha: float
) -> void:
	var center := point - dir * cap_len * 0.16
	var rx := maxf(1.6, cap_len * 0.46)
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	for i in range(16):
		var ang := TAU * float(i) / 16.0
		var v := dir * cos(ang) * rx + normal * sin(ang) * half_w
		outer.append(center + v)
		inner.append(center + v * 0.78)
	canvas.draw_colored_polygon(outer, Color(GOLD_DARK.r, GOLD_DARK.g, GOLD_DARK.b, alpha))
	canvas.draw_colored_polygon(inner, Color(GOLD.r, GOLD.g, GOLD.b, alpha))
	canvas.draw_circle(
		center - dir * rx * 0.18 - normal * half_w * 0.30,
		maxf(0.9, half_w * 0.23),
		Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, 0.78 * alpha)
	)
