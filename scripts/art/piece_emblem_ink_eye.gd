extends RefCounted

## 目涅（mu_nie）徽记：墨庭守御之眼（visual.motif = "ink_eye"）。
## 从 piece_emblems.gd 等价抽出（保持主分发文件 ≤300 行）；纯程序矢量，复用 palette。
## 构图：宣纸眼白杏仁形 + 墨青虹膜 + 金线眼睑与上挑眼尾 + 眼下朱砂瞳印与墨波（涅）；
## 只画在 r 约 1.06 倍以内；不旋转、不随 180° 视角翻转（只翻格位）。


static func draw(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	if r < 1.0:
		return
	var e := center + Vector2(0.0, -r * 0.08)
	# 两段眼睑圆弧在左右眼角 (±0.84r, 0) 相交，上睑隆起到 -0.50r、下睑垂到 +0.42r。
	var up_c := e + Vector2(0.0, r * 0.4556)
	var up_r := r * 0.9556
	var up_a0 := -2.644
	var up_a1 := -0.498
	var dn_c := e + Vector2(0.0, -r * 0.630)
	var dn_r := r * 1.050
	var dn_a0 := 0.644
	var dn_a1 := 2.497

	# 淡墨底晕 + 金线外弧。
	canvas.draw_circle(center, r * 1.06, Color(pal["rim"], 0.16))
	canvas.draw_arc(
		center, r * 1.04, PI * 1.06, PI * 1.56, 18,
		Color(pal["gold"], 0.38), maxf(1.0, r * 0.035), true
	)

	# 眼白：上弧 + 下弧围成杏仁形。
	var almond := _arc_points(up_c, up_r, up_a0, up_a1, 18)
	almond.append_array(_arc_points(dn_c, dn_r, dn_a0, dn_a1, 18))
	canvas.draw_colored_polygon(almond, Color(pal["paper"], 0.94))
	# 上睑内侧淡墨压边，让眼白有上暗下亮的体积。
	canvas.draw_arc(
		up_c, up_r - r * 0.055, up_a0 + 0.14, up_a1 - 0.14, 18,
		Color(pal["ink"], 0.14), maxf(1.0, r * 0.06), true
	)

	# 虹膜：墨青外环 + 金环 + 墨瞳 + 纸白高光。
	canvas.draw_circle(e, r * 0.395, Color(pal["rim"], 0.98))
	canvas.draw_circle(e, r * 0.300, Color(pal["accent"], 0.42))
	canvas.draw_arc(
		e, r * 0.40, 0.0, TAU, 32,
		Color(pal["gold"], 0.90), maxf(1.0, r * 0.05), true
	)
	canvas.draw_circle(e, r * 0.200, Color(pal["ink"], 0.96))
	canvas.draw_arc(
		e, r * 0.285, PI * 0.15, PI * 0.85, 12,
		Color(pal["gold_light"], 0.55), maxf(1.0, r * 0.03), true
	)
	canvas.draw_circle(
		e + Vector2(-r * 0.085, -r * 0.090), r * 0.065, Color(pal["paper"], 0.92)
	)

	# 上睑粗墨扫 + 金线；下睑细金线 + 淡墨压线。
	canvas.draw_arc(
		up_c, up_r, up_a0, up_a1, 20,
		Color(pal["ink"], 0.95), maxf(1.5, r * 0.115), true
	)
	canvas.draw_arc(
		up_c, up_r, up_a0 + 0.08, up_a1 - 0.08, 20,
		Color(pal["gold_light"], 0.85), maxf(1.0, r * 0.04), true
	)
	canvas.draw_arc(
		dn_c, dn_r, dn_a0, dn_a1, 18,
		Color(pal["gold"], 0.78), maxf(1.0, r * 0.06), true
	)
	canvas.draw_arc(
		dn_c, dn_r, dn_a0 + 0.20, dn_a1 - 0.20, 16,
		Color(pal["ink"], 0.55), maxf(1.0, r * 0.04), true
	)

	# 两侧上挑眼尾：金线在外、墨线压内。
	for side in [-1.0, 1.0]:
		var corner := e + Vector2(float(side) * r * 0.84, 0.0)
		var tip := corner + Vector2(float(side) * r * 0.17, -r * 0.15)
		canvas.draw_line(corner, tip, Color(pal["gold"], 0.85), maxf(1.0, r * 0.055), true)
		canvas.draw_line(
			corner + Vector2(float(side) * r * 0.04, r * 0.02),
			tip + Vector2(float(side) * r * 0.04, r * 0.02),
			Color(pal["ink"], 0.70), maxf(1.0, r * 0.035), true
		)

	# 眼下墨波（涅）与朱砂瞳印。
	canvas.draw_arc(
		center + Vector2(0.0, r * 0.60), r * 0.42, PI * 0.10, PI * 0.90, 14,
		Color(pal["ink"], 0.55), maxf(1.0, r * 0.06), true
	)
	canvas.draw_arc(
		center + Vector2(0.0, r * 0.60), r * 0.24, PI * 0.16, PI * 0.84, 12,
		Color(pal["gold_light"], 0.55), maxf(1.0, r * 0.04), true
	)
	var bead := center + Vector2(0.0, r * 0.62)
	canvas.draw_circle(bead, r * 0.115, pal["seal"])
	canvas.draw_arc(
		bead, r * 0.115, 0.0, TAU, 20,
		Color(pal["gold_light"], 0.90), maxf(1.0, r * 0.03), true
	)


## 圆弧采样点（a0 → a1），用于拼接闭合的眼形轮廓。
static func _arc_points(
	origin: Vector2,
	radius: float,
	a0: float,
	a1: float,
	steps: int
) -> PackedVector2Array:
	var points := PackedVector2Array()
	var safe := maxi(2, steps)
	for i in range(safe + 1):
		var angle := lerpf(a0, a1, float(i) / float(safe))
		points.append(origin + Vector2(cos(angle), sin(angle)) * radius)
	return points
