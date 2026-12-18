extends RefCounted

## 定身术纯程序绘制（2026-12-18 用户确认 4 项表现全按推荐）：
## - 常驻状态：赭金轻呼吸黄框（普通棋子令牌框 / 英雄环形黄辉光）+ 细金锁链 + 朱印「定」；
## - 一次施放：0.15s 朱砂结印 → 0.30s 朱砂墨绳单弧飞行 → 命中缠绕/朱印/黄框；
## - 到期解除：0.25s 锁链断成墨屑淡出、恢复原边框色。
## 只画显示，不读规则、不碰状态、不加外部美术。180° 翻转只翻格位，本绘制不旋转文字/图案。

const GOLD := Color("#c8a13a")
const GOLD_LIGHT := Color("#f2dfa0")
const GOLD_DEEP := Color(0.42, 0.29, 0.07, 0.96)
const SEAL_RED := Color("#a64230")
const SEAL_RED_LIGHT := Color("#c8553d")
const SEAL_PAPER := Color("#f0e4c8")
const INK := Color(0.14, 0.10, 0.06, 0.92)

const BREATH_PERIOD := 2.0
const BREATH_MIN := 0.92
const BREATH_MAX := 1.0

## 令牌黄框几何与普通棋子 piece_art.draw_board_token 保持一致。
const PLAQUE_INSET := 0.02
const PLAQUE_SIZE := 0.96
const PLAQUE_RADIUS := 0.145
const PLAQUE_BORDER := 0.045

## 施放时序（秒）：结印 → 单弧墨绳 → 巨「定」缓缓压落 → 命中缠绕收尾。
const SEAL_TIME := 0.15
const ROPE_TIME := 0.30
const DESCENT_TIME := 0.55
const IMPACT_TIME := 0.15
const CAST_DURATION := SEAL_TIME + ROPE_TIME + DESCENT_TIME + IMPACT_TIME  # 1.15s
const EXPIRE_DURATION := 0.25

## 巨「定」：自目标格上方缓缓下降，字号占格宽约 0.82，不越过所在格。
const GIANT_TEXT := "定"
const GIANT_FONT_RATIO := 0.82
const GIANT_START_RATIO := -0.60
const GIANT_END_RATIO := 0.50
const GIANT_SQUASH := 0.055
const GIANT_FALL_POWER := 1.4
## 巨字墨色描边与朱砂填充（复用令牌朱印配色，不引入新外部美术）。
const GIANT_OUTLINE := Color(0.16, 0.09, 0.05, 0.88)

static var _giant_font: SystemFont


## 巨「定」用仿宋字库（与商店/朱印同一字体族），单元测试/无字体环境可回退。
static func giant_font() -> SystemFont:
	if _giant_font == null:
		var font := SystemFont.new()
		font.font_names = PackedStringArray([
			"FangSong", "仿宋", "STKaiti", "KaiTi", "Microsoft YaHei", "SimSun",
		])
		font.font_weight = 700
		_giant_font = font
	return _giant_font


## 轻呼吸（约 2s 周期、幅度 0.92–1.0），只改亮度/不透明度，不做多层柔光。
static func breath(time: float) -> float:
	var wave := 0.5 + 0.5 * sin(TAU * time / BREATH_PERIOD)
	return lerpf(BREATH_MIN, BREATH_MAX, wave)


static func plaque_rect(size: Vector2) -> Rect2:
	var side := minf(size.x, size.y)
	var inset := side * PLAQUE_INSET
	return Rect2(
		Vector2((size.x - side) * 0.5, (size.y - side) * 0.5) + Vector2.ONE * inset,
		Vector2.ONE * (side - inset * 2.0)
	)


static func _box(radius: float, border_color: Color, border_width: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0, 0, 0, 0)
	box.border_color = border_color
	box.border_width_left = maxi(1, int(round(border_width)))
	box.border_width_top = box.border_width_left
	box.border_width_right = box.border_width_left
	box.border_width_bottom = box.border_width_left
	var r := maxi(2, int(round(radius)))
	box.corner_radius_top_left = r
	box.corner_radius_top_right = r
	box.corner_radius_bottom_left = r
	box.corner_radius_bottom_right = r
	return box


## 普通棋子常驻黄框：赭金单框 + 一圈细金内线；覆盖绿框/红框/先攻荧光绿。
## 不画 HP/ATK 徽记、沙漏、星级、印章、烟雾；这些由棋子视图照常绘制。
static func draw_token_frame(
	canvas: CanvasItem, size: Vector2, time: float, alpha := 1.0
) -> void:
	var a := clampf(alpha, 0.0, 1.0)
	if a <= 0.001 or size.x < 6.0 or size.y < 6.0:
		return
	var side := minf(size.x, size.y)
	var plaque := plaque_rect(size)
	var b := breath(time)
	canvas.draw_style_box(
		_box(
			side * PLAQUE_RADIUS,
			Color(GOLD.r, GOLD.g, GOLD.b, a * b),
			maxf(1.0, side * PLAQUE_BORDER)
		),
		plaque
	)
	# 细金内线：不叠柔光，只强调「被锁住」的双线质感。
	canvas.draw_style_box(
		_box(
			maxf(2.0, side * (PLAQUE_RADIUS - 0.045)),
			Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, a * b * 0.72),
			maxf(1.0, side * 0.012)
		),
		plaque.grow(-side * 0.062)
	)


## 细金锁链：沿令牌框一圈的短链环（常驻，到期时随 alpha 淡出）。
static func draw_token_chains(
	canvas: CanvasItem, size: Vector2, time: float, alpha := 1.0
) -> void:
	var a := clampf(alpha, 0.0, 1.0)
	if a <= 0.001 or size.x < 6.0 or size.y < 6.0:
		return
	var side := minf(size.x, size.y)
	var plaque := plaque_rect(size)
	var b := breath(time)
	var tint := Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, a * b * 0.82)
	var links := 14
	var width := maxf(1.0, side * 0.010)
	for i in links:
		var t := float(i) / float(links)
		var p := _perimeter_point(plaque, t)
		var dir := _perimeter_tangent(plaque, t)
		var half := side * 0.030
		var normal := Vector2(-dir.y, dir.x)
		var center := p + normal * side * 0.016
		canvas.draw_line(
			center - dir * half, center + dir * half, tint, width, true
		)
		canvas.draw_arc(
			center, half * 0.62, 0.0, TAU, 10,
			Color(GOLD_DEEP.r, GOLD_DEEP.g, GOLD_DEEP.b, a * 0.55),
			maxf(0.8, width * 0.55), true
		)


static func _perimeter_point(rect: Rect2, t: float) -> Vector2:
	var perim := (rect.size.x + rect.size.y) * 2.0
	var d := fposmod(t, 1.0) * perim
	if d < rect.size.x:
		return Vector2(rect.position.x + d, rect.position.y)
	d -= rect.size.x
	if d < rect.size.y:
		return Vector2(rect.end.x, rect.position.y + d)
	d -= rect.size.y
	if d < rect.size.x:
		return Vector2(rect.end.x - d, rect.end.y)
	d -= rect.size.x
	return Vector2(rect.position.x, rect.end.y - d)


static func _perimeter_tangent(rect: Rect2, t: float) -> Vector2:
	var perim := (rect.size.x + rect.size.y) * 2.0
	var d := fposmod(t, 1.0) * perim
	if d < rect.size.x:
		return Vector2.RIGHT
	d -= rect.size.x
	if d < rect.size.y:
		return Vector2.DOWN
	d -= rect.size.y
	if d < rect.size.x:
		return Vector2.LEFT
	return Vector2.UP


## 朱印「定」：令牌下中（避开星级/沙漏/HP/ATK/关键词印章），英雄画在外框下中。
static func draw_seal(
	canvas: CanvasItem, size: Vector2, font: Font, alpha := 1.0, hero := false
) -> void:
	var a := clampf(alpha, 0.0, 1.0)
	if a <= 0.001 or size.x < 8.0 or size.y < 8.0 or font == null:
		return
	var side := minf(size.x, size.y)
	var radius := side * (0.082 if hero else 0.10)
	var center := Vector2(size.x * 0.5, size.y * (0.83 if hero else 0.68))
	canvas.draw_circle(center, radius, Color(SEAL_RED.r, SEAL_RED.g, SEAL_RED.b, a * 0.92))
	canvas.draw_arc(
		center, radius, 0.0, TAU, 24,
		Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, a * 0.88),
		maxf(1.0, radius * 0.16), true
	)
	var fs := maxi(8, int(round(radius * 1.12)))
	var text := "定"
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var baseline := center.y + (font.get_ascent(fs) - font.get_descent(fs)) * 0.5
	canvas.draw_string(
		font,
		Vector2(center.x - tw * 0.5, baseline),
		text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
		Color(SEAL_PAPER.r, SEAL_PAPER.g, SEAL_PAPER.b, a)
	)


## 英雄常驻黄框：环形黄辉光（单层，避免多层柔光抢绿框/红框语义）。
static func draw_hero_ring(
	canvas: CanvasItem, size: Vector2, time: float, alpha := 1.0
) -> void:
	var a := clampf(alpha, 0.0, 1.0)
	if a <= 0.001 or size.x < 8.0 or size.y < 8.0:
		return
	var side := minf(size.x, size.y)
	var center := size * 0.5 + Vector2(0.0, side * 0.03)
	var radius := side * 0.30
	var b := breath(time)
	canvas.draw_arc(
		center, radius * 1.08, 0.0, TAU, 64,
		Color(GOLD.r, GOLD.g, GOLD.b, a * b * 0.90),
		maxf(2.0, radius * 0.085), true
	)
	canvas.draw_arc(
		center, radius * 1.18, 0.0, TAU, 64,
		Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, a * b * 0.38),
		maxf(1.0, radius * 0.025), true
	)


## 单弧墨绳：起点—终点为弦、控制点沿法线偏出，只有一段弧（与攻击箭片同一语言）。
static func rope_point(from: Vector2, to: Vector2, t: float) -> Vector2:
	var delta := to - from
	var normal := Vector2(-delta.y, delta.x).normalized()
	var bulge := clampf(absf(delta.x) / maxf(1.0, delta.length()), 0.0, 1.0)
	var control := (from + to) * 0.5 + normal * delta.length() * (0.12 + 0.16 * bulge)
	var u := 1.0 - t
	return u * u * from + 2.0 * u * t * control + t * t * to


static func draw_rope_arc(
	canvas: CanvasItem, from: Vector2, to: Vector2, progress: float, cell: float
) -> void:
	var p := clampf(progress, 0.0, 1.0)
	if p <= 0.0:
		return
	var steps := maxi(2, int(round(22.0 * p)))
	var pts := PackedVector2Array()
	for i in steps + 1:
		pts.append(rope_point(from, to, p * float(i) / float(steps)))
	var width := maxf(1.5, cell * 0.024)
	canvas.draw_polyline(pts, Color(INK.r, INK.g, INK.b, 0.55), width * 2.2, true)
	canvas.draw_polyline(
		pts, Color(SEAL_RED_LIGHT.r, SEAL_RED_LIGHT.g, SEAL_RED_LIGHT.b, 0.94), width, true
	)
	# 绳头朱砂结印。
	canvas.draw_circle(pts[pts.size() - 1], width * 1.4, SEAL_RED)


## 命中缠绕：目标格外沿的几道朱砂链环与飞屑（瞬时，不常驻）。
static func draw_impact(
	canvas: CanvasItem, target: Vector2, cell: float, progress: float
) -> void:
	var p := clampf(progress, 0.0, 1.0)
	var fade := clampf((1.0 - p) * 2.4, 0.0, 1.0)
	if fade <= 0.001:
		return
	var radius := cell * (0.30 + 0.14 * p)
	canvas.draw_arc(
		target, radius, 0.0, TAU, 36,
		Color(GOLD.r, GOLD.g, GOLD.b, 0.86 * fade),
		maxf(1.5, cell * 0.030), true
	)
	for i in 6:
		var angle := TAU * float(i) / 6.0 + p * 0.9
		var inner := target + Vector2(cos(angle), sin(angle)) * radius * 0.78
		var outer := target + Vector2(cos(angle), sin(angle)) * radius * 1.12
		canvas.draw_line(
			inner, outer,
			Color(SEAL_RED.r, SEAL_RED.g, SEAL_RED.b, 0.82 * fade),
			maxf(1.0, cell * 0.018), true
		)


## 巨字中心的纵向轨迹（格内本地坐标）：缓入下落，供绘制与测试共用。
static func giant_center_y(side: float, progress: float) -> float:
	var p := clampf(progress, 0.0, 1.0)
	var e := pow(p, GIANT_FALL_POWER)
	return lerp(side * GIANT_START_RATIO, side * GIANT_END_RATIO, e)


## 巨大「定」字自格上方缓缓压落（本次新动画，纯程序绘制）：
## 缓入下落（GIANT_FALL_POWER）+ 落地轻微下压顿感；整体裁在目标格内，不遮其它格。
## 令牌上常驻的小朱印「定」由 draw_seal 画，二者互不替代。
static func draw_descending_glyph(
	canvas: CanvasItem, size: Vector2, font: Font, progress: float
) -> void:
	var p := clampf(progress, 0.0, 1.0)
	var side := minf(size.x, size.y)
	if p >= 1.0 or side < 8.0 or font == null:
		return
	# 缓入：开头慢、接近格心时略快；最后 14% 加一次轻压回弹。
	var squash := 1.0
	if p > 0.86:
		squash = 1.0 - GIANT_SQUASH * sin((p - 0.86) / 0.14 * PI)
	var center_y := giant_center_y(side, p)
	var fs := maxi(12, int(round(side * GIANT_FONT_RATIO * squash)))
	var tw := font.get_string_size(GIANT_TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var x := size.x * 0.5 - tw * 0.5
	var baseline := center_y + (font.get_ascent(fs) - font.get_descent(fs)) * 0.5
	var alpha := clampf(p * 8.0, 0.0, 1.0)
	# 淡金光晕随下落增强，压在字背后（单层，不做多层柔光）。
	canvas.draw_circle(
		Vector2(size.x * 0.5, center_y), side * 0.40,
		Color(GOLD.r, GOLD.g, GOLD.b, 0.10 * alpha)
	)
	# 墨色伪描边：八向微偏移画一遍，再压朱砂实心字。
	var outline := maxf(1.0, side * 0.012)
	for ox in [-1.0, 0.0, 1.0]:
		for oy in [-1.0, 0.0, 1.0]:
			if ox == 0.0 and oy == 0.0:
				continue
			canvas.draw_string(
				font, Vector2(x + ox * outline, baseline + oy * outline),
				GIANT_TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
				Color(GIANT_OUTLINE.r, GIANT_OUTLINE.g, GIANT_OUTLINE.b, alpha)
			)
	canvas.draw_string(
		font, Vector2(x, baseline), GIANT_TEXT,
		HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
		Color(SEAL_RED.r, SEAL_RED.g, SEAL_RED.b, 0.96 * alpha)
	)
	# 落地前一点墨尘，呼应锁链缠绕。
	if p > 0.88:
		var dust := clampf((p - 0.88) / 0.12, 0.0, 1.0)
		for i in 8:
			var angle := TAU * float(i) / 8.0
			var r := side * (0.34 + 0.08 * dust)
			var c := Vector2(size.x * 0.5, side * GIANT_END_RATIO) \
				+ Vector2(cos(angle), sin(angle)) * r
			canvas.draw_circle(
				c, maxf(1.0, side * 0.010),
				Color(INK.r, INK.g, INK.b, 0.55 * (1.0 - dust))
			)


## 到期：锁链断成墨屑向外飞散并淡出（约 0.25s）。
static func draw_expire(
	canvas: CanvasItem, target: Vector2, cell: float, progress: float
) -> void:
	var p := clampf(progress, 0.0, 1.0)
	var fade := clampf(1.0 - p, 0.0, 1.0)
	if fade <= 0.001:
		return
	for i in 12:
		var angle := TAU * float(i) / 12.0
		var r := cell * (0.22 + 0.26 * p)
		var center := target + Vector2(cos(angle), sin(angle)) * r
		var len := cell * 0.045 * fade
		canvas.draw_line(
			center - Vector2(len, 0.0), center + Vector2(len, 0.0),
			Color(INK.r, INK.g, INK.b, 0.78 * fade),
			maxf(1.0, cell * 0.014), true
		)
	canvas.draw_arc(
		target, cell * (0.26 + 0.10 * p), 0.0, TAU, 32,
		Color(GOLD.r, GOLD.g, GOLD.b, 0.62 * fade),
		maxf(1.0, cell * 0.018), true
	)
