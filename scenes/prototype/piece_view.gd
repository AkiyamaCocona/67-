extends Control

## 2D 平面棋子：圆角方形边框 + 内部棋子肖像。
## 阴影、选中框、攻击缩放、命中粒子只做层次感，不做 3D 模型。

const GOLD := Color("#c8a45e")
const PLAYER_FRAME := Color("#2a2f28")
const ENEMY_FRAME := Color("#2a1714")
const PLAYER_BORDER := Color("#c8a45e")
const ENEMY_BORDER := Color("#a8643e")

var unit = null
var is_player := true
var selected := false
var hovered := false

var _portrait: Texture2D
var _particles: CPUParticles2D
var _flash_tween: Tween
var _attack_tween: Tween


func setup(p_unit, p_is_player: bool) -> void:
	unit = p_unit
	is_player = p_is_player
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_load_portrait()
	_build_particles()
	resized.connect(_refresh_layout)
	_refresh_layout()


func _load_portrait() -> void:
	if unit == null:
		return
	var path := "res://assets/art/pieces/%s/%s/icon.svg" % [str(unit.faction), str(unit.def_id)]
	if ResourceLoader.exists(path):
		_portrait = load(path)


func _build_particles() -> void:
	_particles = CPUParticles2D.new()
	_particles.one_shot = true
	_particles.emitting = false
	_particles.amount = 14
	_particles.lifetime = 0.45
	_particles.explosiveness = 1.0
	_particles.direction = Vector2(0, -1)
	_particles.spread = 180.0
	_particles.gravity = Vector2(0, 220)
	_particles.initial_velocity_min = 40.0
	_particles.initial_velocity_max = 120.0
	_particles.scale_amount_min = 2.0
	_particles.scale_amount_max = 4.0
	_particles.color = GOLD
	add_child(_particles)


func _refresh_layout() -> void:
	pivot_offset = size * 0.5
	if _particles != null:
		_particles.position = size * 0.5
	queue_redraw()


func set_selected(value: bool) -> void:
	selected = value
	queue_redraw()


func set_hovered(value: bool) -> void:
	hovered = value
	queue_redraw()


func refresh() -> void:
	queue_redraw()


func play_hit() -> void:
	if _particles != null:
		_particles.restart()
		_particles.emitting = true
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	modulate = Color(1.8, 1.8, 1.8, 1.0)
	_flash_tween = create_tween()
	_flash_tween.tween_property(self, "modulate", Color.WHITE, 0.22)


func play_attack() -> void:
	if _attack_tween != null and _attack_tween.is_valid():
		_attack_tween.kill()
	scale = Vector2.ONE
	_attack_tween = create_tween()
	_attack_tween.tween_property(self, "scale", Vector2(1.10, 1.10), 0.08) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_attack_tween.tween_property(self, "scale", Vector2.ONE, 0.16) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func play_move(target_position: Vector2, duration := 0.22) -> void:
	var tween := create_tween()
	tween.tween_property(self, "position", target_position, duration) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)


func _draw() -> void:
	if unit == null:
		return

	var s := minf(size.x, size.y)
	var frame := Rect2((size - Vector2(s, s)) * 0.5 + Vector2(2, 2), Vector2(s - 4, s - 4))
	var radius := maxi(4, int(s * 0.14))
	var frame_bg := PLAYER_FRAME if is_player else ENEMY_FRAME
	var border := PLAYER_BORDER if is_player else ENEMY_BORDER

	# 2D 软阴影：偏移 + 多层，制造轻微浮起感。
	for i in range(4):
		var alpha := 0.16 - float(i) * 0.032
		var grow := float(i) * 2.0
		var shadow_rect := Rect2(
			frame.position + Vector2(2, 4 + grow),
			frame.size + Vector2(grow, grow)
		)
		draw_style_box(_make_box(Color(0, 0, 0, alpha), Color(0, 0, 0, 0), radius + i), shadow_rect)

	draw_style_box(_make_box(frame_bg, border, radius, 3), frame)

	var inset := maxf(5.0, s * 0.09)
	var inner := Rect2(
		frame.position + Vector2(inset, inset),
		frame.size - Vector2(inset * 2.0, inset * 2.0)
	)
	draw_style_box(_make_box(Color("#141a16"), Color(0, 0, 0, 0), maxi(2, radius - 3)), inner)

	if _portrait != null:
		draw_texture_rect(_portrait, inner, false)
	else:
		_draw_fallback_portrait(inner)

	# 稀有度角标（1–5 星）
	var badge_radius := maxf(7.0, s * 0.105)
	var badge_center := frame.position + Vector2(badge_radius + 5.0, badge_radius + 5.0)
	draw_circle(badge_center, badge_radius, Color("#1b211d"))
	draw_arc(badge_center, badge_radius, 0, TAU, 28, border, 1.5, true)
	var font: Font = ThemeDB.fallback_font
	draw_string(
		font,
		badge_center + Vector2(-badge_radius * 0.38, badge_radius * 0.40),
		str(unit.rarity),
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		maxi(10, int(badge_radius * 1.35)),
		border
	)

	if selected:
		draw_style_box(_make_box(Color(0, 0, 0, 0), GOLD, radius + 2, 3), frame.grow(4))
	elif hovered:
		draw_style_box(
			_make_box(Color(0, 0, 0, 0), Color(GOLD.r, GOLD.g, GOLD.b, 0.58), radius + 1, 2),
			frame.grow(2)
		)

	# HP 条
	var hp_ratio := clampf(float(unit.hp) / float(maxi(1, unit.max_hp)), 0.0, 1.0)
	var bar_w := frame.size.x * 0.72
	var bar_h := maxf(4.0, s * 0.055)
	var bar_pos := Vector2(frame.position.x + (frame.size.x - bar_w) * 0.5, frame.position.y + frame.size.y - bar_h - 5.0)
	draw_rect(Rect2(bar_pos, Vector2(bar_w, bar_h)), Color(0, 0, 0, 0.55))
	draw_rect(
		Rect2(bar_pos, Vector2(bar_w * hp_ratio, bar_h)),
		Color("#98d18f") if is_player else Color("#e07a66")
	)


func _draw_fallback_portrait(rect: Rect2) -> void:
	var center := rect.position + Vector2(rect.size.x * 0.5, rect.size.y * 0.42)
	var head_r := rect.size.x * 0.20
	var skin := Color("#e6c9a8")
	var armor := Color("#3f6b55") if is_player else Color("#5b241d")
	var accent := GOLD if is_player else Color("#a8643e")

	draw_circle(center, head_r, skin)
	draw_circle(center + Vector2(0, -head_r * 0.28), head_r * 0.92, Color("#242b24"))

	var shoulders := PackedVector2Array([
		rect.position + Vector2(rect.size.x * 0.18, rect.size.y * 0.96),
		rect.position + Vector2(rect.size.x * 0.30, rect.size.y * 0.62),
		rect.position + Vector2(rect.size.x * 0.50, rect.size.y * 0.55),
		rect.position + Vector2(rect.size.x * 0.70, rect.size.y * 0.62),
		rect.position + Vector2(rect.size.x * 0.82, rect.size.y * 0.96),
	])
	draw_colored_polygon(shoulders, armor)

	draw_line(
		rect.position + Vector2(rect.size.x * 0.24, rect.size.y * 0.96),
		rect.position + Vector2(rect.size.x * 0.78, rect.size.y * 0.30),
		accent,
		maxf(3.0, rect.size.x * 0.055)
	)
	draw_circle(center + Vector2(-head_r * 0.35, head_r * 0.08), maxf(1.5, head_r * 0.08), Color("#242b24"))
	draw_circle(center + Vector2(head_r * 0.35, head_r * 0.08), maxf(1.5, head_r * 0.08), Color("#242b24"))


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
