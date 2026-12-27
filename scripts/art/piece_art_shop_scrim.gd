extends RefCounted

## 商店宽卡整卡背景（shop_bg.png）的「文字区自适应宣纸渐隐」（2026-12-27，纯表现层）。
## 仅在有 shop_bg.png 时由 piece_art.draw_shop_banner 在背景图之后、月牙间隔底色/金线/圆牌之前绘制，
## 永不盖住圆牌、金线、月牙、价格印与文字；颜色取商店栏底色 ShopStyle.PANEL_BG（#efe5cc）。
##
## 横向（u = 朝文字方向的一维坐标；非镜像等于本地 x，镜像 = 卡宽 - x）：
##   从圆牌轮廓外缘（圆心 0.82h + 轮廓半径 0.678h = 1.498h）附近 α 0 起渐入，
##   渐入带最长 0.50h 达最大不透明度 α 0.88 → 文字带（实测文字占位左右各加 0.10h 留白）
##   保持最大不透明度 → 文字带右缘 + 渐出带 0.35h 渐出到 α 0。
##   文字列起点 1.63h 距轮廓外缘仅 0.132h：为让渐入带保持完整 0.50h 且文字带整体处于 α 0.88
##   以内，渐入带终点取 min(轮廓外缘 + 0.50h, 文字带左缘)，起点 = 终点 - 0.50h；
##   当前布局下起点落在圆牌后方（被圆牌遮住、圆牌中心仍 α 0），轮廓外缘处可见 α≈0.82 平滑过渡。
## 纵向：整卡全高；多边形用卡片圆角（piece_art_clip.rounded_rect_points）裁剪，不越出卡片。
## 文字带由 ShopSlot.layout_for 用仿宋加粗实测字宽（clip_text 截断时取盒宽）后经
## PieceView.banner_text_band 透传；未传（x < 0）的旧调用走文字列常量兜底区。

const SHOP_STYLE := preload("res://scripts/shop/shop_style.gd")
const ART_CLIP := preload("res://scripts/art/piece_art_clip.gd")

## 最大不透明度（宣纸底色叠在整卡背景图上）。
const MAX_ALPHA := 0.88
## 渐入带最大长度 / 卡高 h：从 α 0 到 α MAX_ALPHA。
const RAMP_IN := 0.50
## 渐出带长度 / 卡高 h：从文字带右缘 α MAX_ALPHA 渐出到 α 0。
const FADE_OUT := 0.35
## 文字带左右留白 / 卡高 h（实测文字占位两侧各加）。
const BAND_PAD := 0.10
## 未下发文字带时的兜底文字列：与 PieceArt.SHOP_TEXT_X / ShopSlot.TEXT_RIGHT_PAD 同口径。
const TEXT_X_FALLBACK := 1.63
const TEXT_RIGHT_PAD_FALLBACK := 0.52
## 圆角裁剪每角分段数（与卡片圆角裁切同量级）。
const CLIP_SEGMENTS := 6


## 宣纸渐隐颜色：直接取商店栏（面板）底色常量，与月牙间隔底色同源。
static func scrim_color() -> Color:
	return SHOP_STYLE.PANEL_BG


## 文字带换算到 u 坐标（朝文字方向）；非法/缺省（x < 0）时回退到文字列常量区。
static func band_u(rect: Rect2, text_band: Vector2, mirrored: bool) -> Vector2:
	var w := rect.size.x
	var h := rect.size.y
	var lo := clampf(text_band.x, 0.0, w)
	var hi := clampf(text_band.y, 0.0, w)
	var has_band := text_band.x >= 0.0 and text_band.y > text_band.x and hi > lo
	if not has_band:
		var fb_left := clampf(h * (TEXT_X_FALLBACK - BAND_PAD), 0.0, w)
		var fb_right := w - h * TEXT_RIGHT_PAD_FALLBACK + h * BAND_PAD
		fb_right = clampf(maxf(fb_left, fb_right), fb_left, w)
		lo = fb_left
		hi = fb_right
	return Vector2(w - hi, w - lo) if mirrored else Vector2(lo, hi)


## 渐隐几何（u 坐标；contour_u 为圆牌轮廓外缘在 u 坐标的 x）。
## 返回 u_ramp_start / u_ramp_end / u_band_start / u_band_end / u_fade_end 与长度信息。
static func profile(
	rect: Rect2, contour_u: float, text_band: Vector2, mirrored: bool
) -> Dictionary:
	var w := rect.size.x
	var h := rect.size.y
	var bu := band_u(rect, text_band, mirrored)
	var contour := clampf(contour_u, 0.0, w)
	var b0 := clampf(maxf(bu.x, contour), 0.0, w)
	var b1 := clampf(maxf(bu.y, b0), b0, w)
	var ramp_in_max := RAMP_IN * h
	var ramp_end := minf(contour + ramp_in_max, b0)
	var ramp_start := maxf(0.0, ramp_end - ramp_in_max)
	var fade_len := minf(FADE_OUT * h, w - b1)
	var fade_end := b1 + fade_len
	return {
		"contour_u": contour_u,
		"u_ramp_start": ramp_start,
		"u_ramp_end": ramp_end,
		"u_band_start": b0,
		"u_band_end": b1,
		"u_fade_end": fade_end,
		"ramp_in": ramp_end - ramp_start,
		"ramp_in_max": ramp_in_max,
		"fade_out": fade_len,
		"band_pad": BAND_PAD * h,
		"max_alpha": MAX_ALPHA,
		"mirrored": mirrored,
	}


## u 坐标处的渐隐不透明度（0..MAX_ALPHA）；三段：渐入 → 文字带平台 → 渐出。
static func alpha_u(u: float, prof: Dictionary) -> float:
	var us := float(prof["u_ramp_start"])
	var ur := float(prof["u_ramp_end"])
	var ub := float(prof["u_band_end"])
	var ue := float(prof["u_fade_end"])
	if u <= us or u >= ue:
		return 0.0
	if u < ur:
		var span := ur - us
		if span <= 0.0001:
			return MAX_ALPHA
		return MAX_ALPHA * (u - us) / span
	if u <= ub:
		return MAX_ALPHA
	var fade := ue - ub
	if fade <= 0.0001:
		return 0.0
	return MAX_ALPHA * (ue - u) / fade


## 本地 x 坐标处的渐隐不透明度（镜像卡自动换算到 u 坐标）。
static func alpha_at_x(
	local_x: float, rect_w: float, prof: Dictionary, mirrored: bool
) -> float:
	var u := rect_w - local_x if mirrored else local_x
	return alpha_u(u, prof)


## 渐隐多边形（3 段渐变条带 → 按卡片圆角裁剪）：[{points, colors, x0, x1}]。
## 每段顶点色按条带两端 alpha 线性插值，draw_polygon 逐顶点上色；不越出卡片圆角矩形。
static func scrim_polygons(
	rect: Rect2, radius: float, prof: Dictionary, mirrored: bool
) -> Array:
	var out: Array = []
	var w := rect.size.x
	var h := rect.size.y
	if w <= 0.0 or h <= 0.0:
		return out
	var us := float(prof["u_ramp_start"])
	var ur := float(prof["u_ramp_end"])
	var ub := float(prof["u_band_end"])
	var ue := float(prof["u_fade_end"])
	var segments: Array = []
	if ur > us + 0.0001:
		segments.append([us, ur, 0.0, MAX_ALPHA])
	var plateau_start := maxf(us, ur)
	if ub > plateau_start + 0.0001:
		segments.append([plateau_start, ub, MAX_ALPHA, MAX_ALPHA])
	if ue > ub + 0.0001:
		segments.append([ub, ue, MAX_ALPHA, 0.0])
	var clip := ART_CLIP.rounded_rect_points(rect, radius, CLIP_SEGMENTS)
	var base := scrim_color()
	for raw in segments:
		var seg: Array = raw
		var ua := float(seg[0])
		var uc := float(seg[1])
		var alpha_a := float(seg[2])
		var alpha_b := float(seg[3])
		var x0 := ua
		var x1 := uc
		var a_left := alpha_a
		var a_right := alpha_b
		if mirrored:
			x0 = w - uc
			x1 = w - ua
			a_left = alpha_b
			a_right = alpha_a
		if x1 - x0 <= 0.0001:
			continue
		var strip := PackedVector2Array([
			rect.position + Vector2(x0, 0.0),
			rect.position + Vector2(x1, 0.0),
			rect.position + Vector2(x1, h),
			rect.position + Vector2(x0, h),
		])
		var clipped := ART_CLIP.clip_polygon(strip, clip)
		if clipped.size() < 3:
			continue
		var colors := PackedColorArray()
		for raw_point in clipped:
			var p: Vector2 = raw_point
			var t := clampf((p.x - rect.position.x - x0) / (x1 - x0), 0.0, 1.0)
			var alpha := lerpf(a_left, a_right, t)
			colors.append(Color(base.r, base.g, base.b, alpha))
		out.append({
			"points": clipped,
			"colors": colors,
			"x0": rect.position.x + x0,
			"x1": rect.position.x + x1,
		})
	return out


## 绘制整条渐隐（按卡片圆角裁切）；无整卡背景图时由调用方跳过、不调用本函数。
static func draw_profile(
	canvas: CanvasItem, rect: Rect2, radius: float, prof: Dictionary, mirrored: bool
) -> void:
	for raw in scrim_polygons(rect, radius, prof, mirrored):
		var poly: Dictionary = raw
		var points: PackedVector2Array = poly["points"]
		var colors: PackedColorArray = poly["colors"]
		if points.size() >= 3 and colors.size() == points.size():
			canvas.draw_polygon(points, colors)
