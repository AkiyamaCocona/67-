extends Control

## 火眼金睛表现：猴哥双眼爆光 → 金色视线 → 目标金环/显形烟散。
## 纯视图：不读规则、不改状态；不画常驻标记。

const EYE_GLOW_SCRIPT := preload("res://scripts/board/huoyan_eye_glow.gd")
const EYE_GEOMETRY := preload("res://scripts/board/huoyan_eye_geometry.gd")
const GOLD := Color("#e8c878")
const GOLD_LIGHT := Color("#f7e6ad")
const INK := Color(0.10, 0.08, 0.04, 0.90)
const DURATION := 0.66

var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _cell := 64.0
var _revealed := false
var _time := 0.0
var _eye_glow = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 6


func play(
	board,
	from_global: Vector2,
	to_global: Vector2,
	cell_size: float,
	revealed: bool,
	piece := {}
) -> void:
	var inv := get_global_transform().affine_inverse()
	_from = inv * from_global
	_to = inv * to_global
	_cell = maxf(28.0, cell_size)
	_revealed = revealed
	_time = 0.0
	var eyes: Dictionary = EYE_GEOMETRY.view_offsets(piece)
	_eye_glow = EYE_GLOW_SCRIPT.new()
	add_child(_eye_glow)
	_eye_glow.play(_from, _cell, DURATION, eyes)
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
	var t := clampf(_time / DURATION, 0.0, 1.0)
	var ease := 1.0 - pow(1.0 - t, 3.0)
	_draw_beam(ease)
	_draw_target(t, ease)


## 金色视线：从施法者到目标，带一点呼吸宽度。
func _draw_beam(ease: float) -> void:
	var alpha := clampf(ease * 3.0, 0.0, 1.0) * (1.0 - ease * 0.55)
	var width := maxf(1.0, _cell * (0.026 + 0.010 * sin(ease * PI)))
	draw_line(_from, _to, Color(GOLD.r, GOLD.g, GOLD.b, 0.30 * alpha), width * 3.0, true)
	draw_line(_from, _to, Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, 0.80 * alpha), width, true)


## 目标：扩散金环 + 四道短金线；显形时加一点灰白烟散。
func _draw_target(t: float, ease: float) -> void:
	var ring_alpha := clampf(t / 0.10, 0.0, 1.0) * clampf((1.0 - t) / 0.25, 0.0, 1.0)
	if ring_alpha > 0.0:
		var radius := _cell * (0.18 + ease * 0.34)
		draw_arc(
			_to, radius, 0.0, TAU, 40,
			Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, 0.85 * ring_alpha),
			maxf(1.2, _cell * 0.028), true
		)
		for i in 4:
			var angle := TAU * float(i) / 4.0 + PI * 0.25
			var a := _to + Vector2(cos(angle), sin(angle)) * radius * 0.82
			var b := _to + Vector2(cos(angle), sin(angle)) * radius * 1.34
			draw_line(a, b, Color(GOLD.r, GOLD.g, GOLD.b, 0.55 * ring_alpha), 1.5, true)

	if _revealed and t > 0.10:
		var smoke := clampf((t - 0.10) / 0.40, 0.0, 1.0)
		for i in 6:
			var angle := TAU * float(i) / 6.0 + 0.4
			var radius := _cell * (0.16 + smoke * 0.42)
			draw_circle(
				_to + Vector2(cos(angle), sin(angle)) * radius,
				_cell * (0.05 + 0.03 * smoke),
				Color(0.72, 0.74, 0.70, 0.10 * (1.0 - smoke))
			)
