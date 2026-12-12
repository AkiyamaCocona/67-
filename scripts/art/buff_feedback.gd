extends RefCounted

## 普通棋子与英雄共用的增益反馈（方案第 3、4 层）：
## - 光晕：棋子底部涌起淡金柔光，向上收拢，金色小光点随之上飘；
## - 墨环：金色墨环从棋子中心向外扩散并淡出，大档再补一圈延迟内环。
## 强度按本次总加成点（+ATK + +HP）分档；纯参数与绘制，不持有节点、不读规则。

const GOLD := Color("#e8c66a")
const GOLD_LIGHT := Color("#f4e2a8")
const INK := Color("#2a2416")

const GLOW_BASE := 0.34
const GLOW_GAIN := 0.10
const RING_BASE := 0.26
const RING_GAIN := 0.08
const INTENSITY_MIN := 0.35
const INTENSITY_MAX := 1.1
## 总加成点达到该值时强度封顶（+1/+1 = 2 点，+10/+10 = 20 点）。
const GAIN_FOR_FULL := 8.0
## 超过该强度视为大档：墨环加第二圈、光点更多。
const BIG_TIER := 0.55


## 本次总加成点 → 强度：开方映射，小加成也看得见，大加成迅速接近满档。
static func intensity_for(gain: int) -> float:
	var ratio := clampf(float(maxi(0, gain)) / GAIN_FOR_FULL, 0.0, 1.0)
	return clampf(
		INTENSITY_MIN + (INTENSITY_MAX - INTENSITY_MIN) * sqrt(ratio),
		INTENSITY_MIN,
		INTENSITY_MAX
	)


## 光晕持续时间：强度越高播得越久。
static func glow_time(intensity := 1.0) -> float:
	return GLOW_BASE + GLOW_GAIN * clampf(intensity, INTENSITY_MIN, INTENSITY_MAX)


## 墨环持续时间：强度越高播得越久。
static func ring_time(intensity := 1.0) -> float:
	return RING_BASE + RING_GAIN * clampf(intensity, INTENSITY_MIN, INTENSITY_MAX)


## 整体持续时间（两层取较长者）。
static func duration(intensity := 1.0) -> float:
	return maxf(glow_time(intensity), ring_time(intensity))


## 光晕亮度：前 30% 快速涌起，之后缓慢回落。
static func glow_at(elapsed: float, intensity := 1.0) -> float:
	var total := glow_time(intensity)
	if total <= 0.0 or elapsed < 0.0 or elapsed > total:
		return 0.0
	var progress := elapsed / total
	if progress < 0.3:
		return progress / 0.3
	return 1.0 - (progress - 0.3) / 0.7


## 墨环扩散进度 0 → 1。
static func ring_progress(elapsed: float, intensity := 1.0) -> float:
	var total := ring_time(intensity)
	if total <= 0.0:
		return 1.0
	return clampf(elapsed / total, 0.0, 1.0)


## 0–1 的档位（用于线宽/光点数量等）。
static func tier(intensity := 1.0) -> float:
	return clampf(
		(intensity - INTENSITY_MIN) / (INTENSITY_MAX - INTENSITY_MIN), 0.0, 1.0
	)


## 绘制光晕与墨环；elapsed 从 0 开始，intensity 来自 intensity_for()。
static func draw(
	canvas: CanvasItem,
	view_size: Vector2,
	elapsed: float,
	intensity := 1.0
) -> void:
	var s := minf(view_size.x, view_size.y)
	if s < 6.0 or elapsed < 0.0:
		return
	var strength := clampf(intensity, INTENSITY_MIN, INTENSITY_MAX)
	var norm := tier(strength)
	var center := view_size * 0.5
	_draw_glow(canvas, center, s, elapsed, strength, norm)
	_draw_rings(canvas, center, s, elapsed, strength, norm)


## 第 3 层：底部涌起的金色柔光 + 上飘光点。
static func _draw_glow(
	canvas: CanvasItem,
	center: Vector2,
	s: float,
	elapsed: float,
	strength: float,
	norm: float
) -> void:
	var fade := glow_at(elapsed, strength)
	if fade <= 0.01:
		return
	var rise := clampf(elapsed / glow_time(strength), 0.0, 1.0)
	# 光团从棋子下沿升起，最后收在棋子中心附近。
	var glow_center := center + Vector2(0.0, s * lerpf(0.24, -0.02, rise))
	var alpha := 0.16 * fade * (0.75 + 0.5 * norm)
	for i in range(3):
		var radius := s * (0.26 + 0.10 * float(i)) * (0.85 + 0.25 * rise)
		canvas.draw_circle(
			glow_center, radius,
			Color(GOLD.r, GOLD.g, GOLD.b, alpha * (0.55 - 0.14 * float(i)))
		)
	var motes := 2 + int(round(3.0 * norm))
	for i in range(motes):
		var angle := TAU * float(i) / float(motes) + 0.7
		var spread := Vector2(cos(angle), sin(angle) * 0.5) * s * 0.30
		var mote := center + spread + Vector2(0.0, s * (0.18 - 0.40 * rise))
		canvas.draw_circle(
			mote, maxf(0.8, s * (0.014 + 0.006 * norm)),
			Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, 0.70 * fade)
		)


## 第 4 层：金色墨环向外扩散；大档加一圈延迟内环。
static func _draw_rings(
	canvas: CanvasItem,
	center: Vector2,
	s: float,
	elapsed: float,
	strength: float,
	norm: float
) -> void:
	var progress := ring_progress(elapsed, strength)
	if progress >= 1.0:
		return
	var fade := 1.0 - progress
	var radius := s * lerpf(0.30, 0.62, progress)
	var width := maxf(1.5, s * 0.030 * (1.0 - progress * 0.6) * (0.8 + 0.4 * norm))
	canvas.draw_arc(
		center, radius, 0.0, TAU, 48,
		Color(GOLD.r, GOLD.g, GOLD.b, 0.55 * fade), width, true
	)
	canvas.draw_arc(
		center, radius - width * 0.9, 0.0, TAU, 48,
		Color(INK.r, INK.g, INK.b, 0.30 * fade), maxf(1.0, width * 0.35), true
	)
	if norm < BIG_TIER:
		return
	var total := ring_time(strength)
	var second := clampf((elapsed - total * 0.25) / (total * 0.75), 0.0, 1.0)
	if second <= 0.0 or second >= 1.0:
		return
	canvas.draw_arc(
		center, s * lerpf(0.26, 0.50, second), 0.0, TAU, 40,
		Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, 0.40 * (1.0 - second)),
		maxf(1.0, s * 0.016), true
	)
