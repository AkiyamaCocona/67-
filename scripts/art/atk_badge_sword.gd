extends RefCounted

## 攻击力徽记里的水墨长剑：剑身、勾边、护手、握柄、剑首与飞墨。
## 由 atk_badge.gd 在盾牌之前调用；颜色与盾牌各自独立，只做显示，不参与规则。

const BLADE_PAPER := Color("#efe9d8")
const BLADE_SHADE := Color("#b8b09a")
const INK := Color(0.10, 0.07, 0.02, 0.95)
const INK_WASH := Color(0.07, 0.07, 0.04, 0.24)
const GOLD_LIGHT := Color("#f0d99b")
const GRIP := Color("#6b4a2c")
const SEAL := Color("#a64230")
## 剑身轴线：从左上方插入、右下方穿出（屏幕上从左到右斜下）。
const SWORD_DIR := Vector2(0.7071, 0.7071)


static func draw(canvas: CanvasItem, center: Vector2, radius: float) -> void:
	# 盾牌已放大过一次；剑在盾牌基础上再整体放大 10%。
	radius *= 1.10
	var dir := SWORD_DIR.normalized()
	var perp := Vector2(-dir.y, dir.x)
	var blade_base := center - dir * (radius * 1.28)
	var tip := center + dir * (radius * 1.56)

	# 淡墨晕：比剑身宽一圈，像毛笔落在宣纸上的洇痕。
	var wash := _blade_polygon(
		blade_base - dir * (radius * 0.02),
		tip + dir * (radius * 0.03),
		perp, radius, 1.5
	)
	canvas.draw_colored_polygon(wash, INK_WASH)

	# 剑身：宣纸白，手绘的轻微起伏边缘。
	var blade := _blade_polygon(blade_base, tip, perp, radius, 1.0)
	canvas.draw_colored_polygon(blade, BLADE_PAPER)

	# 下侧淡墨压深 + 上侧飞白高光。
	canvas.draw_colored_polygon(
		_blade_band(blade_base, tip, perp, radius, 1.0, 0.0, 1.0),
		Color(BLADE_SHADE, 0.42)
	)
	canvas.draw_colored_polygon(
		_blade_band(blade_base, tip, perp, radius, -1.0, 0.58, 0.86),
		Color(1.0, 1.0, 1.0, 0.40)
	)

	# 墨线勾边。
	var outline := PackedVector2Array(blade)
	outline.append(blade[0])
	canvas.draw_polyline(
		outline, Color(INK, 0.92), maxf(1.0, radius * 0.05), true
	)

	# 干笔短纹：靠近剑尖的断续墨痕。
	_draw_blade_dry_brush(canvas, blade_base, tip, perp, radius)

	# 护手：两端收尖的叶形墨格，金线提亮。
	var guard_center := center - dir * (radius * 1.34)
	var span := radius * 0.52
	var thick := radius * 0.11
	var guard := PackedVector2Array([
		guard_center - perp * span,
		guard_center - dir * thick - perp * (span * 0.45),
		guard_center - dir * thick + perp * (span * 0.45),
		guard_center + perp * span,
		guard_center + dir * thick + perp * (span * 0.45),
		guard_center + dir * thick - perp * (span * 0.45),
	])
	canvas.draw_colored_polygon(guard, INK)
	var guard_outline := PackedVector2Array(guard)
	guard_outline.append(guard[0])
	canvas.draw_polyline(
		guard_outline, Color(INK, 0.96), maxf(1.0, radius * 0.045), true
	)
	canvas.draw_line(
		guard_center - perp * (span * 0.70),
		guard_center + perp * (span * 0.70),
		Color(GOLD_LIGHT, 0.80), maxf(1.0, radius * 0.030), true
	)

	# 握柄：深墨木柄 + 两道朱砂缠绳。
	# 盾心左上偏移后剑柄更贴近棋子左上角，握柄与剑首各收短一点，保持旧的越界余量。
	var grip_start := guard_center - dir * (radius * 0.10)
	var grip_end := center - dir * (radius * 1.71)
	canvas.draw_line(grip_start, grip_end, INK, maxf(2.0, radius * 0.24), true)
	canvas.draw_line(grip_start, grip_end, GRIP, maxf(1.5, radius * 0.13), true)
	for i in range(2):
		var wrap_at := grip_start.lerp(grip_end, 0.30 + 0.32 * float(i))
		canvas.draw_line(
			wrap_at - perp * (radius * 0.10),
			wrap_at + perp * (radius * 0.10),
			Color(SEAL, 0.92),
			maxf(1.0, radius * 0.045),
			true
		)

	# 剑首：墨色圆钮 + 一点朱砂剑穗。
	var pommel := center - dir * (radius * 1.80)
	canvas.draw_circle(pommel, radius * 0.13, INK)
	canvas.draw_circle(pommel, radius * 0.10, Color("#3a3f34"))
	canvas.draw_circle(
		pommel + Vector2(-radius * 0.025, -radius * 0.025),
		radius * 0.035, Color(BLADE_PAPER, 0.55)
	)
	var tassel := pommel - dir * (radius * 0.12)
	canvas.draw_line(
		pommel, tassel, Color(SEAL, 0.95), maxf(1.0, radius * 0.05), true
	)
	canvas.draw_circle(tassel, radius * 0.035, Color(SEAL, 0.95))

	# 剑旁的几点飞墨，收住水墨气息。
	canvas.draw_circle(
		guard_center + perp * (radius * 0.30) + dir * (radius * 0.16),
		radius * 0.030, Color(INK, 0.40)
	)
	canvas.draw_circle(
		guard_center + perp * (radius * 0.20) - dir * (radius * 0.18),
		radius * 0.020, Color(INK, 0.30)
	)
	# 剑尖穿出盾缘的位置也留两点墨。
	var exit := center + dir * (radius * 1.12)
	canvas.draw_circle(
		exit + perp * (radius * 0.20), radius * 0.022, Color(INK, 0.32)
	)
	canvas.draw_circle(
		exit - perp * (radius * 0.16) + dir * (radius * 0.10),
		radius * 0.016, Color(INK, 0.26)
	)


## 剑身一侧（side=1 为下侧，-1 为上侧）的手绘边缘点；chirp 让边缘像毛笔拖过。
static func _blade_side_points(
	base: Vector2,
	tip: Vector2,
	perp: Vector2,
	radius: float,
	side: float,
	scale: float
) -> PackedVector2Array:
	var points := PackedVector2Array()
	var steps := 5
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var centerline := base.lerp(tip, t)
		centerline += perp * (
			radius * (
				0.022 * sin(t * 6.3 + 0.7)
				+ 0.010 * sin(t * 13.7 + 2.1)
			)
		)
		var width := radius * lerpf(0.19, 0.012, t) * scale
		width *= 1.0 + 0.10 * sin(t * 8.3 + side * 1.1 + 0.5)
		points.append(centerline + perp * (width * side))
	return points


static func _blade_polygon(
	base: Vector2,
	tip: Vector2,
	perp: Vector2,
	radius: float,
	scale: float
) -> PackedVector2Array:
	var right := _blade_side_points(base, tip, perp, radius, 1.0, scale)
	var left := _blade_side_points(base, tip, perp, radius, -1.0, scale)
	var poly := PackedVector2Array()
	for point in right:
		poly.append(point)
	for i in range(left.size() - 1, -1, -1):
		poly.append(left[i])
	return poly


static func _blade_band(
	base: Vector2,
	tip: Vector2,
	perp: Vector2,
	radius: float,
	side: float,
	inner_scale: float,
	outer_scale: float
) -> PackedVector2Array:
	var outer := _blade_side_points(base, tip, perp, radius, side, outer_scale)
	var inner := _blade_side_points(base, tip, perp, radius, side, inner_scale)
	var poly := PackedVector2Array()
	for point in outer:
		poly.append(point)
	for i in range(inner.size() - 1, -1, -1):
		poly.append(inner[i])
	return poly


static func _draw_blade_dry_brush(
	canvas: CanvasItem,
	base: Vector2,
	tip: Vector2,
	perp: Vector2,
	radius: float
) -> void:
	var dry_a0 := base.lerp(tip, 0.86) + perp * (radius * 0.04)
	var dry_a1 := base.lerp(tip, 0.97) + perp * (radius * 0.02)
	canvas.draw_line(
		dry_a0, dry_a1, Color(INK, 0.32), maxf(1.0, radius * 0.025), true
	)
	var dry_b0 := base.lerp(tip, 0.90) - perp * (radius * 0.05)
	var dry_b1 := base.lerp(tip, 0.99) - perp * (radius * 0.03)
	canvas.draw_line(
		dry_b0, dry_b1, Color(INK, 0.22), maxf(1.0, radius * 0.020), true
	)
