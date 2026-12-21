extends RefCounted

## 棋子介绍框的纸面/边框/小装饰绘制（纯静态）。
## 宣纸底、墨金双框、大图座位、朱印、稀有度菱形、分隔线、朝向棋子的小菱形。

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")
const STAR_BADGE := preload("res://scripts/art/piece_star_badge.gd")

const GOLD := Color("#b8975d")
const SEAL_RED := Color("#a64230")


static func paper(s: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.965, 0.941, 0.867, 0.985)
	style.border_color = Color(0.286, 0.247, 0.176, 0.86)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 3
	style.corner_radius_top_right = 3
	style.corner_radius_bottom_left = 3
	style.corner_radius_bottom_right = 3
	style.shadow_color = Color(0.02, 0.03, 0.02, 0.40)
	style.shadow_size = maxi(2, int(round(10.0 * s)))
	style.shadow_offset = Vector2(0.0, 4.0 * s)
	return style


static func chip_style(s: float, gold: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	var tint := GOLD if gold else LobbyTheme.INK
	style.bg_color = Color(tint.r, tint.g, tint.b, 0.055 if not gold else 0.085)
	style.border_color = Color(tint.r, tint.g, tint.b, 0.26 if not gold else 0.40)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 2
	style.corner_radius_top_right = 2
	style.corner_radius_bottom_left = 2
	style.corner_radius_bottom_right = 2
	style.content_margin_left = 0.0
	style.content_margin_right = 0.0
	style.anti_aliasing = true
	return style


## 大图座位：淡墨圆 wash + 一圈金线，棋子放大视图叠在上面。
static func seat_preview(canvas: CanvasItem, preview: Rect2, s: float) -> void:
	var center := preview.get_center()
	var radius := preview.size.x * 0.56
	canvas.draw_circle(
		center, radius,
		Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.045)
	)
	canvas.draw_arc(
		center, radius, PI * 1.05, PI * 1.95, 32,
		Color(GOLD.r, GOLD.g, GOLD.b, 0.22), maxf(1.0, 1.0 * s), true
	)


static func draw_seal(
	canvas: CanvasItem,
	font: Font,
	rect: Rect2,
	text: String,
	s: float
) -> void:
	canvas.draw_rect(rect, SEAL_RED)
	canvas.draw_rect(rect, Color(0.48, 0.16, 0.11, 0.85), false, maxf(1.0, 1.0 * s))
	var font_size := maxi(8, int(round(12.0 * s)))
	var text_w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	canvas.draw_string(
		font,
		Vector2(
			rect.get_center().x - text_w * 0.5,
			rect.get_center().y + (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
		),
		text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color("#f0e4c8")
	)


## 五枚菱形稀有度点；英雄改盖一枚「英」字小朱印。
static func draw_rarity(
	canvas: CanvasItem,
	font: Font,
	center: Vector2,
	rarity: int,
	is_hero: bool,
	s: float
) -> void:
	if is_hero:
		var seal_size := Vector2(17.0, 17.0) * s
		var seal_rect := Rect2(center - seal_size * 0.5, seal_size)
		canvas.draw_rect(seal_rect, SEAL_RED)
		canvas.draw_rect(
			seal_rect, Color(0.48, 0.16, 0.11, 0.85), false, maxf(1.0, 1.0 * s)
		)
		var glyph_size := maxi(8, int(round(10.0 * s)))
		var glyph_w := font.get_string_size("英", HORIZONTAL_ALIGNMENT_LEFT, -1, glyph_size).x
		canvas.draw_string(
			font,
			Vector2(
				center.x - glyph_w * 0.5,
				center.y + (font.get_ascent(glyph_size) - font.get_descent(glyph_size)) * 0.5
			),
			"英", HORIZONTAL_ALIGNMENT_LEFT, -1, glyph_size, Color("#f0e4c8")
		)
		return
	var pip := 3.4 * s
	var gap := 8.4 * s
	var start_x := center.x - gap * 2.0
	for i in range(5):
		var c := Vector2(start_x + gap * float(i), center.y)
		var diamond := PackedVector2Array([
			c + Vector2(0, -pip), c + Vector2(pip, 0),
			c + Vector2(0, pip), c + Vector2(-pip, 0),
		])
		if i < rarity:
			canvas.draw_colored_polygon(diamond, Color(GOLD, 0.95))
			var outline := PackedVector2Array(diamond)
			outline.append(diamond[0])
			canvas.draw_polyline(
				outline, Color(LobbyTheme.INK, 0.40), maxf(1.0, pip * 0.30), true
			)
		else:
			canvas.draw_polyline(
				PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]]),
				Color(GOLD, 0.32), maxf(1.0, pip * 0.26), true
			)


## 稀有度行下方的三合一星级：小金星沿姓名列排开，完全在立绘舞台右侧之外，
## 因此不会被普通棋子的 full.png 大图盖住。复用令牌星级徽记的五角星顶点几何，
## 但画在宣纸底上（淡墨投影 + 金实心 + 墨描边），不加令牌那种深色底板。
static func draw_header_stars(
	canvas: CanvasItem,
	first_center: Vector2,
	count: int,
	radius: float,
	gap: float,
	s: float
) -> void:
	var n := clampi(count, 1, 3)
	for i in n:
		var c := Vector2(first_center.x + gap * float(i), first_center.y)
		var points := STAR_BADGE.star_polygon(c, radius)
		var shadow := PackedVector2Array()
		for p in points:
			shadow.append(p + Vector2(0.0, radius * 0.18))
		canvas.draw_colored_polygon(shadow, Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.32))
		canvas.draw_colored_polygon(points, Color(GOLD.r, GOLD.g, GOLD.b, 0.98))
		var outline := PackedVector2Array(points)
		outline.append(points[0])
		canvas.draw_polyline(
			outline,
			Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.72),
			maxf(1.0, radius * 0.28),
			true
		)


static func rule(
	canvas: CanvasItem,
	origin: Vector2,
	width: float,
	s: float,
	reveal: float
) -> void:
	var w := width * reveal
	if w <= 1.0:
		return
	canvas.draw_rect(
		Rect2(origin, Vector2(w, maxf(1.0, 1.0 * s))),
		Color(GOLD.r, GOLD.g, GOLD.b, 0.34)
	)
	canvas.draw_rect(
		Rect2(origin + Vector2(0.0, 1.0 * s), Vector2(w * 0.42, maxf(1.0, 0.6 * s))),
		Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.10)
	)


## 朝向棋子一侧的小菱形（与技能描述框同一套语言）。
static func draw_tail(
	canvas: CanvasItem,
	rect: Rect2,
	side: String,
	tail_y: float,
	reveal: float,
	s: float
) -> void:
	if reveal <= 0.01:
		return
	var dir := 1.0 if side == "right" else -1.0
	var x := 0.0 if side == "right" else rect.size.x
	var y := clampf(tail_y, 6.0 * s, rect.size.y - 6.0 * s)
	var depth := (3.0 + 2.0 * reveal) * s
	var half := 4.2 * s * reveal
	canvas.draw_colored_polygon(
		PackedVector2Array([
			Vector2(x, y - half),
			Vector2(x - dir * depth, y),
			Vector2(x, y + half),
		]),
		Color(GOLD.r, GOLD.g, GOLD.b, 0.72 * reveal)
	)


## 纸面淡淡的干笔横丝：上沿长、下沿收。
static func wash(canvas: CanvasItem, rect: Rect2, reveal: float, s: float) -> void:
	var ink := LobbyTheme.INK
	var alpha := 0.05 * reveal
	if alpha <= 0.001:
		return
	canvas.draw_rect(
		Rect2(
			rect.position + Vector2(rect.size.x * 0.42, 2.0 * s),
			Vector2(rect.size.x * 0.44, maxf(1.0, 1.0 * s))
		),
		Color(ink.r, ink.g, ink.b, alpha * 1.9)
	)
	canvas.draw_rect(
		Rect2(
			rect.position + Vector2(rect.size.x * 0.16, 3.8 * s),
			Vector2(rect.size.x * 0.26, maxf(1.0, 0.7 * s))
		),
		Color(ink.r, ink.g, ink.b, alpha)
	)
	canvas.draw_rect(
		Rect2(
			rect.end - Vector2(rect.size.x * 0.30, 2.2 * s),
			Vector2(rect.size.x * 0.22, maxf(1.0, 0.8 * s))
		),
		Color(ink.r, ink.g, ink.b, alpha * 1.25)
	)
