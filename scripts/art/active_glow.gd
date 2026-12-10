extends RefCounted

## 可行动棋子的持续高亮：贴边一圈鲜亮描边 + 向外柔和扩散的光晕，圆牌外沿换成环形辉光。
## 纯绘制辅助，不读配置、不碰规则、不处理输入；由 piece_art / hero_piece_view 在 _draw 中调用。
## 全部由传入的累计时间 time（秒）驱动，内部只用 sin/cos，无随机、无全局状态。

const ACTIVE_GREEN := Color("#57b568")

## 呼吸周期（秒）。
const AURA_PERIOD := 1.8

## 外发光层，从贴边最亮向外递减。
## grow / width 相对边框宽；alpha 为基准透明度；lighten 为向白色提亮比例。
const GLOW_LAYERS := [
	{"grow": 0.30, "width": 0.30, "alpha": 0.55, "lighten": 0.45},
	{"grow": 0.75, "width": 0.38, "alpha": 0.30, "lighten": 0.24},
	{"grow": 1.30, "width": 0.45, "alpha": 0.15, "lighten": 0.10},
	{"grow": 1.95, "width": 0.52, "alpha": 0.07, "lighten": 0.02},
	{"grow": 2.70, "width": 0.60, "alpha": 0.03, "lighten": 0.00},
]


## 牌面外侧的呼吸光晕；应在底板绘制之前调用，让光晕落在棋子后方。
static func draw_aura(
	canvas: CanvasItem,
	rect: Rect2,
	radius: float,
	border: float,
	time: float,
	color := ACTIVE_GREEN
) -> void:
	var pulse := 0.5 - 0.5 * cos(TAU * time / AURA_PERIOD)
	var breathe := 0.90 + 0.10 * pulse
	var grow_scale := 0.94 + 0.06 * pulse
	var tint := _glow_tint(color)
	# 弥散底晕：整片淡色铺开，让贴边亮圈与周围格子有柔和过渡。
	var haze := border * 1.8 * grow_scale
	canvas.draw_style_box(
		_box(Color(tint, 0.028 * breathe), int(radius + haze)),
		rect.grow(haze)
	)
	for layer in GLOW_LAYERS:
		var grow: float = border * float(layer["grow"]) * grow_scale
		var width := maxf(1.0, border * float(layer["width"]))
		var alpha: float = float(layer["alpha"]) * breathe
		canvas.draw_style_box(
			_box(
				Color(0, 0, 0, 0),
				int(radius + grow),
				Color(tint.lightened(float(layer["lighten"])), alpha),
				int(round(width))
			),
			rect.grow(grow)
		)


## 牌面上层的持续动效：内侧贴边的一道亮线，与外圈辉光呼应。应在底板绘制之后调用。
static func draw_frame_fx(
	canvas: CanvasItem,
	rect: Rect2,
	radius: float,
	border: float,
	time: float,
	color := ACTIVE_GREEN
) -> void:
	var pulse := 0.5 + 0.5 * sin(TAU * time / AURA_PERIOD)
	var tint := _glow_tint(color)
	# 内侧两道很淡的柔光，把描边与牌面之间的硬边过渡开。
	for i in range(2):
		var inset := border * (0.55 + 1.05 * float(i))
		var alpha := (0.12 - 0.045 * float(i)) * (0.80 + 0.20 * pulse)
		canvas.draw_style_box(
			_box(
				Color(0, 0, 0, 0),
				int(radius),
				Color(tint, alpha),
				maxi(1, int(round(border * 0.70)))
			),
			rect.grow(-inset)
		)
	canvas.draw_style_box(
		_box(
			Color(0, 0, 0, 0),
			int(radius),
			Color(tint.lightened(0.24), 0.14 + 0.10 * pulse),
			maxi(1, int(round(border * 0.30)))
		),
		rect.grow(-border * 0.55)
	)


## 英雄圆牌外沿的环形辉光：贴边一圈亮环 + 向外扩散的柔光，随呼吸轻微起伏。
static func draw_orbit_halo(
	canvas: CanvasItem,
	center: Vector2,
	radius: float,
	time: float,
	color := ACTIVE_GREEN
) -> void:
	var pulse := 0.5 - 0.5 * cos(TAU * time / AURA_PERIOD)
	var breathe := 0.90 + 0.10 * pulse
	var tint := _glow_tint(color)
	canvas.draw_circle(center, radius * 1.14, Color(tint, 0.025 * breathe))
	for i in range(3):
		var grow := radius * (0.008 + 0.020 * float(i)) * (0.94 + 0.06 * pulse)
		var width := maxf(1.0, radius * (0.015 + 0.010 * float(i)))
		var alpha := (0.34 - 0.100 * float(i)) * breathe
		canvas.draw_arc(center, radius + grow, 0.0, TAU, 48, Color(tint, alpha), width, true)


## 把边框色提亮并加饱和，得到接近实心霓虹的辉光色；保持色相（绿/红）不变。
static func _glow_tint(color: Color) -> Color:
	var saturation := minf(1.0, color.s * 1.05 + 0.03)
	var value := minf(1.0, color.v * 1.10 + 0.08)
	return Color.from_hsv(color.h, saturation, value)


static func _box(bg: Color, radius: int, border := Color(0, 0, 0, 0), border_width := 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.border_width_left = border_width
	box.border_width_top = border_width
	box.border_width_right = border_width
	box.border_width_bottom = border_width
	box.corner_radius_top_left = radius
	box.corner_radius_top_right = radius
	box.corner_radius_bottom_left = radius
	box.corner_radius_bottom_right = radius
	box.anti_aliasing = true
	box.anti_aliasing_size = 1.0
	return box
