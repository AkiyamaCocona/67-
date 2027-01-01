extends Control

## 通用「冻结」冰封 / 到期 / 清除表现（纯程序绘制，无外部图 / 无新 shader）：
## 施加时青蓝霜环 + 六向冰晶；到期/清除时霜纹淡出。不锁输入、不晃屏、不闪白、无音效。
## 挂 board 的 TileEffects 层（z 1000 内 z_index = 9）；180° 只翻格位坐标。

const DURATION := 0.50
const Z_INDEX := 9
const FROST := Color("#7cb9d4")
const FROST_BRIGHT := Color("#d7eff7")
const INK := Color("#2b2b2b")

var _center := Vector2.ZERO
var _cell := 64.0
var _time := 0.0
var _active := false
var _applied := true


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = Z_INDEX
	set_process(false)


func play(board, center_global: Vector2, cell_size: float, applied: bool) -> void:
	if board != null and is_inside_tree():
		_center = get_global_transform().affine_inverse() * center_global
	else:
		_center = center_global
	_cell = maxf(24.0, cell_size)
	_time = 0.0
	_active = true
	_applied = applied
	name = "FreezeFX"
	if is_inside_tree():
		set_process(true)
		queue_redraw()


func duration() -> float:
	return DURATION


func cancel_play() -> void:
	_active = false
	if is_inside_tree():
		set_process(false)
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
	var p := clampf(_time / DURATION, 0.0, 1.0)
	var alpha := sin(p * PI) * 0.9
	if not _applied:
		alpha *= 0.65
	var color := Color(FROST.r, FROST.g, FROST.b, alpha)
	var bright := Color(FROST_BRIGHT.r, FROST_BRIGHT.g, FROST_BRIGHT.b, alpha)
	var outer := _cell * (0.30 + (0.10 * p if _applied else -0.08 * p))
	draw_arc(_center, outer, 0.0, TAU, 32, color, maxf(1.5, _cell * 0.04))
	draw_arc(_center, outer * 0.72, 0.0, TAU, 28, bright, maxf(1.0, _cell * 0.025))
	for i in 6:
		var angle := TAU * float(i) / 6.0 + (0.25 * p if _applied else 0.0)
		var dir := Vector2(cos(angle), sin(angle))
		var inner := dir * outer * 0.66
		var tip := dir * outer * 1.04
		draw_line(_center + inner, _center + tip, bright, maxf(1.0, _cell * 0.025))
		draw_circle(_center + tip, maxf(1.0, _cell * 0.03), color)
	if _applied:
		draw_string(get_theme_default_font(), _center + Vector2(-_cell * 0.15, _cell * 0.11),
			"冻", HORIZONTAL_ALIGNMENT_LEFT, -1.0,
			int(maxf(12.0, _cell * 0.30)), Color(INK.r, INK.g, INK.b, alpha))
