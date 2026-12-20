extends RefCounted

## 法天象地第二轮表现（2026-12-20 用户逐条拍板，纯表现层）：
## - 移动落点格（俗称「绿格」）加强：加粗描边 + 柔光呼吸 + 轻微半透明填充 + 四角准星括号，
##   语义是「这里可以落子」，刻意区别于普通棋子贴身的「可行动绿框」（周期/形状都不同）；
## - 3×3 整圈外边框：按行动状态着色（可行动绿呼吸 / 敌方红 / 其余金），只画一圈不逐格；
##   复用 active_glow.gd 的呼吸描边，与普通棋子同一套动效语义。
## 纯静态绘制：不读规则、不改状态、不碰输入；180° 只翻格位、图案不旋转。

const ACTIVE_GLOW := preload("res://scripts/art/active_glow.gd")

const GOLD_LIGHT := Color("#e8cf86")
const GOLD_DEEP := Color("#6d5427")
const RED := Color("#a64230")
const RED_DEEP := Color("#6e2118")
const JADE := Color("#3fbf63")
const JADE_LIGHT := Color("#8fe0a0")

## 落点格呼吸周期 1.2s，不同于 active_glow 的 1.8s（棋子可行动指示），避免语义混淆。
const MOVE_BREATH_PERIOD := 1.2
const MOVE_FILL_ALPHA := 0.12
const MOVE_CORNER_LEN := 0.22


## 移动落点格：整格加粗描边 + 柔光呼吸 + 轻微半透明填充 + 四角准星括号。
## 在法相大图之上绘制（层级由调用方 z 序保证），仍不遮 HP/ATK 与印章。
static func draw_move_outline(canvas: CanvasItem, cell: Rect2, alpha := 1.0, time := 0.0) -> void:
	if cell.size.x <= 4.0:
		return
	var s := minf(cell.size.x, cell.size.y)
	var breathe := move_breathe(time)
	var inner := cell.grow(-s * 0.06)
	var tint := Color(JADE.r, JADE.g, JADE.b, 0.92 * alpha * breathe)
	# 轻微半透明填充：让落点在法相大图上「亮」起来，但仍透出底下图案。
	canvas.draw_style_box(_round_box(Color(tint.r, tint.g, tint.b,
		MOVE_FILL_ALPHA * alpha * breathe), int(s * 0.10)), inner)
	# 柔光呼吸：两层向外递减的淡翠绿光带，不画实心粗块。
	for i in range(2):
		var grow := s * (0.02 + 0.028 * float(i)) * (0.94 + 0.06 * breathe)
		var glow := Color(JADE_LIGHT.r, JADE_LIGHT.g, JADE_LIGHT.b,
			(0.34 - 0.14 * float(i)) * alpha * breathe)
		canvas.draw_style_box(_ring_box(glow, maxf(1.0, s * 0.04), int(s * 0.10)), inner.grow(grow))
	# 加粗描边：贴格一圈明显翠绿实线。
	canvas.draw_style_box(_ring_box(tint, maxf(2.2, s * 0.040), int(s * 0.09)), inner)
	_draw_landing_corners(canvas, inner, s, alpha * breathe)


## 落点格呼吸系数（0.85..1.0）；周期与棋子可行动辉光不同，纯 sin、无随机/全局状态。
static func move_breathe(time := 0.0) -> float:
	var pulse := 0.5 - 0.5 * cos(TAU * time / MOVE_BREATH_PERIOD)
	return 0.85 + 0.15 * pulse


## 四角准星括号：整格落点语义的视觉标记，区别于棋子贴身霓虹绿框（180° 只翻格位不旋转）。
static func _draw_landing_corners(canvas: CanvasItem, inner: Rect2, s: float, alpha: float) -> void:
	var len := s * MOVE_CORNER_LEN
	var col := Color(JADE_LIGHT.r, JADE_LIGHT.g, JADE_LIGHT.b, 0.95 * clampf(alpha, 0.0, 1.0))
	var w := maxf(1.8, s * 0.028)
	var l := inner.position
	var r := inner.end
	canvas.draw_line(l, l + Vector2(len, 0), col, w, true)
	canvas.draw_line(l, l + Vector2(0, len), col, w, true)
	canvas.draw_line(Vector2(r.x, l.y), Vector2(r.x - len, l.y), col, w, true)
	canvas.draw_line(Vector2(r.x, l.y), Vector2(r.x, l.y + len), col, w, true)
	canvas.draw_line(Vector2(l.x, r.y), Vector2(l.x + len, r.y), col, w, true)
	canvas.draw_line(Vector2(l.x, r.y), Vector2(l.x, r.y - len), col, w, true)
	canvas.draw_line(r, r - Vector2(len, 0), col, w, true)
	canvas.draw_line(r, r - Vector2(0, len), col, w, true)


## 3×3 整圈外边框：按行动状态着色（可行动绿呼吸 / 敌方红 / 其余金）。
## 只沿整个九宫外轮廓画一圈，不逐格画框；纯几何、不旋转，180° 由格位坐标自然翻转。
static func draw_footprint_frame(
	canvas: CanvasItem, rect: Rect2, state: String, time := 0.0, alpha := 1.0
) -> void:
	if rect.size.x <= 4.0 or rect.size.y <= 4.0:
		return
	var border := maxf(2.5, rect.size.x * 0.012)
	var radius := int(rect.size.x * 0.014)
	var col := frame_color(state, time)
	var edge := Color(col.r, col.g, col.b, 0.90 * alpha)
	if state == "active":
		ACTIVE_GLOW.draw_aura(canvas, rect, float(radius), border, time)
		canvas.draw_style_box(_ring_box(edge, border, radius), rect)
		ACTIVE_GLOW.draw_frame_fx(canvas, rect, float(radius), border, time)
	else:
		canvas.draw_style_box(_ring_box(edge, border, radius), rect)
		var deep := GOLD_DEEP if state == "gold" else RED_DEEP
		canvas.draw_style_box(
			_ring_box(Color(deep.r, deep.g, deep.b, 0.55 * alpha),
				maxf(1.0, border * 0.45), radius), rect.grow(-border * 1.6)
		)


## 外边框颜色：可行动绿（提亮的翠绿）/ 敌方红 / 其余金；无随机、可静态断言。
static func frame_color(state: String, time := 0.0) -> Color:
	if state == "active":
		var pulse := 0.5 + 0.5 * sin(TAU * time / ACTIVE_GLOW.AURA_PERIOD)
		var tint := ACTIVE_GLOW._glow_tint(ACTIVE_GLOW.ACTIVE_GREEN)
		return Color(tint.r, tint.g, tint.b, 0.86 + 0.14 * pulse)
	if state == "enemy":
		return RED
	return GOLD_LIGHT


static func _round_box(color: Color, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.corner_radius_top_left = radius
	box.corner_radius_top_right = radius
	box.corner_radius_bottom_left = radius
	box.corner_radius_bottom_right = radius
	box.anti_aliasing = true
	return box


static func _ring_box(color: Color, width: float, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0, 0, 0, 0)
	box.border_color = color
	box.set_border_width_all(maxi(1, int(width)))
	box.corner_radius_top_left = radius
	box.corner_radius_top_right = radius
	box.corner_radius_bottom_left = radius
	box.corner_radius_bottom_right = radius
	box.anti_aliasing = true
	return box
