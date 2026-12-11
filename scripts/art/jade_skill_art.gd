extends RefCounted

## 玉鸣表现层的纯绘制工具：玉磬、玉璧、音刃、朱印、玉片。
## 只做 draw_* 调用，不持有节点、不读规则。

const JADE_LIGHT := Color("#e4ead6")
const JADE := Color("#6d9a80")
const JADE_DEEP := Color("#2f4a3a")
const GOLD := Color("#c8a45e")
const GOLD_LIGHT := Color("#f2dda0")
const SEAL := Color("#a64230")
const INK := Color("#242b24")


static func bezier(from: Vector2, ctrl: Vector2, to: Vector2, u: float) -> Vector2:
	var t := clampf(u, 0.0, 1.0)
	return from * (1.0 - t) * (1.0 - t) + ctrl * 2.0 * (1.0 - t) * t + to * t * t


static func tangent(from: Vector2, ctrl: Vector2, to: Vector2, u: float) -> Vector2:
	var t := clampf(u, 0.0, 1.0)
	var value := 2.0 * (1.0 - t) * (ctrl - from) + 2.0 * t * (to - ctrl)
	return value.normalized() if value.length() > 0.001 else Vector2.RIGHT


static func draw_coin(ci: CanvasItem, center: Vector2, radius: float, alpha: float) -> void:
	if alpha <= 0.0 or radius <= 0.0:
		return
	ci.draw_circle(center, radius, Color(GOLD.r, GOLD.g, GOLD.b, 0.82 * alpha))
	ci.draw_arc(
		center, radius, 0.0, TAU, 18,
		Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, alpha), 1.0, true
	)
	var hole := radius * 0.30
	ci.draw_rect(
		Rect2(center - Vector2(hole, hole), Vector2(hole, hole) * 2.0),
		Color(INK.r, INK.g, INK.b, 0.72 * alpha), false, 1.0
	)


## 玉磬：金木小架 + 斜挂玉片；swing 为轻摆，crack 0–1 为荣誉击杀后的金裂。
static func draw_chime(
	ci: CanvasItem, center: Vector2, size: float, alpha: float,
	swing: float, crack: float
) -> void:
	if alpha <= 0.0 or size <= 0.0:
		return
	var tilt := swing
	var bar_y := center.y - size * 0.62
	ci.draw_line(
		center + Vector2(-size * 0.42, -size * 0.78),
		center + Vector2(size * 0.42, -size * 0.78),
		Color(GOLD.r, GOLD.g, GOLD.b, 0.85 * alpha), maxf(1.0, size * 0.035), true
	)
	ci.draw_line(
		center + Vector2(-size * 0.30, -size * 0.78),
		center + Vector2(-size * 0.30, bar_y),
		Color(GOLD.r, GOLD.g, GOLD.b, 0.65 * alpha), 1.0, true
	)
	ci.draw_line(
		center + Vector2(size * 0.30, -size * 0.78),
		center + Vector2(size * 0.30, bar_y),
		Color(GOLD.r, GOLD.g, GOLD.b, 0.65 * alpha), 1.0, true
	)

	var local := [
		Vector2(-0.46, -0.16), Vector2(0.44, -0.30),
		Vector2(0.30, 0.10), Vector2(-0.30, 0.26),
	]
	var poly := PackedVector2Array()
	for point in local:
		var p: Vector2 = point * size
		p = Vector2(p.x * cos(tilt) - p.y * sin(tilt), p.x * sin(tilt) + p.y * cos(tilt))
		poly.append(center + p)
	ci.draw_colored_polygon(poly, Color(JADE.r, JADE.g, JADE.b, 0.42 * alpha))
	var outline := poly.duplicate()
	outline.append(poly[0])
	ci.draw_polyline(outline, Color(JADE_LIGHT.r, JADE_LIGHT.g, JADE_LIGHT.b, 0.85 * alpha), 1.2, true)
	ci.draw_line(poly[0], poly[1], Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, 0.55 * alpha), 1.0, true)

	# 小玉槌：从右上方敲向磬面。
	var mallet := center + Vector2(size * 0.52, -size * 0.42) * Vector2(1.0, 1.0)
	ci.draw_line(
		mallet + Vector2(size * 0.12, -size * 0.12), mallet,
		Color(GOLD.r, GOLD.g, GOLD.b, 0.75 * alpha), maxf(1.0, size * 0.03), true
	)
	ci.draw_circle(mallet, maxf(1.2, size * 0.055), Color(JADE_LIGHT.r, JADE_LIGHT.g, JADE_LIGHT.b, 0.9 * alpha))

	if crack > 0.0:
		var crack_alpha := alpha * clampf(crack, 0.0, 1.0)
		var points := PackedVector2Array([
			center + Vector2(-size * 0.34, -size * 0.06),
			center + Vector2(-size * 0.10, size * 0.04),
			center + Vector2(size * 0.02, -size * 0.10),
			center + Vector2(size * 0.20, size * 0.02),
			center + Vector2(size * 0.34, -size * 0.04),
		])
		ci.draw_polyline(points, Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, crack_alpha), 1.6, true)


## 玉璧：外金环、内玉环、谷纹点按 revealed 依次亮起。
static func draw_bi(
	ci: CanvasItem, center: Vector2, radius: float, alpha: float, revealed: float
) -> void:
	if alpha <= 0.0 or radius <= 0.0:
		return
	ci.draw_arc(
		center, radius, 0.0, TAU, 72,
		Color(GOLD.r, GOLD.g, GOLD.b, 0.85 * alpha), maxf(1.0, radius * 0.035), true
	)
	ci.draw_arc(
		center, radius * 0.74, 0.0, TAU, 64,
		Color(JADE_LIGHT.r, JADE_LIGHT.g, JADE_LIGHT.b, 0.85 * alpha), maxf(1.0, radius * 0.025), true
	)
	ci.draw_arc(
		center, radius * 0.30, 0.0, TAU, 36,
		Color(JADE.r, JADE.g, JADE.b, 0.45 * alpha), 1.0, true
	)
	for i in 16:
		var lit := clampf(revealed * 16.0 - float(i), 0.0, 1.0)
		if lit <= 0.0:
			continue
		var angle := TAU * float(i) / 16.0
		var point := center + Vector2(cos(angle), sin(angle)) * radius * 0.87
		ci.draw_circle(
			point, maxf(0.8, radius * 0.022),
			Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, alpha * lit)
		)


## 弧形音刃：沿二次贝塞尔从 tail 到 head 的渐尖笔触。
static func draw_wave(
	ci: CanvasItem, from: Vector2, ctrl: Vector2, to: Vector2,
	head: float, tail: float, width: float, alpha: float
) -> void:
	if alpha <= 0.0 or head <= tail:
		return
	var steps := 18
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in steps + 1:
		var f := float(i) / float(steps)
		var u := lerpf(tail, head, f)
		var point := bezier(from, ctrl, to, u)
		var dir := tangent(from, ctrl, to, u)
		var normal := Vector2(-dir.y, dir.x)
		var taper := sin(PI * f)
		var w := width * (0.22 + 0.78 * taper)
		left.append(point + normal * w)
		right.append(point - normal * w)

	var poly := PackedVector2Array()
	for point in left:
		poly.append(point)
	for i in range(right.size() - 1, -1, -1):
		poly.append(right[i])
	ci.draw_colored_polygon(poly, Color(JADE_LIGHT.r, JADE_LIGHT.g, JADE_LIGHT.b, 0.62 * alpha))
	ci.draw_polyline(left, Color(JADE.r, JADE.g, JADE.b, 0.95 * alpha), 1.1, true)
	ci.draw_polyline(right, Color(JADE_DEEP.r, JADE_DEEP.g, JADE_DEEP.b, 0.55 * alpha), 1.0, true)


## 朱砂方印：印面 + 内金线 + 居中汉字。
static func draw_seal(
	ci: CanvasItem, center: Vector2, size: float, alpha: float,
	text: String, font: Font
) -> void:
	if alpha <= 0.0 or size <= 0.0:
		return
	var rect := Rect2(center - Vector2(size, size) * 0.5, Vector2(size, size))
	ci.draw_rect(rect, Color(SEAL.r, SEAL.g, SEAL.b, 0.90 * alpha))
	ci.draw_rect(
		rect.grow(-size * 0.055),
		Color(JADE_LIGHT.r, JADE_LIGHT.g, JADE_LIGHT.b, 0.85 * alpha), false,
		maxf(1.0, size * 0.035)
	)
	if font != null:
		ci.draw_string(
			font, Vector2(rect.position.x, center.y + size * 0.24), text,
			HORIZONTAL_ALIGNMENT_CENTER, size, int(size * 0.58),
			Color(JADE_LIGHT.r, JADE_LIGHT.g, JADE_LIGHT.b, alpha)
		)


## 竖排文字：每个字一行。
static func draw_vertical_text(
	ci: CanvasItem, font: Font, center: Vector2, text: String,
	size: float, color: Color, line_gap := 1.08
) -> void:
	if font == null or text == "":
		return
	for i in text.length():
		ci.draw_string(
			font, center + Vector2(-size * 0.5, size * 0.8 + float(i) * size * line_gap),
			text[i], HORIZONTAL_ALIGNMENT_CENTER, size, int(size), color
		)


## 一枚回流玉片：沿弧线从 start 飞向 end。
static func draw_shard(
	ci: CanvasItem, start: Vector2, ctrl: Vector2, end: Vector2,
	t: float, size: float, alpha: float
) -> void:
	if alpha <= 0.0 or size <= 0.0:
		return
	var p := bezier(start, ctrl, end, t)
	var dir := tangent(start, ctrl, end, t)
	var normal := Vector2(-dir.y, dir.x)
	var poly := PackedVector2Array([
		p + dir * size,
		p + normal * size * 0.42,
		p - dir * size * 0.78,
		p - normal * size * 0.42,
	])
	ci.draw_colored_polygon(poly, Color(JADE_LIGHT.r, JADE_LIGHT.g, JADE_LIGHT.b, 0.85 * alpha))
	var outline := poly.duplicate()
	outline.append(poly[0])
	ci.draw_polyline(outline, Color(GOLD.r, GOLD.g, GOLD.b, 0.75 * alpha), 1.0, true)


## 低透明度墨晕：几层不规则外扩圆，代替大量粒子。
static func draw_ink_bloom(
	ci: CanvasItem, center: Vector2, radius: float, alpha: float
) -> void:
	if alpha <= 0.0 or radius <= 0.0:
		return
	for i in 4:
		var r := radius * (0.42 + 0.18 * float(i))
		var a := alpha * 0.10 / (1.0 + float(i) * 0.8)
		ci.draw_circle(
			center + Vector2(sin(float(i) * 2.3), cos(float(i) * 1.7)) * radius * 0.05,
			r, Color(JADE_DEEP.r, JADE_DEEP.g, JADE_DEEP.b, a)
		)
