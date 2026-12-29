extends RefCounted

## 卵神抛硬币「倍率文字」醒目化（纯程序绘制，无外部图片；2026-12-29 用户二次修改）：
## - 去掉「正 面 / 反 面」朱砂红字与分隔线（`result` 仍由事件公开传入，只是不再在屏幕上写字）；
## - 只留单行倍率字（×N / ÷N / 回落），水平居中于铜钱下方，垂直居中于宣纸小牌；
## - 宣纸小牌：核心纸面半透明（α 0.92，最坏暗格上仍保倍率字 ≥ 4.5:1）+ 外沿多层递减羽化（虚化边）
##   + 轻落下影 + 细墨外线 / 细金内线（1px 级）+ 顶高光 + 两端小金菱；透出背后棋盘颜色；
## - 倍率字深版墨（× #8a560c / ÷ #33605c / 回落 #6b4a1a）+ 同色相深一档描边（0.06×字号）；
##   亮粉彩 TINT（#f2c659 / #9fb0ab）仍只给令牌形变 / FX 脉冲；
## - 入场动效（纯绘制参数，不改 Control.scale/position）：0.62–0.70 pop 0.90→1.05、0.70–0.82→1.00；
##   0.62–0.72 自下 +0.045w 上浮归 0（ease-out）；绕组中心 (center.x, center.y + 0.56w) 缩放/平移后复位；
## - mult 为空（1:1 / 非法倍率）时不画牌也不画字（直接早退，避免出现无字空牌）；
## - 0.62 前 alpha 由调用方 result_alpha 给 0 并在此早退（牌 / 字 / 动效都不提前泄露结果）；
## - 180° 只翻格位：全部在本地点正向绘制，不随视角旋转。

const GROW_INK := Color("#8a560c")
const SHRINK_INK := Color("#33605c")
const MULT_FALLBACK_INK := Color("#6b4a1a")
const GROW_OUTLINE_INK := Color("#5c3a06")
const SHRINK_OUTLINE_INK := Color("#1f3e3b")
const MULT_FALLBACK_OUTLINE_INK := Color("#3f2b0e")

## 宣纸小牌样式与几何（全部相对 w = draw_result 的 width = 1.5 × cell_size）。
const RIBBON_FILL := Color("#f4edda")
const RIBBON_CORE_ALPHA := 0.92
const RIBBON_HIGHLIGHT := Color("#fdf8ea")
const RIBBON_HIGHLIGHT_ALPHA := 0.55
const RIBBON_BORDER_INK := Color("#2a2520")
const RIBBON_BORDER_ALPHA := 0.58
const RIBBON_BORDER_WIDTH_RATIO := 0.004
const RIBBON_INNER_LINE := Color("#8a6a2a")
const RIBBON_INNER_LINE_ALPHA := 0.72
const RIBBON_INNER_LINE_WIDTH_RATIO := 0.005
const RIBBON_INNER_INSET := 0.018
const RIBBON_SHADOW := Color("#1b1712")
const SHADOW_FAR_OFFSET_Y := 0.036
const SHADOW_FAR_GROW := 0.012
const SHADOW_FAR_ALPHA := 0.08
const SHADOW_NEAR_OFFSET_Y := 0.018
const SHADOW_NEAR_GROW := 0.004
const SHADOW_NEAR_ALPHA := 0.18
## 外沿羽化（虚化边）：由外向内 4 层递减纸色 α，叠在核心牌外，透出棋盘色。
const FEATHER_LAYERS := [
	{"grow": 0.055, "alpha": 0.12},
	{"grow": 0.038, "alpha": 0.20},
	{"grow": 0.023, "alpha": 0.32},
	{"grow": 0.010, "alpha": 0.48},
]
const RIBBON_DIAMOND := Color("#8a6a2a")
const RIBBON_DIAMOND_ALPHA := 0.55
const RIBBON_DIAMOND_HALF := 0.012
const RIBBON_DIAMOND_INSET := 0.06

## 默认单行几何（无遮挡信息时的缺省「正下方」位置）：
## 牌顶 0.36w = +0.54 cell（距铜钱下缘 0.16 cell、低于单位格底 0.04 cell）；牌高 0.40w；圆角 0.06w；
## 倍率基线在牌内 0.735×牌高（0.36w + 0.294w = 0.654w，字形视觉中心 = 牌中心 0.56w）。
## 实际落位由 coin_flip_result_placement 按棋盘棋子遮挡避让后以 plate_rect 传入。
const RIBBON_TOP := 0.36
const RIBBON_HEIGHT := 0.40
const RIBBON_RADIUS := 0.06
const MULT_BASELINE_IN_CARD := 0.735
const GROUP_CENTER_Y := 0.56
const MULT_SIZE_RATIO := 0.26
const MULT_SIZE_MIN := 11.0
const MULT_OUTLINE_RATIO := 0.06

## 入场动效（纯绘制参数）。
const POP_START_TIME := 0.62
const POP_PEAK_TIME := 0.70
const POP_SETTLE_TIME := 0.82
const POP_START_SCALE := 0.90
const POP_PEAK_SCALE := 1.05
const RISE_START := 0.045
const RISE_END_TIME := 0.72
const ROUNDED_SEGMENTS := 4


## 结果牌 / 倍率字排版（纯几何，供绘制与单测）。draw_string 的 x 是文本盒左缘：
## text_x = 牌左缘，盒宽 = 牌宽，单行倍率水平居中于牌（缺省牌居中于铜钱中心）。
## plate_rect 非空时直接用作牌矩形（避让摆放的结果）；缺省为旧「正下方 +0.36w」位置。
static func result_text_layout(
	center: Vector2, width: float, plate_rect := Rect2()
) -> Dictionary:
	var text_x := center.x - width * 0.5
	var ribbon := Rect2(text_x, center.y + width * RIBBON_TOP, width, width * RIBBON_HEIGHT)
	if plate_rect.has_area():
		ribbon = plate_rect
		text_x = ribbon.position.x
	var baseline := ribbon.position.y + ribbon.size.y * MULT_BASELINE_IN_CARD
	return {
		"box": ribbon,
		"ribbon": ribbon,
		"text_x": text_x,
		"text_width": ribbon.size.x,
		"mult_pos": Vector2(text_x, baseline),
		"group_center": ribbon.get_center(),
		"mult_size": maxf(MULT_SIZE_MIN, width * MULT_SIZE_RATIO),
	}


## 入场 pop 缩放：0.62 起 0.90 → 0.70 峰值 1.05 → 0.82 回到 1.00，之后恒 1.00。
static func result_pop_scale(time: float) -> float:
	if time <= POP_START_TIME:
		return POP_START_SCALE
	if time < POP_PEAK_TIME:
		var k := (time - POP_START_TIME) / (POP_PEAK_TIME - POP_START_TIME)
		return lerpf(POP_START_SCALE, POP_PEAK_SCALE, k)
	if time < POP_SETTLE_TIME:
		var k := (time - POP_PEAK_TIME) / (POP_SETTLE_TIME - POP_PEAK_TIME)
		return lerpf(POP_PEAK_SCALE, 1.0, k)
	return 1.0


## 入场上升位移（正 = 向下）：0.62 起 +0.045w → 0.72 归 0（ease-out），之后恒 0。
static func result_rise_offset(time: float, width: float) -> float:
	if time >= RISE_END_TIME:
		return 0.0
	var start := width * RISE_START
	if time <= POP_START_TIME:
		return start
	var k := (time - POP_START_TIME) / (RISE_END_TIME - POP_START_TIME)
	var inv := 1.0 - clampf(k, 0.0, 1.0)
	return start * inv * inv


## 倍率字描边色：同色相深一档（× / ÷ / 回落各一套）。
static func mult_outline_color(mult_color: Color) -> Color:
	if mult_color == GROW_INK:
		return GROW_OUTLINE_INK
	if mult_color == SHRINK_INK:
		return SHRINK_OUTLINE_INK
	return MULT_FALLBACK_OUTLINE_INK


## 画结果牌 + 单行倍率（_result 保留参数位兼容旧调用，不再绘制正/反红字）；
## mult 为空（1:1 / 非法）时不画牌也不画字；alpha 由调用方 result_alpha 给；
## time 驱动 pop/rise（缺省 999 = 静止）；plate_rect 非空时按避让摆放的位置绘制（组中心 = 牌中心）。
static func draw_result(
	canvas: CanvasItem,
	center: Vector2,
	width: float,
	_result: String,
	mult: String,
	alpha: float,
	font: Font = null,
	mult_color: Color = MULT_FALLBACK_INK,
	time := 999.0,
	plate_rect := Rect2()
) -> void:
	if font == null or alpha <= 0.001 or width <= 0.0 or mult == "":
		return
	var a := clampf(alpha, 0.0, 1.0)
	var layout := result_text_layout(center, width, plate_rect)
	var pop := result_pop_scale(time)
	var rise := result_rise_offset(time, width)
	var group_center: Vector2 = layout["group_center"]
	var origin := group_center + Vector2(0.0, rise) - group_center * pop
	canvas.draw_set_transform_matrix(Transform2D(Vector2(pop, 0.0), Vector2(0.0, pop), origin))
	_draw_ribbon(canvas, width, layout, a)
	_draw_mult(canvas, layout, mult, a, font, mult_color)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)


static func _draw_ribbon(
	canvas: CanvasItem, width: float, layout: Dictionary, a: float
) -> void:
	var ribbon: Rect2 = layout["ribbon"]
	var radius := width * RIBBON_RADIUS
	_draw_shadow_layer(canvas, ribbon, radius, width, SHADOW_FAR_OFFSET_Y, SHADOW_FAR_GROW, SHADOW_FAR_ALPHA * a)
	_draw_shadow_layer(canvas, ribbon, radius, width, SHADOW_NEAR_OFFSET_Y, SHADOW_NEAR_GROW, SHADOW_NEAR_ALPHA * a)
	_draw_feather(canvas, ribbon, radius, width, a)
	var pts := _rounded_rect(ribbon, radius)
	canvas.draw_colored_polygon(pts, Color(RIBBON_FILL, RIBBON_CORE_ALPHA * a))
	canvas.draw_line(
		Vector2(ribbon.position.x + radius, ribbon.position.y + 1.0),
		Vector2(ribbon.end.x - radius, ribbon.position.y + 1.0),
		Color(RIBBON_HIGHLIGHT, RIBBON_HIGHLIGHT_ALPHA * a), 1.0, true
	)
	_draw_closed(pts, canvas, Color(RIBBON_BORDER_INK, RIBBON_BORDER_ALPHA * a),
		maxf(1.0, width * RIBBON_BORDER_WIDTH_RATIO))
	var inner_rect := ribbon.grow(-width * RIBBON_INNER_INSET)
	var inner := _rounded_rect(inner_rect, maxf(0.0, radius - width * RIBBON_INNER_INSET))
	_draw_closed(inner, canvas, Color(RIBBON_INNER_LINE, RIBBON_INNER_LINE_ALPHA * a),
		maxf(1.0, width * RIBBON_INNER_LINE_WIDTH_RATIO))
	_draw_end_diamonds(canvas, ribbon, width, a)


static func _draw_feather(
	canvas: CanvasItem, ribbon: Rect2, radius: float, width: float, a: float
) -> void:
	for layer in FEATHER_LAYERS:
		var grow := width * float(layer["grow"])
		var rect := ribbon.grow(grow)
		canvas.draw_colored_polygon(
			_rounded_rect(rect, radius + grow), Color(RIBBON_FILL, float(layer["alpha"]) * a)
		)


static func _draw_end_diamonds(canvas: CanvasItem, ribbon: Rect2, width: float, a: float) -> void:
	var d := width * RIBBON_DIAMOND_HALF
	var mid := ribbon.get_center()
	var y := mid.y
	var dx := ribbon.size.x * 0.5 - width * RIBBON_DIAMOND_INSET * (ribbon.size.x / width)
	for side in [-1.0, 1.0]:
		var cx: float = mid.x + side * dx
		var diamond := PackedVector2Array([
			Vector2(cx, y - d), Vector2(cx + d, y), Vector2(cx, y + d), Vector2(cx - d, y),
		])
		canvas.draw_colored_polygon(diamond, Color(RIBBON_DIAMOND, RIBBON_DIAMOND_ALPHA * a))


static func _draw_shadow_layer(
	canvas: CanvasItem, ribbon: Rect2, radius: float, width: float,
	offset_y: float, grow_ratio: float, alpha: float
) -> void:
	var grow := width * grow_ratio
	var rect := Rect2(
		ribbon.position.x - grow,
		ribbon.position.y - grow + width * offset_y,
		ribbon.size.x + grow * 2.0,
		ribbon.size.y + grow * 2.0
	)
	canvas.draw_colored_polygon(_rounded_rect(rect, radius + grow), Color(RIBBON_SHADOW, alpha))


static func _draw_mult(
	canvas: CanvasItem, layout: Dictionary, mult: String,
	a: float, font: Font, mult_color: Color
) -> void:
	if mult == "":
		return
	var box_w := float(layout["text_width"])
	var fs := float(layout["mult_size"])
	var fs_int := int(round(fs))
	var pos: Vector2 = layout["mult_pos"]
	var outline := maxi(1, int(round(fs * MULT_OUTLINE_RATIO)))
	canvas.draw_string_outline(
		font, pos, mult, HORIZONTAL_ALIGNMENT_CENTER, box_w, fs_int, outline,
		Color(mult_outline_color(mult_color), a)
	)
	canvas.draw_string(
		font, pos, mult, HORIZONTAL_ALIGNMENT_CENTER, box_w, fs_int, Color(mult_color, a)
	)


## 圆角矩形多边形（四角圆弧，顺时针；与中心/尺寸无关的纯几何）。
static func _rounded_rect(rect: Rect2, radius: float, segments := ROUNDED_SEGMENTS) -> PackedVector2Array:
	var r := minf(maxf(0.0, radius), minf(rect.size.x, rect.size.y) * 0.5)
	var corners := [
		[Vector2(rect.position.x + r, rect.position.y + r), PI, PI * 1.5],
		[Vector2(rect.end.x - r, rect.position.y + r), PI * 1.5, TAU],
		[Vector2(rect.end.x - r, rect.end.y - r), 0.0, PI * 0.5],
		[Vector2(rect.position.x + r, rect.end.y - r), PI * 0.5, PI],
	]
	var points := PackedVector2Array()
	for corner in corners:
		var cpos: Vector2 = corner[0]
		var a0: float = corner[1]
		var a1: float = corner[2]
		for i in range(segments + 1):
			var ang := lerpf(a0, a1, float(i) / float(segments))
			points.append(cpos + Vector2(cos(ang), sin(ang)) * r)
	return points


static func _draw_closed(
	points: PackedVector2Array, canvas: CanvasItem, color: Color, width: float
) -> void:
	var edge := PackedVector2Array(points)
	edge.append(points[0])
	canvas.draw_polyline(edge, color, width, true)
