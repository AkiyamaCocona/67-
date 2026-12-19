extends RefCounted

## 法天象地整块法相绘制（纯表现层，2026-12-19 定稿 decisions/0039 §11）：
## - 一整块跨 3×3 的巨大法相（不是 9 个小猴）：外部图 fatian.png 等比 cover 铺九宫，
##   缺图回退复用猴哥 token.png / full.png（同现 PagodaArtAssets 的 showcase_texture）；
## - 程序绘制保留：金色符文圈 / 金莲墨浪 / 金甲法相虚影 / 经文绕体 / 云雷 / 金砖莲台 /
##   「法」字金纹 / 金光爆闪 / 双线描金四角云纹 / 呼吸光环 / 绿格金色描边 / 40 格红框准星；
## - 中心格的 HP/ATK 只画一次、字号随形态放大；180° 只翻格位、图案文字不旋转。
## 纯静态绘制：不读规则、不改状态、不碰输入。所有点数/路径由调用方预计算传入（性能预算）。

const HpBadgeScript := preload("res://scripts/art/hp_badge.gd")
const AtkBadgeScript := preload("res://scripts/art/atk_badge.gd")

const GOLD := Color("#b8975d")
const GOLD_LIGHT := Color("#e8cf86")
const GOLD_DEEP := Color("#6d5427")
const INK := Color("#242b24")
const PAPER := Color("#f3ecd7")
const RED := Color("#a64230")
const JADE := Color("#3fbf63")
const SHADOW := Color(0.04, 0.03, 0.02, 0.55)


## 等比 cover 的源裁切矩形：在 src 上取与 dst 同宽高比的最大居中区域，不拉伸、不旋转。
static func cover_src_rect(dst: Rect2, src_size: Vector2) -> Rect2:
	if src_size.x <= 0.0 or src_size.y <= 0.0 or dst.size.x <= 0.0 or dst.size.y <= 0.0:
		return Rect2(Vector2.ZERO, src_size)
	var scale := maxf(dst.size.x / src_size.x, dst.size.y / src_size.y)
	var visible := dst.size / maxf(scale, 0.0001)
	visible = Vector2(minf(visible.x, src_size.x), minf(visible.y, src_size.y))
	return Rect2((src_size - visible) * 0.5, visible)


## 整块法相底图：先画外沿墨影，再等比 cover 贴图；texture 为空时调用方已回退。
static func draw_form_image(
	canvas: CanvasItem, rect: Rect2, texture: Texture2D, alpha := 1.0
) -> void:
	if rect.size.x <= 1.0 or rect.size.y <= 1.0:
		return
	var shadow_rect := rect.grow(rect.size.x * 0.012)
	shadow_rect.position.y += rect.size.y * 0.014
	canvas.draw_style_box(
		_round_box(Color(0.04, 0.03, 0.02, 0.42 * alpha), int(rect.size.x * 0.04)),
		shadow_rect
	)
	if texture == null:
		return
	var src := cover_src_rect(rect, texture.get_size())
	canvas.draw_texture_rect_region(
		texture, rect, src, Color(1, 1, 1, alpha), false
	)


## 九宫本体光环：沿九宫外沿画双线描金与呼吸辉光（breath 0..1）。
static func draw_halo(canvas: CanvasItem, rect: Rect2, breath: float, alpha := 1.0) -> void:
	if rect.size.x <= 1.0:
		return
	var pad := rect.size.x * 0.006
	var outer := rect.grow(pad)
	var glow := 0.18 + 0.22 * clampf(breath, 0.0, 1.0)
	canvas.draw_style_box(
		_round_box(Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, glow * alpha), int(rect.size.x * 0.05)),
		outer.grow(rect.size.x * 0.012)
	)
	canvas.draw_style_box(
		_ring_box(GOLD_LIGHT, maxf(1.0, rect.size.x * 0.006), int(rect.size.x * 0.045)), outer
	)
	canvas.draw_style_box(
		_ring_box(GOLD_DEEP, maxf(1.0, rect.size.x * 0.003), int(rect.size.x * 0.038)),
		outer.grow(-rect.size.x * 0.010)
	)


## 四角云纹：每角一笔内卷云头（程序绘制，点位由格尺寸派生）。
static func draw_corner_clouds(canvas: CanvasItem, rect: Rect2, alpha := 1.0) -> void:
	if rect.size.x <= 8.0:
		return
	var r := rect.size.x * 0.055
	var corners := [
		rect.position + Vector2(r, r),
		Vector2(rect.end.x - r, rect.position.y + r),
		rect.position + Vector2(r, rect.end.y - r),
		rect.end - Vector2(r, r),
	]
	var sx := [1.0, -1.0, 1.0, -1.0]
	var sy := [1.0, 1.0, -1.0, -1.0]
	for i in corners.size():
		var c: Vector2 = corners[i]
		var pts := PackedVector2Array()
		for k in range(9):
			var a := TAU * 0.62 * float(k) / 8.0
			var rad := r * (1.0 - 0.09 * float(k))
			pts.append(c + Vector2(cos(a) * sx[i] * rad, sin(a) * sy[i] * rad))
		canvas.draw_polyline(pts, Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, 0.85 * alpha),
			maxf(1.0, rect.size.x * 0.0035), true)


## 单格金色符文圈（内圈 8 格依次亮）：phase 0..1 控制收缩/亮度。
static func draw_rune(canvas: CanvasItem, cell: Rect2, phase: float, alpha := 1.0) -> void:
	if cell.size.x <= 4.0:
		return
	var p := clampf(phase, 0.0, 1.0)
	var center := cell.get_center()
	var radius := minf(cell.size.x, cell.size.y) * (0.44 - 0.10 * p)
	var col := Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, (0.30 + 0.70 * p) * alpha)
	canvas.draw_arc(center, radius, 0.0, TAU, 32, col, maxf(1.4, cell.size.x * 0.028), true)
	for i in range(8):
		var a := TAU * float(i) / 8.0 + p * 0.6
		var pt := center + Vector2(cos(a), sin(a)) * radius
		var tick := center + Vector2(cos(a), sin(a)) * (radius + cell.size.x * 0.05)
		canvas.draw_line(pt, tick, col, maxf(1.0, cell.size.x * 0.018), true)


## 金莲墨浪：沿矩形一圈的墨色波纹（waves ≤2，调用方给 phase）。
static func draw_ink_wave(canvas: CanvasItem, rect: Rect2, phase: float, alpha := 1.0) -> void:
	if rect.size.x <= 8.0:
		return
	var p := clampf(phase, 0.0, 1.0)
	var grow := lerpf(0.86, 1.06, p)
	var ring := rect.grow(rect.size.x * 0.02 * (grow - 1.0))
	var col := Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, (1.0 - p) * 0.65 * alpha)
	canvas.draw_style_box(_ring_box(col, maxf(1.0, rect.size.x * 0.008), int(rect.size.x * 0.04)), ring)


## 云雷纹：从四周向中心汇聚的折线（≤8 条，points 为 PackedVector2Array）。
static func draw_thunder(canvas: CanvasItem, points: PackedVector2Array, phase: float, alpha := 1.0) -> void:
	if points.size() < 2:
		return
	var col := Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, (1.0 - 0.4 * clampf(phase, 0.0, 1.0)) * 0.8 * alpha)
	canvas.draw_polyline(points, col, 1.6, true)


## 金砖莲台：单格隆起的金砖（九宫每格间隔 0.05s，phase 为该格进度）。
static func draw_lotus_brick(canvas: CanvasItem, cell: Rect2, phase: float, alpha := 1.0) -> void:
	if cell.size.x <= 4.0:
		return
	var p := clampf(phase, 0.0, 1.0)
	var lift := cell.size.y * 0.06 * sin(PI * p)
	var inner := cell.grow(-cell.size.x * 0.06)
	inner.position.y -= lift
	var face := Color(0.55, 0.42, 0.16, 0.30 + 0.42 * p * alpha)
	canvas.draw_style_box(_round_box(face, int(cell.size.x * 0.06)), inner)
	canvas.draw_style_box(
		_ring_box(Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, 0.55 * p * alpha),
			maxf(1.0, cell.size.x * 0.01), int(cell.size.x * 0.06)), inner
	)


## 「法」字金纹：中心格上方的大字（程序绘制成笔画，不旋转）。
static func draw_fa_glyph(canvas: CanvasItem, rect: Rect2, font: Font, phase: float, alpha := 1.0) -> void:
	if rect.size.x <= 12.0 or font == null:
		return
	var size := maxi(10, int(rect.size.x * 0.30 * lerpf(0.7, 1.0, clampf(phase, 0.0, 1.0))))
	var text := "法"
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, size).x
	var pos := rect.get_center() + Vector2(-tw * 0.5,
		(font.get_ascent(size) - font.get_descent(size)) * 0.5 - rect.size.y * 0.02)
	canvas.draw_string(font, pos + Vector2(1.5, 1.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		size, Color(0.1, 0.07, 0.02, 0.7 * alpha))
	canvas.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size,
		Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, alpha))


## 金光爆闪：0.08s 不白屏的金色径向亮纹（金光点 ≤24 由调用方传入）。
static func draw_flash(
	canvas: CanvasItem, rect: Rect2, phase: float, points: PackedVector2Array, alpha := 1.0
) -> void:
	if rect.size.x <= 8.0:
		return
	var p := clampf(phase, 0.0, 1.0)
	var a := (1.0 - absf(p - 0.5) * 2.0) * 0.55 * alpha
	var center := rect.get_center()
	canvas.draw_style_box(
		_round_box(Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, a * 0.5), int(rect.size.x * 0.04)),
		rect
	)
	for pt in points:
		var d := (pt - center).normalized()
		canvas.draw_line(pt, pt + d * rect.size.x * (0.05 + 0.08 * p),
			Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, a), 2.0, true)


## 绿格：半透明金色描边、不填充（令牌之上、徽记之下、不遮 HP/ATK）。
static func draw_move_outline(canvas: CanvasItem, cell: Rect2, alpha := 1.0) -> void:
	if cell.size.x <= 4.0:
		return
	var inner := cell.grow(-cell.size.x * 0.05)
	canvas.draw_style_box(
		_ring_box(Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, 0.78 * alpha),
			maxf(1.6, cell.size.x * 0.016), int(cell.size.x * 0.05)), inner
	)


## 40 格攻击高亮：红色细框 + 四角准星（聚焦暗层之上由外部聚焦层负责）。
static func draw_attack_cell(canvas: CanvasItem, cell: Rect2, alpha := 1.0) -> void:
	if cell.size.x <= 4.0:
		return
	var inner := cell.grow(-cell.size.x * 0.06)
	canvas.draw_style_box(
		_ring_box(Color(RED.r, RED.g, RED.b, 0.80 * alpha),
			maxf(1.4, cell.size.x * 0.012), int(cell.size.x * 0.04)), inner
	)
	var cross := minf(inner.size.x, inner.size.y) * 0.22
	var c := inner.get_center()
	var col := Color(RED.r, RED.g, RED.b, 0.92 * alpha)
	canvas.draw_line(c - Vector2(cross, 0), c - Vector2(cross * 0.45, 0), col, 1.6, true)
	canvas.draw_line(c + Vector2(cross * 0.45, 0), c + Vector2(cross, 0), col, 1.6, true)
	canvas.draw_line(c - Vector2(0, cross), c - Vector2(0, cross * 0.45), col, 1.6, true)
	canvas.draw_line(c + Vector2(0, cross * 0.45), c + Vector2(0, cross), col, 1.6, true)


## 中心格 HP/ATK：整枚只画一次、字号随形态放大（base_hp/base_atk 用于加成绿字）。
static func draw_center_badges(
	canvas: CanvasItem, center_cell: Rect2, hp: int, atk: int, font: Font,
	base_hp := -1, base_atk := -1
) -> void:
	if center_cell.size.x <= 12.0 or font == null:
		return
	var v := center_cell.size
	# 血滴（右下）与剑盾（左下）沿竖直中轴对称；字号随九宫放大。
	var hp_center := v - Vector2(v.x * 0.10, v.y * 0.10) + center_cell.position
	var atk_center := Vector2(v.x * 0.10, v.y * 0.10) + center_cell.position
	var rad := v.x * 0.085
	canvas.draw_circle(hp_center, rad, Color(0.12, 0.03, 0.02, 0.82))
	canvas.draw_arc(hp_center, rad, 0.0, TAU, 28, GOLD_LIGHT, maxf(1.4, v.x * 0.010), true)
	canvas.draw_circle(atk_center, rad, Color(0.10, 0.09, 0.06, 0.82))
	canvas.draw_arc(atk_center, rad, 0.0, TAU, 28, GOLD_LIGHT, maxf(1.4, v.x * 0.010), true)
	var hp_col := Color("#f7f7f1")
	if hp > base_hp and base_hp >= 0:
		hp_col = JADE
	var atk_col := Color("#f7f7f1")
	if atk > base_atk and base_atk >= 0:
		atk_col = JADE
	_draw_number(canvas, hp_center, HpBadgeScript.format_hp(hp), font, v, hp_col)
	_draw_number(canvas, atk_center, AtkBadgeScript.format_atk(atk), font, v, atk_col)


static func _draw_number(
	canvas: CanvasItem, center: Vector2, text: String, font: Font, view_size: Vector2, color: Color
) -> void:
	var s := minf(view_size.x, view_size.y)
	var font_size := maxi(10, int(round(s * 0.16)))
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var max_width := s * 0.15
	if tw > max_width:
		font_size = maxi(8, int(round(float(font_size) * max_width / tw)))
		tw = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var pos := center + Vector2(-tw * 0.5,
		(font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5)
	canvas.draw_string(font, pos + Vector2(1.2, 1.2), text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		font_size, Color(0.02, 0.02, 0.02, 0.9))
	canvas.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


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
