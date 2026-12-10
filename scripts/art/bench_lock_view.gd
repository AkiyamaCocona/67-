extends Control

## 备战席锁格：墨底漆牌 + 金锁梁 + 朱砂价格印。
## 只负责画锁定状态；点击由 BenchView 的 hit 层转发。

const VEIL := Color(0.04, 0.06, 0.045, 0.58)
const PLATE_DARK := Color(0.13, 0.16, 0.13, 0.96)
const PLATE_LIGHT := Color(0.22, 0.26, 0.21, 0.96)
const GOLD := Color(0.78, 0.64, 0.36, 1.0)
const GOLD_DIM := Color(0.62, 0.50, 0.28, 0.85)
const SEAL := Color(0.66, 0.24, 0.17, 0.98)
const PAPER := Color(0.97, 0.92, 0.80, 1.0)

var locked := false
var cost := 0
var _time := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)


func set_lock(value: bool, p_cost: int) -> void:
	locked = value
	cost = maxi(0, p_cost)
	visible = locked
	set_process(locked)
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	if not locked:
		return
	var s := minf(size.x, size.y)
	if s < 8.0:
		return
	_draw_veil()
	var body := _draw_body(s)
	_draw_shackle(body, s)
	_draw_keyhole(body, s)
	_draw_cost_seal(body, s)


func _draw_veil() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), VEIL, true)


## 锁体：上浅下深的漆牌，金色双线勾边；返回锁体矩形供锁梁/锁孔定位。
func _draw_body(s: float) -> Rect2:
	var center := size * 0.5
	var body_w := s * 0.46
	var body_h := s * 0.34
	var body := Rect2(
		center.x - body_w * 0.5,
		center.y - body_h * 0.12,
		body_w,
		body_h
	)
	var box := StyleBoxFlat.new()
	box.bg_color = PLATE_DARK
	box.border_color = GOLD
	box.set_border_width_all(maxi(1, int(s * 0.016)))
	var radius := int(s * 0.06)
	box.corner_radius_top_left = radius
	box.corner_radius_top_right = radius
	box.corner_radius_bottom_left = radius
	box.corner_radius_bottom_right = radius
	draw_style_box(box, body)
	var glint := Rect2(
		body.position + Vector2(body.size.x * 0.08, body.size.y * 0.10),
		Vector2(body.size.x * 0.84, body.size.y * 0.30)
	)
	draw_rect(glint, Color(PLATE_LIGHT.r, PLATE_LIGHT.g, PLATE_LIGHT.b, 0.55), true)
	return body


func _draw_shackle(body: Rect2, s: float) -> void:
	var pulse := 0.5 + 0.5 * sin(_time * 2.2)
	var shine := GOLD.lerp(Color(1.0, 0.88, 0.58, 1.0), pulse * 0.55)
	var shackle_w := body.size.x * 0.62
	var shackle_h := body.size.y * 0.86
	var center := Vector2(body.get_center().x, body.position.y - shackle_h * 0.02)
	var width := maxf(2.0, s * 0.045)
	draw_arc(
		center,
		shackle_w * 0.5,
		PI,
		TAU,
		maxi(12, int(s * 0.14)),
		shine,
		width,
		true
	)
	var leg_x := shackle_w * 0.5
	var leg_top := center.y
	var leg_bottom := body.position.y + body.size.y * 0.10
	draw_line(
		Vector2(center.x - leg_x, leg_top),
		Vector2(center.x - leg_x, leg_bottom),
		shine,
		width,
		true
	)
	draw_line(
		Vector2(center.x + leg_x, leg_top),
		Vector2(center.x + leg_x, leg_bottom),
		shine,
		width,
		true
	)


func _draw_keyhole(body: Rect2, s: float) -> void:
	var key_center := Vector2(body.get_center().x, body.position.y + body.size.y * 0.42)
	var ink := Color(0.05, 0.06, 0.05, 0.95)
	draw_circle(key_center, maxf(2.0, s * 0.055), ink)
	draw_line(
		key_center + Vector2(0, s * 0.035),
		key_center + Vector2(0, s * 0.12),
		ink,
		maxf(2.0, s * 0.035),
		true
	)


func _draw_cost_seal(body: Rect2, s: float) -> void:
	var center := Vector2(body.get_center().x, body.position.y + body.size.y + s * 0.12)
	var radius := s * 0.13
	draw_circle(center, radius, SEAL)
	draw_arc(
		center,
		radius,
		0.0,
		TAU,
		28,
		GOLD_DIM,
		maxf(1.0, s * 0.014),
		true
	)
	var font := ThemeDB.fallback_font
	if font == null:
		return
	var font_size := maxi(10, int(round(s * 0.17)))
	var text := str(cost)
	var text_width := font.get_string_size(
		text, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size
	).x
	draw_string(
		font,
		center + Vector2(-text_width * 0.5, font_size * 0.36),
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size,
		PAPER
	)
