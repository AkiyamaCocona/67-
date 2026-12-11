extends RefCounted

## 技能描述框的水墨绘制（纯静态，不持有节点）。
## 宣纸底 + 墨/金双框 + 朱印「述」+ 标题 + 金线 + 描述 + 朝向技能行的墨金小菱形。

const LAYOUT := preload("res://scripts/ui/skill_desc_tooltip_layout.gd")
const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")
const ShopStyle := preload("res://scripts/shop/shop_style.gd")

const GOLD := Color("#b8975d")
const SEAL_RED := Color("#a64230")


static func draw(
	canvas: CanvasItem,
	font: Font,
	rect: Rect2,
	title: String,
	text: String,
	muted: bool,
	side: String,
	tail_y: float,
	reveal: float,
	ui: float
) -> void:
	canvas.draw_style_box(_paper_style(ui), rect)
	_draw_ink_wash(canvas, rect, reveal, ui)

	var pad := LAYOUT.PAD * ui
	var seal_size := 18.0 * ui
	var seal_rect := Rect2(Vector2(pad, pad + 1.0 * ui), Vector2(seal_size, seal_size))
	canvas.draw_rect(seal_rect, SEAL_RED)
	canvas.draw_rect(seal_rect, Color(0.48, 0.16, 0.11, 0.85), false, 1.0)
	var seal_font := maxi(8, int(round(12.0 * ui)))
	var seal_text_w := font.get_string_size(
		"述", HORIZONTAL_ALIGNMENT_LEFT, -1, seal_font
	).x
	canvas.draw_string(
		font,
		Vector2(
			seal_rect.get_center().x - seal_text_w * 0.5,
			seal_rect.get_center().y + float(seal_font) * 0.36
		),
		"述",
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		seal_font,
		Color("#f0e4c8")
	)

	var title_font := LAYOUT.title_font_size(ui)
	var title_x := seal_rect.end.x + 7.0 * ui
	canvas.draw_string(
		font,
		Vector2(title_x, seal_rect.position.y + seal_size * 0.78),
		title if title != "" else "技 能",
		HORIZONTAL_ALIGNMENT_LEFT,
		maxf(1.0, rect.size.x - title_x - pad),
		title_font,
		ShopStyle.ink(0.88)
	)

	var rule_y := seal_rect.end.y + 6.0 * ui
	var rule_w := (rect.size.x - pad * 2.0) * reveal
	if rule_w > 1.0:
		canvas.draw_rect(
			Rect2(Vector2(pad, rule_y), Vector2(rule_w, maxf(1.0, 1.0 * ui))),
			Color(GOLD.r, GOLD.g, GOLD.b, 0.50)
		)

	var text_font := LAYOUT.text_font_size(ui)
	canvas.draw_multiline_string(
		font,
		Vector2(pad, rule_y + 7.0 * ui + float(text_font) * 0.9),
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		maxf(1.0, rect.size.x - pad * 2.0),
		text_font,
		-1,
		ShopStyle.ink(0.46) if muted else ShopStyle.ink(0.86)
	)
	_draw_tail(canvas, rect, side, tail_y, reveal, ui)


static func _draw_ink_wash(canvas: CanvasItem, rect: Rect2, reveal: float, ui: float) -> void:
	var ink := LobbyTheme.INK
	var alpha := 0.055 * reveal
	if alpha <= 0.001:
		return
	# 上沿干笔：长短不一的墨丝，越靠右越淡。
	canvas.draw_rect(
		Rect2(rect.position + Vector2(rect.size.x * 0.40, 0.0),
			Vector2(rect.size.x * 0.46, maxf(1.0, 1.0 * ui))),
		Color(ink.r, ink.g, ink.b, alpha * 1.9)
	)
	canvas.draw_rect(
		Rect2(rect.position + Vector2(rect.size.x * 0.14, 1.7 * ui),
			Vector2(rect.size.x * 0.28, 1.0)),
		Color(ink.r, ink.g, ink.b, alpha)
	)
	# 下沿收笔。
	canvas.draw_rect(
		Rect2(rect.end - Vector2(rect.size.x * 0.28, 1.2 * ui),
			Vector2(rect.size.x * 0.20, 1.0)),
		Color(ink.r, ink.g, ink.b, alpha * 1.3)
	)


static func _draw_tail(
	canvas: CanvasItem,
	rect: Rect2,
	side: String,
	tail_y: float,
	reveal: float,
	ui: float
) -> void:
	if reveal <= 0.01:
		return
	var dir := 1.0 if side == "right" else -1.0
	var x := 0.0 if side == "right" else rect.size.x
	var y := clampf(tail_y, 6.0 * ui, rect.size.y - 6.0 * ui)
	var depth := (3.0 + 2.0 * reveal) * ui
	var half := 4.0 * ui * reveal
	var points := PackedVector2Array([
		Vector2(x, y - half),
		Vector2(x - dir * depth, y),
		Vector2(x, y + half),
	])
	canvas.draw_colored_polygon(points, Color(GOLD.r, GOLD.g, GOLD.b, 0.72 * reveal))


static func _paper_style(ui: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.965, 0.941, 0.867, 0.97)
	style.border_color = Color(0.286, 0.247, 0.176, 0.82)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 2
	style.corner_radius_top_right = 2
	style.corner_radius_bottom_left = 2
	style.corner_radius_bottom_right = 2
	style.shadow_color = Color(0.02, 0.03, 0.02, 0.38)
	style.shadow_size = maxi(2, int(round(8.0 * ui)))
	style.shadow_offset = Vector2(0.0, 3.0 * ui)
	return style
