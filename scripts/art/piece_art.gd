extends RefCounted

## 棋子矢量美术：同一枚棋子在棋盘上用「令牌」样式，在商店里用「宽幅卡」样式。
## 只负责画，不读配置、不碰规则、不处理输入。所有尺寸按传入 rect 等比缩放。
##
## 每枚棋子由 data/pieces/*.json 的 visual.motif 选择徽记：
## blade / orb / brush / jade_sword / dragon / monkey / root。
## 稀有度 1–5 会额外画出星点，4 星以上加角饰，5 星加描金外环。

const INK := Color("#242b24")
const PAPER := Color("#f3ecd7")
const PAPER_DEEP := Color("#e3d6b8")
const GOLD := Color("#c8a45e")
const GOLD_LIGHT := Color("#ead39a")
const SEAL := Color("#a64230")
const BONE := Color("#e6ecd9")
## 视角相关边框：敌方暗红、本回合可行动绿色、先攻可行动荧光绿；其余沿用金色。
const BORDER_ENEMY := Color("#b2382b")
const BORDER_ACTIVE := Color("#57b568")
## 先攻当回合可行动：荧光绿（略压暗，避免过亮），与普通可行动绿色区分。
const BORDER_FIRST_STRIKE := Color("#2bbf0f")

const EMBLEMS := preload("res://scripts/art/piece_emblems.gd")
const MARKS := preload("res://scripts/art/piece_art_marks.gd")
const STAR_BADGE := preload("res://scripts/art/piece_star_badge.gd")
const ACTIVE_GLOW := preload("res://scripts/art/active_glow.gd")


static func palette(piece: Dictionary, faction_color: Color) -> Dictionary:
	var rarity := int(piece.get("rarity", 1))
	var theme := str(piece.get("visual", {}).get("theme", "ink"))
	var base := faction_color
	var face := base.darkened(0.52)
	var rim := base.lightened(0.10)
	var accent := Color("#cfd6c4")
	if theme == "jade":
		face = base.darkened(0.38)
		rim = base.lightened(0.24)
		accent = Color("#bfe3d4")
	if theme == "wukong":
		# 黑 / 金 / 红：黑面、朱红边、金色纹样。
		face = base.darkened(0.68)
		rim = Color("#8f2f22")
		accent = Color("#d9a441")
	if theme == "earth":
		# 土黄 + 墨：土色底、墨绿阴影。
		face = base.darkened(0.42)
		rim = base.lightened(0.16)
		accent = Color("#d9b56b")
	if rarity >= 5:
		face = face.darkened(0.10)
		rim = rim.lightened(0.06)
		accent = Color("#f0e2b8")
	return {
		"face": face,
		"rim": rim,
		"accent": accent,
		"gold": GOLD,
		"gold_light": GOLD_LIGHT,
		"ink": INK,
		"paper": PAPER,
		"paper_deep": PAPER_DEEP,
		"seal": SEAL,
		"rarity": rarity,
		"theme": theme,
	}


## 棋盘令牌：近整格方形漆牌 + 状态描边 + 徽记 + 星级点。
## opts: active(bool), sick(bool), first_strike(bool), ghost(bool), enemy(bool)
## 描边颜色优先级：敌方暗红 > 可行动（先攻荧光绿 / 普通绿色）> 常态金色。
static func draw_board_token(
	canvas: CanvasItem,
	rect: Rect2,
	piece: Dictionary,
	faction_color: Color,
	opts := {}
) -> void:
	var pal := palette(piece, faction_color)
	var s := minf(rect.size.x, rect.size.y)
	if s < 6.0:
		return
	var active := bool(opts.get("active", false))
	var sick := bool(opts.get("sick", false))
	var first_strike := bool(opts.get("first_strike", false))
	var ghost := bool(opts.get("ghost", false))
	var enemy := bool(opts.get("enemy", false))
	var star := clampi(int(opts.get("star", 1)), 1, 3)
	var anim_time := float(opts.get("anim_time", 0.0))

	var plaque := Rect2(rect.position + Vector2.ONE * s * 0.02, Vector2(s * 0.96, s * 0.96))
	var radius := maxi(3, int(s * 0.145))
	var border := maxf(1.0, s * 0.045)
	var active_border := BORDER_FIRST_STRIKE if first_strike else BORDER_ACTIVE
	var border_color := BORDER_ENEMY if enemy else (active_border if active else Color(pal["gold"]))

	# 可行动棋子：边框颜色保持不变，额外叠一层持续呼吸的光晕。
	if active and not ghost:
		ACTIVE_GLOW.draw_aura(canvas, plaque, float(radius), border, anim_time, border_color)

	if not ghost:
		for i in range(3, 0, -1):
			var grow := s * 0.012 * float(i)
			var shadow := Rect2(
				plaque.position + Vector2(grow * 0.45, s * 0.020 + grow * 0.35),
				plaque.size + Vector2(grow, grow)
			)
			canvas.draw_style_box(
				_box(Color(0.01, 0.015, 0.012, 0.16 - float(i) * 0.035), radius + i),
				shadow
			)

	canvas.draw_style_box(_box(pal["face"], radius, border_color, int(round(border))), plaque)
	canvas.draw_style_box(
		_box(Color(0, 0, 0, 0), radius - 2, Color(border_color, 0.42), maxi(1, int(s * 0.012))),
		plaque.grow(-s * 0.075)
	)
	if active and not ghost:
		ACTIVE_GLOW.draw_frame_fx(canvas, plaque, float(radius), border, anim_time, border_color)

	var center := rect.position + rect.size * 0.5 + Vector2(0.0, -s * 0.015)
	var r := s * 0.285

	# 底纹：两笔淡墨 + 一枚淡环，让小尺寸也有层次。
	canvas.draw_circle(center + Vector2(-r * 0.45, r * 0.30), r * 1.15, Color(pal["rim"], 0.055))
	canvas.draw_circle(center + Vector2(r * 0.55, -r * 0.25), r * 0.95, Color(pal["rim"], 0.045))
	canvas.draw_arc(
		center, r * 1.42, PI * 1.06, PI * 1.94, 24,
		Color(pal["gold"], 0.20 if not active else 0.40), maxf(1.0, s * 0.010), true
	)

	_draw_emblem(canvas, center, r, _motif(piece), pal, 1.0)
	MARKS.draw_rarity(canvas, rect.position + Vector2(s * 0.5, s * 0.845), s, pal)
	if star >= 2:
		STAR_BADGE.draw(canvas, rect, s, pal, star)
	if star >= 3:
		canvas.draw_arc(
			center, s * 0.455, 0.0, TAU, 48,
			Color(pal["gold_light"], 0.62), maxf(1.2, s * 0.014), true
		)

	if int(pal["rarity"]) >= 4:
		MARKS.draw_corner_flourish(canvas, plaque.grow(-s * 0.115), s, pal, not active)
	if int(pal["rarity"]) >= 5:
		canvas.draw_arc(
			center, r * 1.62, 0.0, TAU, 48,
			Color(pal["gold_light"], 0.55), maxf(1.0, s * 0.012), true
		)
		canvas.draw_circle(
			rect.position + Vector2(s * 0.185, s * 0.185), s * 0.055,
			Color(pal["seal"], 0.92)
		)
		canvas.draw_arc(
			rect.position + Vector2(s * 0.185, s * 0.185), s * 0.055,
			0.0, TAU, 20, Color(pal["gold_light"], 0.85), maxf(1.0, s * 0.010), true
		)

	if sick:
		MARKS.draw_hourglass(
			canvas,
			rect.position + Vector2(s * 0.815, s * 0.185),
			s * 0.135,
			pal
		)
	elif first_strike:
		MARKS.draw_first_strike_flag(
			canvas,
			rect.position + Vector2(s * 0.815, s * 0.185),
			s * 0.135,
			pal,
			BORDER_FIRST_STRIKE
		)


## 商店宽卡：横向构图——左侧徽记圆牌、中间墨扫、右侧留白给名称与价格。
## 只画背景装饰；名称/费用文字仍由货位标签叠在上面。
static func draw_shop_banner(
	canvas: CanvasItem,
	rect: Rect2,
	piece: Dictionary,
	faction_color: Color,
	ui := 1.0
) -> void:
	var pal := palette(piece, faction_color)
	var w := rect.size.x
	var h := rect.size.y
	if w < 20.0 or h < 16.0:
		return
	var radius := maxi(2, int(h * 0.16))

	canvas.draw_style_box(
		_box(Color(pal["paper"], 0.86), radius, Color(pal["gold"], 0.34), maxi(1, int(1.0 * ui))),
		rect
	)
	# 右侧淡墨底：宽卡比棋盘令牌更疏朗。
	canvas.draw_rect(
		Rect2(rect.position + Vector2(w * 0.30, 0.0), Vector2(w * 0.70, h)),
		Color(pal["face"], 0.05)
	)

	var medallion := rect.position + Vector2(h * 0.56, h * 0.5)
	var r := h * 0.34
	canvas.draw_circle(medallion, r * 1.16, Color(pal["face"], 0.10))
	canvas.draw_circle(medallion, r, pal["face"])
	canvas.draw_arc(medallion, r, 0.0, TAU, 40, pal["gold"], maxf(1.0, h * 0.045), true)
	canvas.draw_arc(
		medallion, r * 0.84, 0.0, TAU, 32,
		Color(pal["gold_light"], 0.60), maxf(1.0, h * 0.016), true
	)
	_draw_emblem(canvas, medallion, r * 0.72, _motif(piece), pal, 1.0)

	# 从圆牌向右扫出的两笔墨痕。
	var sweep_y := rect.position.y + h * 0.5
	for i in range(2):
		var offset := float(i) * h * 0.20
		canvas.draw_arc(
			medallion + Vector2(h * 0.30, -h * 0.10 + offset),
			h * 0.72,
			PI * 1.62, PI * 1.98,
			20,
			Color(pal["rim"], 0.10 - float(i) * 0.03),
			maxf(1.0, h * 0.10), true
		)
	canvas.draw_line(
		Vector2(rect.position.x + h * 1.24, rect.position.y + h * 0.16),
		Vector2(rect.position.x + h * 1.24, rect.position.y + h * 0.84),
		Color(pal["gold"], 0.36), maxf(1.0, ui), true
	)

	# 右下角星级点；5 星多一道金环暗示。
	MARKS.draw_rarity(
		canvas,
		Vector2(rect.position.x + h * 0.56, rect.position.y + h * 0.89),
		h * 0.82,
		pal
	)
	if int(pal["rarity"]) >= 5:
		canvas.draw_arc(
			medallion, r * 1.05, PI * 1.10, PI * 1.90, 24,
			Color(pal["seal"], 0.85), maxf(1.0, h * 0.03), true
		)
	MARKS.draw_corner_flourish(canvas, rect.grow(-h * 0.10), h * 1.4, pal, false)


## 独立徽记（拖拽影子、图鉴等复用）。
static func draw_emblem_for(
	canvas: CanvasItem,
	center: Vector2,
	radius: float,
	piece: Dictionary,
	faction_color: Color
) -> void:
	_draw_emblem(canvas, center, radius, _motif(piece), palette(piece, faction_color), 1.0)



static func _motif(piece: Dictionary) -> String:
	return EMBLEMS.motif_for(piece)


static func _draw_emblem(canvas: CanvasItem, center: Vector2, r: float, motif: String, pal: Dictionary, detail: float) -> void:
	EMBLEMS.draw(canvas, center, r, motif, pal)


static func _box(bg: Color, radius: int, border := Color(0, 0, 0, 0), border_width := 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.border_width_left = border_width
	box.border_width_top = border_width
	box.border_width_right = border_width
	box.border_width_bottom = border_width
	box.corner_radius_top_left = radius
	box.corner_radius_top_right = radius
	box.corner_radius_bottom_left = radius
	box.corner_radius_bottom_right = radius
	box.anti_aliasing = true
	box.anti_aliasing_size = 1.0
	return box
