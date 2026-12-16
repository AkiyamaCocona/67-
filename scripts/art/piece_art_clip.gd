extends RefCounted

## 中央插画的裁剪几何：把矩形贴图裁进圆角矩形令牌内框（纯数学，不碰节点）。
## 由 piece_art.gd 调用；输出多边形顶点与对应 UV，交给 draw_colored_polygon 贴着纹理绘制。

## 圆角矩形闭合顶点（屏幕坐标，顺时针：左上→右上→右下→左下）。
static func rounded_rect_points(rect: Rect2, radius: float, segments := 6) -> PackedVector2Array:
	var r := clampf(radius, 0.0, minf(rect.size.x, rect.size.y) * 0.5)
	var corners := [
		[Vector2(rect.end.x - r, rect.position.y + r), -PI * 0.5],
		[Vector2(rect.end.x - r, rect.end.y - r), 0.0],
		[Vector2(rect.position.x + r, rect.end.y - r), PI * 0.5],
		[Vector2(rect.position.x + r, rect.position.y + r), PI],
	]
	var points := PackedVector2Array()
	var seg := maxi(1, segments)
	for corner in corners:
		var center: Vector2 = corner[0]
		var start: float = corner[1]
		for i in range(seg + 1):
			var angle := start + PI * 0.5 * float(i) / float(seg)
			points.append(center + Vector2(cos(angle), sin(angle)) * r)
	return points


## 把矩形图像区域裁进凸多边形裁剪区，返回 {points, uvs}；完全在框外时两者皆空。
static func clip_texture_rect(
	image_rect: Rect2,
	clip_rect: Rect2,
	clip_radius: float,
	segments := 6
) -> Dictionary:
	if image_rect.size.x <= 0.0 or image_rect.size.y <= 0.0:
		return {"points": PackedVector2Array(), "uvs": PackedVector2Array()}
	var subject := PackedVector2Array([
		image_rect.position,
		Vector2(image_rect.end.x, image_rect.position.y),
		image_rect.end,
		Vector2(image_rect.position.x, image_rect.end.y),
	])
	var clip := rounded_rect_points(clip_rect, clip_radius, segments)
	var points := clip_polygon(subject, clip)
	var uvs := PackedVector2Array()
	for point in points:
		uvs.append(Vector2(
			(point.x - image_rect.position.x) / image_rect.size.x,
			(point.y - image_rect.position.y) / image_rect.size.y
		))
	return {"points": points, "uvs": uvs}


## 用凸裁剪多边形裁剪任意简单多边形（Sutherland–Hodgman），结果保持裁剪区一侧。
static func clip_polygon(subject: PackedVector2Array, clip: PackedVector2Array) -> PackedVector2Array:
	if subject.size() < 3 or clip.size() < 3:
		return PackedVector2Array()
	var area := 0.0
	for i in range(clip.size()):
		var a := clip[i]
		var b := clip[(i + 1) % clip.size()]
		area += a.x * b.y - b.x * a.y
	var inside_sign := 1.0 if area >= 0.0 else -1.0
	var output := subject
	for i in range(clip.size()):
		if output.is_empty():
			break
		var a := clip[i]
		var b := clip[(i + 1) % clip.size()]
		var edge := b - a
		var input := output
		output = PackedVector2Array()
		for j in range(input.size()):
			var current := input[j]
			var previous := input[(j + input.size() - 1) % input.size()]
			var current_in := inside_sign * _cross(edge, current - a) >= -0.00001
			var previous_in := inside_sign * _cross(edge, previous - a) >= -0.00001
			if current_in != previous_in:
				output.append(_line_intersection(previous, current, a, edge))
			if current_in:
				output.append(current)
	return output


static func _cross(a: Vector2, b: Vector2) -> float:
	return a.x * b.y - a.y * b.x


static func _line_intersection(
	from: Vector2, to: Vector2, line_point: Vector2, line_dir: Vector2
) -> Vector2:
	var segment := to - from
	var denominator := _cross(segment, line_dir)
	if absf(denominator) < 0.000001:
		return to
	var t := _cross(line_point - from, line_dir) / denominator
	return from + segment * t
