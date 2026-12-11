extends RefCounted

## 普通棋子与英雄共用的受击反馈：
## 朱红内闪 + 外环、白热冲击环、放射短线，以及短促横向抖动。
## 强度按「伤害 / 最大生命」缩放；纯参数与绘制，不持有节点、不读规则。

const FLASH_BASE := 0.20
const FLASH_GAIN := 0.12
const SHAKE_BASE := 0.16
const SHAKE_GAIN := 0.08
## 抖动幅度占格子边长的比例（强度 1 时）。
const SHAKE_RATIO := 0.07
const INTENSITY_MIN := 0.35
const INTENSITY_MAX := 1.1
## 致死一击至少进入最高档。
const LETHAL_FLOOR := 1.0


## 受击强度：伤害占目标最大生命的比例开方后映射到 0.35–1.1。
## sqrt 让 1 点伤害打 30 点英雄也仍可见；lethal 时至少为 1.0。
static func intensity_for(damage: int, max_hp: int, lethal := false) -> float:
	var ratio := clampf(float(maxi(0, damage)) / float(maxi(1, max_hp)), 0.0, 1.0)
	var intensity := clampf(
		INTENSITY_MIN + (INTENSITY_MAX - INTENSITY_MIN) * sqrt(ratio),
		INTENSITY_MIN, INTENSITY_MAX
	)
	if lethal:
		intensity = maxf(intensity, LETHAL_FLOOR)
	return intensity


## 红闪持续时间：强度越高播得越久。
static func flash_time(intensity := 1.0) -> float:
	return FLASH_BASE + FLASH_GAIN * clampf(intensity, INTENSITY_MIN, INTENSITY_MAX)


## 抖动持续时间：强度越高播得越久。
static func shake_time(intensity := 1.0) -> float:
	return SHAKE_BASE + SHAKE_GAIN * clampf(intensity, INTENSITY_MIN, INTENSITY_MAX)


## 红闪强度：受击开始为 1，随时间线性衰减到 0。
static func flash_at(elapsed: float, intensity := 1.0) -> float:
	return clampf(1.0 - elapsed / flash_time(intensity), 0.0, 1.0)


## 横向抖动偏移：以格子边长为基准，播完回到零。
static func shake_at(elapsed: float, cell: float, intensity := 1.0) -> Vector2:
	var energy := clampf(1.0 - elapsed / shake_time(intensity), 0.0, 1.0)
	var strength := clampf(intensity, INTENSITY_MIN, INTENSITY_MAX)
	return Vector2(sin((1.0 - energy) * 40.0) * cell * SHAKE_RATIO * strength * energy, 0.0)


## 绘制红闪层；fade 取 flash_at() 的结果，intensity 控制亮度/线宽/放射线数量。
static func draw(canvas: CanvasItem, view_size: Vector2, fade: float, intensity := 1.0) -> void:
	if fade <= 0.01:
		return
	var strength := clampf(intensity, INTENSITY_MIN, INTENSITY_MAX)
	var glow := minf(strength, 1.0)
	var side := minf(view_size.x, view_size.y)
	var center := view_size * 0.5
	canvas.draw_circle(center, side * 0.48, Color(1.0, 0.18, 0.12, 0.20 * fade * glow))
	canvas.draw_circle(center, side * 0.34, Color(1.0, 0.62, 0.42, 0.12 * fade * glow))
	canvas.draw_arc(
		center, side * 0.46, 0.0, TAU, 40,
		Color(1.0, 0.28, 0.18, 0.82 * fade * glow),
		maxf(2.0, side * 0.032 * strength), true
	)
	canvas.draw_arc(
		center, side * lerpf(0.30, 0.44, 1.0 - fade), 0.0, TAU, 32,
		Color(1.0, 0.94, 0.84, 0.62 * fade * glow),
		maxf(1.0, side * 0.014 * strength), true
	)
	var lines := 3 + int(round(3.0 * strength))
	for i in lines:
		var angle := TAU * float(i) / float(lines) + 0.35
		var dir := Vector2(cos(angle), sin(angle))
		var inner := center + dir * side * lerpf(0.34, 0.42, 1.0 - fade)
		var outer := center + dir * side * lerpf(0.46, 0.56, 1.0 - fade)
		canvas.draw_line(
			inner, outer, Color(1.0, 0.45, 0.30, 0.55 * fade * glow),
			maxf(1.0, side * 0.012 * strength), true
		)
