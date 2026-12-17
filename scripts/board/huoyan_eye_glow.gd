extends Control

## 火眼金睛的双眼爆光层：白热核心 + 金色虹膜光晕 + 向四周散射的光线与星芒。
## 用加色混合让金光在深色棋盘上真正“发光”；纯视图，不读规则、不改状态。
## 由 huoyan_fx.gd 创建并驱动，生命周期跟随父节点。

const GOLD := Color("#f0c96a")
const GOLD_LIGHT := Color("#ffe9a8")
const HOT := Color("#fffdf2")

## 双眼位置由 huoyan_fx 从当前棋子令牌图片自动识别后传入（相对棋子中心、以令牌边长
## 为单位）；未传入时回退到当前猴哥 token.png 的实测双眼位置。两者都含中间偏移，
## 不再假设脸在令牌正中。爆光时横向间距再乘 FLARE_SPREAD 略作夸张。
const DEFAULT_EYES := {
	"left": Vector2(-0.0019, -0.1270),
	"right": Vector2(0.0911, -0.1281),
}

## 12 条放射光线的长度权重（从正上方开始每 30° 一条）：
## 上方与水平方向更长，斜下与正下方更短。
const RAY_WEIGHTS := [
	1.00, 0.70, 0.90, 1.00, 0.75, 0.55,
	0.45, 0.60, 0.85, 1.00, 0.70, 0.55,
]

## 视线爆光时把两眼间距再夸张一点，避免光晕并成一团。
const FLARE_SPREAD := 1.3

var _origin := Vector2.ZERO
var _cell := 64.0
var _eye_left := DEFAULT_EYES["left"]
var _eye_right := DEFAULT_EYES["right"]
var _time := 0.0
var _duration := 0.66


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = mat
	set_process(false)


## origin 为施法者中心的本地坐标；cell 为棋盘格边长；duration 与主特效一致。
## eyes 可传 {left, right} 双眼偏移（单位=令牌边长）；缺省用 DEFAULT_EYES。
func play(origin: Vector2, cell: float, duration: float, eyes := {}) -> void:
	_origin = origin
	_cell = maxf(28.0, cell)
	_duration = maxf(0.1, duration)
	var left: Vector2 = eyes.get("left", DEFAULT_EYES["left"])
	var right: Vector2 = eyes.get("right", DEFAULT_EYES["right"])
	var mid := (left + right) * 0.5
	var half := (right - left) * 0.5
	half.x *= FLARE_SPREAD
	_eye_left = mid - half
	_eye_right = mid + half
	_time = 0.0
	set_process(true)
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	if _time >= _duration:
		set_process(false)
	queue_redraw()


func _draw() -> void:
	var t := clampf(_time / _duration, 0.0, 1.0)
	var env := _envelope(t)
	if env <= 0.0:
		return
	var k := _cell * 0.095
	var left := _origin + _eye_left * _cell
	var right := _origin + _eye_right * _cell
	_draw_shared_halo(k, t, env, (left + right) * 0.5)
	_draw_eye(left, k, t, env, -1.0)
	_draw_eye(right, k, t, env, 1.0)


## 亮度包络：前 10% 快速点亮，中段保持，后段余晖衰减。
func _envelope(t: float) -> float:
	return smoothstep(0.0, 0.10, t) * (1.0 - smoothstep(0.55, 1.0, t))


## 单眼：光晕 → 虹膜 → 白热核心 → 眼形/眉线 → 放射光线 → 星芒。
func _draw_eye(c: Vector2, k: float, t: float, env: float, side: float) -> void:
	var flicker := 0.86 + 0.14 * sin(t * 46.0 + side * 1.3)
	var a := env * flicker

	# 大范围金色光晕（由外向内逐层加亮）。
	draw_circle(c, k * 3.1, Color(GOLD, 0.032 * a))
	draw_circle(c, k * 2.2, Color(GOLD, 0.055 * a))
	draw_circle(c, k * 1.45, Color(GOLD, 0.095 * a))
	draw_circle(c, k * 0.95, Color(GOLD, 0.200 * a))

	# 虹膜与白热核心。
	draw_circle(c, k * 0.62, Color(GOLD_LIGHT, 0.40 * a))
	draw_circle(c, k * 0.34, Color(GOLD_LIGHT, 0.72 * a))
	draw_circle(c, k * 0.19, Color(HOT, 0.95 * a))
	draw_circle(c, k * 0.09, Color(1, 1, 1, a))

	# 上挑的眼眶（双线）与下眼睑。
	draw_arc(
		c, k * 0.82, PI * 1.06, PI * 1.94, 20,
		Color(GOLD_LIGHT, 0.95 * a), maxf(1.6, k * 0.13), true
	)
	draw_arc(
		c, k * 0.62, PI * 1.14, PI * 1.86, 16,
		Color(GOLD_LIGHT, 0.55 * a), maxf(1.0, k * 0.05), true
	)
	draw_arc(
		c, k * 0.60, PI * 0.22, PI * 0.78, 12,
		Color(GOLD, 0.60 * a), maxf(1.0, k * 0.06), true
	)
	# 眉线：外高内低，做出凌厉眼神。
	draw_line(
		c + Vector2(side * k * 0.98, -k * 0.40),
		c + Vector2(side * k * 0.20, -k * 0.82),
		Color(GOLD_LIGHT, 0.85 * a), maxf(1.2, k * 0.09), true
	)
	# 外眼角上扬的火舌。
	var corner := c + Vector2(side * k * 0.80, -k * 0.28)
	draw_line(
		corner, corner + Vector2(side * k * 0.55, -k * 0.50),
		Color(GOLD_LIGHT, 0.55 * a), maxf(1.0, k * 0.06), true
	)
	draw_line(
		corner + Vector2(side * k * 0.20, -k * 0.18),
		corner + Vector2(side * k * 0.30, -k * 0.72),
		Color(GOLD, 0.38 * a), maxf(1.0, k * 0.04), true
	)

	# 放射光线：每帧轻微摆动，长度呼吸；宽晕 + 锐线两层，长光线更粗。
	var count := RAY_WEIGHTS.size()
	for i in count:
		var angle := TAU * float(i) / float(count) - PI * 0.5
		angle += sin(t * 9.0 + float(i) * 1.7) * 0.05
		var dir := Vector2(cos(angle), sin(angle))
		var weight: float = RAY_WEIGHTS[i]
		var pulse := 0.92 + 0.08 * sin(t * 26.0 + float(i) * 2.1)
		var inner := k * 0.55
		var outer := k * (1.1 + 1.9 * weight) * pulse
		var mid := inner + (outer - inner) * 0.55
		draw_line(
			c + dir * inner, c + dir * outer,
			Color(GOLD, 0.16 * a), maxf(1.2, k * 0.16 * (0.5 + weight * 0.5)), true
		)
		draw_line(
			c + dir * inner, c + dir * mid,
			Color(GOLD_LIGHT, 0.55 * a), maxf(1.0, k * 0.05), true
		)

	# 向外飞散的星芒碎光。
	for i in 8:
		var phase := fmod(t * 1.7 + float(i) * 0.37, 1.0)
		var spark_angle := TAU * float(i) / 8.0 + 0.35
		var spark_dir := Vector2(cos(spark_angle), sin(spark_angle))
		var pos := c + spark_dir * k * lerpf(0.9, 3.4, phase)
		_draw_spark(pos, k * 0.10 * (1.0 - phase), a * (1.0 - phase) * 0.9)


## 双眼共享的逆光与起手冲击环，让整枚令牌被金光罩住。
func _draw_shared_halo(k: float, t: float, env: float, mid: Vector2) -> void:
	var breathe := 0.9 + 0.1 * sin(t * 20.0)
	draw_circle(mid, k * 4.4 * breathe, Color(GOLD, 0.035 * env))
	draw_circle(mid, k * 3.0 * breathe, Color(GOLD, 0.050 * env))
	var wave := clampf(t / 0.30, 0.0, 1.0)
	if wave > 0.0 and wave < 1.0:
		var radius := k * lerpf(0.4, 3.6, 1.0 - pow(1.0 - wave, 2.0))
		draw_arc(
			mid, radius, 0.0, TAU, 40,
			Color(GOLD_LIGHT, 0.50 * (1.0 - wave) * env),
			maxf(1.2, k * 0.06), true
		)


## 四角星芒：横竖两道细光 + 中心亮点，避免极小多边形的三角化问题。
func _draw_spark(pos: Vector2, size: float, alpha: float) -> void:
	if size <= 0.0 or alpha <= 0.0:
		return
	var col := Color(GOLD_LIGHT, alpha)
	draw_line(
		pos + Vector2(0.0, -size * 2.4), pos + Vector2(0.0, size * 2.4),
		col, maxf(1.0, size * 0.6), true
	)
	draw_line(
		pos + Vector2(-size * 1.3, 0.0), pos + Vector2(size * 1.3, 0.0),
		Color(GOLD, alpha * 0.75), maxf(1.0, size * 0.4), true
	)
	draw_circle(pos, maxf(0.6, size * 0.8), col)
