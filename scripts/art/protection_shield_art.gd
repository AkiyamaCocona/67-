extends RefCounted

## 「画地为牢」保护罩的纯绘制（2026-12-17 用户确认）：
## - 单格：古金双线圆角罩 + 贴边淡墨/暖金薄光 + 四角短云纹；中心透明，不遮挡
##   HP/ATK、关键词印章、星级、召唤失调沙漏、「变 N」朱印、英雄星级/王冠等内层内容。
## - 刻度珠只在罩沿（普通 5 颗 / 英雄 2 颗）：亮珠数 = 剩余回合；不画罩顶数字、
##   不写「盾」字（与圣盾的朱砂「盾」印区分）。
## - 颜色为古金/墨/月白金，不用绿/朱红/玉青；结束是收拢淡出、不做碎裂/破盾。
## 只读参数，不碰规则、输入、场景树状态；所有尺寸相对视图短边 s 等比缩放。

const GOLD := Color("#b8975d")
const GOLD_LIGHT := Color("#f0d9a0")
const WARM_GOLD := Color("#f7e6ad")
const PALE := Color("#f3ecd7")
const INK := Color("#242b24")

const NORMAL_BEADS := 5
const HERO_BEADS := 2
const MAX_BEADS := 6

## 双线圆角罩相对视图短边的外扩/内缩比例：普通令牌与英雄圆牌按各自尺寸适配。
const INNER_GROW_NORMAL := 0.024
const OUTER_GROW_NORMAL := 0.050
const INNER_GROW_HERO := 0.020
const OUTER_GROW_HERO := 0.040
const CORNER_RADIUS_RATIO := 0.13
## 罩沿刻度珠半径（s 比例）与最小可读半径。
const BEAD_RADIUS_RATIO := 0.020
const BEAD_MIN_RADIUS := 1.5
## 刻度珠间距（s 比例，按颗数分档；沿顶部罩沿居中排布）。
const BEAD_SPACING_BY_COUNT := {
	"1": 0.0,
	"2": 0.24,
	"3": 0.17,
	"4": 0.15,
	"5": 0.135,
	"6": 0.12,
}
## 1366×768 过挤时的简化阈值：只收短云纹，不压徽记。
const COMPACT_MAX_SIDE := 96.0


## 刻度珠颗数：普通罩 5、英雄罩 2；数据给了 max_turns 时按数据（1–6 夹取）。
static func bead_count(is_hero_shield: bool, max_turns := 0) -> int:
	if max_turns > 0:
		return clampi(max_turns, 1, MAX_BEADS)
	return HERO_BEADS if is_hero_shield else NORMAL_BEADS


static func inner_grow_ratio(is_hero_shield: bool) -> float:
	return INNER_GROW_HERO if is_hero_shield else INNER_GROW_NORMAL


static func outer_grow_ratio(is_hero_shield: bool) -> float:
	return OUTER_GROW_HERO if is_hero_shield else OUTER_GROW_NORMAL


static func corner_radius(view_size: Vector2) -> float:
	return minf(view_size.x, view_size.y) * CORNER_RADIUS_RATIO


static func bead_radius(view_size: Vector2) -> float:
	return maxf(BEAD_MIN_RADIUS, minf(view_size.x, view_size.y) * BEAD_RADIUS_RATIO)


static func is_compact(view_size: Vector2) -> bool:
	return minf(view_size.x, view_size.y) < COMPACT_MAX_SIDE


## 罩框圆角矩形（grow_ratio=s 的外扩比例；可传负值内缩）。
static func frame_rect(
	view_size: Vector2, is_hero_shield: bool, grow_ratio := -999.0
) -> Rect2:
	var ratio := outer_grow_ratio(is_hero_shield) if grow_ratio < -900.0 else grow_ratio
	var s := minf(view_size.x, view_size.y)
	return Rect2(Vector2.ZERO, view_size).grow(ratio * s)


## 刻度珠中心（视图本地坐标）：全部坐在罩框外沿顶部，按颗数居中排开（左→右）。
static func bead_positions(view_size: Vector2, count: int, is_hero_shield: bool) -> Array:
	var safe := clampi(count, 1, MAX_BEADS)
	var s := minf(view_size.x, view_size.y)
	var outer := frame_rect(view_size, is_hero_shield)
	var center_x := view_size.x * 0.5
	var row_y := outer.position.y
	var spacing_ratio := float(BEAD_SPACING_BY_COUNT.get(str(safe), 0.135))
	var spacing := s * spacing_ratio
	var positions: Array = []
	for i in safe:
		positions.append(Vector2(
			center_x + (float(i) - float(safe - 1) * 0.5) * spacing,
			row_y
		))
	return positions


## 第 index 颗刻度珠是否亮着：从左到右前 remaining 颗亮（剩余回合数）。
static func is_bead_lit(index: int, remaining: int) -> bool:
	return index >= 0 and index < maxi(0, remaining)


## 圆角矩形闭合路径（用于双线罩/涟漪描边）。
static func rounded_rect_points(
	rect: Rect2, radius: float, segments := 6
) -> PackedVector2Array:
	var out := PackedVector2Array()
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return out
	var r := clampf(radius, 0.0, minf(rect.size.x, rect.size.y) * 0.5)
	if r <= 0.05:
		out.append(rect.position)
		out.append(Vector2(rect.end.x, rect.position.y))
		out.append(rect.end)
		out.append(Vector2(rect.position.x, rect.end.y))
		out.append(rect.position)
		return out
	var corners := [
		[Vector2(rect.end.x - r, rect.position.y + r), -PI * 0.5],
		[Vector2(rect.end.x - r, rect.end.y - r), 0.0],
		[Vector2(rect.position.x + r, rect.end.y - r), PI * 0.5],
		[Vector2(rect.position.x + r, rect.position.y + r), PI],
	]
	for corner in corners:
		var center: Vector2 = corner[0]
		var start_angle: float = corner[1]
		for i in range(segments + 1):
			var angle := start_angle + PI * 0.5 * float(i) / float(segments)
			out.append(center + Vector2(cos(angle), sin(angle)) * r)
	out.append(out[0])
	return out


## 绘制整座护罩。state:
##   remaining:int, max_beads:int, is_hero:bool,
##   appear:0..1（施放入场；1=完整）, collapse:0..1（收拢淡出；0=完整）,
##   flash:0..1（被选目标尝试时罩框亮一下）, ripple:-1/0..1（免疫伤害淡金涟漪）,
##   bead_pulse_index:int + bead_pulse:0..1（刚熄灭的刻度珠柔和小弹/光环）,
##   tick_glow:0..1（回合刻度珠熄灭时罩轻亮）
static func draw(canvas: CanvasItem, view_size: Vector2, state: Dictionary) -> void:
	var s := minf(view_size.x, view_size.y)
	if s < 10.0:
		return
	var is_hero := bool(state.get("is_hero", false))
	var remaining := maxi(0, int(state.get("remaining", 0)))
	var count := int(state.get("max_beads", bead_count(is_hero)))
	if count <= 0 or count > MAX_BEADS:
		count = bead_count(is_hero)
	var appear := clampf(float(state.get("appear", 1.0)), 0.0, 1.0)
	var collapse := clampf(float(state.get("collapse", 0.0)), 0.0, 1.0)
	var flash := clampf(float(state.get("flash", 0.0)), 0.0, 1.0)
	var tick_glow := clampf(float(state.get("tick_glow", 0.0)), 0.0, 1.0)
	var ripple := float(state.get("ripple", -1.0))
	var bead_pulse_index := int(state.get("bead_pulse_index", -1))
	var bead_pulse := float(state.get("bead_pulse", -1.0))

	var appear_ease := 1.0 - pow(1.0 - appear, 3.0)
	var collapse_ease := collapse * collapse * (3.0 - 2.0 * collapse)
	var frame_alpha := appear_ease * (1.0 - collapse_ease)
	if frame_alpha <= 0.001:
		return

	# 入场从格子内沿稍内处散开归位；收拢时整座向中心收紧并淡出（无碎裂）。
	var extra := -0.020 * s * (1.0 - appear_ease)
	var shrink := -0.035 * s * collapse_ease
	var grow_inner := inner_grow_ratio(is_hero) * s + extra + shrink
	var grow_outer := outer_grow_ratio(is_hero) * s + extra + shrink
	var inner_rect := Rect2(Vector2.ZERO, view_size).grow(grow_inner)
	var outer_rect := Rect2(Vector2.ZERO, view_size).grow(grow_outer)
	var radius := maxf(2.0, corner_radius(view_size) + extra + shrink)

	_draw_halo(canvas, outer_rect, radius, s, frame_alpha, flash, tick_glow, appear_ease)
	_draw_double_frame(
		canvas, inner_rect, outer_rect, radius, s, frame_alpha, flash, tick_glow
	)
	if appear > 0.02:
		_draw_corner_clouds(
			canvas, outer_rect, s, frame_alpha, appear, is_compact(view_size), collapse_ease
		)
	if ripple >= 0.0 and ripple <= 1.0:
		_draw_ripple(canvas, view_size, outer_rect, s, radius, ripple, frame_alpha)
	_draw_beads(
		canvas, view_size, count, remaining, is_hero, s, frame_alpha,
		appear, collapse_ease, ripple, bead_pulse_index, bead_pulse
	)


static func _draw_halo(
	canvas: CanvasItem, outer: Rect2, radius: float, s: float,
	alpha: float, flash: float, tick_glow: float, appear_ease: float
) -> void:
	var pulse := maxf(flash, tick_glow * 0.65)
	# 外侧暖金薄光：只沿罩框外沿一圈，不填充中心。
	var halo_rect := outer.grow(0.012 * s)
	canvas.draw_polyline(
		rounded_rect_points(halo_rect, radius + 0.012 * s),
		Color(WARM_GOLD.r, WARM_GOLD.g, WARM_GOLD.b, (0.10 + 0.05 * appear_ease + 0.26 * pulse) * alpha),
		maxf(2.0, 0.024 * s), true
	)
	if pulse > 0.0:
		canvas.draw_polyline(
			rounded_rect_points(outer.grow(0.022 * s), radius + 0.022 * s),
			Color(WARM_GOLD.r, WARM_GOLD.g, WARM_GOLD.b, 0.22 * pulse * alpha),
			maxf(1.5, 0.014 * s), true
		)
	# 贴边淡墨：压在金线外缘，让古金线在宣纸/亮底色上不发虚。
	canvas.draw_polyline(
		rounded_rect_points(outer.grow(-0.004 * s), maxf(1.0, radius - 0.004 * s)),
		Color(INK.r, INK.g, INK.b, 0.14 * alpha),
		maxf(1.5, 0.016 * s), true
	)


static func _draw_double_frame(
	canvas: CanvasItem, inner: Rect2, outer: Rect2, radius: float, s: float,
	alpha: float, flash: float, tick_glow: float
) -> void:
	var w_inner := maxf(1.0, 0.010 * s)
	var w_outer := maxf(1.0, 0.009 * s)
	var boost := clampf(maxf(flash, tick_glow * 0.6), 0.0, 1.0)
	var outer_pts := rounded_rect_points(outer, radius)
	var inner_pts := rounded_rect_points(inner, maxf(1.0, radius - 0.020 * s))
	# 墨底衬线
	canvas.draw_polyline(outer_pts, Color(INK.r, INK.g, INK.b, 0.42 * alpha), w_outer + 1.2, true)
	canvas.draw_polyline(inner_pts, Color(INK.r, INK.g, INK.b, 0.34 * alpha), w_inner + 1.0, true)
	var outer_color := GOLD.lightened(0.25).lerp(PALE, boost)
	var inner_color := GOLD.lightened(0.08).lerp(PALE, boost)
	canvas.draw_polyline(
		outer_pts,
		Color(outer_color.r, outer_color.g, outer_color.b, (0.82 + 0.15 * boost) * alpha),
		w_outer + 0.8 * boost, true
	)
	canvas.draw_polyline(
		inner_pts,
		Color(inner_color.r, inner_color.g, inner_color.b, (0.86 + 0.10 * boost) * alpha),
		w_inner + 0.6 * boost, true
	)


static func _draw_corner_clouds(
	canvas: CanvasItem, outer: Rect2, s: float, alpha: float,
	appear: float, compact: bool, collapse_ease: float
) -> void:
	var local := clampf((appear - 0.18) / 0.55, 0.0, 1.0)
	var cloud_alpha := local * alpha
	if cloud_alpha <= 0.01:
		return
	var q := maxf(4.0, s * (0.066 if compact else 0.088))
	var shift := (1.0 - local) * q * 0.55 + collapse_ease * q * 0.65
	var corners := [
		[outer.position, Vector2(1.0, 1.0)],
		[Vector2(outer.end.x, outer.position.y), Vector2(-1.0, 1.0)],
		[Vector2(outer.position.x, outer.end.y), Vector2(1.0, -1.0)],
		[outer.end, Vector2(-1.0, -1.0)],
	]
	for item in corners:
		var corner_point: Vector2 = item[0]
		var inward: Vector2 = item[1]
		var origin: Vector2 = corner_point - inward * (shift + 0.004 * s)
		_draw_cloud_hook(canvas, origin, inward, q, s, cloud_alpha, compact)


## 四角短云纹：云头小卷 +（非简化尺寸）一笔短尾；只画在罩框外沿。
static func _draw_cloud_hook(
	canvas: CanvasItem, origin: Vector2, inward: Vector2, q: float,
	s: float, alpha: float, compact: bool
) -> void:
	var width := maxf(1.0, 0.010 * s)
	var center := origin + Vector2(inward.x * q * 0.46, inward.y * q * 0.46)
	var r := q * (0.26 if compact else 0.32)
	var start := PI * 0.55
	var ink_color := Color(INK.r, INK.g, INK.b, 0.38 * alpha)
	var gold_color := Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, 0.82 * alpha)
	canvas.draw_arc(center, r, start, start + PI * 1.30, 12, ink_color, width + 1.1, true)
	canvas.draw_arc(center, r, start, start + PI * 1.30, 12, gold_color, width, true)
	if not compact:
		var tail_a := origin + Vector2(inward.x * q * 0.80, inward.y * q * 0.42)
		var tail_b := origin + Vector2(inward.x * q * 0.98, inward.y * q * 0.50)
		canvas.draw_line(tail_a, tail_b, ink_color, width + 0.9, true)
		canvas.draw_line(tail_a, tail_b, gold_color, width * 0.85, true)
	canvas.draw_circle(center, maxf(1.0, q * 0.11), gold_color)


## 免疫伤害：罩面淡金涟漪向内收拢一圈 + 外沿柔光（不产生数字/不触发受击）。
static func _draw_ripple(
	canvas: CanvasItem, view_size: Vector2, outer: Rect2, s: float,
	radius: float, ripple: float, alpha: float
) -> void:
	var eased := 1.0 - pow(1.0 - ripple, 2.0)
	var fade := (1.0 - ripple) * alpha
	if fade <= 0.01:
		return
	var ring_rect := outer.grow(-eased * 0.075 * s)
	if ring_rect.size.x <= 2.0 or ring_rect.size.y <= 2.0:
		return
	var ring_r := maxf(1.0, radius - eased * 0.06 * s)
	canvas.draw_polyline(
		rounded_rect_points(ring_rect, ring_r),
		Color(WARM_GOLD.r, WARM_GOLD.g, WARM_GOLD.b, 0.62 * fade),
		maxf(1.5, 0.020 * s), true
	)
	var inner_ring := outer.grow(-eased * 0.125 * s)
	if inner_ring.size.x > 2.0 and inner_ring.size.y > 2.0:
		canvas.draw_polyline(
			rounded_rect_points(inner_ring, maxf(1.0, ring_r * 0.86)),
			Color(PALE.r, PALE.g, PALE.b, 0.40 * fade),
			maxf(1.0, 0.012 * s), true
		)


static func _draw_beads(
	canvas: CanvasItem, view_size: Vector2, count: int, remaining: int,
	is_hero: bool, s: float, alpha: float, appear: float, collapse_ease: float,
	ripple: float, bead_pulse_index: int, bead_pulse: float
) -> void:
	var positions := bead_positions(view_size, count, is_hero)
	var r := bead_radius(view_size)
	var ripple_bonus := 0.0
	if ripple >= 0.0 and ripple <= 1.0:
		ripple_bonus = 0.26 * (1.0 - ripple) + 0.10
	var center := view_size * 0.5
	for i in count:
		var pos: Vector2 = positions[i]
		if collapse_ease > 0.0:
			pos = pos.lerp(center, 0.14 * collapse_ease)
		var bead_alpha := alpha
		var lit := is_bead_lit(i, remaining)
		var scale := 1.0
		if appear < 1.0 and lit:
			# 施放时按顺序逐颗点亮（仅点亮 remaining 以内的珠）。
			var lit_start := 0.16 + 0.12 * float(i)
			var p := clampf((appear - lit_start) / 0.22, 0.0, 1.0)
			if p <= 0.0:
				lit = false
			else:
				scale = 1.0 + 0.35 * sin(p * PI)
			bead_alpha *= clampf(appear * 2.2, 0.0, 1.0)
		# 刚熄灭的刻度珠：柔和小弹光环。
		if i == bead_pulse_index and bead_pulse >= 0.0 and bead_pulse <= 1.0:
			var ring_a := (1.0 - bead_pulse) * alpha
			canvas.draw_arc(
				pos, r * (1.15 + 2.1 * bead_pulse), 0.0, TAU, 18,
				Color(WARM_GOLD.r, WARM_GOLD.g, WARM_GOLD.b, 0.62 * ring_a),
				maxf(1.0, r * 0.46), true
			)
		if lit:
			var glow_alpha := (0.16 + 0.08 * sin(appear * PI) + ripple_bonus) * bead_alpha
			canvas.draw_circle(
				pos, r * (1.9 + ripple_bonus * 1.2),
				Color(WARM_GOLD.r, WARM_GOLD.g, WARM_GOLD.b, clampf(glow_alpha, 0.0, 0.6))
			)
			canvas.draw_circle(pos, r * 1.24, Color(INK.r, INK.g, INK.b, 0.84 * bead_alpha))
			canvas.draw_circle(
				pos, r * 0.95 * scale,
				Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, bead_alpha)
			)
			canvas.draw_circle(
				pos + Vector2(-r * 0.26, -r * 0.28), r * 0.34,
				Color(1.0, 0.98, 0.90, 0.85 * bead_alpha)
			)
		else:
			# 熄灭：暗墨珠 + 暗古金细圈（保持刻度位置可读）。
			canvas.draw_circle(pos, r * 1.12, Color(INK.r, INK.g, INK.b, 0.76 * bead_alpha))
			canvas.draw_arc(
				pos, r * 1.12, 0.0, TAU, 16,
				Color(GOLD.r, GOLD.g, GOLD.b, 0.62 * bead_alpha),
				maxf(1.0, r * 0.42), true
			)
			canvas.draw_circle(
				pos, r * 0.46,
				Color(GOLD.darkened(0.35).r, GOLD.darkened(0.35).g, GOLD.darkened(0.35).b, 0.35 * bead_alpha)
			)
