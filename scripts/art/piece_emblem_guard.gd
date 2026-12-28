extends RefCounted

## 保安（bao_an）徽记：墨盾 + 短棍（警棍）（visual.motif = "guard"）。
## 纯程序矢量，复用 piece_art 的 palette；棋盘令牌 / 商店圆牌 / 介绍框预览共用同一路径。
## 构图：墨盾在前（墨边 + 淡宣纸色盾面 + 金线包边 + 盾心朱砂铜钉），短棍斜跨盾后，
## 深墨握柄与金色棍帽从盾沿两角探出（两端约 1.28r，仍在令牌金框 / 商店圆牌内）；
## 不旋转、不随 180° 视角翻转（只翻格位）。

const SHIELD_OUTLINE := [
	Vector2(-0.54, -0.64), Vector2(0.0, -0.72), Vector2(0.54, -0.64),
	Vector2(0.60, -0.28), Vector2(0.56, 0.08), Vector2(0.40, 0.48),
	Vector2(0.0, 0.82), Vector2(-0.40, 0.48), Vector2(-0.56, 0.08),
	Vector2(-0.60, -0.28),
]
const SHIELD_SCALE := 0.94
const INNER_SCALE := 0.82
const BATON_HANDLE := Vector2(-0.88, 0.80)
const BATON_TIP := Vector2(0.84, -0.78)
const BATON_GRIP_END := 0.14


static func draw(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	if r < 1.0:
		return
	_draw_baton(canvas, center, r, pal)
	_draw_shield(canvas, center, r, pal)


## 短棍（警棍）：斜跨盾后；握柄深墨、棍身宣纸、金箍与金色端帽。
static func _draw_baton(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	var p0 := center + BATON_HANDLE * r
	var p1 := center + BATON_TIP * r
	var dir := (p1 - p0).normalized()
	var grip_end := p0.lerp(p1, BATON_GRIP_END)
	# 墨影压底，先画外轮廓保证盾面两侧露出的棍身有清晰边线。
	canvas.draw_line(p0, p1, Color(pal["ink"], 0.60), r * 0.25, true)
	canvas.draw_line(grip_end, p1, Color(pal["paper_deep"], 0.98), r * 0.16, true)
	canvas.draw_line(p0, grip_end, Color(pal["ink"], 0.98), r * 0.19, true)
	# 金箍 + 握柄尾锤 + 端帽。
	canvas.draw_line(grip_end - dir * r * 0.03, grip_end + dir * r * 0.03, pal["gold"], r * 0.075, true)
	canvas.draw_circle(p0, r * 0.085, pal["gold"])
	canvas.draw_circle(p0, r * 0.045, pal["gold_light"])
	canvas.draw_circle(p1 - dir * r * 0.02, r * 0.105, pal["gold"])
	canvas.draw_circle(p1 - dir * r * 0.02, r * 0.052, pal["gold_light"])


## 墨盾：墨影 + 墨边 + 淡色盾面 + 金线包边 + 盾脊 + 朱砂铜钉。
static func _draw_shield(canvas: CanvasItem, center: Vector2, r: float, pal: Dictionary) -> void:
	var shadow := _outline(center + Vector2(r * 0.045, r * 0.055), r, SHIELD_SCALE)
	canvas.draw_colored_polygon(shadow, Color(pal["ink"], 0.34))
	var body := _outline(center, r, SHIELD_SCALE)
	canvas.draw_colored_polygon(body, Color(pal["ink"], 0.96))
	var face := _outline(center, r, SHIELD_SCALE * INNER_SCALE)
	canvas.draw_colored_polygon(face, Color(pal["accent"], 0.95))
	# 上半部受光 / 下半部压暗，给盾面一点体积。
	canvas.draw_arc(
		center + Vector2(0.0, r * 0.14), r * 0.40, PI * 1.10, PI * 1.90, 14,
		Color(pal["paper"], 0.42), maxf(1.0, r * 0.05), true
	)
	canvas.draw_line(
		center + Vector2(0.0, -r * 0.58), center + Vector2(0.0, r * 0.62),
		Color(pal["gold"], 0.55), maxf(1.0, r * 0.045), true
	)
	_closed_polyline(canvas, _outline(center, r, SHIELD_SCALE * INNER_SCALE),
		Color(pal["gold_light"], 0.55), maxf(1.0, r * 0.028))
	_closed_polyline(canvas, body, pal["gold"], maxf(1.2, r * 0.078))
	# 盾心朱砂铜钉（金环 + 纸白高光）。
	var boss := center + Vector2(0.0, -r * 0.04)
	canvas.draw_circle(boss, r * 0.165, pal["seal"])
	canvas.draw_arc(boss, r * 0.165, 0.0, TAU, 24, Color(pal["gold_light"], 0.90),
		maxf(1.0, r * 0.040), true)
	canvas.draw_circle(boss + Vector2(-r * 0.045, -r * 0.045), r * 0.045,
		Color(pal["paper"], 0.88))


static func _outline(center: Vector2, r: float, scale: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var pivot := Vector2(0.0, 0.04)
	for raw in SHIELD_OUTLINE:
		var v: Vector2 = raw
		points.append(center + (pivot + (v - pivot) * scale) * r)
	return points


static func _closed_polyline(
	canvas: CanvasItem, points: PackedVector2Array, color: Color, width: float
) -> void:
	if points.size() < 2:
		return
	var line := PackedVector2Array(points)
	line.append(points[0])
	canvas.draw_polyline(line, color, width, true)
