extends RefCounted

## 攻击箭头的「箭片带」绘制：沿弧线铺等缝箭片、按高度调宽、投墨影。
## 由 attack_arrow_layer.gd 调用；只画，不读对局状态、不执行规则。

const RED := Color("#d2382a")
const RED_DARK := Color("#5c0d08")
const RED_HIGHLIGHT := Color(1.0, 0.42, 0.32, 0.42)
const SHADOW := Color(0.04, 0.01, 0.01, 0.35)

## 箭片：从一条连续的「弧带」上切下来的段。带子宽度只随离棋盘的高度平滑变化，
## 所以相邻段补上缝隙就能接成一条完整弧线；梯形也是带子自身的宽窄变化，不再逐片手工拧。
## 间距按「本片长度 + 固定缝隙」推进，整条虚线缝隙处处一样宽。
const PLATE_LENGTH := 26.0
const PLATE_GAP := 15.0
const PLATE_HALF_WIDTH := 8.0
const PLATE_MIN_LENGTH := 10.0
const PLATE_OUTLINE := 4.2
## 两边的侧边沿带子边界取样几段折线，缺口两侧才能对上同一条弧。
const RIBBON_SIDE_SEGMENTS := 3
## 箭片沿路径向箭头方向滚动；新片在起点处淡入，避免突然冒出。
const PLATE_SPEED := 86.0
const PLATE_FADE_IN := 14.0

## 虚拟高度：只用于箭片尺寸、梯形宽窄和墨影偏移，不改变路径位置。
const ARCH_POWER := 2.0
const PLATE_HEIGHT_PX := 42.0

## 带子尺寸随离棋盘高度平滑变化：弧顶最大、两端缩小。
## 范围收窄，中段才不会突然鼓出一块。
const PLATE_MID_LENGTH_SCALE := 1.14
const PLATE_END_LENGTH_SCALE := 0.84
const PLATE_MID_WIDTH_SCALE := 1.07
const PLATE_END_WIDTH_SCALE := 0.93
## 起伏段（不平行棋盘）再按倾斜缩短。
const PLATE_TILT_SHORTEN := 0.20

## 离棋盘越高，投在棋盘上的墨影越往下偏、越淡、越散。
const PLATE_SHADOW_RISE := 0.20
const PLATE_SHADOW_SOFT := 0.5


## 沿路径铺一串等缝箭片：每片是「连续弧带」上切下来的一段，缝隙保持一样宽；末片在箭头底部前截断。
## 整条箭片链按「起点的步长」循环滚动：起点步长恒定，所以循环点前后画面完全一致，看不出跳变。
static func draw_plates(
	canvas: CanvasItem,
	points: PackedVector2Array,
	total_length: float,
	shaft_end: float,
	time: float
) -> void:
	if shaft_end <= 0.0 or total_length <= 0.0:
		return
	var cycle := _plate_length_at(0.0) + PLATE_GAP
	var distance := fposmod(time * PLATE_SPEED, cycle)
	while distance < shaft_end:
		var u := clampf(distance / total_length, 0.0, 1.0)
		var length_at := _plate_length_at(u)
		var front := minf(shaft_end, distance + length_at)
		if front - distance >= PLATE_MIN_LENGTH:
			_draw_plate(
				canvas,
				points,
				total_length,
				distance,
				front,
				clampf(distance / PLATE_FADE_IN, 0.0, 1.0)
			)
		distance += length_at + PLATE_GAP


## 虚拟高度：0 = 贴棋盘，1 = 弧顶。只用来算箭片尺寸、梯形宽窄和墨影偏移，
## 不再改变路径位置（竖直抬升会让虚线看起来像「直线鼓起一块」）。
static func _arch_lift(u: float) -> float:
	return pow(sin(PI * clampf(u, 0.0, 1.0)), ARCH_POWER)


## 在曲线上按距离取点和切线；箭片用它决定位置与旋转。
static func _sample_path_at_distance(points: PackedVector2Array, distance: float) -> Dictionary:
	var travelled := 0.0
	for i in range(1, points.size()):
		var start := points[i - 1]
		var finish := points[i]
		var segment_length := start.distance_to(finish)
		if segment_length <= 0.0001:
			continue
		if travelled + segment_length >= distance:
			var t := (distance - travelled) / segment_length
			return {
				"point": start.lerp(finish, t),
				"tangent": (finish - start).normalized(),
			}
		travelled += segment_length
	var last := points[points.size() - 1]
	var prev := points[points.size() - 2]
	return {
		"point": last,
		"tangent": (last - prev).normalized(),
	}


## 某处箭片的实际长度：离棋盘越高越长，起伏段再按倾斜缩短。
static func _plate_length_at(u: float) -> float:
	var height := _arch_lift(u)
	var tilt := absf(sin(TAU * clampf(u, 0.0, 1.0)))
	return (
		PLATE_LENGTH
		* lerpf(PLATE_END_LENGTH_SCALE, PLATE_MID_LENGTH_SCALE, height)
		* (1.0 - PLATE_TILT_SHORTEN * tilt)
	)


## 弧带在某处的半宽：只随离棋盘的高度平滑变化。
## 同一个路径位置只有唯一宽度，所以相邻箭片缺口两侧一定同宽、同向，补上就是一条连续弧。
static func _ribbon_half_width(u: float) -> float:
	return PLATE_HALF_WIDTH * lerpf(PLATE_END_WIDTH_SCALE, PLATE_MID_WIDTH_SCALE, _arch_lift(u))


## 弧带在某距离处的位置、切线与法线（法线指向带子左侧）。
static func _ribbon_frame(points: PackedVector2Array, distance: float) -> Dictionary:
	var sample := _sample_path_at_distance(points, distance)
	var tangent: Vector2 = sample.get("tangent", Vector2.RIGHT)
	return {
		"point": sample.get("point", Vector2.ZERO),
		"normal": Vector2(-tangent.y, tangent.x),
	}


## 把弧带切下一段：两侧边都沿 `_ribbon_half_width` 取样，缺口补上能接成一条完整弧。
static func _draw_plate(
	canvas: CanvasItem,
	points: PackedVector2Array,
	total_length: float,
	back_distance: float,
	front_distance: float,
	fade: float
) -> void:
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var centers := PackedVector2Array()
	for i in range(RIBBON_SIDE_SEGMENTS + 1):
		var t := float(i) / float(RIBBON_SIDE_SEGMENTS)
		var distance := lerpf(back_distance, front_distance, t)
		var u := clampf(distance / total_length, 0.0, 1.0)
		var frame := _ribbon_frame(points, distance)
		var point: Vector2 = frame["point"]
		var normal: Vector2 = frame["normal"]
		var half := _ribbon_half_width(u)
		centers.append(point)
		left.append(point + normal * half)
		right.append(point - normal * half)

	var poly := PackedVector2Array(left)
	for i in range(right.size() - 1, -1, -1):
		poly.append(right[i])

	var middle_u := clampf((back_distance + front_distance) * 0.5 / total_length, 0.0, 1.0)
	var lift_px := PLATE_HEIGHT_PX * _arch_lift(middle_u)
	_draw_plate_shadow(canvas, poly, lift_px, fade)
	canvas.draw_colored_polygon(poly, Color(RED.r, RED.g, RED.b, fade))

	var outline := PackedVector2Array(poly)
	outline.append(poly[0])
	canvas.draw_polyline(outline, Color(RED_DARK.r, RED_DARK.g, RED_DARK.b, fade), PLATE_OUTLINE, true)

	# 左上侧边的浅红高光，做出一点浮雕/卡牌厚度；顺着带子边界走。
	var last := left.size() - 1
	var highlight_start := left[0].lerp(centers[0], 0.24)
	var highlight_end := left[last].lerp(centers[last], 0.24)
	canvas.draw_line(
		highlight_start,
		highlight_end,
		Color(RED_HIGHLIGHT.r, RED_HIGHLIGHT.g, RED_HIGHLIGHT.b, RED_HIGHLIGHT.a * fade),
		2.2,
		true
	)


## 箭片离棋盘越高，墨影越往下偏、越淡、越散；贴回棋盘时收紧成薄薄一层。
static func _draw_plate_shadow(canvas: CanvasItem, poly: PackedVector2Array, lift_px: float, fade: float) -> void:
	if fade <= 0.01:
		return
	var shift := Vector2(2.2 + lift_px * 0.10, 2.8 + lift_px * PLATE_SHADOW_RISE)
	var fade_out := clampf(1.0 - lift_px * 0.008, 0.55, 1.0) * fade

	if lift_px > 0.5:
		var centroid := Vector2.ZERO
		for vertex in poly:
			centroid += vertex
		centroid /= float(poly.size())
		var grow := 1.0 + lift_px * 0.022
		var soft := PackedVector2Array()
		for vertex in poly:
			soft.append(centroid + (vertex - centroid) * grow + shift)
		canvas.draw_colored_polygon(
			soft, Color(SHADOW.r, SHADOW.g, SHADOW.b, SHADOW.a * PLATE_SHADOW_SOFT * fade_out)
		)

	var tight := PackedVector2Array()
	for vertex in poly:
		tight.append(vertex + shift)
	canvas.draw_colored_polygon(tight, Color(SHADOW.r, SHADOW.g, SHADOW.b, SHADOW.a * fade_out))
