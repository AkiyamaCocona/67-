extends RefCounted

## 普通棋子顶部中央的三合一星级徽记：1–3 颗小金星。
## 2★/3★ 才显示；3★ 的淡金环由 PieceArt 在外圈另画。
## 只负责画，不读配置、不碰规则。


static func draw(
	canvas: CanvasItem,
	rect: Rect2,
	s: float,
	pal: Dictionary,
	star: int
) -> void:
	var count := clampi(star, 1, 3)
	var radius := s * 0.042
	var gap := s * 0.078
	var center := rect.position + Vector2(s * 0.5, s * 0.128)
	var plate_w := gap * float(count) + radius * 2.0
	var plate := Rect2(
		center - Vector2(plate_w * 0.5, radius * 1.35),
		Vector2(plate_w, radius * 2.7)
	)
	canvas.draw_style_box(
		_box(Color(pal["ink"], 0.72), maxi(2, int(s * 0.028)),
			Color(pal["gold"], 0.62), maxi(1, int(s * 0.008))),
		plate
	)
	var start_x := center.x - gap * float(count - 1) * 0.5
	for i in count:
		var c := Vector2(start_x + gap * float(i), center.y)
		var points := star_polygon(c, radius)
		canvas.draw_colored_polygon(points, pal["gold_light"])
		var outline := PackedVector2Array(points)
		outline.append(points[0])
		canvas.draw_polyline(outline, Color(pal["ink"], 0.72), maxf(1.0, radius * 0.20), true)


## 五角星顶点；测试与棋子星级徽记共用。
static func star_polygon(center: Vector2, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 10:
		var angle := -PI * 0.5 + PI * float(i) / 5.0
		var r := radius if i % 2 == 0 else radius * 0.44
		points.append(center + Vector2(cos(angle), sin(angle)) * r)
	return points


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
