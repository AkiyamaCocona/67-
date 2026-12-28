extends RefCounted

## 安检墙纯绘制与几何（纯表现层，2026-12-28；无外部图片、不碰规则/输入/场景树状态）：
## - 水墨长方墙：覆盖实际 cells 包围盒内收 INSET_RATIO 的整块圆角石墙（1×1..1×5 连续；2★≤3 / 3★≤5）；
## - 墨石/砚青底 + 敌我双色双线描边 + 四角钉（己方金黄 / 敌方朱红，与棋子敌我边框约定一致）；
## - 中央显示当前总血量 hp（满血白字、未满血红字，墨描边，不显示 /max；字形始终正立）；
## - 动画参数：appear 0..1（升起淡入 + 墨尘）、flash 0..1（受击红闪）、destroy 0..1（淡出 + 墨烟）。
## 只读写传入参数；所有尺寸相对块高等比缩放。

const Z_LAYER := 878
## 高于 GroundEffects(870) / GroundTreasures(875)；低于 FatianLayer(879) / 棋子(880/900)。
const INSET_RATIO := 0.08

const STONE_DARK := Color("#1f2723")
const STONE_MID := Color("#313c36")
const STONE_LIGHT := Color("#4a5a51")
const INK := Color("#161c19")
const GOLD := Color("#c9a45f")
const GOLD_LIGHT := Color("#f0d9a0")
## 敌我边框：己方=金黄（沿用原金线），敌方=朱红（与棋子敌方红框 #b2382b 同一色系、略提亮便于
## 在墨石底上辨识）；仍比未满血 HP 红字（HP_HURT #ff5544，另带深墨描边）更深，不混色。
const FRAME_FRIEND := GOLD
const FRAME_FRIEND_LIGHT := GOLD_LIGHT
const FRAME_ENEMY := Color("#c23b2c")
const FRAME_ENEMY_LIGHT := Color("#ee6a58")
const SEAL_RED := Color("#a64230")
const HP_FULL := Color("#f7f7f1")
const HP_HURT := Color("#ff5544")
const HP_OUTLINE := Color(0.09, 0.02, 0.02, 0.95)
const DUST := Color(0.24, 0.29, 0.25, 0.75)
const PREVIEW_FILL := Color(0.86, 0.89, 0.80, 0.16)
const PREVIEW_LINE := Color("#e3c47c")
const HP_FONT_RATIO := 0.38
const MIN_FONT := 12
const MAX_FONT := 72


## 墙块矩形：cells 的局部矩形并集内收 INSET_RATIO × 格短边（0.06–0.10 规格内）。
static func block_rect(cell_rects: Array, inset_ratio := INSET_RATIO) -> Rect2:
	var box := Rect2()
	var has_cell := false
	var min_side := INF
	for raw in cell_rects:
		if not (raw is Rect2):
			continue
		var r: Rect2 = raw
		if r.size.x <= 0.0 or r.size.y <= 0.0:
			continue
		box = r if not has_cell else box.merge(r)
		has_cell = true
		min_side = minf(min_side, minf(r.size.x, r.size.y))
	if not has_cell:
		return Rect2()
	var inset := min_side * clampf(inset_ratio, 0.0, 0.25)
	return box.grow(-inset)


## 圆角矩形闭合路径（填充/描边共用）。
static func rounded_points(rect: Rect2, radius: float, segments := 5) -> PackedVector2Array:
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


static func hp_text(hp: int) -> String:
	return str(maxi(0, hp))


## 敌我边框主色 / 高光色（纯表现；本地/热座按本地视角，联机按 local_side 判敌我）。
static func frame_color(enemy: bool) -> Color:
	return FRAME_ENEMY if enemy else FRAME_FRIEND


static func frame_light(enemy: bool) -> Color:
	return FRAME_ENEMY_LIGHT if enemy else FRAME_FRIEND_LIGHT


## 满血白字、未满血红字（与 HP 徽记口径一致）。
static func hp_color(hp: int, max_hp: int) -> Color:
	if max_hp > 0 and hp >= max_hp:
		return HP_FULL
	return HP_HURT


static func font_size_for(rect: Rect2) -> int:
	return clampi(int(round(rect.size.y * HP_FONT_RATIO)), MIN_FONT, MAX_FONT)


## 讲解/测试用：血量文字相对块矩形的居中布局。
static func hp_text_layout(font: Font, hp: int, max_hp: int, rect: Rect2) -> Dictionary:
	var size := font_size_for(rect)
	var text := hp_text(hp)
	return {
		"text": text,
		"font_size": size,
		"color": hp_color(hp, max_hp),
		"center": rect.get_center(),
		"outline_size": maxi(2, int(round(float(size) * 0.14))),
	}


## 绘制整面墙。params: hp, max_hp, enemy(bool 相对本地视角是否敌方), appear(0..1),
## flash(0..1), destroy(0..1), shake(Vector2), cell_count(int)。文字始终正立（仅平移/淡出/不旋转）。
static func draw(canvas: CanvasItem, rect: Rect2, params: Dictionary, font: Font = null) -> void:
	if rect.size.x <= 1.0 or rect.size.y <= 1.0:
		return
	var hp := maxi(0, int(params.get("hp", 0)))
	var max_hp := maxi(0, int(params.get("max_hp", hp)))
	var appear := clampf(float(params.get("appear", 1.0)), 0.0, 1.0)
	var flash := clampf(float(params.get("flash", 0.0)), 0.0, 1.0)
	var destroy := clampf(float(params.get("destroy", 0.0)), 0.0, 1.0)
	var shake_raw = params.get("shake", Vector2.ZERO)
	var shake: Vector2 = shake_raw if shake_raw is Vector2 else Vector2.ZERO
	var cell_count := maxi(1, int(params.get("cell_count", 1)))
	var enemy := bool(params.get("enemy", false))
	var appear_ease := 1.0 - pow(1.0 - appear, 3.0)
	var destroy_ease := destroy * destroy * (3.0 - 2.0 * destroy)
	var alpha := appear_ease * (1.0 - destroy_ease)
	if alpha <= 0.002:
		return
	var s := minf(rect.size.x, rect.size.y)
	var radius := clampf(s * 0.14, 3.0, rect.size.y * 0.35)
	var rise := Vector2(0.0, (1.0 - appear_ease) * rect.size.y * 0.22)
	canvas.draw_set_transform(shake + rise, 0.0, Vector2.ONE)
	_draw_shadow(canvas, rect, radius, s, alpha)
	_draw_body(canvas, rect, radius, s, alpha, flash)
	_draw_ornaments(canvas, rect, s, alpha, flash, enemy)
	if font != null:
		_draw_hp(canvas, font, rect, hp, max_hp, alpha)
	if appear < 1.0:
		_draw_dust(canvas, rect, 1.0 - appear_ease, alpha, cell_count, true)
	if destroy > 0.0:
		_draw_dust(canvas, rect, destroy_ease, alpha, cell_count, false)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 选点悬停预览：半透明墙形状 + 金色外框，让玩家看清实际生成形状（1×1..1×5 连续）。
static func draw_preview(canvas: CanvasItem, rect: Rect2) -> void:
	if rect.size.x <= 1.0 or rect.size.y <= 1.0:
		return
	var s := minf(rect.size.x, rect.size.y)
	var radius := clampf(s * 0.14, 3.0, rect.size.y * 0.35)
	var pts := rounded_points(rect, radius)
	canvas.draw_colored_polygon(pts, PREVIEW_FILL)
	var base := rounded_points(rect, radius)
	canvas.draw_polyline(base, Color(GOLD.r, GOLD.g, GOLD.b, 0.85), maxf(1.6, s * 0.035), true)
	var inner := rounded_points(rect.grow(-s * 0.075), maxf(1.0, radius - s * 0.075))
	canvas.draw_polyline(inner, Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, 0.55), maxf(1.0, s * 0.02), true)


static func _draw_shadow(canvas: CanvasItem, rect: Rect2, radius: float, s: float, alpha: float) -> void:
	var shadow := Rect2(rect.position + Vector2(0.0, s * 0.06), rect.size)
	canvas.draw_colored_polygon(rounded_points(shadow, radius), Color(0.02, 0.03, 0.02, 0.38 * alpha))


static func _draw_body(canvas: CanvasItem, rect: Rect2, radius: float, s: float, alpha: float, flash: float) -> void:
	var outer := rounded_points(rect, radius)
	canvas.draw_colored_polygon(outer, Color(STONE_DARK.r, STONE_DARK.g, STONE_DARK.b, 0.96 * alpha))
	var mid_rect := rect.grow(-s * 0.055)
	var mid := rounded_points(mid_rect, maxf(1.0, radius - s * 0.055))
	canvas.draw_colored_polygon(mid, Color(STONE_MID.r, STONE_MID.g, STONE_MID.b, 0.97 * alpha))
	# 砚青石面高光与横向墨筋。
	var top_band := Rect2(mid_rect.position + Vector2(s * 0.05, s * 0.05), Vector2(mid_rect.size.x - s * 0.10, mid_rect.size.y * 0.30))
	canvas.draw_colored_polygon(rounded_points(top_band, maxf(1.0, radius * 0.6)), Color(STONE_LIGHT.r, STONE_LIGHT.g, STONE_LIGHT.b, 0.24 * alpha))
	var grain_y := mid_rect.position.y + mid_rect.size.y * 0.68
	canvas.draw_line(
		Vector2(mid_rect.position.x + s * 0.12, grain_y),
		Vector2(mid_rect.end.x - s * 0.12, grain_y + s * 0.02),
		Color(INK.r, INK.g, INK.b, 0.42 * alpha), maxf(1.0, s * 0.03), true
	)
	canvas.draw_line(
		Vector2(mid_rect.position.x + s * 0.22, grain_y + s * 0.07),
		Vector2(mid_rect.end.x - s * 0.18, grain_y + s * 0.085),
		Color(INK.r, INK.g, INK.b, 0.28 * alpha), maxf(1.0, s * 0.022), true
	)
	# 受击红闪：淡朱砂罩层 + 红描边。
	if flash > 0.01:
		canvas.draw_colored_polygon(mid, Color(1.0, 0.32, 0.22, 0.42 * flash * alpha))
		canvas.draw_polyline(rounded_points(rect.grow(-s * 0.02), radius), Color(1.0, 0.42, 0.32, 0.85 * flash * alpha), maxf(1.6, s * 0.045), true)


static func _draw_ornaments(
	canvas: CanvasItem, rect: Rect2, s: float, alpha: float, flash: float, enemy := false
) -> void:
	var radius := clampf(s * 0.14, 3.0, rect.size.y * 0.35)
	var outer_rect := rect.grow(-s * 0.025)
	var inner_rect := rect.grow(-s * 0.075)
	var base := frame_color(enemy)
	var light := frame_light(enemy)
	var gold_boost := clampf(flash, 0.0, 1.0)
	var outer_color := base.lightened(0.18).lerp(light, gold_boost)
	canvas.draw_polyline(
		rounded_points(outer_rect, maxf(1.0, radius - s * 0.025)),
		Color(outer_color.r, outer_color.g, outer_color.b, 0.92 * alpha),
		maxf(1.4, s * 0.032), true
	)
	var inner_alpha := 0.62 if enemy else 0.55
	canvas.draw_polyline(
		rounded_points(inner_rect, maxf(1.0, radius - s * 0.075)),
		Color(base.r, base.g, base.b, inner_alpha * alpha),
		maxf(1.0, s * 0.022), true
	)
	# 四角钉（小圆点）：己方金钉 / 敌方红钉，几何不变。
	var inset := s * 0.115
	var stud := maxf(1.4, s * 0.035)
	for corner in [
		rect.position + Vector2(inset, inset),
		Vector2(rect.end.x - inset, rect.position.y + inset),
		Vector2(rect.position.x + inset, rect.end.y - inset),
		rect.end - Vector2(inset, inset),
	]:
		canvas.draw_circle(corner, stud + maxf(1.0, s * 0.012), Color(INK.r, INK.g, INK.b, 0.65 * alpha))
		canvas.draw_circle(corner, stud, Color(light.r, light.g, light.b, 0.92 * alpha))


static func _draw_hp(canvas: CanvasItem, font: Font, rect: Rect2, hp: int, max_hp: int, alpha: float) -> void:
	var layout := hp_text_layout(font, hp, max_hp, rect)
	var size := int(layout["font_size"])
	var center: Vector2 = layout["center"]
	var baseline := Vector2(
		rect.position.x,
		center.y + (font.get_ascent(size) - font.get_descent(size)) * 0.5
	)
	var text := str(layout["text"])
	var col: Color = layout["color"]
	canvas.draw_string_outline(
		font, baseline, text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, size,
		int(layout["outline_size"]), Color(HP_OUTLINE.r, HP_OUTLINE.g, HP_OUTLINE.b, HP_OUTLINE.a * alpha)
	)
	canvas.draw_string(
		font, baseline, text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, size,
		Color(col.r, col.g, col.b, alpha)
	)


## 升起/消散墨尘：确定性排布（不用随机），围绕块四周向上/向外飘散。
static func _draw_dust(
	canvas: CanvasItem, rect: Rect2, progress: float, alpha: float,
	cell_count: int, rising: bool
) -> void:
	var count := 4 + cell_count * 3
	var s := minf(rect.size.x, rect.size.y)
	var fade := (1.0 - progress) if rising else progress
	var puff := clampf(progress, 0.0, 1.0)
	for i in count:
		var frac := fposmod(float(i) * 0.37 + 0.13, 1.0)
		var x := rect.position.x + rect.size.x * frac
		var local := clampf(puff - float(i % 4) * 0.07, 0.0, 1.0)
		var y := rect.end.y - local * rect.size.y * (0.42 if rising else 0.55)
		var radius := maxf(1.2, s * (0.045 + 0.022 * float(i % 3)))
		var dust_alpha := alpha * (1.0 - puff) * 0.72 if rising else alpha * fade * 0.8
		canvas.draw_circle(Vector2(x, y), radius * (1.0 + puff * 0.6), Color(DUST.r, DUST.g, DUST.b, dust_alpha))
		if i % 3 == 0:
			canvas.draw_circle(
				Vector2(x, y), radius * 0.45,
				Color(SEAL_RED.r, SEAL_RED.g, SEAL_RED.b, dust_alpha * 0.45)
			)
