extends Control

## 救命毫毛「救回」动画（纯程序绘制，不新增外部美术）：
##   0.00–0.18s 致命拦截：淡金涟漪 + 金色细丝螺旋缠上棋子（不出伤害数字 / 不红闪）；
##   0.18–0.62s 金毛腾移：三缕金毛沿一条单弧从棋盘格飞向备战席格；
##   0.62–0.90s 落席回血：金毛聚拢重现棋子（轻缩放回弹），HP 由落席回调静默刷满，淡金墨环扩散消失。
## 只读公开事件给出的坐标/满血值，不读规则、不预测、不改状态。
## 挂在 board 的 TileEffects 层（z 1000，沿用现有层级），180° 翻转只影响传入的格位坐标，
## 金毛自身按屏幕坐标绘制、不旋转。

const TOTAL := 0.90
const T_INTERCEPT := 0.18
const T_FLIGHT := 0.62

const GOLD := Color("#d9b660")
const GOLD_BRIGHT := Color("#fff1bd")
const GOLD_FAINT := Color(0.85, 0.72, 0.42, 0.30)
const INK_SOFT := Color(0.12, 0.10, 0.06, 0.45)

var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _cell := 64.0
var _time := 0.0
var _active := false
var _landed := false
var _board = null
var _on_land := Callable()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_process(false)


## from_global/to_global 为屏幕坐标；play 换算到本层局部坐标。
func play(
	board,
	from_global: Vector2,
	to_global: Vector2,
	cell_size: float,
	on_land: Callable
) -> void:
	var inv: Transform2D = get_global_transform().affine_inverse()
	_from = inv * from_global
	_to = inv * to_global
	_cell = maxf(28.0, cell_size)
	_board = board
	_on_land = on_land
	_time = 0.0
	_landed = false
	_active = true
	name = "HaomaoRescueFX"
	set_process(true)
	queue_redraw()


func duration() -> float:
	return TOTAL


## 重赛/返回大厅：立即停手并释放，不再触发落席回调。
func cancel_play() -> void:
	_active = false
	_landed = true
	set_process(false)
	queue_free()


func _process(delta: float) -> void:
	if not _active:
		return
	_time += delta
	if not _landed and _time >= T_FLIGHT:
		_landed = true
		if _on_land.is_valid():
			_on_land.call()
	if _time >= TOTAL + 0.04:
		_active = false
		set_process(false)
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	if not _active:
		return
	if _time < T_INTERCEPT:
		_draw_intercept(clampf(_time / T_INTERCEPT, 0.0, 1.0))
	elif _time < T_FLIGHT:
		var p := clampf((_time - T_INTERCEPT) / (T_FLIGHT - T_INTERCEPT), 0.0, 1.0)
		_draw_flight(p)
	else:
		var q := clampf((_time - T_FLIGHT) / (TOTAL - T_FLIGHT), 0.0, 1.0)
		_draw_land(q)


## 阶段一：命中帧只画淡金涟漪与细丝螺旋，绝不飘字/红闪。
func _draw_intercept(p: float) -> void:
	var ease := 1.0 - pow(1.0 - p, 2.0)
	var fade := clampf(1.0 - p * 0.35, 0.0, 1.0)
	for i in 2:
		var radius := _cell * (0.16 + 0.30 * ease) + float(i) * _cell * 0.09
		draw_arc(
			_from, radius, 0.0, TAU, 32,
			Color(GOLD_BRIGHT.r, GOLD_BRIGHT.g, GOLD_BRIGHT.b, (0.50 - 0.18 * float(i)) * fade),
			maxf(1.0, _cell * 0.018), true
		)
	draw_circle(_from, _cell * 0.13 * (1.0 - 0.3 * ease), Color(GOLD.r, GOLD.g, GOLD.b, 0.20 * fade))
	_draw_spiral(p, fade)


## 金色细丝螺旋：从棋子中心向外缠绕约 1.6 圈，线宽随进度收细。
func _draw_spiral(p: float, fade: float) -> void:
	var turns := 1.6
	var steps := 26
	var prev := _from
	for i in range(1, steps + 1):
		var t := float(i) / float(steps)
		var angle := t * TAU * turns - PI * 0.5
		var radius := _cell * (0.05 + 0.30 * t) * (0.45 + 0.55 * p)
		var point := _from + Vector2(cos(angle), sin(angle)) * radius
		var alpha := (0.22 + 0.55 * t) * fade
		draw_line(
			prev, point,
			Color(GOLD_BRIGHT.r, GOLD_BRIGHT.g, GOLD_BRIGHT.b, alpha),
			maxf(0.8, _cell * (0.024 - 0.012 * t))
		)
		prev = point


## 阶段二：一条单弧（二次贝塞尔）+ 三缕金毛细丝 + 稀疏光点，不旋转令牌。
func _draw_flight(p: float) -> void:
	var control := (_from + _to) * 0.5 + Vector2(0.0, -maxf(22.0, _cell * 0.62))
	var head := clampf(p * 1.08, 0.0, 1.0)
	var tail := maxf(0.0, head - 0.55)
	var dir := (_to - _from).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.RIGHT
	var normal := Vector2(-dir.y, dir.x)
	for strand in 3:
		var offset := (float(strand) - 1.0) * _cell * 0.075
		_draw_hair(control, tail, head, normal * offset, strand, p)
	for i in 5:
		var u := fmod(head + float(i) * 0.17, 1.0)
		if u < tail or u > head:
			continue
		var point := _bezier(_from, control, _to, u)
		draw_circle(point, maxf(1.2, _cell * 0.028), Color(GOLD_BRIGHT.r, GOLD_BRIGHT.g, GOLD_BRIGHT.b, 0.72))


func _draw_hair(control: Vector2, tail: float, head: float, offset: Vector2, strand: int, p: float) -> void:
	var segs := 12
	var prev := Vector2.ZERO
	for i in range(segs + 1):
		var u := lerpf(tail, head, float(i) / float(segs))
		# 两端收拢、中段散开，三缕始终贴同一条弧线。
		var spread: float = sin(PI * clampf(u, 0.0, 1.0))
		var point := _bezier(_from, control, _to, u) + offset * spread
		if i > 0:
			var alpha := (0.30 + 0.42 * float(i) / float(segs)) * (1.0 - 0.20 * float(strand))
			draw_line(
				prev, point,
				Color(GOLD.r, GOLD.g, GOLD.b, alpha),
				maxf(0.9, _cell * (0.016 - 0.002 * float(strand)))
			)
		prev = point
	var head_pos := _bezier(_from, control, _to, head) + offset * sin(PI * clampf(head, 0.0, 1.0))
	draw_circle(head_pos, maxf(2.0, _cell * 0.04), Color(GOLD_BRIGHT.r, GOLD_BRIGHT.g, GOLD_BRIGHT.b, 0.88 - 0.12 * p))


## 阶段三：金毛聚拢、令牌缩放入回弹、淡金墨环扩散；HP 由 _on_land 静默刷满，此处不飘任何字。
func _draw_land(p: float) -> void:
	var ease := 1.0 - pow(1.0 - p, 3.0)
	var fade := clampf(1.0 - p, 0.0, 1.0)
	var ring := _cell * (0.20 + 0.38 * ease)
	draw_arc(
		_to, ring, 0.0, TAU, 36,
		Color(GOLD_BRIGHT.r, GOLD_BRIGHT.g, GOLD_BRIGHT.b, 0.62 * fade),
		maxf(1.2, _cell * 0.022), true
	)
	draw_arc(
		_to, ring * 0.72, 0.0, TAU, 30,
		Color(INK_SOFT.r, INK_SOFT.g, INK_SOFT.b, 0.40 * fade),
		maxf(1.0, _cell * 0.012), true
	)
	# 轻缩放回弹：0.58 → 1.06 → 1.0，末段淡出交还给真正的备战席视图。
	var scale := 0.58 + 0.48 * ease
	if p > 0.72:
		scale = lerpf(1.06, 1.0, clampf((p - 0.72) / 0.28, 0.0, 1.0))
	var half := _cell * 0.40 * scale
	var rect := Rect2(_to - Vector2(half, half), Vector2(half * 2.0, half * 2.0))
	draw_rect(rect, Color(GOLD_FAINT.r, GOLD_FAINT.g, GOLD_FAINT.b, 0.42 * fade), true)
	draw_rect(rect, Color(GOLD_BRIGHT.r, GOLD_BRIGHT.g, GOLD_BRIGHT.b, 0.78 * fade), false, maxf(1.2, _cell * 0.02))
	for i in 8:
		var angle := TAU * float(i) / 8.0 + 0.4
		var dot := _to + Vector2(cos(angle), sin(angle)) * ring * 0.86
		draw_circle(dot, maxf(1.0, _cell * 0.02 * fade), Color(GOLD_BRIGHT.r, GOLD_BRIGHT.g, GOLD_BRIGHT.b, 0.55 * fade))


func _bezier(a: Vector2, control: Vector2, b: Vector2, t: float) -> Vector2:
	var inv := 1.0 - t
	return a * inv * inv + control * 2.0 * inv * t + b * t * t
