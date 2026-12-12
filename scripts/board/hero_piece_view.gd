extends Control

## 英雄棋子矢量视图：先用 _draw() 画近整格的金框底板，再画底座、圆牌、王冠和徽记。
## 只处理悬停放大与点击转发；规则、移动校验、网络或数据加载都不在这里。

## 左键按下：只用于攻击长按计时，不立即选中/显示移动格。
signal hero_press_started(side: String)
## 左键松开：短按选中英雄并显示移动格；长按攻击时不会收到。
signal hero_pressed(side: String)
## 指针进入/离开英雄：只用于介绍框等被动提示层。
signal hover_started
signal hover_ended

const HOVER_SCALE := 1.06
const PRESS_SCALE := 0.97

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
const CELL_FILL_RATIO := 1.04
## 攻击箭头从圆形棋子边缘出发；这是相对棋子视图边长的半径比例。
const EDGE_RADIUS_RATIO := 0.34
## 右下角点数生命由共用 HP 徽记绘制；这两个常量保留给既有测试/调用方。
const HP_FULL_COLOR := Color("#f7f7f1")
const HP_HURT_COLOR := Color("#ff5544")
const HP_BADGE := preload("res://scripts/art/hp_badge.gd")
## 左上角展示星级：水墨盾形徽记 + 金色五角星。
const RANK_BADGE := preload("res://scripts/art/hero_rank_badge.gd")
const ACTIVE_GLOW := preload("res://scripts/art/active_glow.gd")
const HIT_FEEDBACK := preload("res://scripts/art/hit_feedback.gd")
const BUFF_FEEDBACK := preload("res://scripts/art/buff_feedback.gd")

var side := "player"
var crest_theme := "ink"
var faction_color := Color("#3f493f")
var active := false
## 仅悬停放大、不接收点击；宝箱强制选择时保留英雄 hover。
var hoverable := false
## 相对当前视角是否为敌方英雄；只影响边框颜色。
var enemy := false

## 英雄当前/最大生命（点数）。hp >= max_hp 时数字显示白色。
var hp := 0
var max_hp := 0
## 左上角展示星级；暂定等于英雄所属方当前商店等级，0 表示不显示。
var stars := 0

const DEATH_FADE_TIME := 0.56

var _hovering := false
var _pressing := false
var _hover_tween: Tween
var _hp_font_resource: SystemFont
## 可行动边框持续动画的累计时间（秒）；只在 active 时推进。
var _anim_time := 0.0
## 受击闪红强度（0–1）；只做表现，不参与规则。
var hit_flash := 0.0
## 受击抖动累计时间；< 0 表示当前没有受击动画。
var _hit_time := -1.0
## 已经施加到 position 上的抖动偏移，用于逐帧增量移动与收尾归位。
var _hit_applied := Vector2.ZERO
## 本次受击强度（按伤害占最大生命比例）；只影响表现。
var _hit_intensity := 1.0
## 增益动画累计时间；< 0 表示当前没有增益动画。
var _buff_time := -1.0
## 本次增益强度（按总加成点）；只影响表现。
var _buff_intensity := 1.0
## 阵亡时的红闪衰减（与受击共用 hit_flash 数值）。
var _death_flash_tween: Tween
## 阵亡动画期间保持视图存在，由 Board 延迟移除。
var dying := false


func _ready() -> void:
	set_process(false)
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)


## 可行动时逐帧推进边框动效；受击/增益动画播放期间也继续走表。
func _process(delta: float) -> void:
	if active:
		_anim_time += delta
		queue_redraw()
	if _hit_time >= 0.0:
		_advance_hit(delta)
	if _buff_time >= 0.0:
		_advance_buff(delta)


func setup(p_side: String, p_theme: String, p_faction_color: Color) -> void:
	side = p_side
	crest_theme = p_theme
	faction_color = p_faction_color
	_set_interactive(false)
	scale = Vector2.ONE
	queue_redraw()


## 圆形棋子边缘半径（显示坐标）；攻击箭头据此从棋子边缘出发。
func edge_radius() -> float:
	return minf(size.x, size.y) * EDGE_RADIUS_RATIO


## 朝向 direction 的圆形边缘点（视图本地坐标）。
func edge_point(direction: Vector2) -> Vector2:
	var center := size * 0.5
	var dir := direction.normalized()
	if dir == Vector2.ZERO:
		return center
	return center + dir * edge_radius()


## 更新英雄点数生命；满血白字、掉血红字。只改显示，不改规则。
func set_hp(value: int, max_value: int) -> void:
	var next_max := maxi(0, max_value)
	var next_hp := clampi(value, 0, next_max)
	if next_hp == hp and next_max == max_hp:
		return
	hp = next_hp
	max_hp = next_max
	queue_redraw()


## 更新左上角展示星级（暂定等于己方商店等级）。只改显示，不改规则。
func set_stars(value: int) -> void:
	var next := clampi(value, 0, RANK_BADGE.MAX_STARS)
	if next == stars:
		return
	stars = next
	queue_redraw()


## 受击表现：与普通棋子同一套红闪 + 冲击环 + 横向抖动；intensity 由伤害占最大生命比例决定。
## 只改显示，不参与规则。
func play_hit(intensity := 1.0) -> void:
	if dying:
		return
	_hit_intensity = clampf(intensity, HIT_FEEDBACK.INTENSITY_MIN, HIT_FEEDBACK.INTENSITY_MAX)
	hit_flash = 1.0
	_hit_time = 0.0
	set_process(true)
	queue_redraw()


## 增益表现：底部金色光晕 + 墨环扩散；gain 为本次总加成点（+ATK + +HP）。
## 只改显示，不参与规则。
func play_buff(gain: int) -> void:
	if dying:
		return
	_buff_intensity = BUFF_FEEDBACK.intensity_for(gain)
	_buff_time = 0.0
	set_process(true)
	queue_redraw()


## 逐帧推进增益动画，播完自动停表。
func _advance_buff(delta: float) -> void:
	_buff_time += delta
	queue_redraw()
	if _buff_time >= BUFF_FEEDBACK.duration(_buff_intensity):
		_buff_time = -1.0
		if not active and _hit_time < 0.0 and not dying:
			set_process(false)


## 逐帧衰减红闪与抖动；抖动以增量方式写进 position，布局若中途改位也能正确收尾。
func _advance_hit(delta: float) -> void:
	_hit_time += delta
	hit_flash = HIT_FEEDBACK.flash_at(_hit_time, _hit_intensity)
	var offset := HIT_FEEDBACK.shake_at(_hit_time, minf(size.x, size.y), _hit_intensity)
	position += offset - _hit_applied
	_hit_applied = offset
	queue_redraw()
	if _hit_time >= HIT_FEEDBACK.flash_time(_hit_intensity):
		_finish_hit()
		if not active and not dying and _buff_time < 0.0:
			set_process(false)


## 立即结束受击动画并把抖动偏移归位。
func _finish_hit() -> void:
	if _hit_time < 0.0:
		return
	position -= _hit_applied
	_hit_applied = Vector2.ZERO
	_hit_time = -1.0


## 英雄阵亡：红色闪光 + 轻微倾倒/缩小/淡出，实际移除由 Board 在动画结束后做。
func play_death() -> void:
	if dying:
		return
	dying = true
	active = false
	_finish_hit()
	set_process(false)
	_set_interactive(false)
	_hovering = false
	_pressing = false
	if is_instance_valid(_hover_tween) and _hover_tween.is_valid():
		_hover_tween.kill()
	if is_instance_valid(_death_flash_tween) and _death_flash_tween.is_valid():
		_death_flash_tween.kill()
	hit_flash = 1.0
	queue_redraw()
	_death_flash_tween = create_tween()
	_death_flash_tween.tween_method(_set_hit_flash, 1.0, 0.0, 0.34) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var tilt := 7.0 if side == "player" else -7.0
	var fall: Tween = create_tween()
	fall.set_parallel(true)
	fall.tween_property(self, "scale", Vector2(0.66, 0.66), DEATH_FADE_TIME) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	fall.tween_property(self, "rotation", deg_to_rad(tilt), DEATH_FADE_TIME) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	fall.tween_property(self, "modulate:a", 0.0, DEATH_FADE_TIME) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## 攻击手势接管长按后，取消按下的缩放下沉。
func cancel_press() -> void:
	if not _pressing:
		return
	_pressing = false
	_refresh_scale(0.10)


func _set_hit_flash(value: float) -> void:
	hit_flash = value
	queue_redraw()


## 这些静态接口保留兼容；实际逻辑在共用 HP 徽记中。
static func hp_text_color(value: int, max_value: int) -> Color:
	return HP_BADGE.hp_text_color(value, max_value)


static func hp_badge_center(view_size: Vector2) -> Vector2:
	return HP_BADGE.badge_center(view_size)


static func hp_badge_radius(view_size: Vector2) -> float:
	return HP_BADGE.badge_radius(view_size)


static func format_hp(value: int) -> String:
	return HP_BADGE.format_hp(value)


## 当前回合可行动高亮；只影响显示，不改规则。
## 仅可行动的棋子接收鼠标事件，其他棋子让点击穿透到下面的格子。
func set_active(value: bool) -> void:
	if active == value:
		return
	active = value
	_set_interactive(active or hoverable)
	set_process(active or _hit_time >= 0.0 or _buff_time >= 0.0)
	if not active and not hoverable and (_hovering or _pressing):
		if _hovering:
			hover_ended.emit()
		_hovering = false
		_pressing = false
		_tween_scale(1.0)
	queue_redraw()


## 宝箱强制选择期间：保留 hover 放大，但不接收点击。
func set_hoverable(value: bool) -> void:
	if hoverable == value:
		return
	hoverable = value
	_set_interactive(active or hoverable)
	if not value and not active and (_hovering or _pressing):
		if _hovering:
			hover_ended.emit()
		_hovering = false
		_pressing = false
		_tween_scale(1.0)
	queue_redraw()


func _set_interactive(value: bool) -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP if value else Control.MOUSE_FILTER_IGNORE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if value else Control.CURSOR_ARROW


## 设置视觉上的敌我归属；敌方英雄用红色边框区分。
func set_enemy(value: bool) -> void:
	if enemy == value:
		return
	enemy = value
	queue_redraw()


func _on_mouse_entered() -> void:
	if not active and not hoverable:
		return
	_hovering = true
	hover_started.emit()
	_refresh_scale(0.12)


func _on_mouse_exited() -> void:
	if not _hovering:
		return
	_hovering = false
	_pressing = false
	hover_ended.emit()
	_refresh_scale(0.12)


func _gui_input(event: InputEvent) -> void:
	if not active:
		return
	if not (event is InputEventMouseButton) or event.button_index != MOUSE_BUTTON_LEFT:
		return

	if event.pressed:
		_pressing = true
		_refresh_scale(0.07)
		hero_press_started.emit(side)
	elif _pressing:
		_pressing = false
		_refresh_scale(0.12)
		hero_pressed.emit(side)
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
	if active:
		var glow_color := BORDER_ENEMY if enemy else BORDER_ACTIVE
		ACTIVE_GLOW.draw_orbit_halo(self, token_center, radius, _anim_time, glow_color)
	_draw_token(token_center, radius, ring, face)
	_draw_emblem(token_center, radius, face, emblem)
	_draw_crown(token_center, radius, ring)
	HP_BADGE.draw(self, size, hp, max_hp, _hp_font())
	# 星级徽记最后画，压在圆牌/金环边缘之上，像别在棋子左上角。
	RANK_BADGE.draw(self, size, stars)
	HIT_FEEDBACK.draw(self, size, hit_flash, _hit_intensity)
	if _buff_time >= 0.0:
		BUFF_FEEDBACK.draw(self, size, _buff_time, _buff_intensity)


func _draw_frame(s: float) -> void:
	var frame := Rect2((size - Vector2(s, s)) * 0.5 + Vector2(1, 1), Vector2(s - 2, s - 2))
	var radius := maxi(5, int(s * 0.11))
	var border_width := maxi(3, int(round(s * 0.045)))
	var fill := PLAQUE_FILL
	var border_color := BORDER_ENEMY if enemy else (BORDER_ACTIVE if active else GOLD)

	# 可行动英雄：底板外侧的呼吸光晕。
	if active:
		ACTIVE_GLOW.draw_aura(self, frame, float(radius), float(border_width), _anim_time, border_color)

	# 轻微的接触阴影，让边框从格子里浮起来。
	for i in range(3):
		var grow := float(i) * s * 0.010 + s * 0.006
		var alpha := 0.16 - float(i) * 0.045
		var shadow_rect := Rect2(
			frame.position + Vector2(0.0, s * 0.022),
			frame.size + Vector2(grow, grow)
		)
		draw_style_box(_make_box(Color(0, 0, 0, alpha), Color(0, 0, 0, 0), radius + i), shadow_rect)

	# 第一层：外框 + 纯色底板；边框颜色随敌我与行动状态变化。
	draw_style_box(_make_box(fill, border_color, radius, border_width), frame)
	if active:
		ACTIVE_GLOW.draw_frame_fx(self, frame, float(radius), float(border_width), _anim_time, border_color)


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
	var breath := 0.0
	if active:
		breath = 0.5 + 0.5 * sin(TAU * _anim_time / ACTIVE_GLOW.AURA_PERIOD)
	draw_circle(token_center, radius * 1.14, Color(ring.r, ring.g, ring.b, 0.055 + breath * 0.035))
	draw_arc(
		token_center,
		radius * 1.08,
		PI * 1.08,
		PI * 1.92,
		32,
		Color(ring.r, ring.g, ring.b, 0.46 + breath * 0.24),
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


func _hp_font() -> SystemFont:
	if _hp_font_resource == null:
		_hp_font_resource = HP_BADGE.make_font()
	return _hp_font_resource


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
