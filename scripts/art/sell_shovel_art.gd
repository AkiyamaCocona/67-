extends RefCounted

## 出售铲子的矢量绘制：铲子本体、拖动准星、可出售环、朱砂爆闪。
## 纯绘制，不读状态、不碰输入/规则。

const SEAL := Color("#a64230")
const STEEL := Color("#b7c0bb")
const WOOD := Color("#8a5a36")


static func draw_shovel(
	canvas: CanvasItem,
	center: Vector2,
	s: float,
	alpha: float,
	disabled: bool
) -> void:
	if s <= 2.0:
		return
	var a := clampf(alpha, 0.0, 1.0)
	var wood := Color(WOOD.r, WOOD.g, WOOD.b, a)
	var wood_dark := Color(0.35, 0.21, 0.12, a)
	var steel := Color(STEEL.r, STEEL.g, STEEL.b, a)
	var steel_light := Color(0.86, 0.89, 0.85, a)
	var ink := Color(0.14, 0.16, 0.14, a)
	var seal := Color(SEAL.r, SEAL.g, SEAL.b, a)
	if disabled:
		wood = Color(0.40, 0.39, 0.35, a * 0.72)
		wood_dark = Color(0.30, 0.29, 0.26, a * 0.72)
		steel = Color(0.58, 0.60, 0.56, a * 0.72)
		steel_light = Color(0.68, 0.70, 0.66, a * 0.72)
		ink = Color(0.25, 0.26, 0.23, a * 0.62)
		seal = Color(0.48, 0.30, 0.25, a * 0.55)

	canvas.draw_set_transform(center, -0.42, Vector2.ONE)

	# 木柄 + 顶端横握
	canvas.draw_line(
		Vector2(0.0, -0.36 * s),
		Vector2(0.0, 0.04 * s),
		wood,
		maxf(2.0, s * 0.085),
		true
	)
	canvas.draw_line(
		Vector2(-0.095 * s, -0.37 * s),
		Vector2(0.095 * s, -0.37 * s),
		wood_dark,
		maxf(2.0, s * 0.055),
		true
	)

	# 铲头
	var blade := PackedVector2Array([
		Vector2(-0.18 * s, 0.00 * s),
		Vector2(0.18 * s, 0.00 * s),
		Vector2(0.25 * s, 0.19 * s),
		Vector2(0.12 * s, 0.37 * s),
		Vector2(0.0, 0.43 * s),
		Vector2(-0.12 * s, 0.37 * s),
		Vector2(-0.25 * s, 0.19 * s),
	])
	canvas.draw_colored_polygon(blade, steel)
	var outline := blade.duplicate()
	outline.append(blade[0])
	canvas.draw_polyline(outline, ink, maxf(1.0, s * 0.028), true)
	canvas.draw_line(
		Vector2(0.0, 0.03 * s),
		Vector2(0.0, 0.33 * s),
		Color(steel_light.r, steel_light.g, steel_light.b, a * 0.70),
		maxf(1.0, s * 0.020),
		true
	)
	canvas.draw_line(
		Vector2(0.04 * s, 0.04 * s),
		Vector2(0.10 * s, 0.27 * s),
		Color(ink.r, ink.g, ink.b, a * 0.26),
		maxf(1.0, s * 0.016),
		true
	)

	# 朱印小方块
	var seal_center := Vector2(-0.17 * s, -0.17 * s)
	var half := s * 0.085
	var seal_pts := PackedVector2Array([
		seal_center + Vector2(-half, -half),
		seal_center + Vector2(half, -half),
		seal_center + Vector2(half, half),
		seal_center + Vector2(-half, half),
	])
	canvas.draw_colored_polygon(seal_pts, seal)
	var inner := half * 0.52
	var inner_pts := PackedVector2Array([
		seal_center + Vector2(-inner, -inner),
		seal_center + Vector2(inner, -inner),
		seal_center + Vector2(inner, inner),
		seal_center + Vector2(-inner, inner),
	])
	canvas.draw_colored_polygon(inner_pts, Color(0.96, 0.89, 0.76, a * 0.92))

	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func draw_sellable_rings(canvas: CanvasItem, targets: Array) -> void:
	for item in targets:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var center: Vector2 = item.get("center", Vector2.ZERO)
		var radius := float(item.get("radius", 0.0))
		if radius <= 0.0:
			continue
		canvas.draw_arc(
			center, radius, 0.0, TAU, 40, Color(0.72, 0.23, 0.16, 0.30), 1.4, true
		)


static func draw_target(canvas: CanvasItem, target: Dictionary) -> void:
	if target.is_empty():
		return
	var center: Vector2 = target.get("center", Vector2.ZERO)
	var radius := maxf(8.0, float(target.get("radius", 0.0)))
	var valid := bool(target.get("valid", false))
	var color := Color(0.79, 0.25, 0.16, 0.95) if valid \
		else Color(0.55, 0.33, 0.27, 0.72)
	canvas.draw_arc(center, radius, 0.0, TAU, 48, color, 2.4, true)
	canvas.draw_arc(center, radius + 4.0, 0.0, TAU, 48, Color(color, 0.32), 1.2, true)
	if valid:
		for i in 4:
			var angle := TAU * float(i) / 4.0 + PI * 0.25
			var dir := Vector2(cos(angle), sin(angle))
			canvas.draw_line(
				center + dir * (radius + 3.0),
				center + dir * (radius + 9.0),
				color,
				2.0,
				true
			)
	else:
		var cross := radius * 0.42
		canvas.draw_line(
			center + Vector2(-cross, -cross),
			center + Vector2(cross, cross),
			color,
			1.8,
			true
		)
		canvas.draw_line(
			center + Vector2(-cross, cross),
			center + Vector2(cross, -cross),
			color,
			1.8,
			true
		)


static func draw_ghost_shadow(canvas: CanvasItem, center: Vector2, s: float) -> void:
	canvas.draw_set_transform(center + Vector2(0.0, s * 0.42), 0.0, Vector2(1.0, 0.32))
	canvas.draw_circle(Vector2.ZERO, s * 0.36, Color(0.02, 0.03, 0.02, 0.20))
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func draw_bursts(canvas: CanvasItem, bursts: Array) -> void:
	for burst in bursts:
		var center: Vector2 = burst.get("center", Vector2.ZERO)
		var radius := float(burst.get("radius", 10.0))
		var t := clampf(float(burst.get("time", 0.0)) / 0.55, 0.0, 1.0)
		var eased := 1.0 - pow(1.0 - t, 3.0)
		var ring_radius := radius * (0.85 + 0.95 * eased)
		var alpha := (1.0 - t) * 0.82
		canvas.draw_arc(
			center,
			ring_radius,
			0.0,
			TAU,
			40,
			Color(0.74, 0.20, 0.13, alpha),
			maxf(1.0, 3.0 * (1.0 - t)),
			true
		)
		for i in 8:
			var angle := TAU * float(i) / 8.0 + 0.35
			var dir := Vector2(cos(angle), sin(angle))
			canvas.draw_line(
				center + dir * ring_radius * 0.55,
				center + dir * ring_radius * 1.08,
				Color(0.74, 0.20, 0.13, alpha * 0.88),
				maxf(1.0, 2.2 * (1.0 - t)),
				true
			)
