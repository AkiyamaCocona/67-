extends RefCounted

## 英雄左上角展示星级徽记：星数暂定等于英雄所属方当前商店等级（1–5）。
## 只负责绘制水墨盾形徽记与金色五角星，不读配置、不碰规则、不处理输入。
## 布局：1–2 星单行；3 星 2+1；4 星 2+2；5 星 2+1+2。

const MAX_STARS := 5

const INK_FILL := Color("#1b211b")
const INK_HI := Color("#2d352c")
const INK_SHADOW := Color(0.02, 0.03, 0.02, 0.30)
const RIM_DEEP := Color("#7d6231")
const RIM := Color("#c8a45e")
const STAR_GOLD := Color("#e6c069")
const STAR_DEEP := Color("#a9823d")
const STAR_EDGE := Color("#2a2115")
const STAR_LIGHT := Color("#fff1c2")

const MARGIN_RATIO := 0.026
## 窄长盾形：宽度收窄，贴住棋子左侧。
const WIDTH_RATIO := 0.280
const HEIGHT_RATIO := 0.320
## 5 星三行整体下移，给最上方星尖留出与金边的间距（单位：星半径）。
const THREE_ROW_DROP_RATIO := 0.35


## 徽记整体矩形（含底部尖角），锚在棋子左上角。
static func rect_for(view_size: Vector2) -> Rect2:
	var s := minf(view_size.x, view_size.y)
	return Rect2(
		Vector2(s * MARGIN_RATIO, s * MARGIN_RATIO),
		Vector2(s * WIDTH_RATIO, s * HEIGHT_RATIO)
	)


## 每行星数：0 不画；1–2 星单行；3 星 2+1；4 星 2+2；5 星 2+1+2。
static func rows_for(count: int) -> Array:
	var safe := clampi(count, 0, MAX_STARS)
	if safe <= 0:
		return []
	match safe:
		1:
			return [1]
		2:
			return [2]
		3:
			return [2, 1]
		4:
			return [2, 2]
		_:
			return [2, 1, 2]


## 五角星轮廓；i 为偶数时取外半径，奇数时取内半径。
static func star_points(
	center: Vector2,
	radius: float,
	inner_ratio := 0.46
) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(10):
		var angle := -PI * 0.5 + PI * float(i) / 5.0
		var r := radius if i % 2 == 0 else radius * inner_ratio
		points.append(center + Vector2(cos(angle), sin(angle)) * r)
	return points


static func draw(canvas: CanvasItem, view_size: Vector2, stars: int) -> void:
	var count := clampi(stars, 0, MAX_STARS)
	if count <= 0:
		return
	var s := minf(view_size.x, view_size.y)
	if s < 24.0:
		return
	var rect := rect_for(view_size)
	_draw_wash(canvas, rect)
	_draw_shield(canvas, rect, s)
	_draw_stars(canvas, rect, count)


## 淡墨晕开：两三团低透明度墨色，让盾牌像压在宣纸上。
static func _draw_wash(canvas: CanvasItem, rect: Rect2) -> void:
	var w := rect.size.x
	canvas.draw_circle(
		rect.position + Vector2(w * 0.52, rect.size.y * 0.50),
		w * 0.48,
		Color(0.05, 0.07, 0.05, 0.08)
	)
	canvas.draw_circle(
		rect.position + Vector2(w * 0.30, rect.size.y * 0.68),
		w * 0.34,
		Color(0.05, 0.07, 0.05, 0.10)
	)


## 盾形墨底 + 内侧干笔 + 底部积水 + 双线描金。
static func _draw_shield(canvas: CanvasItem, rect: Rect2, s: float) -> void:
	var points := _shield_points(rect)
	# 落影：向下偏一点，像盾牌压在棋盘上。
	canvas.draw_colored_polygon(
		_offset_points(points, Vector2(0.0, s * 0.016)),
		INK_SHADOW
	)
	canvas.draw_colored_polygon(
		_offset_points(points, Vector2(s * 0.008, s * 0.010)),
		Color(0.02, 0.03, 0.02, 0.16)
	)

	# 墨底与内侧干笔：中间薄、边缘厚，保留一点宣纸透气感。
	canvas.draw_colored_polygon(points, Color(INK_FILL, 0.97))
	var inner := Rect2(
		rect.position + Vector2(rect.size.x * 0.10, rect.size.y * 0.08),
		Vector2(rect.size.x * 0.80, rect.size.y * 0.62)
	)
	canvas.draw_colored_polygon(_shield_points(inner), Color(INK_HI, 0.55))

	# 底部尖角积水：深墨向尖端聚一笔。
	var cx := rect.get_center().x
	var pool := PackedVector2Array([
		Vector2(cx - rect.size.x * 0.17, rect.position.y + rect.size.y * 0.66),
		Vector2(cx + rect.size.x * 0.17, rect.position.y + rect.size.y * 0.66),
		Vector2(cx, rect.end.y),
	])
	canvas.draw_colored_polygon(pool, Color(0.04, 0.05, 0.04, 0.35))

	# 金边：外深内亮，像两笔描金。
	var outline := _closed(points)
	canvas.draw_polyline(outline, RIM_DEEP, maxf(1.0, s * 0.021), true)
	canvas.draw_polyline(outline, RIM, maxf(1.0, s * 0.009), true)


static func _draw_stars(canvas: CanvasItem, rect: Rect2, count: int) -> void:
	var rows := rows_for(count)
	var radius := rect.size.x * 0.171
	var spacing := radius * 2.25
	# 三行（5 星 2+1+2）单独收紧行距，让星群更紧凑。
	var row_gap := radius * (1.50 if rows.size() >= 3 else 2.05)
	var body_h := rect.size.y * 0.80
	var total_h := float(rows.size() - 1) * row_gap + radius * 2.0
	var first_y := rect.position.y + (body_h - total_h) * 0.5 + radius
	# 三行时整体下移一点：顶部星尖不要压到盾牌金边，底部仍在盾牌内。
	if rows.size() >= 3:
		first_y += radius * THREE_ROW_DROP_RATIO
	var cx := rect.get_center().x
	for row_index in range(rows.size()):
		var row_count: int = rows[row_index]
		var y := first_y + float(row_index) * row_gap
		var start_x := cx - float(row_count - 1) * spacing * 0.5
		for i in range(row_count):
			_draw_star(canvas, Vector2(start_x + float(i) * spacing, y), radius)


static func _draw_star(canvas: CanvasItem, center: Vector2, radius: float) -> void:
	var points := star_points(center, radius)
	canvas.draw_colored_polygon(
		_offset_points(points, Vector2(0.0, radius * 0.22)),
		Color(0.06, 0.04, 0.02, 0.55)
	)
	canvas.draw_colored_polygon(points, STAR_GOLD)
	canvas.draw_polyline(_closed(points), STAR_EDGE, maxf(1.0, radius * 0.22), true)
	# 金箔中心一点亮，再压一道深金底线。
	canvas.draw_circle(
		center + Vector2(-radius * 0.14, -radius * 0.18),
		maxf(0.5, radius * 0.16),
		Color(STAR_LIGHT, 0.90)
	)
	canvas.draw_line(
		center + Vector2(-radius * 0.42, radius * 0.30),
		center + Vector2(radius * 0.42, radius * 0.30),
		Color(STAR_DEEP, 0.55),
		maxf(1.0, radius * 0.18),
		true
	)


static func _shield_points(rect: Rect2) -> PackedVector2Array:
	var x0 := rect.position.x
	var y0 := rect.position.y
	var x1 := rect.end.x
	var y1 := rect.position.y + rect.size.y * 0.80
	var cx := (x0 + x1) * 0.5
	var y2 := rect.end.y
	return PackedVector2Array([
		Vector2(x0, y0),
		Vector2(x1, y0),
		Vector2(x1, y1),
		Vector2(cx, y2),
		Vector2(x0, y1),
	])


static func _offset_points(
	points: PackedVector2Array,
	offset: Vector2
) -> PackedVector2Array:
	var out := PackedVector2Array()
	for point in points:
		out.append(point + offset)
	return out


static func _closed(points: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array(points)
	if not points.is_empty():
		out.append(points[0])
	return out
