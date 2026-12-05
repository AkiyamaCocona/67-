extends Control

# ---------------------------------------------------------------------------
#  Ornaments for the Dunhuang board.
#  Four corner rosettes and four mid-edge lotus medallions sit inside the
#  painted frame band, in the same mineral palette as the tiles.
# ---------------------------------------------------------------------------

const RED_DEEP := Color("#3c1c12")
const BROWN := Color("#552f1c")
const BLUE := Color("#2f6e86")
const BLUE_LIGHT := Color("#5d98a9")
const GREEN := Color("#4f8b70")
const GREEN_LIGHT := Color("#86b49a")
const OCHRE := Color("#d3a145")
const CREAM := Color("#f0e3c4")
const GOLD := Color("#c9a14c")
const GOLD_SOFT := Color(0.788, 0.627, 0.298, 0.42)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func _draw() -> void:
	var s := minf(size.x, size.y)
	if s < 160.0:
		return

	var pad := s * 0.0923
	var corner := pad * 0.50
	var corner_r := pad * 0.225

	_draw_corner_medallion(Vector2(corner, corner), corner_r, 0.0)
	_draw_corner_medallion(Vector2(s - corner, corner), corner_r, PI * 0.5)
	_draw_corner_medallion(Vector2(s - corner, s - corner), corner_r, PI)
	_draw_corner_medallion(Vector2(corner, s - corner), corner_r, -PI * 0.5)

	var edge_r := pad * 0.195
	_draw_lotus_roundel(Vector2(s * 0.5, corner), edge_r, 8, 0.0)
	_draw_lotus_roundel(Vector2(s * 0.5, s - corner), edge_r, 8, PI * 0.25)
	_draw_lotus_roundel(Vector2(corner, s * 0.5), edge_r, 8, PI * 0.125)
	_draw_lotus_roundel(Vector2(s - corner, s * 0.5), edge_r, 8, -PI * 0.125)


func _draw_corner_medallion(center: Vector2, radius: float, rotation: float) -> void:
	# ruyi cloud arcs opening toward the playfield
	draw_arc(center, radius * 1.55, rotation - PI * 0.18, rotation + PI * 1.48, 26, GOLD_SOFT, 1.2, true)
	draw_arc(center, radius * 1.92, rotation + PI * 0.05, rotation + PI * 1.30, 24, GOLD_SOFT, 0.8, true)

	_draw_lotus_roundel(center, radius, 4, rotation + PI * 0.25)

	# small pendant beads at the outer diagonal
	var dir := Vector2(cos(rotation + PI * 0.25), sin(rotation + PI * 0.25))
	for i in range(3):
		var t := 1.45 + float(i) * 0.38
		draw_circle(center + dir * radius * t, radius * 0.11, BROWN)
		draw_circle(center + dir * radius * t, radius * 0.085, CREAM if i == 1 else GOLD)


func _draw_lotus_roundel(center: Vector2, radius: float, petals: int, rotation: float) -> void:
	draw_circle(center, radius * 1.12, Color(BROWN.r, BROWN.g, BROWN.b, 0.92))
	draw_arc(center, radius * 1.12, 0.0, TAU, 30, GOLD, 1.1, true)
	draw_arc(center, radius * 0.96, 0.0, TAU, 28, Color(CREAM.r, CREAM.g, CREAM.b, 0.35), 0.7, true)

	for i in range(petals):
		var angle := rotation + TAU * float(i) / float(petals)
		var petal_color := GREEN if i % 2 == 0 else BLUE
		var petal_light := GREEN_LIGHT if i % 2 == 0 else BLUE_LIGHT
		_draw_petal(center, angle, radius * 0.92, radius * 0.42, petal_color)
		_draw_petal(center, angle, radius * 0.58, radius * 0.26, petal_light)
		_draw_petal(center, angle, radius * 0.34, radius * 0.14, OCHRE)

	draw_circle(center, radius * 0.24, BROWN)
	draw_circle(center, radius * 0.19, GOLD)
	draw_circle(center, radius * 0.12, CREAM)
	draw_circle(center + Vector2(-radius * 0.03, -radius * 0.03), radius * 0.055, OCHRE)

	for i in range(petals * 2):
		var angle := rotation + TAU * float(i) / float(petals * 2) + PI / float(petals * 2)
		var bead_pos := center + Vector2(cos(angle), sin(angle)) * radius * 1.30
		draw_circle(bead_pos, radius * 0.075, BROWN)
		draw_circle(bead_pos, radius * 0.055, GOLD)


func _draw_petal(center: Vector2, angle: float, length: float, width: float, color: Color) -> void:
	var dir := Vector2(cos(angle), sin(angle))
	var perp := Vector2(-dir.y, dir.x)
	var base := center + dir * length * 0.10
	var mid := center + dir * length * 0.52
	var tip := center + dir * length
	var points := PackedVector2Array([
		base,
		mid + perp * width,
		tip,
		mid - perp * width,
	])
	draw_colored_polygon(points, color)
