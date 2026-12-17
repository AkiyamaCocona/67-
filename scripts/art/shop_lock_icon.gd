extends RefCounted

## 商店「锁定」按钮的金色小锁图标：几何、配色与矢量绘制。
## 纯表现层工具，不读规则/场景树；按钮命中区与禁用状态仍由 Button 负责。
## 未锁定画打开的锁梁（右腿抬起悬空），已锁定画闭合锁梁，两种状态均为金色系。

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")

const ICON_SIDE_RATIO := 0.46
const ICON_SIDE_MIN := 10.0
const ICON_SIDE_MAX := 32.0
const GAP_RATIO := 0.16
const GAP_MIN := 3.0
const GAP_MAX := 12.0
const DISABLED_ALPHA := 0.36

# 归一化（相对图标边长）的锁身/锁梁/锁孔比例，便于单测断言几何范围。
const BODY_X := 0.14
const BODY_Y := 0.48
const BODY_W := 0.72
const BODY_H := 0.46
const BODY_RADIUS := 0.14
const SHACKLE_RADIUS := 0.22
const SHACKLE_STROKE := 0.145
const SHACKLE_CLOSED_CENTER_Y := 0.48
const SHACKLE_OPEN_CENTER_Y := 0.36
const KEYHOLE_Y := 0.66


## 图标边长（随按钮行高缩放，小屏保底 10px）。
static func icon_side(row_height: float) -> float:
	return clampf(row_height * ICON_SIDE_RATIO, ICON_SIDE_MIN, ICON_SIDE_MAX)


## 文字右缘到锁图标左缘的间距（随按钮行高缩放）。
static func gap_width(row_height: float) -> float:
	return clampf(row_height * GAP_RATIO, GAP_MIN, GAP_MAX)


## 未锁定 = 锁梁打开；已锁定 = 锁梁闭合。
static func shackle_open(locked: bool) -> bool:
	return not locked


## 在按钮局部坐标内计算「文字 + 间距 + 锁图标」整体居中排布的矩形。
## text_width 由调用方用当前字体/字号测量；row_height 取按钮实际高度。
static func group_metrics(
	button_rect: Rect2,
	text_width: float,
	row_height := -1.0
) -> Dictionary:
	var h := row_height if row_height > 0.0 else button_rect.size.y
	var safe_text_w := maxf(0.0, text_width)
	var side := icon_side(h)
	var gap := gap_width(h)
	var total := safe_text_w + gap + side
	var fits := total <= button_rect.size.x + 0.001
	var content_left := button_rect.position.x + (button_rect.size.x - total) * 0.5
	if not fits:
		content_left = button_rect.position.x
	var text_rect := Rect2(
		Vector2(content_left, button_rect.position.y),
		Vector2(safe_text_w, button_rect.size.y)
	)
	var icon_rect := Rect2(
		Vector2(
			content_left + safe_text_w + gap,
			button_rect.position.y + (button_rect.size.y - side) * 0.5
		),
		Vector2(side, side)
	)
	var group_rect := Rect2(
		Vector2(content_left, button_rect.position.y),
		Vector2(total, button_rect.size.y)
	)
	return {
		"icon_rect": icon_rect,
		"text_rect": text_rect,
		"group_rect": group_rect,
		"total_width": total,
		"text_width": safe_text_w,
		"icon_side": side,
		"gap": gap,
		"fits": fits,
		"center_offset": group_rect.get_center().x - button_rect.get_center().x,
	}


## 按钮文字颜色：未锁定墨色 / 悬停金 / 已锁定朱砂 / 禁用淡墨。
static func text_color(locked: bool, disabled: bool, hovered: bool) -> Color:
	if disabled:
		return Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.30)
	if locked:
		return LobbyTheme.SEAL_RED
	if hovered:
		return LobbyTheme.GOLD.darkened(0.15)
	return LobbyTheme.INK


## 金色小锁配色：未锁定略亮金、已锁定沉稳金、悬停加深、禁用半透明；始终是暖金色系。
static func icon_color(locked: bool, disabled: bool, hovered: bool) -> Color:
	var base: Color = LobbyTheme.GOLD
	if disabled:
		return Color(base.r, base.g, base.b, DISABLED_ALPHA)
	if locked:
		return base.darkened(0.06)
	if hovered:
		return base.darkened(0.14)
	return base.lightened(0.06)


## 绘制矢量小锁：金色锁身（圆角描边）+ 金锁梁 + 墨色锁孔。
static func draw_icon(
	canvas: CanvasItem,
	icon_rect: Rect2,
	locked: bool,
	color: Color
) -> void:
	if canvas == null:
		return
	var s := minf(icon_rect.size.x, icon_rect.size.y)
	if s < 3.0:
		return
	var origin := icon_rect.position + (icon_rect.size - Vector2(s, s)) * 0.5
	_draw_shackle(canvas, origin, s, locked, color)
	_draw_body(canvas, origin, s, color)
	_draw_keyhole(canvas, origin, s, color)


static func _draw_shackle(
	canvas: CanvasItem,
	origin: Vector2,
	s: float,
	locked: bool,
	color: Color
) -> void:
	var open := shackle_open(locked)
	var center_y := SHACKLE_OPEN_CENTER_Y if open else SHACKLE_CLOSED_CENTER_Y
	var center := origin + Vector2(0.5, center_y) * s
	var radius := SHACKLE_RADIUS * s
	var stroke := maxf(1.3, SHACKLE_STROKE * s)
	var segments := maxi(12, int(ceil(s * 1.2)))
	canvas.draw_arc(center, radius, PI, TAU, segments, color, stroke, true)
	var leg_bottom_y := origin.y + (BODY_Y + 0.06) * s
	# 左腿始终接入锁身；闭合状态右腿也接入，打开状态右腿抬离锁身留出缺口。
	var left_x := center.x - radius
	canvas.draw_line(
		Vector2(left_x, center.y),
		Vector2(left_x, leg_bottom_y),
		color,
		stroke,
		true
	)
	if not open:
		var right_x := center.x + radius
		canvas.draw_line(
			Vector2(right_x, center.y),
			Vector2(right_x, leg_bottom_y),
			color,
			stroke,
			true
		)


static func _draw_body(
	canvas: CanvasItem,
	origin: Vector2,
	s: float,
	color: Color
) -> void:
	var body := Rect2(
		origin + Vector2(BODY_X, BODY_Y) * s,
		Vector2(BODY_W, BODY_H) * s
	)
	var box := StyleBoxFlat.new()
	box.bg_color = color
	var edge := color.darkened(0.28)
	edge.a = color.a
	box.border_color = edge
	box.set_border_width_all(maxi(1, int(round(s * 0.045))))
	var radius := maxi(1, int(round(BODY_RADIUS * s)))
	box.corner_radius_top_left = radius
	box.corner_radius_top_right = radius
	box.corner_radius_bottom_left = radius
	box.corner_radius_bottom_right = radius
	canvas.draw_style_box(box, body)


static func _draw_keyhole(
	canvas: CanvasItem,
	origin: Vector2,
	s: float,
	color: Color
) -> void:
	var ink: Color = LobbyTheme.INK
	var alpha := 0.84 if color.a >= 0.6 else 0.42
	var key_color := Color(ink.r, ink.g, ink.b, alpha)
	var center := origin + Vector2(0.5, KEYHOLE_Y) * s
	canvas.draw_circle(center, maxf(0.8, s * 0.072), key_color)
	canvas.draw_line(
		center + Vector2(0.0, s * 0.04),
		center + Vector2(0.0, s * 0.14),
		key_color,
		maxf(1.0, s * 0.062),
		true
	)
