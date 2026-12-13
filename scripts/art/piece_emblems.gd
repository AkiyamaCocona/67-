extends RefCounted

## 棋子徽记矢量（基础组）：blade / orb / brush。
## jade_sword / dragon / monkey / root 在 piece_emblems_exotic.gd。
## 只被 piece_art.gd 调用来画中央图案；颜色由 piece_art 的 palette 提供。

const EXOTIC := preload("res://scripts/art/piece_emblems_exotic.gd")


## 数据里的 visual.motif；缺省按主题兜底。
static func motif_for(piece: Dictionary) -> String:
	var motif := str(piece.get("visual", {}).get("motif", ""))
	if motif != "":
		return motif
	var theme := str(piece.get("visual", {}).get("theme", "ink"))
	if theme == "jade":
		return "orb"
	return "blade"


static func draw(
	canvas: CanvasItem,
	center: Vector2,
	r: float,
	motif: String,
	pal: Dictionary
) -> void:
	if r < 1.0:
		return
	match motif:
		"orb":
			_draw_orb(canvas, center, r, pal)
		"brush":
			_draw_brush(canvas, center, r, pal)
		"jade_sword":
			EXOTIC.draw_jade_sword(canvas, center, r, pal)
		"dragon":
			EXOTIC.draw_dragon(canvas, center, r, pal)
		"monkey":
			EXOTIC.draw_monkey(canvas, center, r, pal)
		"root":
			EXOTIC.draw_root(canvas, center, r, pal)
		_:
			_draw_blade(canvas, center, r, pal)


static func _draw_blade(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	var steel := Color(pal["accent"], 0.95)
	var edge := Color(pal["gold_light"], 0.95)
	var base := center + Vector2(-r * 0.05, r * 0.72)
	var tip := center + Vector2(r * 0.62, -r * 0.78)
	var dir := (tip - base).normalized()
	var normal := Vector2(-dir.y, dir.x)
	var blade := PackedVector2Array([
		base + normal * r * 0.10,
		base + dir * r * 0.30 + normal * r * 0.17,
		tip + normal * r * 0.05,
		tip - normal * r * 0.05,
		base - normal * r * 0.06,
	])
	canvas.draw_colored_polygon(blade, steel)
	var outline := PackedVector2Array(blade)
	outline.append(blade[0])
	canvas.draw_polyline(outline, Color(pal["ink"], 0.55), maxf(1.0, r * 0.035), true)
	canvas.draw_line(
		base + dir * r * 0.18 + normal * r * 0.02,
		tip - dir * r * 0.10,
		edge, maxf(1.0, r * 0.045), true
	)
	var guard_center := base + dir * r * 0.10
	canvas.draw_line(
		guard_center - normal * r * 0.30,
		guard_center + normal * r * 0.30,
		pal["gold"], maxf(1.5, r * 0.10), true
	)
	canvas.draw_line(
		guard_center - dir * r * 0.02,
		guard_center - dir * r * 0.46,
		Color("#5a4630"), maxf(1.5, r * 0.10), true
	)
	canvas.draw_circle(guard_center - dir * r * 0.50, r * 0.075, pal["gold"])
	for i in range(2):
		canvas.draw_arc(
			center + Vector2(-r * 0.55, r * 0.15 + float(i) * r * 0.22),
			r * (0.55 + float(i) * 0.16),
			PI * 1.55, PI * 1.98,
			14,
			Color(pal["rim"], 0.35 - float(i) * 0.10),
			maxf(1.0, r * 0.05), true
		)


static func _draw_orb(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	var glow := Color(pal["accent"], 0.16)
	canvas.draw_circle(center, r * 1.12, glow)
	canvas.draw_circle(center, r * 0.94, Color(pal["accent"], 0.10))
	canvas.draw_arc(center, r * 1.02, 0.0, TAU, 48, Color(pal["gold"], 0.75), maxf(1.0, r * 0.035), true)
	canvas.draw_arc(
		center, r * 0.78, PI * 0.10, PI * 0.92,
		20, Color(pal["gold_light"], 0.55), maxf(1.0, r * 0.028), true
	)
	canvas.draw_circle(center, r * 0.56, pal["accent"])
	canvas.draw_circle(center + Vector2(r * 0.10, -r * 0.10), r * 0.42, pal["face"].lightened(0.18))
	canvas.draw_circle(center + Vector2(-r * 0.18, -r * 0.20), r * 0.10, Color(1, 1, 1, 0.72))
	for i in range(4):
		var angle := TAU * float(i) / 4.0 + PI * 0.25
		var dir := Vector2(cos(angle), sin(angle))
		canvas.draw_line(
			center + dir * r * 0.70,
			center + dir * r * 0.92,
			Color(pal["gold"], 0.80), maxf(1.0, r * 0.035), true
		)
		canvas.draw_circle(center + dir * r * 0.98, r * 0.055, pal["gold_light"])


static func _draw_brush(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	var tip := center + Vector2(r * 0.72, -r * 0.68)
	var tail := center + Vector2(-r * 0.58, r * 0.62)
	var dir := (tail - tip).normalized()
	var normal := Vector2(-dir.y, dir.x)
	var shaft := PackedVector2Array([
		tip + normal * r * 0.075,
		tail + normal * r * 0.095,
		tail - normal * r * 0.095,
		tip - normal * r * 0.075,
	])
	canvas.draw_colored_polygon(shaft, Color("#d9c49a"))
	var shaft_outline := PackedVector2Array(shaft)
	shaft_outline.append(shaft[0])
	canvas.draw_polyline(shaft_outline, Color(pal["ink"], 0.45), maxf(1.0, r * 0.028), true)
	canvas.draw_line(
		tail + normal * r * 0.12,
		tail - normal * r * 0.12,
		pal["gold"], maxf(1.5, r * 0.09), true
	)
	var brush_base := tip + dir * r * 0.10
	var bristles := PackedVector2Array([
		brush_base + normal * r * 0.12,
		brush_base + dir * r * 0.52 + normal * r * 0.03,
		brush_base - normal * r * 0.12,
	])
	canvas.draw_colored_polygon(bristles, pal["ink"])
	canvas.draw_circle(brush_base + dir * r * 0.50, r * 0.075, Color(pal["ink"], 0.92))
	var drop := center + Vector2(r * 0.42, r * 0.55)
	canvas.draw_circle(drop, r * 0.10, Color(pal["rim"], 0.55))
	canvas.draw_circle(drop + Vector2(r * 0.16, r * 0.10), r * 0.045, Color(pal["rim"], 0.35))
	canvas.draw_arc(
		center, r * 0.95, PI * 1.02, PI * 1.52, 18,
		Color(pal["gold"], 0.40), maxf(1.0, r * 0.035), true
	)
