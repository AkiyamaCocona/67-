extends Control

const GOLD := Color(0.840, 0.690, 0.390, 0.48)
const GOLD_SOFT := Color(0.840, 0.690, 0.390, 0.27)
const GEM_DARK := Color(0.060, 0.085, 0.072, 0.95)
const GEM_JADE := Color(0.235, 0.420, 0.325, 1.0)
const GEM_LIGHT := Color(0.700, 0.820, 0.690, 0.70)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func _draw() -> void:
	var s := minf(size.x, size.y)
	if s < 160.0:
		return

	var pad := s * 0.0923
	var corner_offset := pad * 0.47
	var radius := pad * 0.285

	_draw_corner_cloud(Vector2(corner_offset, corner_offset), 0.0, radius)
	_draw_corner_cloud(Vector2(s - corner_offset, corner_offset), PI * 0.5, radius)
	_draw_corner_cloud(Vector2(s - corner_offset, s - corner_offset), PI, radius)
	_draw_corner_cloud(Vector2(corner_offset, s - corner_offset), -PI * 0.5, radius)

	var gem_r := pad * 0.078
	_draw_jade_gem(Vector2(s * 0.5, pad * 0.49), gem_r)
	_draw_jade_gem(Vector2(s * 0.5, s - pad * 0.49), gem_r)
	_draw_jade_gem(Vector2(pad * 0.49, s * 0.5), gem_r)
	_draw_jade_gem(Vector2(s - pad * 0.49, s * 0.5), gem_r)


func _draw_corner_cloud(origin: Vector2, rotation: float, radius: float) -> void:
	draw_set_transform(origin, rotation, Vector2.ONE)

	# main curl, opening toward the playfield
	draw_arc(Vector2(0.0, 0.0), radius, -0.22, PI * 1.48, 30, GOLD, 1.45, true)
	draw_arc(Vector2(0.0, 0.0), radius * 0.68, 0.16, PI * 1.40, 24, GOLD_SOFT, 1.05, true)
	draw_arc(Vector2(0.0, 0.0), radius * 1.16, -0.10, PI * 1.28, 30, GOLD_SOFT, 0.85, true)

	# two smaller ruyi curls on either side
	draw_arc(Vector2(-radius * 0.62, radius * 0.18), radius * 0.42, PI * 0.22, PI * 1.62, 18, GOLD, 1.15, true)
	draw_arc(Vector2(radius * 0.62, radius * 0.18), radius * 0.42, -PI * 0.22, -PI * 1.62, 18, GOLD, 1.15, true)

	# little connecting strokes
	var stem := PackedVector2Array([
		Vector2(-radius * 0.18, radius * 0.08),
		Vector2(-radius * 0.02, radius * 0.72),
		Vector2(radius * 0.38, radius * 0.98),
	])
	draw_polyline(stem, GOLD_SOFT, 1.0, true)

	# jade bead at the heart of the cloud
	draw_circle(Vector2(0.0, 0.0), radius * 0.135, GEM_DARK)
	draw_circle(Vector2(0.0, 0.0), radius * 0.095, GEM_JADE)
	draw_circle(Vector2(-radius * 0.028, -radius * 0.030), radius * 0.034, GEM_LIGHT)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_jade_gem(pos: Vector2, radius: float) -> void:
	draw_circle(pos, radius * 1.70, GEM_DARK)
	draw_circle(pos, radius * 1.43, Color(0.590, 0.465, 0.245, 0.78))
	draw_circle(pos, radius * 1.23, Color(0.900, 0.785, 0.510, 0.72))
	draw_circle(pos, radius, GEM_JADE)
	draw_circle(pos + Vector2(-radius * 0.26, -radius * 0.28), radius * 0.38, GEM_LIGHT)
	draw_arc(pos, radius * 1.76, 0.0, TAU, 28, Color(0.900, 0.760, 0.430, 0.22), 0.9, true)
