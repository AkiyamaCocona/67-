extends RefCounted

## 通用「冻结」常驻视觉（Q13 B，纯程序绘制、无外部美术 / 无新 shader）：
## 冰蓝霜框 + 小「冻」印，独立角标/独立绘制，不改 scripts/art/keyword_stamps.gd 的 8 项唯一单字映射；
## 与定身术赭金黄框 / 巨「定」动画并存、互不覆盖（令牌霜框内收，英雄冰环在外圈）。
## 180° 只翻格位，霜框与「冻」字正立不旋转。

const Stamps := preload("res://scripts/art/keyword_stamps.gd")

const FROST := Color("#8ecfe4")
const FROST_LIGHT := Color("#d8f2f8")
const FROST_DEEP := Color("#28586b")
const SEAL_BG := Color("#2b5f74")
const SEAL_TEXT := Color("#f2fafc")

static func draw_token_frost(
	canvas: CanvasItem, size: Vector2, font: Font, turns := 0
) -> void:
	var s := minf(size.x, size.y)
	if s < 8.0:
		return
	var pad := s * 0.045
	var rect := Rect2(pad, pad, s - pad * 2.0, s - pad * 2.0)
	_draw_frost_frame(canvas, rect, s)
	_draw_crystals(canvas, rect, s)
	_draw_seal(canvas, Vector2(size.x * 0.50, size.y * 0.47), s * 0.078, font, "冻")


static func draw_hero_frost(
	canvas: CanvasItem, size: Vector2, font: Font, turns := 0
) -> void:
	var s := minf(size.x, size.y)
	if s < 8.0:
		return
	var center := size * 0.5
	var radius := s * 0.36
	canvas.draw_arc(center, radius, 0.0, TAU, 40,
		Color(FROST.r, FROST.g, FROST.b, 0.86), maxf(1.6, s * 0.040), true)
	canvas.draw_arc(center, radius * 1.10, 0.0, TAU, 40,
		Color(FROST_LIGHT.r, FROST_LIGHT.g, FROST_LIGHT.b, 0.40), maxf(1.0, s * 0.020), true)
	for i in 6:
		var angle := TAU * float(i) / 6.0 - PI * 0.5
		var dir := Vector2(cos(angle), sin(angle))
		draw_spike(canvas, center + dir * radius, dir, s * 0.075, s * 0.026)
	_draw_seal(canvas, Vector2(size.x * 0.50, size.y * 0.68), s * 0.072, font, "冻")


static func _draw_frost_frame(canvas: CanvasItem, rect: Rect2, s: float) -> void:
	canvas.draw_rect(rect.grow(s * 0.012), Color(FROST_LIGHT.r, FROST_LIGHT.g, FROST_LIGHT.b, 0.12))
	var w := maxf(1.2, s * 0.032)
	canvas.draw_rect(rect, Color(FROST.r, FROST.g, FROST.b, 0.82), false, w)
	canvas.draw_rect(rect.grow(-w * 1.3), Color(FROST_LIGHT.r, FROST_LIGHT.g, FROST_LIGHT.b, 0.42), false, maxf(1.0, w * 0.5))


static func _draw_crystals(canvas: CanvasItem, rect: Rect2, s: float) -> void:
	for raw in [rect.position, Vector2(rect.end.x, rect.position.y),
			Vector2(rect.position.x, rect.end.y), rect.end]:
		var corner: Vector2 = raw
		var dir: Vector2 = (rect.get_center() - corner).normalized()
		draw_spike(canvas, corner, dir, s * 0.10, s * 0.032)


static func draw_spike(canvas: CanvasItem, origin: Vector2, dir: Vector2, len: float, w: float) -> void:
	var normal := Vector2(-dir.y, dir.x)
	var mid := origin + dir * len * 0.42
	var pts := PackedVector2Array([
		origin - normal * w * 0.5,
		mid - normal * w,
		origin + dir * len,
		mid + normal * w,
		origin + normal * w * 0.5,
	])
	canvas.draw_colored_polygon(pts, Color(FROST_LIGHT.r, FROST_LIGHT.g, FROST_LIGHT.b, 0.72))
	canvas.draw_polyline(PackedVector2Array([
		pts[0], pts[1], pts[2], pts[3], pts[4],
	]), Color(FROST_DEEP.r, FROST_DEEP.g, FROST_DEEP.b, 0.52), maxf(1.0, w * 0.28), true)


static func _draw_seal(canvas: CanvasItem, center: Vector2, radius: float, font: Font, glyph: String) -> void:
	if radius < 4.0:
		return
	var box := Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)
	canvas.draw_rect(box, Color(SEAL_BG.r, SEAL_BG.g, SEAL_BG.b, 0.92))
	canvas.draw_rect(box.grow(-radius * 0.12),
		Color(FROST_LIGHT.r, FROST_LIGHT.g, FROST_LIGHT.b, 0.72), false, maxf(1.0, radius * 0.12))
	if font == null:
		return
	var fs := maxi(8, int(round(radius * 1.10)))
	var sz := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var baseline := center + Vector2(-sz.x * 0.5, (font.get_ascent(fs) - font.get_descent(fs)) * 0.5)
	canvas.draw_string(font, baseline, glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
		Color(SEAL_TEXT.r, SEAL_TEXT.g, SEAL_TEXT.b, 0.98))
