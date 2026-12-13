extends RefCounted

## 棋子令牌/宽卡的装饰标记：稀有度星点、角饰、召唤失调沙漏、先攻小旗。
## 纯绘制辅助，由 piece_art.gd 调用；不读配置、不碰规则。



static func draw_rarity(canvas: CanvasItem, center: Vector2, scale_ref: float, pal: Dictionary) -> void:
	var rarity := int(pal["rarity"])
	var count := 5
	var pip := maxf(1.2, scale_ref * 0.030)
	var gap := maxf(2.0, scale_ref * 0.055)
	var start_x := center.x - gap * float(count - 1) * 0.5
	for i in range(count):
		var c := Vector2(start_x + gap * float(i), center.y)
		var diamond := PackedVector2Array([
			c + Vector2(0, -pip), c + Vector2(pip, 0),
			c + Vector2(0, pip), c + Vector2(-pip, 0),
		])
		if i < rarity:
			canvas.draw_colored_polygon(diamond, pal["gold_light"])
			var outline := PackedVector2Array(diamond)
			outline.append(diamond[0])
			canvas.draw_polyline(outline, Color(pal["ink"], 0.45), maxf(1.0, pip * 0.30), true)
		else:
			canvas.draw_polyline(
				PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]]),
				Color(pal["gold"], 0.36), maxf(1.0, pip * 0.28), true
			)


static func draw_corner_flourish(canvas: CanvasItem, rect: Rect2, s: float, pal: Dictionary, muted: bool) -> void:
	var alpha := 0.34 if muted else 0.66
	var color := Color(pal["gold"], alpha)
	var length := maxf(2.0, s * 0.16)
	var width := maxf(1.0, s * 0.012)
	var inset := maxf(1.0, s * 0.02)
	var corners := [
		[rect.position + Vector2(inset, inset), Vector2(1, 0), Vector2(0, 1)],
		[rect.position + Vector2(rect.size.x - inset, inset), Vector2(-1, 0), Vector2(0, 1)],
		[rect.end - Vector2(inset, inset), Vector2(-1, 0), Vector2(0, -1)],
		[rect.position + Vector2(inset, rect.size.y - inset), Vector2(1, 0), Vector2(0, -1)],
	]
	for corner in corners:
		var origin: Vector2 = corner[0]
		canvas.draw_line(origin, origin + corner[1] * length, color, width, true)
		canvas.draw_line(origin, origin + corner[2] * length, color, width, true)


static func draw_hourglass(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	canvas.draw_circle(center, r, Color(pal["ink"], 0.86))
	canvas.draw_arc(center, r, 0.0, TAU, 24, Color(pal["gold"], 0.90), maxf(1.0, r * 0.13), true)
	var hw := r * 0.46
	var hh := r * 0.54
	var top := center.y - hh
	var bottom := center.y + hh
	var frame := Color(pal["gold_light"], 0.96)
	canvas.draw_line(Vector2(center.x - hw, top), Vector2(center.x + hw, top), frame, maxf(1.0, r * 0.14), true)
	canvas.draw_line(Vector2(center.x - hw, bottom), Vector2(center.x + hw, bottom), frame, maxf(1.0, r * 0.14), true)
	# 上半只画空沙漏轮廓，下半留沙：避免小尺寸下两枚实心三角糊成一个 X。
	var upper := PackedVector2Array([
		Vector2(center.x - hw * 0.80, top + r * 0.12),
		Vector2(center.x + hw * 0.80, top + r * 0.12),
		Vector2(center.x + r * 0.07, center.y - r * 0.08),
		Vector2(center.x - r * 0.07, center.y - r * 0.08),
	])
	canvas.draw_polyline(
		PackedVector2Array([upper[0], upper[1], upper[2], upper[3], upper[0]]),
		Color(frame, 0.80), maxf(1.0, r * 0.055), true
	)
	var sand := Color(pal["gold_light"], 0.95)
	canvas.draw_colored_polygon(PackedVector2Array([
		Vector2(center.x - r * 0.06, center.y + r * 0.06),
		Vector2(center.x + r * 0.06, center.y + r * 0.06),
		Vector2(center.x + hw * 0.70, bottom - r * 0.12),
		Vector2(center.x - hw * 0.70, bottom - r * 0.12),
	]), sand)
	canvas.draw_line(
		Vector2(center.x, center.y - r * 0.10),
		Vector2(center.x, center.y + r * 0.34),
		Color(pal["gold_light"], 0.75), maxf(1.0, r * 0.045), true
	)


static func draw_first_strike_flag(
	canvas: CanvasItem,
	center: Vector2,
	r: float,
	pal: Dictionary,
	flag_color: Color
) -> void:
	# 墨底圆牌 + 荧光绿旗：与沙漏同尺寸，表示「本回合因先攻可行动」。
	canvas.draw_circle(center, r, Color(pal["ink"], 0.86))
	canvas.draw_arc(center, r, 0.0, TAU, 24, Color(pal["gold"], 0.90), maxf(1.0, r * 0.13), true)
	var pole_x := center.x - r * 0.38
	var top := center.y - r * 0.50
	var bottom := center.y + r * 0.50
	canvas.draw_line(
		Vector2(pole_x, bottom), Vector2(pole_x, top),
		Color(pal["gold_light"], 0.96), maxf(1.0, r * 0.12), true
	)
	var flag := PackedVector2Array([
		Vector2(pole_x, top),
		Vector2(pole_x + r * 0.74, top + r * 0.20),
		Vector2(pole_x, top + r * 0.42),
	])
	canvas.draw_colored_polygon(flag, flag_color)
	canvas.draw_polyline(
		PackedVector2Array([flag[0], flag[1], flag[2]]),
		Color(pal["ink"], 0.38), maxf(1.0, r * 0.06), true
	)
