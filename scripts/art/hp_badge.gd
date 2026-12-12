extends RefCounted

## 棋子右下角生命徽记：水墨朱砂血滴 + 当前 HP。
## 英雄与普通棋子共用同一套颜色、缩写和绘制；只做显示，不参与规则。

const HP_FULL_COLOR := Color("#f7f7f1")
const HP_HURT_COLOR := Color("#ff5544")
const HP_OUTLINE_COLOR := Color(0.09, 0.02, 0.02, 0.95)
## 属性高于默认值（永久/临时加成）时的水墨风翠绿；HP/ATK 共用。
const BADGE_BUFF_COLOR := Color("#62e08a")
const BADGE_BUFF_OUTLINE_COLOR := Color(0.03, 0.12, 0.06, 0.96)
const HP_DROP_FILL := Color("#93241a")
const HP_DROP_LIGHT := Color("#b83f30")
const HP_DROP_DEEP := Color("#4f0c08")
const HP_DROP_INK := Color("#1e100c")
const HP_DROP_PAPER := Color("#f1e5c9")
const HP_SUFFIXES := ["", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc"]


static func make_font() -> SystemFont:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Arial", "Segoe UI", "Verdana"])
	font.font_weight = 700
	return font


## 颜色优先级：掉血红 > 满血且上限高于默认值（绿） > 满血白。
## base_value < 0 表示未知默认值，不显示绿色。
static func hp_text_color(value: int, max_value: int, base_value := -1) -> Color:
	if max_value <= 0 or value < max_value:
		return HP_HURT_COLOR
	if base_value >= 0 and max_value > base_value:
		return BADGE_BUFF_COLOR
	return HP_FULL_COLOR


## 生命徽记的圆肚中心（也是数字中心）：贴在棋子最右下角。
static func badge_center(view_size: Vector2) -> Vector2:
	var s := minf(view_size.x, view_size.y)
	return view_size - Vector2(s * 0.108, s * 0.108)


static func badge_radius(view_size: Vector2) -> float:
	return minf(view_size.x, view_size.y) * 0.10


## 血量数字缩写：1000 → 1K，2000 → 2K，1000000 → 1M，1e9 → 1B。
static func format_hp(value: int) -> String:
	if value < 0:
		return "-" + format_hp(-value)
	if value < 1000:
		return str(value)

	var amount := float(value)
	var suffix_index := 0
	var last_index := HP_SUFFIXES.size() - 1
	while amount >= 1000.0 and suffix_index < last_index:
		amount /= 1000.0
		suffix_index += 1

	var text := ""
	if amount < 10.0:
		text = String.num(amount, 1)
		if text.ends_with(".0"):
			text = text.substr(0, text.length() - 2)
	else:
		var rounded := roundi(amount)
		if rounded >= 1000 and suffix_index < last_index:
			suffix_index += 1
			rounded = roundi(amount / 1000.0)
		text = str(rounded)
	return text + HP_SUFFIXES[suffix_index]


## 绘制右下角生命徽记。font 由调用方缓存，避免每帧新建字体。
## base_value 是当前星级下的默认最大生命；传入后高于默认值显示绿色。
static func draw(
	canvas: CanvasItem,
	view_size: Vector2,
	hp: int,
	max_hp: int,
	font: Font,
	base_value := -1
) -> void:
	if max_hp <= 0:
		return
	var s := minf(view_size.x, view_size.y)
	if s < 24.0:
		return
	var center := badge_center(view_size)
	var bulb_radius := badge_radius(view_size)
	_draw_blood_drop(canvas, center, bulb_radius)

	var text := format_hp(hp)
	var font_size := maxi(8, int(round(s * 0.20)))
	var text_width := font.get_string_size(
		text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size
	).x
	var max_width := bulb_radius * 2.6
	if text_width > max_width:
		font_size = maxi(8, int(round(float(font_size) * max_width / text_width)))
		text_width = font.get_string_size(
			text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size
		).x
	var baseline := center + Vector2(
		-text_width * 0.5,
		(font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	)
	var text_color := hp_text_color(hp, max_hp, base_value)
	var outline_color := (
		BADGE_BUFF_OUTLINE_COLOR if text_color == BADGE_BUFF_COLOR else HP_OUTLINE_COLOR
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


static func _draw_blood_drop(canvas: CanvasItem, center: Vector2, radius: float) -> void:
	canvas.draw_colored_polygon(
		_blood_drop_points(center + Vector2(radius * 0.02, radius * 0.03), radius * 1.10, 0.65),
		Color(HP_DROP_DEEP, 0.16)
	)
	canvas.draw_colored_polygon(
		_blood_drop_points(center, radius * 1.04, 0.35),
		Color(HP_DROP_DEEP, 0.20)
	)

	var points := _blood_drop_points(center, radius, 1.0)
	canvas.draw_colored_polygon(points, Color(HP_DROP_FILL, 0.96))

	var light_center := center + Vector2(-radius * 0.08, -radius * 0.06)
	canvas.draw_set_transform(light_center, 0.0, Vector2(1.0, 0.86))
	canvas.draw_circle(Vector2.ZERO, radius * 0.72, Color(HP_DROP_LIGHT, 0.30))
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	var pool_center := center + Vector2(0.0, radius * 0.40)
	canvas.draw_set_transform(pool_center, 0.0, Vector2(1.0, 0.55))
	canvas.draw_circle(Vector2.ZERO, radius * 0.62, Color(HP_DROP_DEEP, 0.18))
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	canvas.draw_arc(
		center + Vector2(-radius * 0.26, -radius * 0.10),
		radius * 0.62,
		PI * 0.86,
		PI * 1.30,
		10,
		Color(HP_DROP_PAPER, 0.20),
		maxf(1.0, radius * 0.075),
		true
	)

	for i in range(points.size()):
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		var phase := float(i) / float(points.size()) * TAU
		var width := radius * (0.105 + 0.055 * absf(sin(phase * 1.7 + 0.4)))
		canvas.draw_line(a, b, Color(HP_DROP_INK, 0.88), maxf(1.0, width), true)

	canvas.draw_circle(
		center + Vector2(radius * 1.02, -radius * 0.40),
		radius * 0.062, Color(HP_DROP_DEEP, 0.68)
	)
	canvas.draw_circle(
		center + Vector2(radius * 1.16, -radius * 0.18),
		radius * 0.038, Color(HP_DROP_DEEP, 0.46)
	)
	canvas.draw_circle(
		center + Vector2(-radius * 0.94, radius * 0.58),
		radius * 0.045, Color(HP_DROP_DEEP, 0.42)
	)


static func _blood_drop_points(center: Vector2, radius: float, wobble: float) -> PackedVector2Array:
	var bulb_center := center
	var tip := center + Vector2(0.0, -radius * 2.28)
	var distance := bulb_center.y - tip.y
	var half_angle := rad_to_deg(acos(clampf(radius / distance, -1.0, 1.0)))
	var segments := 22
	var start_angle := deg_to_rad(-90.0 + half_angle)
	var end_angle := deg_to_rad(-90.0 - half_angle + 360.0)

	var arc := PackedVector2Array()
	for i in range(segments + 1):
		var angle := lerpf(start_angle, end_angle, float(i) / float(segments))
		var wobble_scale := 1.0
		if wobble > 0.0:
			wobble_scale += wobble * (
				0.035 * sin(float(i) * 2.3 + 0.7)
				+ 0.018 * sin(float(i) * 5.1 + 1.3)
			)
		arc.append(bulb_center + Vector2(cos(angle), sin(angle)) * radius * wobble_scale)

	var points := PackedVector2Array()
	points.append(tip)
	var right_tangent := arc[0]
	var left_tangent := arc[arc.size() - 1]
	var right_control := tip.lerp(right_tangent, 0.5) + Vector2(radius * 0.10, -radius * 0.03)
	var left_control := left_tangent.lerp(tip, 0.5) + Vector2(-radius * 0.10, -radius * 0.03)
	for i in range(1, 5):
		var t := float(i) / 5.0
		var u := 1.0 - t
		points.append(u * u * tip + 2.0 * u * t * right_control + t * t * right_tangent)
	for i in range(0, arc.size()):
		points.append(arc[i])
	for i in range(1, 5):
		var t := float(i) / 5.0
		var u := 1.0 - t
		points.append(u * u * left_tangent + 2.0 * u * t * left_control + t * t * tip)
	return points
