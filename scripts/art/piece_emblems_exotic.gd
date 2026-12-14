extends RefCounted

## 棋子徽记矢量（扩展组）：jade_sword / dragon / monkey / root。
## 由 piece_emblems.gd 的 draw() 分发调用；颜色来自 piece_art 的 palette。



static func draw_jade_sword(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	var tip := center + Vector2(0.0, -r * 0.88)
	var base := center + Vector2(0.0, r * 0.42)
	var blade_w := r * 0.14
	var blade := PackedVector2Array([
		tip,
		Vector2(center.x + blade_w, -r * 0.52),
		Vector2(center.x + blade_w * 0.82, base.y),
		Vector2(center.x, base.y - r * 0.16),
		Vector2(center.x - blade_w * 0.82, base.y),
		Vector2(center.x - blade_w, -r * 0.52),
	])
	canvas.draw_colored_polygon(blade, Color(pal["accent"], 0.95))
	var outline := PackedVector2Array(blade)
	outline.append(blade[0])
	canvas.draw_polyline(outline, Color(pal["ink"], 0.50), maxf(1.0, r * 0.028), true)
	canvas.draw_line(tip + Vector2(0, r * 0.18), base - Vector2(0, r * 0.10),
		Color(pal["gold_light"], 0.85), maxf(1.0, r * 0.028), true)
	canvas.draw_line(
		Vector2(center.x - r * 0.34, base.y),
		Vector2(center.x + r * 0.34, base.y),
		pal["gold"], maxf(1.5, r * 0.11), true
	)
	canvas.draw_circle(Vector2(center.x, base.y), r * 0.08, pal["gold_light"])
	canvas.draw_line(
		Vector2(center.x, base.y + r * 0.05),
		Vector2(center.x, base.y + r * 0.44),
		Color("#4c3b28"), maxf(1.5, r * 0.10), true
	)
	canvas.draw_arc(
		Vector2(center.x, base.y + r * 0.50), r * 0.16,
		0.0, TAU, 28, pal["gold_light"], maxf(1.0, r * 0.035), true
	)
	for side in [-1.0, 1.0]:
		canvas.draw_arc(
			center + Vector2(float(side) * r * 0.55, r * 0.05),
			r * 0.42,
			PI * (1.15 if side > 0 else 1.45),
			PI * (1.55 if side > 0 else 1.85),
			14,
			Color(pal["accent"], 0.45), maxf(1.0, r * 0.045), true
		)


static func draw_dragon(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	var head := center + Vector2(0.0, r * 0.10)
	var skull := PackedVector2Array([
		head + Vector2(-r * 0.78, -r * 0.10),
		head + Vector2(-r * 0.46, -r * 0.40),
		head + Vector2(r * 0.10, -r * 0.48),
		head + Vector2(r * 0.52, -r * 0.20),
		head + Vector2(r * 0.60, r * 0.18),
		head + Vector2(r * 0.22, r * 0.50),
		head + Vector2(-r * 0.26, r * 0.46),
		head + Vector2(-r * 0.62, r * 0.22),
		head + Vector2(-r * 0.84, r * 0.20),
	])
	canvas.draw_colored_polygon(skull, Color(pal["face"].lightened(0.10)))
	var outline := PackedVector2Array(skull)
	outline.append(skull[0])
	canvas.draw_polyline(outline, Color(pal["gold"], 0.62), maxf(1.0, r * 0.035), true)
	var jaw := PackedVector2Array([
		head + Vector2(-r * 0.80, r * 0.22),
		head + Vector2(-r * 0.20, r * 0.30),
		head + Vector2(r * 0.20, r * 0.52),
		head + Vector2(-r * 0.10, r * 0.68),
		head + Vector2(-r * 0.62, r * 0.50),
	])
	canvas.draw_colored_polygon(jaw, Color(pal["ink"], 0.75))
	canvas.draw_arc(head + Vector2(r * 0.10, -r * 0.42), r * 0.42, PI * 1.04, PI * 1.62,
		18, pal["gold"], maxf(1.5, r * 0.075), true)
	canvas.draw_arc(head + Vector2(r * 0.34, -r * 0.30), r * 0.30, PI * 1.10, PI * 1.66,
		16, Color(pal["gold_light"], 0.90), maxf(1.0, r * 0.05), true)
	for i in range(2):
		var wave := PackedVector2Array()
		for step in range(7):
			var t := float(step) / 6.0
			wave.append(head + Vector2(
				-r * (0.70 + t * 0.62),
				r * (0.30 + 0.16 * sin(t * PI * 1.4) + float(i) * 0.20)
			))
		canvas.draw_polyline(wave, Color(pal["gold_light"], 0.55), maxf(1.0, r * 0.03), true)
	canvas.draw_circle(head + Vector2(-r * 0.34, -r * 0.16), r * 0.085, pal["gold_light"])
	canvas.draw_circle(head + Vector2(-r * 0.34, -r * 0.16), r * 0.035, pal["ink"])
	canvas.draw_circle(center + Vector2(r * 0.02, -r * 0.82), r * 0.10, Color(pal["seal"], 0.90))
	canvas.draw_arc(center + Vector2(r * 0.02, -r * 0.82), r * 0.10, 0.0, TAU, 20,
		Color(pal["gold_light"], 0.90), maxf(1.0, r * 0.025), true)
	for i in range(3):
		canvas.draw_arc(
			head + Vector2(r * 0.10 + float(i) * r * 0.13, r * 0.02),
			r * 0.10,
			PI * 1.05, PI * 1.95, 10,
			Color(pal["gold"], 0.45), maxf(1.0, r * 0.022), true
		)


## 猴哥：黑金红配色的猴王面首 + 金箍 + 背后金箍棒。
## 面部按 1.5 倍绘制、金箍棒加长（用户 2026-12-13）；外缘约 1.32r，令牌内框约 1.4r，不越框。
static func draw_monkey(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	var fur := Color(pal["ink"], 0.96)
	var gold: Color = pal["gold"]
	var gold_light: Color = pal["gold_light"]
	var red: Color = pal["seal"]
	var face := Color("#e6c88f")
	var fr := r * 1.5

	# 背后斜插的金箍棒（两端朱红）；比初版更长，端点仍留在内框以内。
	var staff_a := center + Vector2(-fr * 0.72, fr * 0.65)
	var staff_b := center + Vector2(fr * 0.69, -fr * 0.69)
	canvas.draw_line(staff_a, staff_b, Color(gold, 0.55), maxf(1.0, r * 0.09), true)
	canvas.draw_line(staff_a, staff_a.lerp(staff_b, 0.12), red, maxf(1.0, r * 0.09), true)
	canvas.draw_line(staff_b.lerp(staff_a, 0.12), staff_b, red, maxf(1.0, r * 0.09), true)

	# 耳朵。
	for side in [-1.0, 1.0]:
		var ear := center + Vector2(float(side) * fr * 0.62, fr * 0.02)
		canvas.draw_circle(ear, fr * 0.26, fur)
		canvas.draw_arc(ear, fr * 0.26, 0.0, TAU, 20, Color(gold, 0.80), maxf(1.0, fr * 0.035), true)
		canvas.draw_circle(ear, fr * 0.13, Color(red, 0.72))

	# 头与金色轮廓。
	canvas.draw_circle(center, fr * 0.64, fur)
	canvas.draw_arc(center, fr * 0.64, 0.0, TAU, 28, Color(gold, 0.85), maxf(1.0, fr * 0.04), true)

	# 桃心面罩。
	canvas.draw_circle(center + Vector2(-fr * 0.17, -fr * 0.10), fr * 0.32, face)
	canvas.draw_circle(center + Vector2(fr * 0.17, -fr * 0.10), fr * 0.32, face)
	canvas.draw_circle(center + Vector2(0.0, fr * 0.18), fr * 0.29, face)

	# 火眼金睛。
	for side in [-1.0, 1.0]:
		var eye := center + Vector2(float(side) * fr * 0.19, -fr * 0.14)
		canvas.draw_circle(eye, fr * 0.105, Color(red, 0.95))
		canvas.draw_circle(eye, fr * 0.05, Color("#1a120c"))
		canvas.draw_circle(eye + Vector2(-fr * 0.03, -fr * 0.03), fr * 0.022, Color(1, 1, 1, 0.82))

	# 鼻与嘴。
	canvas.draw_circle(center + Vector2(0.0, fr * 0.08), fr * 0.052, Color("#7a3b2a"))
	canvas.draw_arc(
		center + Vector2(0.0, fr * 0.16), fr * 0.15,
		PI * 0.18, PI * 0.82, 12,
		Color("#7a3b2a"), maxf(1.0, fr * 0.03), true
	)

	# 紧箍咒与额前朱珠。
	canvas.draw_arc(center, fr * 0.64, PI * 1.10, PI * 1.90, 20, gold_light, maxf(1.5, fr * 0.07), true)
	var gem := center + Vector2(0.0, -fr * 0.62)
	canvas.draw_circle(gem, fr * 0.10, red)
	canvas.draw_arc(gem, fr * 0.10, 0.0, TAU, 18, Color(gold_light, 0.90), maxf(1.0, fr * 0.025), true)


## 硕根：土黄的粗壮根茎 + 墨色须根（用户 2026-12-12：土黄 + 墨，以后导入正式图片替换）。
static func draw_root(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	var ink := Color(pal["ink"], 0.88)
	var body := Color("#b0833f")
	var body_light := Color("#d9b56b")
	var body_dark := Color("#7a5526")

	# 地表淡墨线。
	canvas.draw_line(
		center + Vector2(-r * 0.95, r * 0.44),
		center + Vector2(r * 0.95, r * 0.44),
		Color(pal["ink"], 0.28), maxf(1.0, r * 0.035), true
	)
	for i in range(4):
		canvas.draw_circle(
			center + Vector2(-r * 0.72 + float(i) * r * 0.48, r * 0.5),
			maxf(0.8, r * 0.022), Color(pal["ink"], 0.35)
		)

	# 须根：从根块四周向外散开的渐细曲线。
	var starts := [
		Vector2(-r * 0.30, r * 0.16),
		Vector2(-r * 0.10, r * 0.28),
		Vector2(r * 0.08, r * 0.29),
		Vector2(r * 0.28, r * 0.18),
		Vector2(r * 0.44, r * 0.00),
	]
	var ends := [
		Vector2(-r * 0.90, r * 0.78),
		Vector2(-r * 0.40, r * 0.92),
		Vector2(r * 0.12, r * 0.94),
		Vector2(r * 0.60, r * 0.86),
		Vector2(r * 0.92, r * 0.50),
	]
	for i in range(starts.size()):
		var start: Vector2 = center + starts[i]
		var end: Vector2 = center + ends[i]
		var bend := 1.0 if i < 3 else -1.0
		var ctrl: Vector2 = (start + end) * 0.5 + Vector2(
			(end - start).y * 0.35 * bend,
			r * 0.10
		)
		var prev := start
		for step in range(1, 9):
			var t := float(step) / 8.0
			var point: Vector2 = start * (1.0 - t) * (1.0 - t) \
				+ ctrl * 2.0 * t * (1.0 - t) \
				+ end * t * t
			canvas.draw_line(
				prev, point, ink,
				maxf(1.0, r * 0.06 * (1.0 - t * 0.7)), true
			)
			if step == 5:
				canvas.draw_line(
					point,
					point + Vector2(bend * r * 0.14, r * 0.10),
					Color(ink, 0.70), maxf(1.0, r * 0.03), true
				)
			prev = point

	# 主根块：上窄下宽的胖根茎。
	var bulb := PackedVector2Array([
		center + Vector2(-r * 0.12, -r * 0.74),
		center + Vector2(-r * 0.46, -r * 0.30),
		center + Vector2(-r * 0.54, r * 0.02),
		center + Vector2(-r * 0.36, r * 0.28),
		center + Vector2(0.0, r * 0.36),
		center + Vector2(r * 0.36, r * 0.28),
		center + Vector2(r * 0.54, r * 0.02),
		center + Vector2(r * 0.46, -r * 0.30),
		center + Vector2(r * 0.12, -r * 0.74),
	])
	canvas.draw_colored_polygon(bulb, body)
	var outline := PackedVector2Array(bulb)
	outline.append(bulb[0])
	canvas.draw_polyline(outline, ink, maxf(1.0, r * 0.035), true)

	# 受光面与内侧纹理。
	canvas.draw_circle(center + Vector2(-r * 0.16, -r * 0.28), r * 0.20, Color(body_light, 0.55))
	for i in range(3):
		canvas.draw_arc(
			center + Vector2(r * 0.06, -r * 0.08 + float(i) * r * 0.16),
			r * (0.30 - float(i) * 0.06),
			PI * 1.15, PI * 1.65, 10,
			Color(ink, 0.45 - float(i) * 0.10), maxf(1.0, r * 0.025), true
		)
	canvas.draw_circle(center + Vector2(r * 0.20, r * 0.10), maxf(0.8, r * 0.035), Color(ink, 0.5))
	canvas.draw_circle(center + Vector2(-r * 0.05, r * 0.20), maxf(0.8, r * 0.028), Color(ink, 0.4))

	# 顶部短茎。
	canvas.draw_line(
		center + Vector2(0.0, -r * 0.72),
		center + Vector2(r * 0.05, -r * 0.98),
		body_dark, maxf(1.0, r * 0.06), true
	)

	# 金色高光弧。
	canvas.draw_arc(
		center, r * 0.95, PI * 1.05, PI * 1.55, 18,
		Color(pal["gold"], 0.40), maxf(1.0, r * 0.035), true
	)
