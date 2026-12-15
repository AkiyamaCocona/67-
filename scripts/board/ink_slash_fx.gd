extends Control

## 墨锋表现（2026-12-11 重制：一笔斜扫 · 笔毛模拟）：
## 从左下到右上的一整笔书法墨扫：起笔钝厚、中段实心、收笔散成大面积飞白；
## 画完之后整体渐渐淡出。只用墨色。
##
## 笔触由一束笔毛叠出来：中间各毛互相覆盖成实心，边缘与尾端单根毛各自断开，
## 自然形成毛边与飞白。纯视图：不读规则、不改状态；坐标用全局坐标传入，内部转本地。
## 所有偏移/断点由固定哈希决定，不使用随机数。

const TOTAL := 1.00
## 笔头扫过目标的时刻：命中表现（HP、红闪、伤害数字）在这里对齐。
const IMPACT_TIME := 0.12
## 笔头从左下扫到右上的窗口。
const REVEAL_START := 0.02
const REVEAL_TIME := 0.42
## 画完后稍作停留，再整体淡出。
const FADE_START := 0.55
const FADE_TIME := 0.42
## 笔毛数量与每根毛的分段数。
const STRANDS := 22
const SEGMENTS := 24

const INK_DEEP := Color(0.018, 0.022, 0.018)

var _target := Vector2.ZERO
var _start := Vector2.ZERO
var _end := Vector2.ZERO
## 轻微弧度的法线与幅度。
var _normal := Vector2(0.7071, 0.7071)
var _bend := 0.0
## 笔肚半宽（一格棋子宽度的一半）。
var _belly := 45.0
var _time := 0.0
var _impact_callback := Callable()
var _impact_done := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 5


func play(from_global: Vector2, to_global: Vector2, on_impact := Callable()) -> void:
	var inv := get_global_transform().affine_inverse()
	var caster := inv * from_global
	_target = inv * to_global
	var dist := maxf((_target - caster).length(), 1.0)
	var dir := Vector2(1.0, -1.0).normalized()
	_normal = Vector2(-dir.y, dir.x)
	var length := clampf(dist * 3.0, 260.0, 460.0)
	_start = _target - dir * length * 0.5
	_end = _target + dir * length * 0.5
	_bend = clampf(dist * 0.18, 12.0, 40.0)
	_belly = clampf(dist * 0.50, 34.0, 62.0)
	_impact_callback = on_impact
	_impact_done = false
	_time = 0.0
	set_process(true)
	queue_redraw()


func duration() -> float:
	return TOTAL


func _process(delta: float) -> void:
	_time += delta
	if not _impact_done and _time >= IMPACT_TIME:
		_impact_done = true
		if _impact_callback.is_valid():
			_impact_callback.call()
	if _time >= TOTAL:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var head := _ease_out(_phase(REVEAL_START, REVEAL_TIME))
	var fade := 1.0 - _phase(FADE_START, FADE_TIME)
	if head <= 0.01 or fade <= 0.0:
		return
	_draw_start_press(head, fade)
	_draw_bristles(head, fade)
	_draw_splat(head, fade)


# ---------------------------------------------------------------------------
# Layers
# ---------------------------------------------------------------------------

## 起笔钝厚：笔毫按下压出的实心脚跟。
func _draw_start_press(head: float, fade: float) -> void:
	var reach := minf(head, 0.10)
	if reach <= 0.0:
		return
	for i in 3:
		var u := reach * (0.2 + 0.4 * float(i))
		var radius := _belly * (0.34 + 0.10 * float(i)) * (0.7 + 0.3 * _hash(i, 1))
		draw_circle(
			_point(u), radius,
			Color(INK_DEEP.r, INK_DEEP.g, INK_DEEP.b, 0.88 * fade)
		)


## 一束笔毛：中间的毛叠成实心，边缘和尾端的毛各自断续。
func _draw_bristles(head: float, fade: float) -> void:
	for s in STRANDS:
		var lane := lerpf(-1.0, 1.0, float(s) / float(STRANDS - 1))
		var edge := absf(lane)
		var thickness := (2.2 + 2.8 * _hash(s, 2)) * (1.0 - 0.35 * edge)
		var dry_start := 0.42 + 0.40 * _hash(s, 3)
		var tint := 1.0 - 0.25 * edge
		var phase := _hash(s, 4) * TAU
		var strand_head := maxf(0.0, head - 0.035 * _hash(s, 6))
		if strand_head <= 0.0:
			continue
		# 下方的毛更早收笔、上方的毛留得更长，尾巴看起来朝右上收。
		var strand_end := 1.0 - 0.34 * maxf(lane, 0.0) - 0.08 * edge
		for i in SEGMENTS:
			var u0 := strand_head * float(i) / float(SEGMENTS)
			var u1 := strand_head * float(i + 1) / float(SEGMENTS)
			if u0 > strand_end:
				continue
			var load := clampf(1.0 - (u0 - dry_start) / (1.0 - dry_start) * 1.7, 0.0, 1.0)
			if load <= 0.05:
				continue
			if _hash(s * 31 + i, 5) > 0.30 + 0.70 * load:
				continue
			# 越靠尾越干：强制掉一部分短段，让毛与毛之间真的裂开。
			var dryness := clampf((u0 - 0.55) / 0.45, 0.0, 1.0)
			if _hash(s * 57 + i, 7) < dryness * 0.62:
				continue
			var spread0 := _belly * (0.55 + 0.60 * pow(u0, 1.6))
			var spread1 := _belly * (0.55 + 0.60 * pow(u1, 1.6))
			var wobble0 := sin(u0 * 9.0 + phase) * _belly * 0.05 * (0.3 + edge)
			var wobble1 := sin(u1 * 9.0 + phase) * _belly * 0.05 * (0.3 + edge)
			var normal0 := _edge_normal(u0)
			var normal1 := _edge_normal(u1)
			var alpha := 0.78 * tint * load * fade
			draw_line(
				_point(u0) + normal0 * (lane * spread0 + wobble0),
				_point(u1) + normal1 * (lane * spread1 + wobble1),
				Color(INK_DEEP.r, INK_DEEP.g, INK_DEEP.b, alpha),
				thickness * (0.55 + 0.65 * load) * (1.0 - 0.45 * dryness), true
			)


## 命中：笔肚掠过目标时几点墨星。
func _draw_splat(head: float, fade: float) -> void:
	var hit := clampf((head - 0.50) / 0.16, 0.0, 1.0)
	if hit <= 0.0:
		return
	for i in 6:
		var angle := TAU * float(i) / 6.0 + 0.4
		var offset := Vector2(cos(angle), sin(angle)) * _belly \
			* (0.4 + 0.9 * hit) * (0.4 + 0.6 * _hash(i, 8))
		draw_circle(
			_target + offset, (1.4 + 2.4 * _hash(i, 9)) * (1.0 - hit * 0.55),
			Color(INK_DEEP.r, INK_DEEP.g, INK_DEEP.b, 0.42 * fade * (1.0 - hit))
		)


# ---------------------------------------------------------------------------
# Geometry
# ---------------------------------------------------------------------------

## 斜向笔路：中点正好落在目标格，两端各占半程。
func _point(u: float) -> Vector2:
	var t := clampf(u, 0.0, 1.0)
	return _start.lerp(_end, t) + _normal * _bend * sin(PI * t)


func _tangent(u: float) -> Vector2:
	var t := clampf(u, 0.0, 1.0)
	var along := _end - _start
	var across := _normal * _bend * PI * cos(PI * t)
	return (along + across).normalized()


## 笔路在 u 处的横向法线（用于铺开笔毛）。
func _edge_normal(u: float) -> Vector2:
	var tangent := _tangent(u)
	return Vector2(-tangent.y, tangent.x)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _phase(start: float, length: float) -> float:
	return clampf((_time - start) / maxf(length, 0.001), 0.0, 1.0)


func _ease_out(value: float) -> float:
	return 1.0 - pow(1.0 - value, 3.0)


## 固定哈希：同一索引每帧结果一致，避免散点在闪。
func _hash(index: int, salt: int) -> float:
	var value := sin(float(index) * 12.9898 + float(salt) * 78.233) * 43758.5453
	return value - floor(value)
