extends RefCounted

## 令牌上的关键词印章：朱砂小印 + 单字，贴在令牌左右两列边缘。
## 只负责排布与绘制，不读规则、不读配置、不处理输入。
##
## 关键词 id → 单字的映射属于表现层（与 piece_emblems.gd 的 motif 映射同层）：
## 未知关键词不画，层数为 0 的不画，带数值词条（反伤 / 减伤）在印面下方缀数值。
## 商店宽卡、英雄圆牌、三合动画暂不画印章（后续再做）。

## 固定顺序：左列最多 3 枚、右列最多 2 枚，共 5 枚；再多交给介绍框。
const ORDER := [
	"divine_shield", "taunt", "windfury", "lifesteal", "thorns", "damage_cut",
	"first_strike",
]
const GLYPHS := {
	"divine_shield": "盾",
	"taunt": "嘲",
	"windfury": "怒",
	"lifesteal": "吸",
	"thorns": "反",
	"damage_cut": "减",
	"first_strike": "先",
}
## 带数值的词条：数值 > 1 时在印面下方缀数字（反伤 = 层数，减伤 = 星级数值 2/4/6）。
const VALUE_KEYWORDS := ["thorns", "damage_cut"]
## 每列容量：左列 3、右列 2（右列下缘避开 HP/ATK 徽记）。
const COLUMN_CAPACITY := [3, 2]
const MAX_STAMPS := 5
## 超过上限时最后一枚画成竖排省略号（同款印面 + 三个点）。
const OVERFLOW_DOT_OFFSETS := [-0.20, 0.0, 0.20]
const OVERFLOW_DOT_RADIUS := 0.085
## 印面内单字的基础最大字宽（相对边长）：正好收在内圈金线以内，绝不超出格子。
const GLYPH_MAX_WIDTH := 0.78
## 单字印章只放大文字 10%，印面边长（STAMP_SIZE）保持不变；
## 框内文字多于 1 个（反伤带数值，如「反2」）时保持原字号。
const SINGLE_GLYPH_SCALE := 1.10
## 以下的比例都相对令牌边长 s。
const STAMP_SIZE := 0.16
## 左右两列的中心 x：让印章贴边但不压到令牌描边。
const COLUMN_X := [0.155, 0.845]
## 右列从略低的 y 开始：右上角留给召唤失调沙漏 / 先攻小旗，
## 下缘仍远离 HP 血滴（0.590 + 0.08 = 0.670 < 0.792）。
const COLUMN_START_Y := [0.295, 0.415]
const STAMP_PITCH := 0.175
## 手盖印的固定倾斜角：按下标取，同一棋子每帧一致，不用随机数。
const TILTS := [-0.055, 0.045, -0.030, 0.060, -0.045, 0.035]

static var _seal_font: SystemFont


## 楷体优先、系统字体兜底；印章里的单字都是中文。
static func seal_font() -> SystemFont:
	if _seal_font == null:
		_seal_font = SystemFont.new()
		_seal_font.font_names = PackedStringArray([
			"KaiTi", "STKaiti", "楷体",
			"Microsoft YaHei UI", "Microsoft YaHei",
			"Noto Sans CJK SC",
		])
		_seal_font.font_weight = 700
		_seal_font.allow_system_fallback = true
	return _seal_font


## 拥有的关键词数量超过印章槽位：最后一格画竖排省略号，表示还有更多。
static func has_overflow(keywords: Dictionary) -> bool:
	if typeof(keywords) != TYPE_DICTIONARY:
		return false
	var count := 0
	for key in keywords:
		if int(keywords[key]) > 0:
			count += 1
			if count > MAX_STAMPS:
				return true
	return false


## 实际会画出来的关键词：按获得顺序只留最近若干枚（有省略号时少留 1 枚），
## 再按固定顺序排位（同一词条永远在同一个印章槽，不会随获得顺序乱跳）。
## 获得顺序 = 字典插入顺序（固有词条最先，后来获得/重新获得的追加在后）。
static func visible_keywords(keywords: Dictionary) -> Array:
	if typeof(keywords) != TYPE_DICTIONARY:
		return []
	var acquired: Array = []
	for key in keywords:
		if int(keywords[key]) <= 0:
			continue
		acquired.append(str(key))
	var slots := MAX_STAMPS - (1 if has_overflow(keywords) else 0)
	var recent: Array = acquired.slice(maxi(0, acquired.size() - slots))
	var result: Array = []
	for keyword_id in ORDER:
		if recent.has(keyword_id):
			result.append(keyword_id)
	return result


## 第 index 枚印章的槽位（列, 行）：先填左列 3 枚，再填右列 2 枚。
static func stamp_slot(index: int) -> Vector2i:
	var safe := clampi(index, 0, MAX_STAMPS - 1)
	if safe < int(COLUMN_CAPACITY[0]):
		return Vector2i(0, safe)
	return Vector2i(1, safe - int(COLUMN_CAPACITY[0]))


## 第 index 枚印章的中心（视图本地坐标）。
static func stamp_center(rect: Rect2, s: float, index: int) -> Vector2:
	var slot := stamp_slot(index)
	return rect.position + Vector2(
		float(COLUMN_X[slot.x]) * s,
		(float(COLUMN_START_Y[slot.x]) + STAMP_PITCH * float(slot.y)) * s
	)


## 第 index 枚印章的外接方形（视图本地坐标）。
static func stamp_rect(rect: Rect2, s: float, index: int) -> Rect2:
	var side := STAMP_SIZE * s
	return Rect2(
		stamp_center(rect, s, index) - Vector2.ONE * side * 0.5,
		Vector2.ONE * side
	)


static func stamp_tilt(index: int) -> float:
	return float(TILTS[index % TILTS.size()])


## 单字印章放大 10%；框内文字多于 1 个（反伤 / 减伤带数值）保持原字号。
static func glyph_scale(has_value: bool) -> float:
	return 1.0 if has_value else SINGLE_GLYPH_SCALE


## 该关键词在给定层数/数值下是否在印面下方缀数字。
static func shows_value(keyword_id: String, stacks: int) -> bool:
	return VALUE_KEYWORDS.has(keyword_id) and stacks > 1


## 在令牌上画关键词印章。keywords 是 id → 层数/数值（反伤 = 层数，减伤 = 数值）。
static func draw(
	canvas: CanvasItem,
	rect: Rect2,
	s: float,
	keywords: Dictionary,
	pal: Dictionary
) -> void:
	if s < 36.0:
		return
	var shown := visible_keywords(keywords)
	var overflow := has_overflow(keywords)
	if shown.is_empty() and not overflow:
		return
	var font := seal_font()
	for i in shown.size():
		var keyword_id: String = shown[i]
		_draw_stamp(
			canvas, rect, s, i, keyword_id,
			int(keywords.get(keyword_id, 1)), pal, font
		)
	# 省略号固定占最后一格（右下角），与字印同一印面。
	if overflow:
		_draw_overflow_stamp(canvas, rect, s, MAX_STAMPS - 1, pal)


static func _draw_stamp(
	canvas: CanvasItem,
	rect: Rect2,
	s: float,
	index: int,
	keyword_id: String,
	stacks: int,
	pal: Dictionary,
	font: Font
) -> void:
	var center := stamp_center(rect, s, index)
	var side := STAMP_SIZE * s
	canvas.draw_set_transform(center, stamp_tilt(index), Vector2.ONE)
	_draw_seal_face(canvas, side, pal)

	var glyph := str(GLYPHS.get(keyword_id, "印"))
	var value_shown := shows_value(keyword_id, stacks)
	var scale := glyph_scale(value_shown)
	var glyph_size := maxi(7, int(round(side * (0.68 if value_shown else 0.78) * scale)))
	var glyph_offset := -side * 0.11 if value_shown else 0.0
	_draw_centered_glyph(
		canvas, font, glyph, Vector2(0.0, glyph_offset), glyph_size,
		Color(pal["paper"], 0.97), Color(pal["ink"], 0.55), side,
		GLYPH_MAX_WIDTH * scale
	)
	if value_shown:
		_draw_centered_glyph(
			canvas, font, str(mini(stacks, 99)), Vector2(0.0, side * 0.26),
			maxi(6, int(round(side * 0.39))),
			Color(pal["paper"], 0.95), Color(pal["ink"], 0.45), side,
			GLYPH_MAX_WIDTH
		)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 竖排省略号：与关键词印章共用印面，只把单字换成三个竖排纸白圆点。
static func _draw_overflow_stamp(
	canvas: CanvasItem,
	rect: Rect2,
	s: float,
	index: int,
	pal: Dictionary
) -> void:
	var center := stamp_center(rect, s, index)
	var side := STAMP_SIZE * s
	canvas.draw_set_transform(center, stamp_tilt(index), Vector2.ONE)
	_draw_seal_face(canvas, side, pal)
	for offset in OVERFLOW_DOT_OFFSETS:
		canvas.draw_circle(
			Vector2(0.0, float(offset) * side),
			side * OVERFLOW_DOT_RADIUS,
			Color(pal["paper"], 0.96)
		)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 印面：投影 + 朱砂底 + 墨线压边 + 内侧淡金线。字印与省略号共用。
static func _draw_seal_face(canvas: CanvasItem, side: float, pal: Dictionary) -> void:
	var half := side * 0.5
	var square := Rect2(-half, -half, side, side)
	var corner := maxi(2, int(side * 0.22))

	# 印泥晕 + 投影：让印章像盖在牌面上，而不是贴一张纯色方块。
	var shadow := Rect2(square.position + Vector2(side * 0.035, side * 0.045), square.size)
	canvas.draw_style_box(_box(Color(0.05, 0.02, 0.01, 0.28), corner), shadow)

	canvas.draw_style_box(
		_box(Color(pal["seal"], 0.94), corner,
			Color(pal["ink"], 0.55), maxi(1, int(round(side * 0.05)))),
		square
	)
	canvas.draw_style_box(
		_box(Color(0, 0, 0, 0), maxi(1, int(side * 0.12)),
			Color(pal["gold_light"], 0.30), maxi(1, int(round(side * 0.025)))),
		square.grow(-side * 0.10)
	)


## 以 offset 为中心画一个字：水平居中、按 ascent/descent 垂直居中。
## 字宽超过印面可用宽度（max_width_ratio × side）时自动缩小，保证永远不超出格子。
static func _draw_centered_glyph(
	canvas: CanvasItem,
	font: Font,
	text: String,
	offset: Vector2,
	font_size: int,
	color: Color,
	outline: Color,
	side: float,
	max_width_ratio: float
) -> void:
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var max_width := side * max_width_ratio
	if text_size.x > max_width and text_size.x > 0.0:
		font_size = maxi(6, int(round(float(font_size) * max_width / text_size.x)))
		text_size = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var baseline := offset + Vector2(
		-text_size.x * 0.5,
		(font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	)
	canvas.draw_string_outline(
		font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
		maxi(1, int(round(side * 0.05))), outline
	)
	canvas.draw_string(
		font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color
	)


static func _box(
	bg: Color,
	radius: int,
	border := Color(0, 0, 0, 0),
	border_width := 0
) -> StyleBoxFlat:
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
