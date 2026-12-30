extends Control

## 治疗「续杯」/ 回合开始「临时金币」柔和光环一次性表现（纯程序绘制，无外部美术 / 无新 shader）：
## 目标格：淡色调外扩光环（双环）+ 中心柔光 + 4 枚上浮光点；
## 治疗满血（healed==0）用 0.25s 短促轻光环；临时金币用暖金色 0.50s；
## 不晃屏、不闪白、无音效、不旋转文字；挂在 board 的 TileEffects 层（z 1000，沿用既有层级）；
## 180° 由传入的格心屏幕坐标自动处理（只翻格位）。

const HEAL_DURATION := 0.55
const ZERO_DURATION := 0.25
const GOLD_DURATION := 0.50
const HEAL_TONE := Color("#8fe08a")
const HEAL_BRIGHT := Color("#e9f6dc")
const GOLD_TONE := Color("#e8c878")
const GOLD_BRIGHT := Color("#fff0c2")
const GOLD := Color("#c9a45f")
const PAPER := Color("#f3ecd7")
const MOTES := 4

var _center := Vector2.ZERO
var _cell := 64.0
var _duration := HEAL_DURATION
var _tone := HEAL_TONE
var _bright := HEAL_BRIGHT
var _time := 0.0
var _active := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 6
	set_process(false)


func play(
	_board,
	center_global: Vector2,
	cell_size: float,
	duration: float = HEAL_DURATION,
	tone: Color = HEAL_TONE,
	bright: Color = HEAL_BRIGHT,
	node_name := "HealFX"
) -> void:
	var local := center_global
	if is_inside_tree():
		local = get_global_transform().affine_inverse() * center_global
	_center = local
	_cell = maxf(24.0, cell_size)
	_duration = maxf(0.05, duration)
	_tone = tone
	_bright = bright
	_time = 0.0
	_active = true
	name = node_name
	if is_inside_tree():
		set_process(true)
		queue_redraw()


func duration() -> float:
	return _duration


func cancel_play() -> void:
	_active = false
	if is_inside_tree():
		set_process(false)
		queue_free()


func _process(delta: float) -> void:
	if not _active:
		return
	_time += delta
	if _time >= _duration:
		_active = false
		set_process(false)
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	if not _active:
		return
	var t := clampf(_time / _duration, 0.0, 1.0)
	var fade_in := clampf(t / 0.12, 0.0, 1.0)
	var fade_out := clampf((1.0 - t) / 0.35, 0.0, 1.0)
	var alpha := minf(fade_in, fade_out)
	if alpha <= 0.0:
		return
	var ease := 1.0 - pow(1.0 - t, 2.0)
	draw_circle(
		_center, _cell * (0.16 + 0.28 * ease),
		Color(_tone.r, _tone.g, _tone.b, 0.10 * alpha * (1.0 - t * 0.6))
	)
	var radius := _cell * (0.12 + 0.36 * ease)
	draw_arc(
		_center, radius, 0.0, TAU, 28,
		Color(_tone.r, _tone.g, _tone.b, 0.72 * alpha),
		maxf(1.0, _cell * 0.042), true
	)
	draw_arc(
		_center, radius * 0.72, 0.0, TAU, 24,
		Color(PAPER.r, PAPER.g, PAPER.b, 0.46 * alpha),
		maxf(1.0, _cell * 0.026), true
	)
	for i in MOTES:
		var angle := -PI * 0.5 + (float(i) - 1.5) * 0.55
		var dir := Vector2(cos(angle), sin(angle))
		var pos := _center + dir * radius * 0.72 + Vector2(0.0, -_cell * 0.10 * ease)
		var size := _cell * 0.038 * (1.0 - 0.25 * t)
		draw_circle(pos, size, Color(_bright.r, _bright.g, _bright.b, 0.85 * alpha))
		draw_arc(
			pos, size, 0.0, TAU, 12,
			Color(GOLD.r, GOLD.g, GOLD.b, 0.65 * alpha),
			maxf(1.0, _cell * 0.016), true
		)
