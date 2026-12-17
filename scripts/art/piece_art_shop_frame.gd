extends RefCounted

## 商店宽卡「月牙边框」：细金线圆角长方边框在左侧圆牌所在处断开，
## 左右两段各自沿圆牌外沿收口，形成左短（贴圆牌）右长（包文字与价格）两枚月牙。
## 纯几何绘制辅助，由 piece_art.gd 调用；不读配置、不碰规则。

## 圆弧采样段数（圆角与轮廓弧共用）。
const ARC_STEPS := 10


## 返回 [左月牙描边点列, 右月牙描边点列]（均为闭合折线，坐标已按 border_w 内缩半线宽）。
## 圆牌外沿以 ring_outer + gap 为轮廓半径；轮廓圆超出卡片上下边时只保留卡内弧段，
## 在上下边与轮廓圆交点处自然断开，形成两枚月牙。
static func crescent_paths(
	rect: Rect2,
	corner_radius: float,
	medallion_center: Vector2,
	ring_outer: float,
	gap: float,
	border_w := 1.0
) -> Array:
	var inset := border_w * 0.5
	var left := rect.position.x + inset
	var top := rect.position.y + inset
	var right := rect.end.x - inset
	var bottom := rect.end.y - inset
	var cr := clampf(corner_radius - inset, 0.0, minf(rect.size.x, rect.size.y) * 0.5)
	var contour := ring_outer + gap
	var dy := absf(medallion_center.y - top)
	var dx := sqrt(maxf(0.0, contour * contour - dy * dy))
	# 轮廓圆与卡片上下边的交点：左月牙在中心左侧、右月牙在中心右侧。
	var top_left := Vector2(medallion_center.x - dx, top)
	var top_right := Vector2(medallion_center.x + dx, top)
	var bottom_left := Vector2(medallion_center.x - dx, bottom)
	var bottom_right := Vector2(medallion_center.x + dx, bottom)

	var left_path := PackedVector2Array()
	left_path.append(top_left)
	left_path.append(Vector2(left + cr, top))
	_append_arc(left_path, Vector2(left + cr, top + cr), cr, -PI * 0.5, -PI)
	left_path.append(Vector2(left, bottom - cr))
	_append_arc(left_path, Vector2(left + cr, bottom - cr), cr, PI, PI * 0.5)
	left_path.append(bottom_left)
	# 沿轮廓圆左弧从下交点回到上交点（经过圆牌最左侧），向外鼓起成月牙内缘。
	var left_start := atan2(dy, -dx)
	var left_end := atan2(-dy, -dx)
	if left_end < left_start:
		left_end += TAU
	_append_arc(left_path, medallion_center, contour, left_start, left_end)
	left_path.append(left_path[0])

	var right_path := PackedVector2Array()
	right_path.append(top_right)
	right_path.append(Vector2(right - cr, top))
	_append_arc(right_path, Vector2(right - cr, top + cr), cr, -PI * 0.5, 0.0)
	right_path.append(Vector2(right, bottom - cr))
	_append_arc(right_path, Vector2(right - cr, bottom - cr), cr, 0.0, PI * 0.5)
	right_path.append(bottom_right)
	# 沿轮廓圆右弧从下交点回到上交点（经过圆牌最右侧），向内凹进包住文字区。
	_append_arc(
		right_path, medallion_center, contour,
		atan2(dy, dx), atan2(-dy, dx)
	)
	right_path.append(right_path[0])
	return [left_path, right_path]


## 逐段追加圆弧采样点（angle 线性插值，支持逆时针/顺时针）。
static func _append_arc(
	points: PackedVector2Array,
	center: Vector2,
	radius: float,
	start_angle: float,
	end_angle: float
) -> void:
	if radius <= 0.01:
		return
	for i in range(1, ARC_STEPS + 1):
		var angle := lerpf(start_angle, end_angle, float(i) / float(ARC_STEPS))
		points.append(center + Vector2(cos(angle), sin(angle)) * radius)


## 月牙与圆环之间的间隔区填充多边形（[左片, 右片]）：沿圆牌外沿的同心环带，
## 内径 = 圆环外缘 ring_outer、外径 = ring_outer + gap；被月牙轮廓和卡片上下边截断。
## 圆牌再放大后 ring_outer 可能超过半卡高（内圆会切到卡片上下边），此时环带分成左右两片
## 独立月牙带（外弧 + 内弧 + 卡片上下边封口）；旧尺寸（ring_outer ≤ 半卡高）保留按中心
## 竖线分左右两半的构造。两种情况多边形都天然不含圆牌圆盘与文字列。
static func gap_fill_polygons(
	rect: Rect2,
	medallion_center: Vector2,
	ring_outer: float,
	gap: float
) -> Array:
	var contour := ring_outer + gap
	var top := rect.position.y
	var bottom := rect.end.y
	var half_h := minf(medallion_center.y - top, bottom - medallion_center.y)
	if ring_outer > half_h + 0.001:
		# 内圆也切出卡片上下边：环带只剩左右两片，不再跨过中心竖线。
		var inner_dx := sqrt(maxf(0.0, ring_outer * ring_outer - half_h * half_h))
		var outer_dx := sqrt(maxf(0.0, contour * contour - half_h * half_h))
		var left := PackedVector2Array()
		left.append(Vector2(medallion_center.x - outer_dx, top))
		var outer_top := atan2(-half_h, -outer_dx)
		var outer_bottom := atan2(half_h, -outer_dx)
		# 沿轮廓圆左弧从左上交点向下（经最左点）到左下交点。
		_append_arc(left, medallion_center, contour, outer_top, outer_bottom - TAU)
		left.append(Vector2(medallion_center.x - inner_dx, bottom))
		# 沿圆环外缘左弧从下交点向上（经最左点）回到上交点。
		var inner_bottom := atan2(half_h, -inner_dx)
		var inner_top := atan2(-half_h, -inner_dx)
		if inner_top < inner_bottom:
			inner_top += TAU
		_append_arc(left, medallion_center, ring_outer, inner_bottom, inner_top)
		var right := PackedVector2Array()
		for point in left:
			var p: Vector2 = point
			right.append(Vector2(medallion_center.x * 2.0 - p.x, p.y))
		return [left, right]

	var dx := sqrt(maxf(0.0, contour * contour - half_h * half_h))
	var outer_start := atan2(-half_h, dx)
	var outer_end := atan2(half_h, dx)
	var dy := absf(medallion_center.y - top)
	var inner_radius := minf(ring_outer, dy)

	var right := PackedVector2Array()
	# 卡片上边中心 -> 轮廓圆右上交点 -> 沿轮廓圆右弧到右下交点 -> 卡片下边中心。
	right.append(Vector2(medallion_center.x, top))
	right.append(Vector2(medallion_center.x + dx, top))
	for i in range(1, ARC_STEPS + 1):
		var angle := lerpf(outer_start, outer_end, float(i) / float(ARC_STEPS))
		right.append(medallion_center + Vector2(cos(angle), sin(angle)) * contour)
	right.append(Vector2(medallion_center.x, bottom))
	# 圆心竖线向上到圆环外缘下端点，再沿圆环外缘右弧回到上端点，最后回到卡片上边中心。
	right.append(Vector2(medallion_center.x, medallion_center.y + inner_radius))
	for i in range(1, ARC_STEPS + 1):
		var angle := lerpf(PI * 0.5, -PI * 0.5, float(i) / float(ARC_STEPS))
		right.append(
			medallion_center + Vector2(cos(angle), sin(angle)) * inner_radius
		)

	var left := PackedVector2Array()
	for point in right:
		var p: Vector2 = point
		left.append(Vector2(medallion_center.x * 2.0 - p.x, p.y))
	return [left, right]


## 在月牙与圆环之间填入不透明商店栏底色（沿圆牌外沿同心环带，被月牙轮廓与卡片上下边截断）。
static func draw_gap_fill(
	canvas: CanvasItem,
	rect: Rect2,
	medallion_center: Vector2,
	ring_outer: float,
	gap: float,
	color: Color
) -> void:
	var polygons := gap_fill_polygons(rect, medallion_center, ring_outer, gap)
	for raw in polygons:
		var points: PackedVector2Array = raw
		if points.size() >= 3:
			canvas.draw_colored_polygon(points, color)


## 绘制两枚月牙描边（不填充）。
static func draw_crescent_border(
	canvas: CanvasItem,
	rect: Rect2,
	corner_radius: float,
	medallion_center: Vector2,
	ring_outer: float,
	gap: float,
	color: Color,
	border_w := 1.0
) -> void:
	var paths := crescent_paths(
		rect, corner_radius, medallion_center, ring_outer, gap, border_w
	)
	for raw in paths:
		var path: PackedVector2Array = raw
		canvas.draw_polyline(path, color, border_w, true)
