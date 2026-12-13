extends RefCounted

## 普通棋子左下角攻击力徽记：圆形金盾 + 斜插的剑 + 当前 ATK。
## 剑从盾牌左上插入、剑尖从右下穿出；与右下角 HP 血滴徽记配对。
## 只做显示，不参与规则。

const NUMBER_BADGE := preload("res://scripts/art/hp_badge.gd")
const ATK_SWORD := preload("res://scripts/art/atk_badge_sword.gd")

const GOLD := Color("#c8a45e")
const GOLD_LIGHT := Color("#f0d99b")
const GOLD_DEEP := Color("#7d5a24")
const SHIELD_FACE := Color("#e8b93c")
const SHIELD_FACE_LIGHT := Color("#f7da72")
const SHIELD_FACE_DEEP := Color("#b07c1c")
const INK := Color(0.10, 0.07, 0.02, 0.95)
const TEXT_COLOR := Color("#fffaf0")
const TEXT_OUTLINE := Color(0.12, 0.07, 0.01, 0.96)
## 剑身轴线：实际绘制在 atk_badge_sword.gd；这里保留公开几何给外部/测试读取。
const SWORD_DIR := ATK_SWORD.SWORD_DIR
## 最外墨线圆环相对盾半径的倍数；盾牌底边以它为基准钉住。
const SHIELD_OUTER_SCALE := 1.09
## 盾心的光学偏移（单位：名义半径）。数字看起来偏左上，盾心跟着往左上挪，
## 数字本身不动；底边由 atk_shield_radius() 反推保持原位。
const SHIELD_OFFSET := Vector2(-0.08, -0.08)


## 数字锚点：与右下角 HP 数字沿竖直中轴对称。
## 直接用 HP 圆心做镜像，保证左右两个数字始终同高、同距边。
static func atk_badge_center(view_size: Vector2) -> Vector2:
	var hp_center := NUMBER_BADGE.badge_center(view_size)
	return Vector2(view_size.x - hp_center.x, hp_center.y)


## 盾牌名义半径；数字字号等仍按棋子边长计算。
static func atk_badge_radius(view_size: Vector2) -> float:
	return minf(view_size.x, view_size.y) * 0.0968


## 盾心：数字锚点 + 光学偏移；只影响盾牌与剑，不影响数字。
static func atk_shield_center(view_size: Vector2) -> Vector2:
	return atk_badge_center(view_size) + SHIELD_OFFSET * atk_badge_radius(view_size)


## 盾牌半径：由「最外墨线圆环底边保持原位」反推。
## 盾心上移多少，半径就增加多少，保证底边 y 与旧版完全一致。
static func atk_shield_radius(view_size: Vector2) -> float:
	var bottom_y := (
		atk_badge_center(view_size).y
		+ SHIELD_OUTER_SCALE * atk_badge_radius(view_size)
	)
	return (bottom_y - atk_shield_center(view_size).y) / SHIELD_OUTER_SCALE


## 攻击力数字沿用 HP 徽记的缩写规则，保持两个徽记的字体口径一致。
static func format_atk(value: int) -> String:
	return NUMBER_BADGE.format_hp(value)


## 攻击力高于当前星级默认值时显示水墨翠绿；否则保持宣纸白。
static func atk_text_color(value: int, base_value := -1) -> Color:
	if base_value >= 0 and value > base_value:
		return NUMBER_BADGE.BADGE_BUFF_COLOR
	return TEXT_COLOR


## 攻击力数字字号与 hp_badge 保持一致（0.20 倍棋子边长），
## 保证左右两个数字看起来一样大。
static func atk_font_size(view_size: Vector2) -> int:
	return maxi(8, int(round(minf(view_size.x, view_size.y) * 0.20)))


## 绘制左下角攻击力徽记。font 由调用方缓存，避免每帧新建字体。
## 先画剑、再画盾：剑身中段被盾牌盖住，只露出左上剑柄和右下剑尖。
## base_value 是当前星级下的默认攻击力；传入后高于默认值显示绿色。
static func draw(
	canvas: CanvasItem,
	view_size: Vector2,
	atk: int,
	font: Font,
	base_value := -1
) -> void:
	var s := minf(view_size.x, view_size.y)
	if s < 24.0:
		return
	var number_center := atk_badge_center(view_size)
	var shield_center := atk_shield_center(view_size)
	var shield_radius := atk_shield_radius(view_size)
	ATK_SWORD.draw(canvas, shield_center, shield_radius)
	_draw_shield(canvas, shield_center, shield_radius)
	_draw_value(canvas, number_center, view_size, atk, font, base_value)


static func _draw_shield(canvas: CanvasItem, center: Vector2, radius: float) -> void:
	# 触点阴影。
	canvas.draw_set_transform(
		center + Vector2(radius * 0.05, radius * 0.16), 0.0, Vector2(1.0, 0.86)
	)
	canvas.draw_circle(Vector2.ZERO, radius * 1.12, Color(0.02, 0.015, 0.0, 0.28))
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 墨线外圈 + 描金盾缘。
	canvas.draw_circle(center, radius * SHIELD_OUTER_SCALE, INK)
	canvas.draw_circle(center, radius * 1.00, GOLD)
	canvas.draw_circle(center + Vector2(0.0, radius * 0.03), radius * 0.95, GOLD_DEEP)
	canvas.draw_circle(center, radius * 0.92, GOLD_LIGHT)
	canvas.draw_arc(
		center, radius * 0.89, 0.0, TAU, 40,
		Color(GOLD_DEEP, 0.55), maxf(1.0, radius * 0.05), true
	)

	# 黄色盾面：上缘受光、下缘压深，做出圆盾的鼓面。
	canvas.draw_circle(center, radius * 0.83, SHIELD_FACE)
	canvas.draw_set_transform(
		center + Vector2(-radius * 0.08, -radius * 0.10), 0.0, Vector2(1.0, 0.78)
	)
	canvas.draw_circle(Vector2.ZERO, radius * 0.64, Color(SHIELD_FACE_LIGHT, 0.55))
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	canvas.draw_set_transform(
		center + Vector2(0.0, radius * 0.22), 0.0, Vector2(1.0, 0.58)
	)
	canvas.draw_circle(Vector2.ZERO, radius * 0.82, Color(SHIELD_FACE_DEEP, 0.34))
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 高光与盾缘反光。
	canvas.draw_arc(
		center + Vector2(-radius * 0.12, -radius * 0.12),
		radius * 0.55,
		PI * 0.86,
		PI * 1.34,
		14,
		Color(1.0, 0.97, 0.80, 0.46),
		maxf(1.0, radius * 0.09),
		true
	)
	canvas.draw_arc(
		center, radius * 0.965, PI * 1.08, PI * 1.74, 18,
		Color(1.0, 0.96, 0.78, 0.58), maxf(1.0, radius * 0.055), true
	)


static func _draw_value(
	canvas: CanvasItem,
	center: Vector2,
	view_size: Vector2,
	atk: int,
	font: Font,
	base_value := -1
) -> void:
	var s := minf(view_size.x, view_size.y)
	var text := format_atk(atk)
	# 字号/最大宽度/描边与 hp_badge 的数字口径一致（0.20s、0.26s、0.032s），
	# 保证左右两个数字一样大、一样粗。
	var font_size := atk_font_size(view_size)
	var text_width := font.get_string_size(
		text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size
	).x
	var max_width := s * 0.26
	if text_width > max_width:
		font_size = maxi(8, int(round(float(font_size) * max_width / text_width)))
		text_width = font.get_string_size(
			text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size
		).x
	var baseline := center + Vector2(
		-text_width * 0.5,
		(font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	)
	var text_color := atk_text_color(atk, base_value)
	var outline_color := (
		NUMBER_BADGE.BADGE_BUFF_OUTLINE_COLOR
		if text_color == NUMBER_BADGE.BADGE_BUFF_COLOR
		else TEXT_OUTLINE
	)
	canvas.draw_string_outline(
		font,
		baseline,
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size,
		maxi(2, int(round(s * 0.032))),
		outline_color
	)
	canvas.draw_string(
		font,
		baseline,
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size,
		text_color
	)
