extends Control

## 英雄攻击瞄准层：从英雄中心向鼠标画红色弧线箭头；
## 鼠标落在可攻击的敌方英雄格时，在目标格中心画大号红色十字准星与细红框。
## 只做绘制和鼠标位置接收，不执行规则、不读状态。
##
## 箭头风格参考炉石：由一串厚红色「箭片」沿曲线排列，箭头是带凹口的
## 大号红色箭头；箭片持续向箭头方向流动，并在箭头底部前被截断。

const RED := Color("#d2382a")
const RED_DARK := Color("#5c0d08")
const RED_HIGHLIGHT := Color(1.0, 0.42, 0.32, 0.42)
const SHADOW := Color(0.04, 0.01, 0.01, 0.35)
const CROSS := Color("#ff4a35")
const CROSS_SHADOW := Color(0.28, 0.02, 0.01, 0.55)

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

## 单弧：起点到终点是一条横向单弧（二次贝塞尔），整条链只有一个弧度。
## 两端切线与连线约差 15°，箭头会随弧稍微歪；tip 仍落在目标格中心。
## 只影响瞄准表现，不改变起点/落点。
const ARC_BULGE_SCALE := 0.14
const ARC_BULGE_MAX := 60.0
const ARC_BULGE_MIN := 12.0
const PATH_SEGMENTS := 32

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

## 箭头：带凹口的大号箭头，底边裁掉箭片。
const HEAD_MIN_LENGTH := 32.0
const HEAD_MAX_LENGTH := 48.0
const HEAD_WIDTH_SCALE := 1.05
const HEAD_NOTCH_DEPTH := 0.26
const HEAD_NOTCH_HALF := 0.42
const HEAD_OUTLINE := 5.0

var _active := false
## 棋子中心；真正出箭头的位置按目标方向实时取棋子边缘。
var _source_center := Vector2.ZERO
## 接收全局方向，返回全局边缘点；不同棋子形状由 Board 决定。
var _edge_provider: Callable = Callable()
var _to := Vector2.ZERO
var _valid_target := false
var _target_center := Vector2.ZERO
var _target_rect := Rect2()
var _time := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 1100
	visible = false
	set_process(false)


func begin(from_global: Vector2, edge_provider: Callable = Callable()) -> void:
	_active = true
	visible = true
	_source_center = _to_local(from_global)
	_edge_provider = edge_provider
	_to = _to_local(_mouse_global())
	_valid_target = false
	_target_center = Vector2.ZERO
	_target_rect = Rect2()
	_time = 0.0
	set_process(true)
	queue_redraw()


## valid 时 target_center/target_rect 用全局坐标；箭头末端吸附到目标格中心。
func set_aim(
	to_global: Vector2,
	valid: bool,
	target_center_global := Vector2.ZERO,
	target_rect_global := Rect2()
) -> void:
	if not _active:
		return
	_to = _to_local(to_global)
	_valid_target = valid
	_target_center = _to_local(target_center_global)
	_target_rect = Rect2(_to_local(target_rect_global.position), target_rect_global.size)
	queue_redraw()


func _to_local(global_pos: Vector2) -> Vector2:
	return get_global_transform().affine_inverse() * global_pos


func _mouse_global() -> Vector2:
	return get_global_mouse_position()


func stop() -> void:
	_active = false
	visible = false
	set_process(false)
	queue_redraw()


func is_aiming() -> bool:
	return _active


func _process(delta: float) -> void:
	if not _active:
		return
	_time += delta
	queue_redraw()


func _draw() -> void:
	if not _active:
		return

	var end := _target_center if _valid_target else _to
	var center_delta := end - _source_center
	var center_distance := center_delta.length()
	if center_distance < 3.0:
		draw_circle(_source_center, maxf(4.0, _target_rect.size.x * 0.03), RED)
		return

	# 起点随目标方向实时落在棋子边缘；不同棋子形状由 Board 的 edge_provider 决定。
	var aim_direction := center_delta / center_distance
	var start := _source_center
	if _edge_provider.is_valid():
		var global_dir: Vector2 = get_global_transform().basis_xform(aim_direction)
		var global_start: Vector2 = _edge_provider.call(global_dir)
		start = _to_local(global_start)
	var start_distance := (start - _source_center).length()
	if start_distance > center_distance * 0.85:
		start = _source_center + aim_direction * (center_distance * 0.85)
	var delta := end - start
	var length := delta.length()
	if length < 3.0:
		draw_circle(start, maxf(4.0, _target_rect.size.x * 0.03), RED)
		return

	var direction := delta / length
	# 与棋盘侧边平行（正上/正下）时不鼓出 → 整条虚线是直线；越接近左右越弯。
	var lean := clampf(absf(direction.x), 0.0, 1.0)
	var bulge := clampf(length * ARC_BULGE_SCALE, ARC_BULGE_MIN, ARC_BULGE_MAX) * lean
	var points := _build_arc_path(start, end, direction, bulge)
	var total_length := _curve_length(points)

	var head_direction := _path_end_direction(points, direction)
	var head_length := clampf(length * 0.32, HEAD_MIN_LENGTH, HEAD_MAX_LENGTH)
	var head_width := head_length * HEAD_WIDTH_SCALE
	var shaft_end := maxf(0.0, total_length - head_length)

	_draw_plates(points, total_length, shaft_end)
	_draw_start_orb(start)
	if _valid_target:
		_draw_crosshair()
	_draw_arrow_head(end, head_direction, head_length, head_width)


## 起点到终点的一条**单弧**：控制点沿连线的法线偏出，整条链只有一个横向弧度。
## 两端切线与连线成 atan(2*bulge/length)，箭头会随弧稍微歪；tip 仍落在目标格中心。
func _build_arc_path(
	start: Vector2,
	end: Vector2,
	direction: Vector2,
	bulge: float
) -> PackedVector2Array:
	var normal := Vector2(-direction.y, direction.x)
	if normal.y > 0.0:
		normal = -normal  # 优先朝屏幕上方弯；竖直箭头时固定朝一侧
	var control := start.lerp(end, 0.5) + normal * bulge
	var points := PackedVector2Array()
	for i in range(PATH_SEGMENTS + 1):
		var t := float(i) / float(PATH_SEGMENTS)
		points.append(start.lerp(control, t).lerp(control.lerp(end, t), t))
	return points


## 虚拟高度：0 = 贴棋盘，1 = 弧顶。只用来算箭片尺寸、梯形宽窄和墨影偏移，
## 不再改变路径位置（竖直抬升会让虚线看起来像「直线鼓起一块」）。
func _arch_lift(u: float) -> float:
	return pow(sin(PI * clampf(u, 0.0, 1.0)), ARCH_POWER)


## 箭头必须和箭片链同向：取弧线最后一段的切线。
## 直接沿用未抬起的贝塞尔切线，会和被拱高下坡带偏的箭片对不上，看起来「箭头乱拐」。
func _path_end_direction(points: PackedVector2Array, fallback: Vector2) -> Vector2:
	if points.size() < 2:
		return fallback
	var tip := points[points.size() - 1]
	for i in range(points.size() - 2, -1, -1):
		var segment := tip - points[i]
		if segment.length() > 0.5:
			return segment.normalized()
	return fallback


func _curve_length(points: PackedVector2Array) -> float:
	var total := 0.0
	for i in range(1, points.size()):
		total += points[i - 1].distance_to(points[i])
	return total


## 在曲线上按距离取点和切线；箭片用它决定位置与旋转。
func _sample_path_at_distance(points: PackedVector2Array, distance: float) -> Dictionary:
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


## 沿路径铺一串等缝箭片：每片是「连续弧带」上切下来的一段，缝隙保持一样宽；末片在箭头底部前截断。
## 整条箭片链按「起点的步长」循环滚动：起点步长恒定，所以循环点前后画面完全一致，看不出跳变。
func _draw_plates(
	points: PackedVector2Array,
	total_length: float,
	shaft_end: float
) -> void:
	if shaft_end <= 0.0 or total_length <= 0.0:
		return
	var cycle := _plate_length_at(0.0) + PLATE_GAP
	var distance := fposmod(_time * PLATE_SPEED, cycle)
	while distance < shaft_end:
		var u := clampf(distance / total_length, 0.0, 1.0)
		var length_at := _plate_length_at(u)
		var front := minf(shaft_end, distance + length_at)
		if front - distance >= PLATE_MIN_LENGTH:
			_draw_plate(
				points,
				total_length,
				distance,
				front,
				clampf(distance / PLATE_FADE_IN, 0.0, 1.0)
			)
		distance += length_at + PLATE_GAP


## 某处箭片的实际长度：离棋盘越高越长，起伏段再按倾斜缩短。
func _plate_length_at(u: float) -> float:
	var height := _arch_lift(u)
	var tilt := absf(sin(TAU * clampf(u, 0.0, 1.0)))
	return (
		PLATE_LENGTH
		* lerpf(PLATE_END_LENGTH_SCALE, PLATE_MID_LENGTH_SCALE, height)
		* (1.0 - PLATE_TILT_SHORTEN * tilt)
	)


## 弧带在某处的半宽：只随离棋盘的高度平滑变化。
## 同一个路径位置只有唯一宽度，所以相邻箭片缺口两侧一定同宽、同向，补上就是一条连续弧。
func _ribbon_half_width(u: float) -> float:
	return PLATE_HALF_WIDTH * lerpf(PLATE_END_WIDTH_SCALE, PLATE_MID_WIDTH_SCALE, _arch_lift(u))


## 弧带在某距离处的位置、切线与法线（法线指向带子左侧）。
func _ribbon_frame(points: PackedVector2Array, distance: float) -> Dictionary:
	var sample := _sample_path_at_distance(points, distance)
	var tangent: Vector2 = sample.get("tangent", Vector2.RIGHT)
	return {
		"point": sample.get("point", Vector2.ZERO),
		"normal": Vector2(-tangent.y, tangent.x),
	}


## 把弧带切下一段：两侧边都沿 `_ribbon_half_width` 取样，缺口补上能接成一条完整弧。
func _draw_plate(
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
	_draw_plate_shadow(poly, lift_px, fade)
	draw_colored_polygon(poly, Color(RED.r, RED.g, RED.b, fade))

	var outline := PackedVector2Array(poly)
	outline.append(poly[0])
	draw_polyline(outline, Color(RED_DARK.r, RED_DARK.g, RED_DARK.b, fade), PLATE_OUTLINE, true)

	# 左上侧边的浅红高光，做出一点浮雕/卡牌厚度；顺着带子边界走。
	var last := left.size() - 1
	var highlight_start := left[0].lerp(centers[0], 0.24)
	var highlight_end := left[last].lerp(centers[last], 0.24)
	draw_line(
		highlight_start,
		highlight_end,
		Color(RED_HIGHLIGHT.r, RED_HIGHLIGHT.g, RED_HIGHLIGHT.b, RED_HIGHLIGHT.a * fade),
		2.2,
		true
	)


## 箭片离棋盘越高，墨影越往下偏、越淡、越散；贴回棋盘时收紧成薄薄一层。
func _draw_plate_shadow(poly: PackedVector2Array, lift_px: float, fade: float) -> void:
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
		draw_colored_polygon(
			soft, Color(SHADOW.r, SHADOW.g, SHADOW.b, SHADOW.a * PLATE_SHADOW_SOFT * fade_out)
		)

	var tight := PackedVector2Array()
	for vertex in poly:
		tight.append(vertex + shift)
	draw_colored_polygon(tight, Color(SHADOW.r, SHADOW.g, SHADOW.b, SHADOW.a * fade_out))


func _draw_start_orb(center: Vector2) -> void:
	draw_circle(center + Vector2(2.0, 2.6), 7.0, SHADOW)
	draw_circle(center, 6.2, RED_DARK)
	draw_circle(center, 4.2, RED)
	draw_circle(center + Vector2(-1.3, -1.4), 1.4, RED_HIGHLIGHT)


## 带凹口的大号箭头：tip → 左右倒钩 → 内凹 → 中央凹口 → 内凹 → 右倒钩。
func _draw_arrow_head(
	end: Vector2,
	direction: Vector2,
	head_length: float,
	head_width: float
) -> void:
	if direction == Vector2.ZERO:
		return
	var perpendicular := Vector2(-direction.y, direction.x)
	var half_width := head_width * 0.5
	var base := end - direction * head_length
	var left_barb := base + perpendicular * half_width
	var right_barb := base - perpendicular * half_width
	var notch_depth := head_length * HEAD_NOTCH_DEPTH
	var notch_half := half_width * HEAD_NOTCH_HALF
	var left_inner := base + perpendicular * notch_half + direction * notch_depth
	var right_inner := base - perpendicular * notch_half + direction * notch_depth
	var center_notch := base + direction * (notch_depth * 1.55)

	var head := PackedVector2Array([
		end,
		left_barb,
		left_inner,
		center_notch,
		right_inner,
		right_barb,
	])
	var shadow_head := PackedVector2Array()
	for vertex in head:
		shadow_head.append(vertex + Vector2(2.8, 3.2))
	draw_colored_polygon(shadow_head, SHADOW)
	draw_colored_polygon(head, RED)

	var outline := PackedVector2Array(head)
	outline.append(end)
	draw_polyline(outline, RED_DARK, HEAD_OUTLINE, true)

	# 箭头内侧亮边，避免大块纯红显得平。
	draw_line(
		end.lerp(left_barb, 0.18),
		left_inner.lerp(left_barb, 0.25),
		RED_HIGHLIGHT,
		2.6,
		true
	)


func _draw_crosshair() -> void:
	var cell_size := minf(_target_rect.size.x, _target_rect.size.y)
	var radius := maxf(20.0, cell_size * 0.40)
	var pulse := 1.0 + sin(_time * 9.0) * 0.045
	radius *= pulse
	var center := _target_center

	# 细红框；只影响瞄准表现。
	if _target_rect.size.x > 0.0 and _target_rect.size.y > 0.0:
		draw_rect(_target_rect.grow(-1.0), Color(CROSS.r, CROSS.g, CROSS.b, 0.52), false, 2.0)

	draw_arc(center, radius * 0.98, 0.0, TAU, 48, Color(CROSS.r, CROSS.g, CROSS.b, 0.34), 1.6, true)
	draw_arc(center, radius * 0.60, 0.0, TAU, 48, CROSS_SHADOW, 6.0, true)
	draw_arc(center, radius * 0.60, 0.0, TAU, 48, CROSS, 2.6, true)
	draw_circle(center, maxf(3.0, cell_size * 0.040), CROSS_SHADOW)
	draw_circle(center, maxf(2.0, cell_size * 0.025), CROSS)

	for i in range(4):
		var angle := float(i) * TAU / 4.0
		var dir := Vector2(cos(angle), sin(angle))
		draw_line(center + dir * radius * 0.70, center + dir * radius * 1.28, CROSS_SHADOW, 5.5, true)
		draw_line(center + dir * radius * 0.70, center + dir * radius * 1.28, CROSS, 2.5, true)
