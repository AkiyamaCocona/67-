extends Control

## 备战席宝箱：水墨漆箱 + 金箍 + 锁牌 + 稀有度金点。
## 只做显示，不持有规则；右键由 BenchView 转发。

const INK := Color("#1d1813")
const INK_SOFT := Color("#3b2c20")
const WOOD_DARK := Color("#4d3322")
const WOOD := Color("#6d4a2d")
const WOOD_LIGHT := Color("#8a6238")
const GOLD := Color("#c9a45c")
const GOLD_LIGHT := Color("#e6cd92")
const SEAL := Color("#a64230")

var rarity := 1
var _spawn_tween: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_rarity(value: int) -> void:
	rarity = clampi(int(value), 1, 5)
	queue_redraw()


## 宝箱生成：从缩小/轻斜的状态弹回，配合 ChestAnimation 的金色墨环。
func play_spawn() -> void:
	if is_instance_valid(_spawn_tween) and _spawn_tween.is_valid():
		_spawn_tween.kill()
	pivot_offset = size * 0.5
	scale = Vector2(0.32, 0.32)
	rotation = -0.14
	modulate.a = 0.0
	_spawn_tween = create_tween()
	_spawn_tween.set_parallel(true)
	_spawn_tween.tween_property(self, "modulate:a", 1.0, 0.16)
	_spawn_tween.tween_property(self, "scale", Vector2.ONE, 0.40) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_spawn_tween.tween_property(self, "rotation", 0.0, 0.40) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _draw() -> void:
	if size.x < 8.0 or size.y < 8.0:
		return
	var w := size.x * 0.74
	var h := size.y * 0.54
	var x := (size.x - w) * 0.5
	var y := (size.y - h) * 0.5 + size.y * 0.055
	var body := Rect2(x, y + h * 0.30, w, h * 0.70)
	var lid := Rect2(x, y, w, h * 0.42)

	# 落影
	var shadow := Rect2(x - w * 0.06, y + h * 0.92, w * 1.12, h * 0.16)
	var shadow_box := _box(Color(0.02, 0.02, 0.02, 0.30), 4, Color.TRANSPARENT, 0)
	draw_style_box(shadow_box, shadow)

	# 箱体
	draw_style_box(_box(WOOD_DARK, 4, INK, 2), body)
	draw_rect(
		Rect2(body.position.x + 2.0, body.position.y + 2.0, body.size.x - 4.0, body.size.y * 0.26),
		WOOD
	)
	# 箱盖
	var lid_style := _box(WOOD, 6, INK, 2)
	lid_style.corner_radius_bottom_left = 2
	lid_style.corner_radius_bottom_right = 2
	draw_style_box(lid_style, lid)
	draw_rect(
		Rect2(lid.position.x + 2.0, lid.position.y + 2.0, lid.size.x - 4.0, lid.size.y * 0.34),
		WOOD_LIGHT
	)
	# 盖缝
	draw_line(
		Vector2(x + 1.0, y + h * 0.42),
		Vector2(x + w - 1.0, y + h * 0.42),
		Color(INK.r, INK.g, INK.b, 0.86),
		maxf(1.0, h * 0.035)
	)

	# 金箍
	var band_w := maxf(1.6, w * 0.055)
	for t in [0.22, 0.78]:
		var bx: float = x + w * float(t) - band_w * 0.5
		draw_rect(Rect2(bx, y + 1.0, band_w, h - 2.0), GOLD)
		draw_rect(Rect2(bx, y + 1.0, maxf(1.0, band_w * 0.32), h - 2.0), GOLD_LIGHT)
	# 锁牌
	var lock_w := w * 0.20
	var lock_h := h * 0.24
	var lock_rect := Rect2(
		x + (w - lock_w) * 0.5,
		y + h * 0.35,
		lock_w,
		lock_h
	)
	draw_style_box(_box(SEAL, 3, Color(0.30, 0.12, 0.08, 0.95), 1), lock_rect)
	draw_circle(
		lock_rect.position + lock_rect.size * 0.5,
		maxf(1.2, lock_w * 0.16),
		Color(0.95, 0.86, 0.66, 0.95)
	)
	# 提手
	var handle_y := y + h * 0.30
	var handle_w := w * 0.22
	draw_line(
		Vector2(x + (w - handle_w) * 0.5, handle_y),
		Vector2(x + (w + handle_w) * 0.5, handle_y),
		Color(GOLD.r, GOLD.g, GOLD.b, 0.9),
		maxf(1.4, h * 0.045)
	)

	# 稀有度金点（箱盖前沿）
	var dots := clampi(rarity, 1, 5)
	var dot_r := maxf(1.4, w * 0.026)
	var total_w := float(dots - 1) * dot_r * 2.8
	for i in dots:
		var cx: float = x + w * 0.5 - total_w * 0.5 + float(i) * dot_r * 2.8
		draw_circle(Vector2(cx, y + h * 0.58), dot_r, GOLD_LIGHT)
		draw_arc(
			Vector2(cx, y + h * 0.58), dot_r, 0.0, TAU, 12,
			Color(0.25, 0.17, 0.10, 0.85), 1.0
		)


func _box(bg: Color, radius: int, border: Color, width: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.corner_radius_top_left = radius
	box.corner_radius_top_right = radius
	box.corner_radius_bottom_left = radius
	box.corner_radius_bottom_right = radius
	box.border_color = border
	box.border_width_left = width
	box.border_width_top = width
	box.border_width_right = width
	box.border_width_bottom = width
	box.anti_aliasing = true
	box.anti_aliasing_size = 1.0
	return box
