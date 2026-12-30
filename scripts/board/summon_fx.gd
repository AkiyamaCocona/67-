extends Control

## 贝宁「唤犀」召唤犀玉一次性表现（纯程序绘制，无外部美术 / 无新 shader）：
## 目标格：水墨涟漪外扩 + 宣纸淡环 + 墨线向心汇聚 + 玉色光点/珍珠光聚拢 + 中心玉光轻闪 0.40s；
## 不晃屏、不闪白、无音效、不旋转文字；挂在 board 的 TileEffects 层（z 1000，沿用既有层级），
## 180° 由传入的格心屏幕坐标自动处理（只翻格位）。

const DURATION := 0.40
const SPOKES := 6
const MOTES := 6
const JADE := Color("#bfe3d4")
const JADE_BRIGHT := Color("#eef7f2")
const PAPER := Color("#f3ecd7")
const INK := Color(0.07, 0.09, 0.08, 0.95)
const GOLD := Color("#c9a45f")

var _center := Vector2.ZERO
var _cell := 64.0
var _time := 0.0
var _active := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 6
	set_process(false)


func play(_board, center_global: Vector2, cell_size: float) -> void:
	var inv: Transform2D = get_global_transform().affine_inverse()
	_center = inv * center_global
	_cell = maxf(24.0, cell_size)
	_time = 0.0
	_active = true
	name = "SummonFX"
	set_process(true)
	queue_redraw()


func duration() -> float:
	return DURATION


func cancel_play() -> void:
	_active = false
	set_process(false)
	if is_inside_tree():
		queue_free()


func _process(delta: float) -> void:
	if not _active:
		return
	_time += delta
	if _time >= DURATION:
		_active = false
		set_process(false)
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	if not _active:
		return
	var t := clampf(_time / DURATION, 0.0, 1.0)
	var fade_in := clampf(t / 0.12, 0.0, 1.0)
	var fade_out := clampf((1.0 - t) / 0.30, 0.0, 1.0)
	var alpha := minf(fade_in, fade_out)
	if alpha <= 0.0:
		return
	var ease := 1.0 - pow(1.0 - t, 2.0)
	_draw_ripple(t, ease, alpha)
	_draw_spokes(t, alpha)
	_draw_motes(t, alpha)
	_draw_core(t, alpha)


## 宣纸淡晕 + 外扩水墨涟漪环（内环稍慢半拍）。
func _draw_ripple(t: float, ease: float, alpha: float) -> void:
	draw_circle(_center, _cell * (0.16 + 0.26 * ease),
		Color(PAPER.r, PAPER.g, PAPER.b, 0.10 * alpha * (1.0 - t * 0.6)))
	var radius := _cell * (0.14 + 0.34 * ease)
	draw_arc(_center, radius, 0.0, TAU, 30,
		Color(INK.r, INK.g, INK.b, 0.55 * alpha),
		maxf(1.0, _cell * 0.040), true)
	draw_arc(_center, radius * 0.74, 0.0, TAU, 26,
		Color(PAPER.r, PAPER.g, PAPER.b, 0.46 * alpha),
		maxf(1.0, _cell * 0.028), true)


## 墨线向心汇聚：六条短墨线从外向内收束。
func _draw_spokes(t: float, alpha: float) -> void:
	for i in SPOKES:
		var angle := TAU * float(i) / float(SPOKES) + PI * 0.25
		var dir := Vector2(cos(angle), sin(angle))
		var dist := _cell * 0.44 * (1.0 - t)
		var length := _cell * 0.13 * (1.0 - t * 0.4)
		draw_line(
			_center + dir * (dist + length),
			_center + dir * dist,
			Color(INK.r, INK.g, INK.b, 0.40 * alpha),
			maxf(1.0, _cell * 0.026), true
		)


## 玉色光点：沿罗盘弧线向中心聚拢，带高光小点。
func _draw_motes(t: float, alpha: float) -> void:
	for i in MOTES:
		var angle := TAU * float(i) / float(MOTES) + float(i) * 0.35
		var dir := Vector2(cos(angle), sin(angle))
		var dist := _cell * (0.40 - 0.30 * (1.0 - pow(1.0 - t, 2.0)))
		var pos := _center + dir * dist
		var size := _cell * 0.050 * (1.0 - 0.25 * t)
		draw_circle(pos, size, Color(JADE.r, JADE.g, JADE.b, 0.88 * alpha))
		draw_arc(pos, size, 0.0, TAU, 14,
			Color(GOLD.r, GOLD.g, GOLD.b, 0.70 * alpha),
			maxf(1.0, _cell * 0.018), true)
		draw_circle(pos + Vector2(-size * 0.30, -size * 0.30), size * 0.38,
			Color(JADE_BRIGHT.r, JADE_BRIGHT.g, JADE_BRIGHT.b, 0.90 * alpha))


## 中心落点：玉光轻闪 + 金色细环（后半段淡出，不闪白）。
func _draw_core(t: float, alpha: float) -> void:
	var pulse := clampf((t - 0.35) / 0.35, 0.0, 1.0)
	if pulse <= 0.0:
		return
	var core_alpha := alpha * (1.0 - pulse * 0.7)
	draw_circle(_center, _cell * 0.085 * (1.0 + 0.35 * pulse),
		Color(JADE.r, JADE.g, JADE.b, 0.36 * core_alpha))
	draw_arc(_center, _cell * (0.12 + 0.10 * pulse), 0.0, TAU, 20,
		Color(GOLD.r, GOLD.g, GOLD.b, 0.62 * core_alpha),
		maxf(1.0, _cell * 0.030), true)
