extends RefCounted

## 棋子介绍框的内容绘制（纯静态，不持有节点）。
## 名称/阵营、属性笺、技能与加成文字；纸面与边框装饰在 piece_info_decor.gd。
## 大图本身由 PieceInfoPanel 里的放大棋子视图绘制。

const LAYOUT := preload("res://scripts/ui/piece_info_layout.gd")
const DECOR := preload("res://scripts/ui/piece_info_decor.gd")
const ShopStyle := preload("res://scripts/shop/shop_style.gd")


static func draw(
	canvas: CanvasItem,
	font: Font,
	layout: Dictionary,
	info: Dictionary,
	reveal: float
) -> void:
	var s := float(layout.get("scale", 1.0))
	var rect := Rect2(Vector2.ZERO, layout["box"])
	canvas.draw_style_box(DECOR.paper(s), rect)
	DECOR.wash(canvas, rect, reveal, s)
	canvas.draw_rect(
		rect.grow(-3.5 * s),
		Color(DECOR.GOLD.r, DECOR.GOLD.g, DECOR.GOLD.b, 0.30 * reveal),
		false,
		maxf(1.0, 1.0 * s)
	)
	DECOR.seat_preview(canvas, layout["preview"], s)
	DECOR.draw_seal(canvas, font, layout["seal"], "鉴", s)
	var is_hero := bool(info.get("is_hero", false))
	if not is_hero:
		canvas.draw_string(
			font, layout["rarity_label_pos"], LAYOUT.RARITY_LABEL,
			HORIZONTAL_ALIGNMENT_LEFT, -1, LAYOUT.meta_font_size(s),
			ShopStyle.ink(0.45)
		)
	DECOR.draw_rarity(
		canvas, font, layout["rarity_center"],
		int(info.get("rarity", 0)), is_hero, s
	)
	# 星级行：左侧「星级」标签与「稀有度」标签同字号墨色，星星排在其右侧、
	# 与稀有度菱形列对齐；整行在稀有度行下方、立绘舞台右侧之外（不被大图遮挡）。
	canvas.draw_string(
		font, layout["star_label_pos"], LAYOUT.STAR_LABEL,
		HORIZONTAL_ALIGNMENT_LEFT, -1, LAYOUT.meta_font_size(s),
		ShopStyle.ink(0.45)
	)
	DECOR.draw_header_stars(
		canvas,
		layout["star_pos"], int(layout["star_count"]),
		float(layout["star_radius"]), float(layout["star_gap"]), s
	)

	# 名字按布局算出的字号与可用宽度绘制，绝不压到右上角「鉴」朱印。
	var name_size := int(layout["name_size"])
	canvas.draw_string(
		font, layout["name_pos"], str(info.get("name", "")),
		HORIZONTAL_ALIGNMENT_LEFT, float(layout["name_max_w"]),
		name_size, ShopStyle.ink(0.92)
	)
	var meta_size := LAYOUT.meta_font_size(s)
	canvas.draw_string(
		font, layout["meta_pos"], str(info.get("meta", "")),
		HORIZONTAL_ALIGNMENT_LEFT, -1, meta_size, ShopStyle.ink(0.50)
	)

	var pad := float(layout["pad"])
	var line_w := rect.size.x - pad * 2.0
	DECOR.rule(canvas, Vector2(pad, layout["divider"]), line_w, s, reveal)

	if bool(layout.get("has_transform", false)):
		var body_t := LAYOUT.body_font_size(s)
		canvas.draw_multiline_string(
			font,
			Vector2(pad, float(layout["transform_pos"].y) + font.get_ascent(body_t)),
			str(layout.get("transform_text", "")),
			HORIZONTAL_ALIGNMENT_LEFT, float(layout["inner_w"]), body_t, -1,
			Color(DECOR.SEAL_RED.darkened(0.08), 0.92)
		)

	if bool(layout.get("has_shield", false)):
		var shield_body := LAYOUT.body_font_size(s)
		canvas.draw_multiline_string(
			font,
			Vector2(pad, float(layout["shield_pos"].y) + font.get_ascent(shield_body)),
			str(layout.get("shield_text", "")),
			HORIZONTAL_ALIGNMENT_LEFT, float(layout["inner_w"]), shield_body, -1,
			Color(DECOR.GOLD.darkened(0.34), 0.96)
		)

	if bool(layout.get("has_passive", false)):
		var passive_body := LAYOUT.body_font_size(s)
		canvas.draw_multiline_string(
			font,
			Vector2(pad, float(layout["passive_pos"].y) + font.get_ascent(passive_body)),
			str(layout.get("passive_text", "")),
			HORIZONTAL_ALIGNMENT_LEFT, float(layout["inner_w"]), passive_body, -1,
			Color(DECOR.GOLD.darkened(0.22), 0.96)
		)

	for chip in layout["chips"]:
		_draw_chip(canvas, font, chip, s)

	DECOR.rule(canvas, Vector2(pad, layout["skill_divider"]), line_w, s, reveal)
	_section_title(
		canvas, font, layout["skill_title_pos"], "技 能",
		str(info.get("skill_title", "")), s
	)
	var body := LAYOUT.body_font_size(s)
	canvas.draw_multiline_string(
		font,
		Vector2(pad, float(layout["desc_pos"].y) + font.get_ascent(body)),
		str(info.get("skill_desc", "暂无")),
		HORIZONTAL_ALIGNMENT_LEFT, float(layout["inner_w"]), body, -1,
		ShopStyle.ink(0.80)
	)

	if bool(layout.get("has_traits", false)):
		DECOR.rule(canvas, Vector2(pad, layout["trait_divider"]), line_w, s, reveal)
		_section_title(canvas, font, layout["trait_title_pos"], "词 条", "", s)
		var trait_font := LAYOUT.trait_font_size(s)
		canvas.draw_multiline_string(
			font,
			Vector2(pad, float(layout["trait_pos"].y) + font.get_ascent(trait_font)),
			str(layout.get("trait_text", "")),
			HORIZONTAL_ALIGNMENT_LEFT, float(layout["inner_w"]), trait_font, -1,
			ShopStyle.ink(0.90)
		)

	if bool(layout.get("has_bonus", false)):
		DECOR.rule(canvas, Vector2(pad, layout["bonus_divider"]), line_w, s, reveal)
		_section_title(canvas, font, layout["bonus_title_pos"], "加 成", "", s)
		canvas.draw_multiline_string(
			font,
			Vector2(pad, float(layout["bonus_pos"].y) + font.get_ascent(body)),
			str(layout.get("bonus_text", "")),
			HORIZONTAL_ALIGNMENT_LEFT, float(layout["inner_w"]), body, -1,
			Color(DECOR.GOLD.darkened(0.18), 0.95)
		)

	DECOR.draw_tail(
		canvas, rect, str(layout["side"]), float(layout["tail_y"]), reveal, s
	)


static func _draw_chip(canvas: CanvasItem, font: Font, chip: Dictionary, s: float) -> void:
	var rect: Rect2 = chip["rect"]
	canvas.draw_style_box(DECOR.chip_style(s, bool(chip["gold"])), rect)
	var label_size := LAYOUT.chip_label_size(s)
	var value_size := LAYOUT.chip_value_size(s)
	var baseline := rect.position.y + rect.size.y * 0.5 \
		+ (font.get_ascent(value_size) - font.get_descent(value_size)) * 0.5
	canvas.draw_string(
		font, Vector2(rect.position.x + 8.0 * s, baseline),
		str(chip["label"]),
		HORIZONTAL_ALIGNMENT_LEFT, -1, label_size, ShopStyle.ink(0.42)
	)
	var value := str(chip["value"])
	var value_w := font.get_string_size(
		value, HORIZONTAL_ALIGNMENT_LEFT, -1, value_size
	).x
	canvas.draw_string(
		font, Vector2(rect.end.x - 8.0 * s - value_w, baseline),
		value,
		HORIZONTAL_ALIGNMENT_LEFT, -1, value_size,
		DECOR.GOLD.darkened(0.15) if bool(chip["gold"]) else ShopStyle.ink(0.86)
	)


static func _section_title(
	canvas: CanvasItem,
	font: Font,
	pos: Vector2,
	label: String,
	title: String,
	s: float
) -> void:
	var size := LAYOUT.title_font_size(s)
	var diamond := 3.6 * s
	var center := Vector2(pos.x + diamond, pos.y - 3.6 * s)
	canvas.draw_colored_polygon(
		PackedVector2Array([
			center + Vector2(0, -diamond), center + Vector2(diamond, 0),
			center + Vector2(0, diamond), center + Vector2(-diamond, 0),
		]),
		Color(DECOR.SEAL_RED, 0.85)
	)
	var x := pos.x + diamond * 2.0 + 6.0 * s
	canvas.draw_string(
		font, Vector2(x, pos.y), label,
		HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(DECOR.GOLD.darkened(0.18), 0.95)
	)
	var label_w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if title != "":
		canvas.draw_string(
			font, Vector2(x + label_w + 5.0 * s, pos.y), "· " + title,
			HORIZONTAL_ALIGNMENT_LEFT, -1, size, ShopStyle.ink(0.82)
		)
