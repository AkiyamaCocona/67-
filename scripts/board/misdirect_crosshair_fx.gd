extends Control

## 被动「误打误撞」准星游走动画（纯程序绘制，无外部美术）：
##   0.00–0.15s 原目标格（chosen_cell）朱红准星亮起；
##   0.15–0.60s 在敌方存活单位间跳 3 跳（每跳 0.15s，缺单位时平滑移到实际目标）；
##   0.60–0.80s 落实际目标格（actual_cell / 实际目标单位中心）定格；
##   0.80–0.88s 轻闪收束；总时长 0.88s（入队 estimate 0.9s，队列 1s 超时兜底 + 全锁）。
## 只读公开事件 / 屏幕坐标（board.*_global_center 已按 180° 翻转自动换算）；
## 不旋转文字/贴图、不晃屏、无音效、不改语义边框/控件位置。reset()/cancel_play 清除。

const T_SHOW := 0.15
const T_HOPS := 0.45
const T_HOLD := 0.20
const T_FLASH := 0.08
const TOTAL := T_SHOW + T_HOPS + T_HOLD + T_FLASH
const ESTIMATE := 0.9

const CROSS := Color("#d2452f")
const CROSS_BRIGHT := Color("#f0d9a0")
const CROSS_SHADOW := Color(0.11, 0.05, 0.04, 0.62)

var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _hops: Array = []
var _cell := 64.0
var _time := 0.0
var _active := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 7
	set_process(false)


## from_global / to_global / hops_global 均为屏幕坐标；play 换算到本层局部坐标。
func play(board, from_global: Vector2, hops_global: Array, to_global: Vector2, cell_size: float) -> void:
	var inv: Transform2D = get_global_transform().affine_inverse()
	_from = inv * from_global
	_to = inv * to_global
	_hops = []
	for raw in hops_global:
		if typeof(raw) == TYPE_VECTOR2 or typeof(raw) == TYPE_VECTOR2I:
			_hops.append(inv * Vector2(raw))
	_cell = maxf(24.0, cell_size)
	_time = 0.0
	_active = true
	name = "MisdirectCrosshairFX"
	set_process(true)
	queue_redraw()


func duration() -> float:
	return TOTAL


func cancel_play() -> void:
	_active = false
	set_process(false)
	if is_inside_tree():
		queue_free()


func _process(delta: float) -> void:
	if not _active:
		return
	_time += delta
	if _time >= TOTAL:
		_active = false
		set_process(false)
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	if not _active:
		return
	if _time < T_SHOW:
		_draw_at(_from, clampf(_time / 0.06, 0.0, 1.0), 1.0, false)
	elif _time < T_SHOW + T_HOPS:
		_draw_hop((_time - T_SHOW) / T_HOPS)
	elif _time < T_SHOW + T_HOPS + T_HOLD:
		var hold := (_time - T_SHOW - T_HOPS) / T_HOLD
		_draw_at(_to, 1.0, 1.0 + hold * 0.06, false)
	else:
		var flash := clampf((_time - T_SHOW - T_HOPS - T_HOLD) / T_FLASH, 0.0, 1.0)
		var pop := 1.12 - flash * 0.12
		_draw_at(_to, 1.0 - flash, pop, true)


## 3 跳：逐跳从上一落点移到下一跳点（缓出）；无跳点时从原目标平滑滑向实际目标。
func _draw_hop(p: float) -> void:
	var hops := _hops
	if hops.is_empty():
		var pos := _from.lerp(_to, clampf(p, 0.0, 1.0))
		_draw_at(pos, 1.0, 1.0, false)
		return
	var hops_total := 3
	var u := clampf(p, 0.0, 0.9999) * float(hops_total)
	var idx := int(floor(u))
	var local := u - float(idx)
	var prev := _from
	for i in range(mini(idx, hops.size())):
		prev = hops[i]
	var next: Vector2
	if idx < hops.size():
		next = hops[idx]
	elif hops.size() > 0:
		next = hops[mini(idx, hops.size() - 1)]
	else:
		next = _to
	var ease := 1.0 - pow(1.0 - local, 2.0)
	var pos := prev.lerp(next, ease)
	var settle := 1.0 - local * 0.12
	_draw_at(pos, 1.0, settle, local > 0.82)


## 朱红准星：十字 + 细红框 + 双环（仿 attack_arrow_layer._draw_crosshair 样式）。
func _draw_at(center: Vector2, alpha: float, scale: float, bright: bool) -> void:
	if alpha <= 0.0:
		return
	var cell := _cell
	var radius := maxf(20.0, cell * 0.40) * scale
	var a := clampf(alpha, 0.0, 1.0)
	var color := CROSS_BRIGHT if bright else CROSS
	var rect := Rect2(
		center - Vector2(cell, cell) * 0.46,
		Vector2(cell, cell) * 0.92
	)
	draw_rect(rect, Color(CROSS.r, CROSS.g, CROSS.b, 0.52 * a), false, 2.0)

	draw_arc(center, radius * 0.98, 0.0, TAU, 40,
		Color(CROSS.r, CROSS.g, CROSS.b, 0.34 * a), 1.6, true)
	draw_arc(center, radius * 0.60, 0.0, TAU, 40,
		Color(CROSS_SHADOW.r, CROSS_SHADOW.g, CROSS_SHADOW.b, 0.85 * a), 6.0, true)
	draw_arc(center, radius * 0.60, 0.0, TAU, 40,
		Color(color.r, color.g, color.b, a), 2.6, true)
	draw_circle(center, maxf(3.0, cell * 0.040), Color(CROSS_SHADOW.r, CROSS_SHADOW.g, CROSS_SHADOW.b, a))
	draw_circle(center, maxf(2.0, cell * 0.025), Color(color.r, color.g, color.b, a))

	for i in range(4):
		var angle := float(i) * TAU / 4.0
		var dir := Vector2(cos(angle), sin(angle))
		draw_line(
			center + dir * radius * 0.70, center + dir * radius * 1.28,
			Color(CROSS_SHADOW.r, CROSS_SHADOW.g, CROSS_SHADOW.b, 0.90 * a), 5.5, true
		)
		draw_line(
			center + dir * radius * 0.70, center + dir * radius * 1.28,
			Color(color.r, color.g, color.b, a), 2.5, true
		)
	if bright:
		draw_arc(center, radius * 1.22, 0.0, TAU, 40,
			Color(CROSS_BRIGHT.r, CROSS_BRIGHT.g, CROSS_BRIGHT.b, 0.75 * a), 2.0, true)


## 当前准星位置（测试/调试用；视图本地坐标）。
func current_pos() -> Vector2:
	if not _active:
		return Vector2.ZERO
	if _time < T_SHOW:
		return _from
	if _time < T_SHOW + T_HOPS:
		var p := (_time - T_SHOW) / T_HOPS
		if _hops.is_empty():
			return _from.lerp(_to, p)
		var u := clampf(p, 0.0, 0.9999) * 3.0
		var idx := int(floor(u))
		var local := u - float(idx)
		var prev := _from
		for i in range(mini(idx, _hops.size())):
			prev = _hops[i]
		var next: Vector2 = _hops[mini(idx, _hops.size() - 1)] if _hops.size() > 0 else _to
		return prev.lerp(next, 1.0 - pow(1.0 - local, 2.0))
	return _to
