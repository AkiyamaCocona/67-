extends Control

## 定海神针普攻的贴地表现层：棋子腾空投影、落点预警圈、棒子投影、
## 命中冲击波（压扁椭圆）/地面裂纹/水墨金尘。位于棋子视图之下，只做表现。
## 由 dinghai_strike_fx.gd 每帧写入状态并驱动重绘。

const HIT_TIME := 0.32
const IMPACT_FADE := 0.28

const GOLD := Color("#f2dda0")
const GOLD_DEEP := Color("#c7a25c")
const RED_ORANGE := Color("#e0603a")
const INK := Color("#22261f")
const IVORY := Color("#efe6cf")

var elapsed := 0.0
var base_center := Vector2.ZERO
var target := Vector2.ZERO
var token := 64.0
var dir := Vector2.RIGHT
var rod_base := Vector2.ZERO
var rod_tip := Vector2.ZERO
var rod_w := 6.0
var rod_alpha := 0.0
var rod_height := 0.0
var lift := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_process(false)


func sync_state(
	p_elapsed: float, p_base: Vector2, p_target: Vector2, p_token: float,
	p_dir: Vector2, p_rod_base: Vector2, p_rod_tip: Vector2, p_rod_w: float,
	p_rod_alpha: float, p_rod_height: float, p_lift: float
) -> void:
	elapsed = p_elapsed
	base_center = p_base
	target = p_target
	token = p_token
	dir = p_dir
	rod_base = p_rod_base
	rod_tip = p_rod_tip
	rod_w = p_rod_w
	rod_alpha = p_rod_alpha
	rod_height = p_rod_height
	lift = p_lift
	queue_redraw()


func cancel_play() -> void:
	queue_free()


func _draw() -> void:
	if lift > 0.01:
		_draw_attacker_shadow()
	if rod_alpha > 0.01 and rod_height > 0.02:
		_draw_rod_shadow()
	if elapsed > 0.08 and elapsed < HIT_TIME:
		_draw_landing_ring()
	if elapsed >= HIT_TIME:
		_draw_impact(elapsed - HIT_TIME)


## 棋子腾空后留在地面的墨影：随高度缩小变淡。
func _draw_attacker_shadow() -> void:
	var center := base_center + Vector2(0.0, token * 0.30)
	var shrink := lerpf(1.0, 0.52, clampf(lift, 0.0, 1.0))
	var alpha := 0.30 * clampf(lift * 1.5, 0.0, 1.0)
	var rx := token * 0.34 * shrink
	var ry := token * 0.14 * shrink
	draw_colored_polygon(_ellipse_points(center, rx * 1.22, ry * 1.25, 22),
		Color(INK.r, INK.g, INK.b, alpha * 0.35))
	draw_colored_polygon(_ellipse_points(center, rx, ry, 22),
		Color(0.10, 0.11, 0.09, alpha))


## 棒子投在地面上的墨影：离地越高越偏右下、越淡越散。
func _draw_rod_shadow() -> void:
	var height := clampf(rod_height, 0.0, 1.0)
	var offset := Vector2(token * 0.14, token * 0.24) * (0.35 + 0.65 * height)
	var a := rod_base + offset
	var b := rod_tip + offset
	var alpha := 0.22 * rod_alpha * (0.35 + 0.65 * height)
	var width := maxf(2.0, rod_w * 2.0)
	draw_line(a, b, Color(INK.r, INK.g, INK.b, alpha * 0.45), width * 1.9 + 4.0, true)
	draw_line(a, b, Color(0.08, 0.09, 0.07, alpha), width * 1.15, true)


## 下砸前的落点预警：压扁的淡金椭圆圈，随时间收紧变亮。
func _draw_landing_ring() -> void:
	var p := clampf((elapsed - 0.08) / (HIT_TIME - 0.08), 0.0, 1.0)
	var rx := token * lerpf(0.52, 0.40, p)
	var ry := rx * 0.52
	var alpha := (0.16 + 0.26 * p) * clampf((elapsed - 0.08) / 0.06, 0.0, 1.0)
	draw_polyline(_closed_ellipse(target, rx, ry, 26),
		Color(GOLD.r, GOLD.g, GOLD.b, alpha), 1.6, true)
	draw_polyline(_closed_ellipse(target, rx * 0.62, ry * 0.62, 22),
		Color(GOLD_DEEP.r, GOLD_DEEP.g, GOLD_DEEP.b, alpha * 0.55), 1.1, true)


func _draw_impact(u: float) -> void:
	if u > IMPACT_FADE:
		return
	var life := clampf(1.0 - u / IMPACT_FADE, 0.0, 1.0)
	var e := 1.0 - pow(1.0 - clampf(u / 0.26, 0.0, 1.0), 2.0)
	_draw_cracks(u, e, life)
	_draw_shock_rings(u, e, life)
	_draw_dust(u, e, life)


func _draw_cracks(u: float, e: float, life: float) -> void:
	if u > 0.24:
		return
	for i in range(6):
		var ang := -0.35 + TAU * float(i) / 6.0 + (_hash(i + 1.0) - 0.5) * 0.5
		var reach := token * (0.36 + 0.22 * _hash(i + 7.0)) * (0.55 + 0.45 * e)
		var mid := target + Vector2(cos(ang), sin(ang) * 0.52) * reach * 0.55
		mid += Vector2(-sin(ang), cos(ang)) * token * 0.06 * (_hash(i + 3.0) - 0.5)
		var end := target + Vector2(cos(ang), sin(ang) * 0.52) * reach
		var pts := PackedVector2Array([target, mid, end])
		draw_polyline(pts, Color(INK.r, INK.g, INK.b, 0.52 * life), 2.4 * life + 0.6, true)
		draw_polyline(pts, Color(GOLD_DEEP.r, GOLD_DEEP.g, GOLD_DEEP.b, 0.40 * life),
			1.0, true)


func _draw_shock_rings(u: float, e: float, life: float) -> void:
	var rx := token * lerpf(0.28, 1.12, e)
	var ry := rx * 0.52
	var ring_a := 0.78 * pow(life, 1.35)
	draw_polyline(_closed_ellipse(target, rx, ry, 32),
		Color(1.0, 0.94, 0.76, ring_a), 4.6 * life + 0.8, true)
	draw_polyline(_closed_ellipse(target, rx * 0.82, ry * 0.82, 28),
		Color(GOLD.r, GOLD.g, GOLD.b, ring_a * 0.72), 2.6 * life + 0.6, true)
	var u2 := u - 0.04
	if u2 >= 0.0:
		var e2 := 1.0 - pow(1.0 - clampf(u2 / 0.22, 0.0, 1.0), 2.0)
		var rx2 := token * lerpf(0.22, 0.86, e2)
		var a2 := 0.55 * pow(clampf(1.0 - u2 / 0.22, 0.0, 1.0), 1.4)
		draw_polyline(_closed_ellipse(target, rx2, rx2 * 0.52, 26),
			Color(RED_ORANGE.r, RED_ORANGE.g, RED_ORANGE.b, a2), 2.6 * life + 0.5, true)
	if u < 0.24:
		var seal_a := 0.34 * clampf(1.0 - u / 0.24, 0.0, 1.0)
		draw_polyline(_closed_ellipse(target, token * 0.46, token * 0.24, 28),
			Color(GOLD.r, GOLD.g, GOLD.b, seal_a), 1.4, true)


## 水墨金尘：贴地压扁的尘团向外扩散并略向上飘，尘团先墨影后纸白/金芯。
func _draw_dust(u: float, e: float, life: float) -> void:
	for i in range(10):
		var ang := TAU * float(i) / 10.0 + (_hash(i + 11.0) - 0.5) * 0.6
		var dist := token * (0.26 + 0.52 * e) * (0.75 + 0.4 * _hash(i + 17.0))
		var pos := target + Vector2(cos(ang) * dist, sin(ang) * dist * 0.46)
		pos.y -= token * 0.14 * (u / IMPACT_FADE)
		var radius := token * (0.085 + 0.065 * _hash(i + 23.0)) * (0.75 + 0.45 * e)
		var alpha := 0.62 * pow(life, 1.15)
		draw_circle(pos, radius * 1.22, Color(INK.r, INK.g, INK.b, alpha * 0.32))
		draw_circle(pos, radius, Color(IVORY.r, IVORY.g, IVORY.b, alpha * 0.72))
		draw_circle(pos + Vector2(-radius * 0.22, -radius * 0.20), radius * 0.42,
			Color(1.0, 0.88, 0.60, alpha * 0.55))


func _ellipse_points(center: Vector2, rx: float, ry: float, segments: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(segments):
		var ang := TAU * float(i) / float(segments)
		pts.append(center + Vector2(cos(ang) * rx, sin(ang) * ry))
	return pts


func _closed_ellipse(center: Vector2, rx: float, ry: float, segments: int) -> PackedVector2Array:
	var pts := _ellipse_points(center, rx, ry, segments)
	pts.append(pts[0])
	return pts


static func _hash(seed_value: float) -> float:
	return fposmod(sin(seed_value * 12.9898 + 4.1414) * 43758.5453, 1.0)
