extends RefCounted

## 定海神针普攻空中表现辅助绘制：金红弧带残影、下砸速度线、命中径向金红爆闪。
## 全部为局部、轻量的矢量绘制；不做全屏闪白/晃屏。颜色沿用乌铁金箍色板。

const ROD_ART := preload("res://scripts/art/dinghai_rod_art.gd")
const GOLD_LIGHT := Color("#f2dda0")
const GOLD := Color("#ffcf7a")
const GOLD_DEEP := Color("#e0963a")
const RED_ORANGE := Color("#e04a34")
const RED_SOFT := Color("#ff7a52")


## 弧带残影：沿远端轨迹拖出的金红渐宽带 + 近几帧的棒子淡影。
static func draw_trail(canvas: CanvasItem, trail: Array, token: float, fade: float) -> void:
	if canvas == null or trail.size() < 2 or fade <= 0.001:
		return
	for gi in range(1, mini(4, trail.size())):
		var ghost: Dictionary = trail[trail.size() - 1 - gi]
		var ga := 0.30 * fade * (1.0 - float(gi) / 5.0)
		ROD_ART.draw_rod(
			canvas, ghost.get("base", Vector2.ZERO), ghost.get("tip", Vector2.ZERO),
			float(ghost.get("w_base", 3.0)) * 0.85, float(ghost.get("w_tip", 4.0)) * 0.85,
			ga, 0.85, false
		)
	var count := trail.size()
	for i in range(1, count):
		var prev: Dictionary = trail[i - 1]
		var cur: Dictionary = trail[i]
		var frac := float(i) / float(count)
		var a_prev: Vector2 = prev.get("tip", Vector2.ZERO)
		var a_cur: Vector2 = cur.get("tip", Vector2.ZERO)
		canvas.draw_line(a_prev, a_cur,
			Color(RED_ORANGE.r, RED_ORANGE.g, RED_ORANGE.b, 0.30 * frac * fade),
			token * 0.22 * frac + 2.0, true)
		canvas.draw_line(a_prev, a_cur,
			Color(GOLD.r, GOLD.g, GOLD.b, 0.44 * frac * fade),
			token * 0.13 * frac + 1.2, true)
		canvas.draw_line(a_prev, a_cur,
			Color(1.0, 0.95, 0.78, 0.58 * frac * fade),
			maxf(0.9, token * 0.05 * frac), true)


## 下砸速度线：在棒身中段两侧拉出几条短金线，跟随棒子方向。
static func draw_speed_lines(canvas: CanvasItem, pose: Dictionary, token: float, p: float) -> void:
	if canvas == null or p <= 0.0:
		return
	var base: Vector2 = pose.get("base", Vector2.ZERO)
	var tip: Vector2 = pose.get("tip", Vector2.ZERO)
	var axis: Vector2 = tip - base
	var length: float = axis.length()
	if length < 2.0:
		return
	var dir: Vector2 = axis / length
	var normal := Vector2(-dir.y, dir.x)
	for i in range(4):
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var lane: float = 0.35 + 0.42 * float(i / 2)
		var anchor: Vector2 = base.lerp(tip, lane)
		var offset: Vector2 = normal * side * token * (0.10 + 0.03 * float(i))
		var streak: float = token * (0.34 + 0.28 * p) * (0.8 + 0.15 * float(i % 2))
		var a: float = 0.36 * (1.0 - 0.35 * p)
		canvas.draw_line(anchor + offset, anchor + offset - dir * streak,
			Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, a), 1.8, true)


## 命中帧空中爆闪：目标格上的白热金核 + 径向金红短线 + 少量上升余烬。
static func draw_burst(canvas: CanvasItem, center: Vector2, token: float, u: float) -> void:
	if canvas == null or u < 0.0 or u > 0.28:
		return
	var core := clampf(1.0 - u / 0.12, 0.0, 1.0)
	if core > 0.001:
		canvas.draw_circle(center, token * 0.58 * (0.45 + 0.55 * core),
			Color(1.0, 0.72, 0.34, 0.32 * core))
		canvas.draw_circle(center, token * 0.34 * core,
			Color(1.0, 0.94, 0.76, 0.75 * core))
		canvas.draw_circle(center, token * 0.16 * core,
			Color(1.0, 1.0, 0.96, 0.92 * core))
	_draw_rays(canvas, center, token, u)
	_draw_embers(canvas, center, token, u)


static func _draw_rays(canvas: CanvasItem, center: Vector2, token: float, u: float) -> void:
	var life := clampf(1.0 - u / 0.22, 0.0, 1.0)
	if life <= 0.001:
		return
	for i in range(14):
		var ang := TAU * float(i) / 14.0 + (_hash(i + 2.0) - 0.5) * 0.34
		var reach := 0.80 + 0.35 * _hash(i + 13.0)
		var inner := token * (0.16 + 1.55 * u)
		var outer := inner + token * (0.34 + 0.26 * _hash(i + 5.0)) * reach * life
		var color := GOLD if i % 3 != 0 else (RED_ORANGE if i % 2 == 0 else RED_SOFT)
		canvas.draw_line(center + Vector2(cos(ang), sin(ang) * 0.72) * inner,
			center + Vector2(cos(ang), sin(ang) * 0.72) * outer,
			Color(color.r, color.g, color.b, 0.72 * life),
			2.4 * life + 0.7, true)


static func _draw_embers(canvas: CanvasItem, center: Vector2, token: float, u: float) -> void:
	var life := clampf(1.0 - u / 0.26, 0.0, 1.0)
	if life <= 0.001:
		return
	for i in range(9):
		var ang := TAU * _hash(i + 31.0)
		var dist := token * (0.18 + 0.50 * _hash(i + 41.0)) * (0.55 + u * 2.4)
		var rise := token * (0.35 + 0.45 * _hash(i + 47.0)) * u * 2.2
		var pos := center + Vector2(cos(ang) * dist, sin(ang) * dist * 0.55 - rise)
		var radius := maxf(1.1, token * 0.032 * (0.7 + 0.6 * _hash(i + 53.0)))
		canvas.draw_circle(pos, radius,
			Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, 0.72 * life))
		canvas.draw_circle(pos, radius * 0.45,
			Color(1.0, 0.98, 0.88, 0.85 * life))


static func _hash(seed_value: float) -> float:
	return fposmod(sin(seed_value * 12.9898 + 4.1414) * 43758.5453, 1.0)
