extends RefCounted

## 英雄棋子的矢量绘制：金框底板、底座、圆牌、王冠、徽记与生命/星级徽记。
## 由 hero_piece_view.gd 调用；只画，不处理输入、不碰规则。

const GOLD := Color("#c8a45e")
const BONE := Color("#e4ead6")
const INK := Color("#242b24")
const PLAYER_RING := Color("#c8a45e")
const ENEMY_RING := Color("#a64230")
## 视角相关边框：敌方暗红、本回合可行动绿色；其余沿用金色。
const BORDER_ENEMY := Color("#b2382b")
const BORDER_ACTIVE := Color("#57b568")
# 英雄棋子底板：与普通棋子令牌一致的近黑色填充；敌我靠边框与徽记区分。
const PLAQUE_FILL := Color("#1e231e")

const HP_BADGE := preload("res://scripts/art/hp_badge.gd")
## 左上角展示星级：水墨盾形徽记 + 金色五角星。
const RANK_BADGE := preload("res://scripts/art/hero_rank_badge.gd")
const ACTIVE_GLOW := preload("res://scripts/art/active_glow.gd")
const HIT_FEEDBACK := preload("res://scripts/art/hit_feedback.gd")
const BUFF_FEEDBACK := preload("res://scripts/art/buff_feedback.gd")

static var _hp_font_resource: SystemFont


## 完整绘制（普通 / 未定身路径）：底板 → HP/星级/受击/增益，顺序与拆分前完全一致。
static func draw(view: Control) -> void:
	draw_base(view)
	draw_foreground(view)


## 底图层：近整格外框 + 圆牌 / 底座 / 徽记 / 王冠；定身黄辉光画在这层之上。
static func draw_base(view: Control) -> void:
	var s := minf(view.size.x, view.size.y)
	if s < 8.0:
		return
	_draw_frame(view, s)

	var center: Vector2 = view.size * 0.5
	var radius := s * 0.30
	var token_center := center + Vector2(0.0, s * 0.03)
	var ring := PLAYER_RING if view.side == "player" else ENEMY_RING
	var face := _face_color(view)
	var emblem := BONE if face.get_luminance() < 0.42 else INK

	_draw_shadow(view, token_center, radius)
	_draw_pedestal(view, token_center, radius, ring)
	_draw_halo(view, token_center, radius, ring)
	if view.active or view.highlighted:
		var glow_color := BORDER_ENEMY if view.enemy else BORDER_ACTIVE
		ACTIVE_GLOW.draw_orbit_halo(view, token_center, radius, view._anim_time, glow_color)
	_draw_token(view, token_center, radius, ring, face)
	_draw_emblem(view, token_center, radius, face, emblem)
	_draw_crown(view, token_center, radius, ring)


## 前景层：HP 徽记 / 星级 / 受击 / 增益，均压在定身黄辉光之上保证数字可读。
static func draw_foreground(view: Control) -> void:
	if minf(view.size.x, view.size.y) < 8.0:
		return
	HP_BADGE.draw(view, view.size, view.hp, view.max_hp, _hp_font())
	# 星级徽记最后画，压在圆牌/金环边缘之上，像别在棋子左上角。
	RANK_BADGE.draw(view, view.size, view.stars)
	HIT_FEEDBACK.draw(view, view.size, view.hit_flash, view._hit_intensity)
	if view._buff_time >= 0.0:
		BUFF_FEEDBACK.draw(view, view.size, view._buff_time, view._buff_intensity)


static func _draw_frame(view: Control, s: float) -> void:
	var frame := Rect2(
		(view.size - Vector2(s, s)) * 0.5 + Vector2(1, 1), Vector2(s - 2, s - 2)
	)
	var radius := maxi(5, int(s * 0.11))
	var border_width := maxi(3, int(round(s * 0.045)))
	var fill := PLAQUE_FILL
	var border_color := BORDER_ENEMY if view.enemy \
		else (BORDER_ACTIVE if view.active or view.highlighted else GOLD)

	# 可行动英雄：底板外侧的呼吸光晕。
	if view.active or view.highlighted:
		ACTIVE_GLOW.draw_aura(view, frame, float(radius), float(border_width), view._anim_time, border_color)

	# 轻微的接触阴影，让边框从格子里浮起来。
	for i in range(3):
		var grow := float(i) * s * 0.010 + s * 0.006
		var alpha := 0.16 - float(i) * 0.045
		var shadow_rect := Rect2(
			frame.position + Vector2(0.0, s * 0.022),
			frame.size + Vector2(grow, grow)
		)
		view.draw_style_box(_make_box(Color(0, 0, 0, alpha), Color(0, 0, 0, 0), radius + i), shadow_rect)

	# 第一层：外框 + 纯色底板；边框颜色随敌我与行动状态变化。
	view.draw_style_box(_make_box(fill, border_color, radius, border_width), frame)
	if view.active or view.highlighted:
		ACTIVE_GLOW.draw_frame_fx(view, frame, float(radius), float(border_width), view._anim_time, border_color)


static func _face_color(view: Control) -> Color:
	if view.faction_color.get_luminance() < 0.40:
		return view.faction_color.darkened(0.30)
	return view.faction_color.lightened(0.24)


static func _draw_shadow(view: Control, token_center: Vector2, radius: float) -> void:
	var ground := token_center + Vector2(0.0, radius * 1.02)
	view.draw_set_transform(ground, 0.0, Vector2(1.0, 0.38))
	view.draw_circle(Vector2.ZERO, radius * 1.02, Color(0.02, 0.03, 0.02, 0.22))
	view.draw_circle(Vector2.ZERO, radius * 0.82, Color(0.02, 0.03, 0.02, 0.20))
	view.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func _draw_pedestal(view: Control, token_center: Vector2, radius: float, ring: Color) -> void:
	var ground := token_center + Vector2(0.0, radius * 0.93)
	view.draw_set_transform(ground, 0.0, Vector2(1.0, 0.36))
	view.draw_circle(Vector2.ZERO, radius * 1.04, Color(0.04, 0.05, 0.04, 0.85))
	view.draw_circle(Vector2.ZERO, radius * 0.92, ring.darkened(0.30))
	view.draw_circle(Vector2.ZERO, radius * 0.78, Color(0.07, 0.09, 0.07, 0.95))
	view.draw_circle(Vector2.ZERO, radius * 0.66, Color(0.12, 0.15, 0.12, 0.95))
	view.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func _draw_halo(view: Control, token_center: Vector2, radius: float, ring: Color) -> void:
	var breath := 0.0
	if view.active or view.highlighted:
		breath = 0.5 + 0.5 * sin(TAU * view._anim_time / ACTIVE_GLOW.AURA_PERIOD)
	view.draw_circle(token_center, radius * 1.14, Color(ring.r, ring.g, ring.b, 0.055 + breath * 0.035))
	view.draw_arc(
		token_center,
		radius * 1.08,
		PI * 1.08,
		PI * 1.92,
		32,
		Color(ring.r, ring.g, ring.b, 0.46 + breath * 0.24),
		maxf(1.0, radius * 0.045),
		true
	)


static func _draw_token(view: Control, token_center: Vector2, radius: float, ring: Color, face: Color) -> void:
	view.draw_circle(token_center, radius, Color(0.03, 0.04, 0.03, 0.92))
	view.draw_arc(token_center, radius * 0.965, 0.0, TAU, 64, ring, radius * 0.082, true)
	view.draw_arc(token_center, radius * 0.885, 0.0, TAU, 64, Color(GOLD.r, GOLD.g, GOLD.b, 0.88), radius * 0.030, true)
	view.draw_circle(token_center, radius * 0.845, face)
	view.draw_circle(token_center + Vector2(0.0, radius * 0.10), radius * 0.72, face.darkened(0.14))
	view.draw_arc(
		token_center,
		radius * 0.70,
		PI * 1.08,
		PI * 1.62,
		28,
		Color(1.0, 1.0, 1.0, 0.12),
		radius * 0.050,
		true
	)

	# Gold studs make the token read as a crafted piece even at 64px.
	for i in range(8):
		var angle := TAU * float(i) / 8.0
		var stud := token_center + Vector2(cos(angle), sin(angle)) * radius * 0.925
		view.draw_circle(stud, maxf(1.0, radius * 0.035), Color(GOLD.r, GOLD.g, GOLD.b, 0.85))


static func _draw_emblem(view: Control, token_center: Vector2, radius: float, face: Color, emblem: Color) -> void:
	if view.crest_theme == "jade":
		_draw_spirit_orb(view, token_center, radius, face)
	else:
		_draw_sword(view, token_center, radius, emblem)


static func _draw_sword(view: Control, token_center: Vector2, radius: float, emblem: Color) -> void:
	var center := token_center + Vector2(0.0, radius * 0.20)
	var blade_len := radius * 0.52
	var blade_w := radius * 0.105
	var blade := PackedVector2Array([
		center + Vector2(0.0, -blade_len),
		center + Vector2(blade_w, -blade_len * 0.58),
		center + Vector2(blade_w * 0.72, blade_len * 0.16),
		center + Vector2(-blade_w * 0.72, blade_len * 0.16),
		center + Vector2(-blade_w, -blade_len * 0.58),
	])
	view.draw_colored_polygon(blade, emblem)
	var outline := PackedVector2Array(blade)
	outline.append(blade[0])
	view.draw_polyline(outline, Color(0.10, 0.12, 0.10, 0.55), maxf(1.0, radius * 0.022), true)
	view.draw_line(
		center + Vector2(0.0, -blade_len * 0.82),
		center + Vector2(0.0, blade_len * 0.10),
		Color(GOLD.r, GOLD.g, GOLD.b, 0.90),
		maxf(1.0, radius * 0.022),
		true
	)

	var guard_y := center.y + blade_len * 0.18
	var guard := Rect2(center.x - radius * 0.30, guard_y, radius * 0.60, radius * 0.095)
	view.draw_rect(guard, GOLD)
	view.draw_rect(
		Rect2(center.x - radius * 0.055, guard_y + radius * 0.095, radius * 0.11, radius * 0.25),
		Color("#5a4630")
	)
	view.draw_circle(Vector2(center.x, guard_y + radius * 0.38), radius * 0.072, GOLD)


static func _draw_spirit_orb(view: Control, token_center: Vector2, radius: float, face: Color) -> void:
	var center := token_center + Vector2(0.0, radius * 0.22)
	view.draw_circle(center, radius * 0.30, Color(0.62, 0.90, 0.82, 0.16))
	for i in range(4):
		var angle := TAU * float(i) / 4.0 + PI * 0.25
		var dir := Vector2(cos(angle), sin(angle))
		view.draw_line(
			center + dir * radius * 0.28,
			center + dir * radius * 0.40,
			Color(GOLD.r, GOLD.g, GOLD.b, 0.86),
			maxf(1.0, radius * 0.024),
			true
		)

	view.draw_circle(center, radius * 0.205, Color("#bfe3d4"))
	view.draw_circle(center + Vector2(radius * 0.070, -radius * 0.035), radius * 0.165, face)
	view.draw_circle(center + Vector2(-radius * 0.075, -radius * 0.080), radius * 0.034, Color(1.0, 1.0, 1.0, 0.85))
	view.draw_arc(center, radius * 0.205, 0.0, TAU, 40, GOLD, maxf(1.0, radius * 0.026), true)


static func _hp_font() -> SystemFont:
	if _hp_font_resource == null:
		_hp_font_resource = HP_BADGE.make_font()
	return _hp_font_resource


static func _draw_crown(view: Control, token_center: Vector2, radius: float, ring: Color) -> void:
	var cx := token_center.x
	var base_y := token_center.y - radius * 0.83
	var crown_w := radius * 0.44
	var crown_h := radius * 0.46
	var crown := PackedVector2Array([
		Vector2(cx - crown_w, base_y),
		Vector2(cx - crown_w * 0.76, base_y - crown_h * 0.52),
		Vector2(cx - crown_w * 0.38, base_y - crown_h * 0.20),
		Vector2(cx, base_y - crown_h),
		Vector2(cx + crown_w * 0.38, base_y - crown_h * 0.20),
		Vector2(cx + crown_w * 0.76, base_y - crown_h * 0.52),
		Vector2(cx + crown_w, base_y),
	])
	view.draw_colored_polygon(crown, GOLD)
	var outline := PackedVector2Array(crown)
	outline.append(crown[0])
	view.draw_polyline(outline, Color(0.34, 0.24, 0.12, 0.80), maxf(1.0, radius * 0.026), true)
	view.draw_rect(
		Rect2(cx - crown_w, base_y, crown_w * 2.0, maxf(1.5, radius * 0.070)),
		GOLD.darkened(0.12)
	)
	view.draw_circle(Vector2(cx, base_y - crown_h * 0.50), maxf(1.5, radius * 0.055), ring)


static func _make_box(bg: Color, border: Color, radius: int, border_width := 0) -> StyleBoxFlat:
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
