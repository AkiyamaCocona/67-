extends Control

var progress := 0.0:
	set(value):
		progress = value
		queue_redraw()

var accent := Color(0.855, 0.655, 0.285)
var jade := Color(0.225, 0.455, 0.350)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func play(max_radius: float = 62.0, duration: float = 0.64) -> void:
	set_meta("max_radius", max_radius)
	var tween := create_tween()
	tween.tween_method(_set_progress, 0.0, 1.0, duration) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_callback(queue_free)


func _set_progress(value: float) -> void:
	progress = value


func _draw() -> void:
	var center := size * 0.5
	var max_radius: float = float(get_meta("max_radius", 62.0))
	var fade := pow(maxf(1.0 - progress, 0.0), 1.75)

	var radius_a := 7.0 + max_radius * progress
	var width_a := 0.9 + 2.8 * fade
	draw_arc(center, radius_a, 0.0, TAU, 72, Color(0.060, 0.095, 0.075, 0.26 * fade), width_a + 2.0, true)
	draw_arc(center, radius_a, 0.0, TAU, 72, Color(accent.r, accent.g, accent.b, 0.78 * fade), width_a, true)

	var p2 := clampf((progress - 0.13) / 0.87, 0.0, 1.0)
	var radius_b := 4.0 + max_radius * 0.74 * p2
	var fade_b := pow(1.0 - p2, 1.9)
	draw_arc(center, radius_b, 0.0, TAU, 64, Color(jade.r, jade.g, jade.b, 0.62 * fade_b), 0.8 + 2.1 * fade_b, true)

	# A handful of tiny motes catch the light as the ring expands.
	for i in range(12):
		var angle := TAU * float(i) / 12.0 + 0.31
		var distance := radius_a * (0.62 + 0.22 * sin(float(i) * 2.17))
		var mote_pos := center + Vector2(cos(angle), sin(angle)) * distance
		var mote_size := (0.9 + 1.7 * absf(sin(float(i) * 1.7))) * fade
		var mote_color := accent if i % 3 != 0 else jade
		draw_circle(mote_pos, maxf(mote_size, 0.0), Color(mote_color.r, mote_color.g, mote_color.b, 0.42 * fade))
