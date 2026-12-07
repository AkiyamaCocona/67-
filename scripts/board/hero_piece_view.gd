extends Control

## 英雄棋子矢量视图：先用 _draw() 画近整格的金框底板，再画底座、圆牌、王冠和徽记。
## 只处理悬停放大与点击转发；规则、移动校验、网络或数据加载都不在这里。

signal hero_pressed(side: String)

const HOVER_SCALE := 1.06
const PRESS_SCALE := 0.97

const GOLD := Color("#c8a45e")
const BONE := Color("#e4ead6")
const INK := Color("#242b24")
const PLAYER_RING := Color("#c8a45e")
const ENEMY_RING := Color("#a64230")
# 英雄棋子的纯色底板：玩家墨绿、敌人暗红；外框统一描金。
const PLAYER_FILL := Color("#35573f")
const ENEMY_FILL := Color("#5b241d")
const CELL_FILL_RATIO := 1.04

var side := "player"
var crest_theme := "ink"
var faction_color := Color("#3f493f")
var active := false

var _hovering := false
var _pressing := false
var _hover_tween: Tween


func _ready() -> void:
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)


func setup(p_side: String, p_theme: String, p_faction_color: Color) -> void:
	side = p_side
	crest_theme = p_theme
	faction_color = p_faction_color
	_set_interactive(false)
	scale = Vector2.ONE
	queue_redraw()


## 当前回合可行动高亮；只影响显示，不改规则。
## 仅可行动的棋子接收鼠标事件，其他棋子让点击穿透到下面的格子。
func set_active(value: bool) -> void:
	if active == value:
		return
	active = value
	_set_interactive(active)
	if not active and (_hovering or _pressing):
		_hovering = false
		_pressing = false
		_tween_scale(1.0)
	queue_redraw()


func _set_interactive(value: bool) -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP if value else Control.MOUSE_FILTER_IGNORE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if value else Control.CURSOR_ARROW


func _on_mouse_entered() -> void:
	if not active:
		return
	_hovering = true
	_refresh_scale(0.12)


func _on_mouse_exited() -> void:
	if not _hovering:
		return
	_hovering = false
	_pressing = false
	_refresh_scale(0.12)


func _gui_input(event: InputEvent) -> void:
	if not active:
		return
	if not (event is InputEventMouseButton) or event.button_index != MOUSE_BUTTON_LEFT:
		return

	if event.pressed:
		_pressing = true
		_refresh_scale(0.07)
		hero_pressed.emit(side)
	elif _pressing:
		_pressing = false
		_refresh_scale(0.12)
	else:
		return
	accept_event()


func _refresh_scale(duration: float) -> void:
	var target := HOVER_SCALE if _hovering else 1.0
	if _pressing:
		target = PRESS_SCALE
	_tween_scale(target, duration)


func _tween_scale(value: float, duration := 0.12) -> void:
	if is_instance_valid(_hover_tween) and _hover_tween.is_valid():
		_hover_tween.kill()
	_hover_tween = create_tween()
	_hover_tween.tween_property(self, "scale", Vector2.ONE * value, duration) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _draw() -> void:
	var s := minf(size.x, size.y)
	if s < 8.0:
		return

	# 棋子边框尽量铺满一个格子：近整格的金色外框 + 纯色底板，
	# 英雄圆牌再绘制在底板上面。
	_draw_frame(s)

	var center := size * 0.5
	var radius := s * 0.30
	var token_center := center + Vector2(0.0, s * 0.03)
	var ring := PLAYER_RING if side == "player" else ENEMY_RING
	var face := _face_color()
	var emblem := BONE if face.get_luminance() < 0.42 else INK

	_draw_shadow(token_center, radius)
	_draw_pedestal(token_center, radius, ring)
	_draw_halo(token_center, radius, ring)
	_draw_token(token_center, radius, ring, face)
	_draw_emblem(token_center, radius, face, emblem)
	_draw_crown(token_center, radius, ring)


func _draw_frame(s: float) -> void:
	var frame := Rect2((size - Vector2(s, s)) * 0.5 + Vector2(1, 1), Vector2(s - 2, s - 2))
	var radius := maxi(5, int(s * 0.11))
	var border_width := maxi(3, int(round(s * 0.045)))
	var fill := PLAYER_FILL if side == "player" else ENEMY_FILL

	# 轻微的接触阴影，让边框从格子里浮起来。
	for i in range(3):
		var grow := float(i) * s * 0.010 + s * 0.006
		var alpha := 0.16 - float(i) * 0.045
		var shadow_rect := Rect2(
			frame.position + Vector2(0.0, s * 0.022),
			frame.size + Vector2(grow, grow)
		)
		draw_style_box(_make_box(Color(0, 0, 0, alpha), Color(0, 0, 0, 0), radius + i), shadow_rect)

	# 第一层：金色外框 + 纯色底板。
	draw_style_box(_make_box(fill, GOLD, radius, border_width), frame)

	# 可行动高亮：外扩一圈半透明金边，不改变棋子本身。
	if active:
		var glow := Rect2(
			frame.position - Vector2(s * 0.014, s * 0.014),
			frame.size + Vector2(s * 0.028, s * 0.028)
		)
		draw_style_box(
			_make_box(Color(GOLD.r, GOLD.g, GOLD.b, 0.10), Color(GOLD.r, GOLD.g, GOLD.b, 0.86),
				radius + 2, maxi(2, border_width)),
			glow
		)

	# 第二层：英雄圆牌绘制在底板上面（见 _draw 调用顺序）。


func _face_color() -> Color:
	if faction_color.get_luminance() < 0.40:
		return faction_color.darkened(0.30)
	return faction_color.lightened(0.24)


func _draw_shadow(token_center: Vector2, radius: float) -> void:
	var ground := token_center + Vector2(0.0, radius * 1.02)
	draw_set_transform(ground, 0.0, Vector2(1.0, 0.38))
	draw_circle(Vector2.ZERO, radius * 1.02, Color(0.02, 0.03, 0.02, 0.22))
	draw_circle(Vector2.ZERO, radius * 0.82, Color(0.02, 0.03, 0.02, 0.20))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_pedestal(token_center: Vector2, radius: float, ring: Color) -> void:
	var ground := token_center + Vector2(0.0, radius * 0.93)
	draw_set_transform(ground, 0.0, Vector2(1.0, 0.36))
	draw_circle(Vector2.ZERO, radius * 1.04, Color(0.04, 0.05, 0.04, 0.85))
	draw_circle(Vector2.ZERO, radius * 0.92, ring.darkened(0.30))
	draw_circle(Vector2.ZERO, radius * 0.78, Color(0.07, 0.09, 0.07, 0.95))
	draw_circle(Vector2.ZERO, radius * 0.66, Color(0.12, 0.15, 0.12, 0.95))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_halo(token_center: Vector2, radius: float, ring: Color) -> void:
	draw_circle(token_center, radius * 1.14, Color(ring.r, ring.g, ring.b, 0.055))
	draw_arc(
		token_center,
		radius * 1.08,
		PI * 1.08,
		PI * 1.92,
		32,
		Color(ring.r, ring.g, ring.b, 0.46),
		maxf(1.0, radius * 0.045),
		true
	)


func _draw_token(token_center: Vector2, radius: float, ring: Color, face: Color) -> void:
	draw_circle(token_center, radius, Color(0.03, 0.04, 0.03, 0.92))
	draw_arc(token_center, radius * 0.965, 0.0, TAU, 64, ring, radius * 0.082, true)
	draw_arc(token_center, radius * 0.885, 0.0, TAU, 64, Color(GOLD.r, GOLD.g, GOLD.b, 0.88), radius * 0.030, true)
	draw_circle(token_center, radius * 0.845, face)
	draw_circle(token_center + Vector2(0.0, radius * 0.10), radius * 0.72, face.darkened(0.14))
	draw_arc(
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
		draw_circle(stud, maxf(1.0, radius * 0.035), Color(GOLD.r, GOLD.g, GOLD.b, 0.85))


func _draw_emblem(token_center: Vector2, radius: float, face: Color, emblem: Color) -> void:
	if crest_theme == "jade":
		_draw_spirit_orb(token_center, radius, face)
	else:
		_draw_sword(token_center, radius, emblem)


func _draw_sword(token_center: Vector2, radius: float, emblem: Color) -> void:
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
	draw_colored_polygon(blade, emblem)
	var outline := PackedVector2Array(blade)
	outline.append(blade[0])
	draw_polyline(outline, Color(0.10, 0.12, 0.10, 0.55), maxf(1.0, radius * 0.022), true)
	draw_line(
		center + Vector2(0.0, -blade_len * 0.82),
		center + Vector2(0.0, blade_len * 0.10),
		Color(GOLD.r, GOLD.g, GOLD.b, 0.90),
		maxf(1.0, radius * 0.022),
		true
	)

	var guard_y := center.y + blade_len * 0.18
	var guard := Rect2(center.x - radius * 0.30, guard_y, radius * 0.60, radius * 0.095)
	draw_rect(guard, GOLD)
	draw_rect(
		Rect2(center.x - radius * 0.055, guard_y + radius * 0.095, radius * 0.11, radius * 0.25),
		Color("#5a4630")
	)
	draw_circle(Vector2(center.x, guard_y + radius * 0.38), radius * 0.072, GOLD)


func _draw_spirit_orb(token_center: Vector2, radius: float, face: Color) -> void:
	var center := token_center + Vector2(0.0, radius * 0.22)
	draw_circle(center, radius * 0.30, Color(0.62, 0.90, 0.82, 0.16))
	for i in range(4):
		var angle := TAU * float(i) / 4.0 + PI * 0.25
		var dir := Vector2(cos(angle), sin(angle))
		draw_line(
			center + dir * radius * 0.28,
			center + dir * radius * 0.40,
			Color(GOLD.r, GOLD.g, GOLD.b, 0.86),
			maxf(1.0, radius * 0.024),
			true
		)

	draw_circle(center, radius * 0.205, Color("#bfe3d4"))
	draw_circle(center + Vector2(radius * 0.070, -radius * 0.035), radius * 0.165, face)
	draw_circle(center + Vector2(-radius * 0.075, -radius * 0.080), radius * 0.034, Color(1.0, 1.0, 1.0, 0.85))
	draw_arc(center, radius * 0.205, 0.0, TAU, 40, GOLD, maxf(1.0, radius * 0.026), true)


func _draw_crown(token_center: Vector2, radius: float, ring: Color) -> void:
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
	draw_colored_polygon(crown, GOLD)
	var outline := PackedVector2Array(crown)
	outline.append(crown[0])
	draw_polyline(outline, Color(0.34, 0.24, 0.12, 0.80), maxf(1.0, radius * 0.026), true)
	draw_rect(
		Rect2(cx - crown_w, base_y, crown_w * 2.0, maxf(1.5, radius * 0.070)),
		GOLD.darkened(0.12)
	)
	draw_circle(Vector2(cx, base_y - crown_h * 0.50), maxf(1.5, radius * 0.055), ring)


func _make_box(bg: Color, border: Color, radius: int, border_width := 0) -> StyleBoxFlat:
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
