extends Control

## 七十二变到期：原身变回的水墨金环特效（纯表现，不读规则、不改状态）。
## 与令牌翻转同步：金环扩散 + 旋转弧 + 墨点散开，duration 后自动释放。

const GOLD := Color("#e8c878")
const GOLD_LIGHT := Color("#f7e6ad")
const INK := Color(0.10, 0.08, 0.04, 0.90)
const DURATION := 0.44

var _center := Vector2.ZERO
var _base := 64.0
var _time := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 6


func play(board, center_global: Vector2, base_size: float) -> void:
	var inv: Transform2D = get_global_transform().affine_inverse()
	_center = inv * center_global
	_base = maxf(28.0, base_size)
	_time = 0.0
	set_process(true)
	queue_redraw()


func duration() -> float:
	return DURATION


func _process(delta: float) -> void:
	_time += delta
	if _time >= DURATION:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var p := clampf(_time / DURATION, 0.0, 1.0)
	var ease := 1.0 - pow(1.0 - p, 3.0)
	var fade := clampf(1.0 - p, 0.0, 1.0)

	var ring_radius := _base * (0.16 + 0.34 * ease)
	draw_arc(
		_center, ring_radius, 0.0, TAU, 40,
		Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, 0.72 * fade),
		maxf(1.2, _base * 0.024), true
	)
	draw_arc(
		_center, ring_radius * 0.78, 0.0, TAU, 32,
		Color(INK.r, INK.g, INK.b, 0.36 * fade),
		maxf(1.0, _base * 0.012), true
	)

	# 两段旋转弧：表现「变回」时形态流转的方向感。
	var spin := p * PI * 0.9
	for i in 2:
		var start := spin + PI * float(i)
		draw_arc(
			_center, _base * (0.22 + 0.16 * ease), start, start + PI * 0.55, 18,
			Color(GOLD.r, GOLD.g, GOLD.b, 0.62 * fade),
			maxf(1.0, _base * 0.018), true
		)

	# 八枚墨点沿径向散开并淡出。
	for i in 8:
		var angle := TAU * float(i) / 8.0 + 0.35
		var distance := _base * (0.18 + 0.46 * ease)
		var dot := _center + Vector2(cos(angle), sin(angle)) * distance
		draw_circle(dot, _base * (0.022 + 0.010 * fade), Color(INK.r, INK.g, INK.b, 0.42 * fade))
