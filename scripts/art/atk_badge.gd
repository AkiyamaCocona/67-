extends RefCounted

## 普通棋子左下角攻击力徽记：圆形金盾 + 斜插的剑 + 当前 ATK。
## 剑从盾牌左上插入、剑尖从右下穿出；与右下角 HP 血滴徽记配对。
## 只做显示，不参与规则。

const NUMBER_BADGE := preload("res://scripts/art/hp_badge.gd")

const GOLD := Color("#c8a45e")
const GOLD_LIGHT := Color("#f0d99b")
const GOLD_DEEP := Color("#7d5a24")
const SHIELD_FACE := Color("#e8b93c")
const SHIELD_FACE_LIGHT := Color("#f7da72")
const SHIELD_FACE_DEEP := Color("#b07c1c")
const INK := Color(0.10, 0.07, 0.02, 0.95)
const TEXT_COLOR := Color("#fffaf0")
const TEXT_OUTLINE := Color(0.12, 0.07, 0.01, 0.96)
const BLADE_PAPER := Color("#efe9d8")
const BLADE_SHADE := Color("#b8b09a")
const INK_WASH := Color(0.07, 0.07, 0.04, 0.24)
const GRIP := Color("#6b4a2c")
const SEAL := Color("#a64230")
## 剑身轴线：从左上方插入、右下方穿出（屏幕上从左到右斜下）。
const SWORD_DIR := Vector2(0.7071, 0.7071)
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
	_draw_sword(canvas, shield_center, shield_radius)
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


static func _draw_sword(canvas: CanvasItem, center: Vector2, radius: float) -> void:
	# 盾牌已放大过一次；剑在盾牌基础上再整体放大 10%。
	radius *= 1.10
	var dir := SWORD_DIR.normalized()
	var perp := Vector2(-dir.y, dir.x)
	var blade_base := center - dir * (radius * 1.28)
	var tip := center + dir * (radius * 1.56)

	# 淡墨晕：比剑身宽一圈，像毛笔落在宣纸上的洇痕。
	var wash := _blade_polygon(
		blade_base - dir * (radius * 0.02),
		tip + dir * (radius * 0.03),
		perp, radius, 1.5
	)
	canvas.draw_colored_polygon(wash, INK_WASH)

	# 剑身：宣纸白，手绘的轻微起伏边缘。
	var blade := _blade_polygon(blade_base, tip, perp, radius, 1.0)
	canvas.draw_colored_polygon(blade, BLADE_PAPER)

	# 下侧淡墨压深 + 上侧飞白高光。
	canvas.draw_colored_polygon(
		_blade_band(blade_base, tip, perp, radius, 1.0, 0.0, 1.0),
		Color(BLADE_SHADE, 0.42)
	)
	canvas.draw_colored_polygon(
		_blade_band(blade_base, tip, perp, radius, -1.0, 0.58, 0.86),
		Color(1.0, 1.0, 1.0, 0.40)
	)

	# 墨线勾边。
	var outline := PackedVector2Array(blade)
	outline.append(blade[0])
	canvas.draw_polyline(
		outline, Color(INK, 0.92), maxf(1.0, radius * 0.05), true
	)

	# 干笔短纹：靠近剑尖的断续墨痕。
	_draw_blade_dry_brush(canvas, blade_base, tip, perp, radius)

	# 护手：两端收尖的叶形墨格，金线提亮。
	var guard_center := center - dir * (radius * 1.34)
	var span := radius * 0.52
	var thick := radius * 0.11
	var guard := PackedVector2Array([
		guard_center - perp * span,
		guard_center - dir * thick - perp * (span * 0.45),
		guard_center - dir * thick + perp * (span * 0.45),
		guard_center + perp * span,
		guard_center + dir * thick + perp * (span * 0.45),
		guard_center + dir * thick - perp * (span * 0.45),
	])
	canvas.draw_colored_polygon(guard, INK)
	var guard_outline := PackedVector2Array(guard)
	guard_outline.append(guard[0])
	canvas.draw_polyline(
		guard_outline, Color(INK, 0.96), maxf(1.0, radius * 0.045), true
	)
	canvas.draw_line(
		guard_center - perp * (span * 0.70),
		guard_center + perp * (span * 0.70),
		Color(GOLD_LIGHT, 0.80), maxf(1.0, radius * 0.030), true
	)

	# 握柄：深墨木柄 + 两道朱砂缠绳。
	# 盾心左上偏移后剑柄更贴近棋子左上角，握柄与剑首各收短一点，保持旧的越界余量。
	var grip_start := guard_center - dir * (radius * 0.10)
	var grip_end := center - dir * (radius * 1.71)
	canvas.draw_line(grip_start, grip_end, INK, maxf(2.0, radius * 0.24), true)
	canvas.draw_line(grip_start, grip_end, GRIP, maxf(1.5, radius * 0.13), true)
	for i in range(2):
		var wrap_at := grip_start.lerp(grip_end, 0.30 + 0.32 * float(i))
		canvas.draw_line(
			wrap_at - perp * (radius * 0.10),
			wrap_at + perp * (radius * 0.10),
			Color(SEAL, 0.92),
			maxf(1.0, radius * 0.045),
			true
		)

	# 剑首：墨色圆钮 + 一点朱砂剑穗。
	var pommel := center - dir * (radius * 1.80)
	canvas.draw_circle(pommel, radius * 0.13, INK)
	canvas.draw_circle(pommel, radius * 0.10, Color("#3a3f34"))
	canvas.draw_circle(
		pommel + Vector2(-radius * 0.025, -radius * 0.025),
		radius * 0.035, Color(BLADE_PAPER, 0.55)
	)
	var tassel := pommel - dir * (radius * 0.12)
	canvas.draw_line(
		pommel, tassel, Color(SEAL, 0.95), maxf(1.0, radius * 0.05), true
	)
	canvas.draw_circle(tassel, radius * 0.035, Color(SEAL, 0.95))

	# 剑旁的几点飞墨，收住水墨气息。
	canvas.draw_circle(
		guard_center + perp * (radius * 0.30) + dir * (radius * 0.16),
		radius * 0.030, Color(INK, 0.40)
	)
	canvas.draw_circle(
		guard_center + perp * (radius * 0.20) - dir * (radius * 0.18),
		radius * 0.020, Color(INK, 0.30)
	)
	# 剑尖穿出盾缘的位置也留两点墨。
	var exit := center + dir * (radius * 1.12)
	canvas.draw_circle(
		exit + perp * (radius * 0.20), radius * 0.022, Color(INK, 0.32)
	)
	canvas.draw_circle(
		exit - perp * (radius * 0.16) + dir * (radius * 0.10),
		radius * 0.016, Color(INK, 0.26)
	)


## 剑身一侧（side=1 为下侧，-1 为上侧）的手绘边缘点；chirp 让边缘像毛笔拖过。
static func _blade_side_points(
	base: Vector2,
	tip: Vector2,
	perp: Vector2,
	radius: float,
	side: float,
	scale: float
) -> PackedVector2Array:
	var points := PackedVector2Array()
	var steps := 5
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var centerline := base.lerp(tip, t)
		centerline += perp * (
			radius * (
				0.022 * sin(t * 6.3 + 0.7)
				+ 0.010 * sin(t * 13.7 + 2.1)
			)
		)
		var width := radius * lerpf(0.19, 0.012, t) * scale
		width *= 1.0 + 0.10 * sin(t * 8.3 + side * 1.1 + 0.5)
		points.append(centerline + perp * (width * side))
	return points


static func _blade_polygon(
	base: Vector2,
	tip: Vector2,
	perp: Vector2,
	radius: float,
	scale: float
) -> PackedVector2Array:
	var right := _blade_side_points(base, tip, perp, radius, 1.0, scale)
	var left := _blade_side_points(base, tip, perp, radius, -1.0, scale)
	var poly := PackedVector2Array()
	for point in right:
		poly.append(point)
	for i in range(left.size() - 1, -1, -1):
		poly.append(left[i])
	return poly


static func _blade_band(
	base: Vector2,
	tip: Vector2,
	perp: Vector2,
	radius: float,
	side: float,
	inner_scale: float,
	outer_scale: float
) -> PackedVector2Array:
	var outer := _blade_side_points(base, tip, perp, radius, side, outer_scale)
	var inner := _blade_side_points(base, tip, perp, radius, side, inner_scale)
	var poly := PackedVector2Array()
	for point in outer:
		poly.append(point)
	for i in range(inner.size() - 1, -1, -1):
		poly.append(inner[i])
	return poly


static func _draw_blade_dry_brush(
	canvas: CanvasItem,
	base: Vector2,
	tip: Vector2,
	perp: Vector2,
	radius: float
) -> void:
	var dry_a0 := base.lerp(tip, 0.86) + perp * (radius * 0.04)
	var dry_a1 := base.lerp(tip, 0.97) + perp * (radius * 0.02)
	canvas.draw_line(
		dry_a0, dry_a1, Color(INK, 0.32), maxf(1.0, radius * 0.025), true
	)
	var dry_b0 := base.lerp(tip, 0.90) - perp * (radius * 0.05)
	var dry_b1 := base.lerp(tip, 0.99) - perp * (radius * 0.03)
	canvas.draw_line(
		dry_b0, dry_b1, Color(INK, 0.22), maxf(1.0, radius * 0.020), true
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
