extends TestCase

## 商店宽卡可读性：圆牌放大 20% 且描金环收细，金线锚点从圆牌派生；货位文字放大加粗。
## 纯表现层/几何测试，不涉及规则，也不依赖场景树。

const PieceArt := preload("res://scripts/art/piece_art.gd")
const PieceArtAssets := preload("res://scripts/art/piece_art_assets.gd")
const ShopSlot := preload("res://scripts/shop/shop_slot_view.gd")
const ShopStyle := preload("res://scripts/shop/shop_style.gd")
const ShopLayout := preload("res://scripts/shop/shop_layout.gd")
const ShopViewBuild := preload("res://scripts/shop/shop_view_build.gd")
const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")

const CARD_H := 83.0


func test_medallion_is_twenty_percent_wider_and_ring_is_thinner() -> void:
	var metrics: Dictionary = PieceArt.shop_banner_metrics(CARD_H)
	var radius := float(metrics["radius"])
	assert_almost_eq(
		radius,
		CARD_H * 0.62,
		0.001,
		"medallion radius is 0.62h for a 1.24h diameter"
	)
	assert_almost_eq(radius / CARD_H, 0.62, 0.00001, "current medallion radius ratio is 0.62h")
	assert_almost_eq(radius * 2.0 / CARD_H, 1.24, 0.0001, "medallion diameter is 1.24h")
	assert_gt(PieceArt.SHOP_HEAD_FILL, 0.86, "head art covers more of the ring")
	assert_almost_eq(PieceArt.SHOP_RING_WIDTH, 0.016, 0.0001, "outer gold stroke stays 0.016h")
	assert_almost_eq(PieceArt.SHOP_RING_INNER_WIDTH, 0.008, 0.0001, "inner highlight stays 0.008h")

	# 圆牌直径 1.24h：含描金环外缘 0.628h，纵向上探出卡片上下边约 0.128h；
	# 行距收紧到 10ui：卡片矩形不重叠；相邻行圆牌一左一右、允许纵向越叠但水平不相交；
	# 同侧隔行（相差 2 行）圆牌纵向中心距远大于圆牌外径，不碰。
	var center: Vector2 = metrics["center"]
	var ring_outer := float(metrics["ring_outer"])
	var overhang := ring_outer - CARD_H * 0.5
	assert_almost_eq(overhang / CARD_H, 0.128, 0.001, "ring outer overhangs card by 0.128h each side")
	assert_gt(overhang, 0.0, "enlarged medallion intentionally overhangs card top/bottom")
	assert_almost_eq(ring_outer / CARD_H, 0.628, 0.001, "ring outer edge is 0.628h")
	assert_lt(overhang, CARD_H * 0.14, "vertical overhang stays at about 0.128h")
	var overhang_ui := overhang * ShopLayout.SLOT_HEIGHT / CARD_H
	var outer_diameter_ui := ring_outer * 2.0 * ShopLayout.SLOT_HEIGHT / CARD_H
	var row_gap_ui := ShopLayout.SLOT_ROW_GAP
	assert_almost_eq(row_gap_ui, 13.0, 0.001, "row gap is tuned to 13ui")
	assert_gt(row_gap_ui, 0.0, "card rectangles keep a visible vertical gap")
	assert_almost_eq(ShopLayout.CONTROLS_TOP, 52.0, 0.001, "controls row returns to 52ui (bottom 120ui)")
	assert_almost_eq(ShopLayout.SLOTS_TOP + ShopLayout.SLOT_HEIGHT * 5.0 + row_gap_ui * 4.0 + ShopLayout.SLOT_BOTTOM_MARGIN, ShopLayout.PANEL_HEIGHT, 0.01, "vertical layout sums to panel height 638ui")
	# 相邻行圆牌允许纵向越叠（圆心行距 96ui < 外径 104.248ui），但相邻格一左一右水平错开。
	var center_step_ui := ShopLayout.SLOT_HEIGHT + row_gap_ui
	assert_lt(center_step_ui, outer_diameter_ui, "adjacent-row medallions overlap vertically as allowed")
	assert_almost_eq(outer_diameter_ui - center_step_ui, 8.248, 0.01, "adjacent-row vertical overlap is about 8.25ui")
	# 实际主场景最窄卡宽（1600×1000 卡宽 330.74px）下相邻行圆牌水平中心距：
	var min_card_w := CARD_H * (330.74 / 83.0)
	var horiz_center_dist := min_card_w - center.x * 2.0
	assert_gt(horiz_center_dist, ring_outer * 2.0, "alternating-row medallions are horizontally separated at min card width")
	assert_gt(horiz_center_dist - ring_outer * 2.0, CARD_H * 0.5, "horizontal clearance stays generous between alternating rows")
	# 同侧隔行（第 1 与第 3 格 / 第 2 与第 4 格）：纵向中心距 = 2×(83+gap)。
	var same_side_center_dist := center_step_ui * 2.0
	assert_gt(same_side_center_dist, outer_diameter_ui + 40.0, "same-side rows two apart never collide vertically")
	# 末格圆牌外缘 ≤ 面板 638ui；首格圆牌顶缘不侵控件底 120ui 且留有余量。
	var last_card_bottom := ShopLayout.SLOTS_TOP \
		+ ShopLayout.SLOT_HEIGHT * 5.0 \
		+ ShopLayout.SLOT_ROW_GAP * 4.0
	var last_ring_bottom := last_card_bottom + overhang_ui
	assert_le(last_ring_bottom, ShopLayout.PANEL_HEIGHT + 0.01, "last medallion outer edge stays within panel bottom")
	assert_gt(ShopLayout.PANEL_HEIGHT - last_ring_bottom, 10.0, "last medallion keeps generous bottom margin inside panel")
	var controls_bottom := ShopLayout.CONTROLS_TOP \
		+ ShopLayout.CONTROLS_ROW_HEIGHT * 2.0 \
		+ ShopLayout.CONTROLS_ROW_GAP
	var first_ring_top := ShopLayout.SLOTS_TOP - overhang_ui
	assert_gt(first_ring_top, controls_bottom + 10.0, "first medallion clears controls bottom with generous margin")
	assert_almost_eq(ShopLayout.SLOT_BOTTOM_MARGIN, 25.5, 0.001, "bottom margin rebalanced to 25.5ui")
	assert_almost_eq(first_ring_top - controls_bottom, ShopLayout.PANEL_HEIGHT - last_ring_bottom, 0.01, "top and bottom medallion margins are symmetric")
	var head_radius := radius * PieceArt.SHOP_HEAD_FILL
	assert_lt(head_radius, ring_outer, "avatar head circle stays inside the ring outer edge")
	assert_lt(
		head_radius - CARD_H * 0.5,
		overhang,
		"head circle overhangs the card less than the ring does (never clipped)"
	)
	var ring_band := ring_outer - head_radius
	assert_lt(ring_band, CARD_H * 0.08, "visible ring band stays slim on the 1.24h medallion")
	assert_gt(ring_band, 0.0, "ring band stays positive")

	assert_le(float(metrics["halo_radius"]), ring_outer, "halo never spills past the ring outer edge")
	assert_almost_eq(center.x / CARD_H, 0.82, 0.0001, "current center x stays 0.82h")
	assert_almost_eq((center.x - ring_outer) / CARD_H, 0.192, 0.001, "ring left edge keeps 0.192h margin inside card")
	var contour := float(metrics["crescent_radius"])
	assert_almost_eq((center.x - contour) / CARD_H, 0.142, 0.001, "left crescent contour keeps 0.142h margin inside card")
	assert_almost_eq(
		PieceArt.SHOP_TEXT_X,
		ShopSlot.TEXT_X_RATIO,
		0.0001,
		"banner text column ratio stays in sync with shop slot layout"
	)
	assert_almost_eq(PieceArt.SHOP_TEXT_X, 1.63, 0.001, "text column follows enlarged medallion to 1.63h")
	assert_almost_eq(
		PieceArt.SHOP_TEXT_X - PieceArt.SHOP_MEDALLION_X,
		0.81,
		0.001,
		"text column keeps the same offset from the medallion center after both shifts"
	)
	assert_gt(
		PieceArt.SHOP_TEXT_X,
		PieceArt.SHOP_MEDALLION_X + PieceArt.SHOP_MEDALLION_R,
		"text column starts right of the medallion"
	)
	assert_almost_eq(PieceArt.SHOP_CRESCENT_GAP, 0.05, 0.0001, "crescent gap tuned to 0.05h for the enlarged medallion")
	assert_ge(PieceArt.SHOP_CRESCENT_GAP, 0.05, "crescent gap at least 0.05h")
	assert_le(PieceArt.SHOP_CRESCENT_GAP, 0.08, "crescent gap at most 0.08h")


func test_card_border_breaks_into_two_crescents_around_medallion() -> void:
	var rect := Rect2(Vector2.ZERO, Vector2(288.0, CARD_H))
	var corner_radius := float(maxi(2, int(CARD_H * 0.16)))
	var paths: Array = PieceArt.shop_crescent_paths(rect, corner_radius, 1.0)
	assert_eq(paths.size(), 2, "border splits into left and right crescent paths")

	var metrics: Dictionary = PieceArt.shop_banner_metrics(CARD_H)
	var center: Vector2 = metrics["center"]
	var ring_outer := float(metrics["ring_outer"])
	var contour := float(metrics["crescent_radius"])
	assert_almost_eq(contour - ring_outer, CARD_H * PieceArt.SHOP_CRESCENT_GAP, 0.001, "contour keeps fixed gap from ring")
	assert_ge(contour - ring_outer, CARD_H * 0.049, "gap between ring and crescent is visibly enlarged")
	assert_almost_eq(PieceArt.SHOP_DIVIDER_GAP, 0.06, 0.001, "divider gap tuned to 0.06h for the 1.15h medallion")
	assert_gt(contour, CARD_H * 0.5, "contour exceeds card half height so border opens naturally at top/bottom")

	var left: PackedVector2Array = paths[0]
	var right: PackedVector2Array = paths[1]
	assert_true(left.size() >= 3 and right.size() >= 3, "both crescents have sampled outlines")
	assert_true(left[0].is_equal_approx(left[left.size() - 1]), "left crescent outline is closed")
	assert_true(right[0].is_equal_approx(right[right.size() - 1]), "right crescent outline is closed")

	var eps := 0.05
	var left_max_x := -INF
	var left_min_x := INF
	var right_min_x := INF
	var right_max_x := -INF
	for path in [left, right]:
		for point in path:
			var p: Vector2 = point
			assert_ge(p.x, rect.position.x - eps, "border stays inside card left edge")
			assert_le(p.x, rect.end.x + eps, "border stays inside card right edge")
			assert_ge(p.y, rect.position.y - eps, "border stays inside card top edge")
			assert_le(p.y, rect.end.y + eps, "border stays inside card bottom edge")
			assert_ge(
				p.distance_to(center),
				contour - eps,
				"border never crosses the medallion contour"
			)
	# 左右两段各自只占圆牌一侧，中间留出圆牌断口。
	for point in left:
		left_max_x = maxf(left_max_x, (point as Vector2).x)
		left_min_x = minf(left_min_x, (point as Vector2).x)
	for point in right:
		right_min_x = minf(right_min_x, (point as Vector2).x)
		right_max_x = maxf(right_max_x, (point as Vector2).x)
	assert_lt(left_max_x, center.x, "left short crescent stays on the left of the medallion")
	assert_gt(right_min_x, center.x, "right long crescent stays on the right of the medallion")
	assert_lt(left_min_x, center.x - contour + 1.0, "left crescent hugs the medallion outer arc")
	assert_gt(right_max_x, rect.size.x - 1.0, "right crescent reaches the card right border")

	# 两段月牙在圆牌左右两侧最宽处贴着轮廓圆收口/内凹。
	var left_arc_reach := _min_x_at_mid_height(left, center.y, 2.0)
	var right_arc_reach := _max_x_at_mid_height(right, center.y, 2.0)
	assert_almost_eq(left_arc_reach, center.x - contour, 2.0, "left crescent closes along ring outer arc")
	assert_almost_eq(right_arc_reach, center.x + contour, 2.0, "right crescent indents along ring outer arc")
	assert_lt(
		center.x + contour,
		CARD_H * ShopSlot.TEXT_X_RATIO,
		"crescent contour stays clear of the text column"
	)


func test_gap_fill_uses_shop_panel_bg_constant_and_is_opaque() -> void:
	var fill: Color = PieceArt.shop_gap_fill_color()
	assert_true(
		fill.is_equal_approx(ShopStyle.PANEL_BG),
		"gap fill color comes from the shop panel background constant, not a magic value"
	)
	assert_almost_eq(fill.a, 1.0, 0.0001, "gap fill is opaque so it hides card paper and shop_bg image")
	assert_true(
		ShopStyle.PANEL_BG.is_equal_approx(Color("#efe5cc")),
		"shop panel background aligns with the ShopPaper shader base color"
	)
	assert_false(
		fill.is_equal_approx(PieceArt.PAPER),
		"gap fill is the shop panel color, distinct from the card paper tint"
	)


func test_gap_fill_ring_covers_annulus_without_covering_medallion_or_text() -> void:
	var rect := Rect2(Vector2.ZERO, Vector2(288.0, CARD_H))
	var polygons: Array = PieceArt.shop_gap_fill_polygons(rect)
	assert_eq(polygons.size(), 2, "gap fill splits into left and right ring halves")
	var metrics: Dictionary = PieceArt.shop_banner_metrics(CARD_H)
	var center: Vector2 = metrics["center"]
	var ring_outer := float(metrics["ring_outer"])
	var contour := float(metrics["crescent_radius"])
	var text_x := float(metrics["text_x"])
	var eps := 0.05
	assert_gt(contour, ring_outer, "gap annulus has positive width")

	var left_points: PackedVector2Array = polygons[0]
	var right_points: PackedVector2Array = polygons[1]
	assert_true(left_points.size() >= 3 and right_points.size() >= 3, "both halves are polygons")
	for path in [left_points, right_points]:
		for raw in path:
			var p: Vector2 = raw
			assert_ge(p.x, rect.position.x - eps, "gap fill stays inside card left edge")
			assert_le(p.x, rect.end.x + eps, "gap fill stays inside card right edge")
			assert_ge(p.y, rect.position.y - eps, "gap fill stays inside card top edge")
			assert_le(p.y, rect.end.y + eps, "gap fill stays inside card bottom edge")
			var dist := p.distance_to(center)
			assert_ge(dist, ring_outer - eps, "gap fill never enters the medallion disk")
			assert_le(dist, contour + eps, "gap fill never crosses the crescent contour toward text")
	for raw in right_points:
		assert_ge((raw as Vector2).x, center.x - eps, "right half stays on the right of medallion center")
	for raw in left_points:
		assert_le((raw as Vector2).x, center.x + eps, "left half stays on the left of medallion center")

	# 环带左右中段与卡片上边开口处都应有填充。
	var mid_r := (ring_outer + contour) * 0.5
	assert_true(
		_inside_any_polygon(center + Vector2(mid_r, 0.0), polygons),
		"right gap band is filled"
	)
	assert_true(
		_inside_any_polygon(center - Vector2(mid_r, 0.0), polygons),
		"left gap band is filled"
	)
	var top_probe_y := CARD_H * 0.02
	var top_dy := center.y - top_probe_y
	var top_inner := sqrt(maxf(0.0, ring_outer * ring_outer - top_dy * top_dy))
	var top_outer := sqrt(maxf(0.0, contour * contour - top_dy * top_dy))
	assert_gt(top_outer, top_inner, "top opening keeps a visible gap band between ring and contour")
	assert_true(
		_inside_any_polygon(
			Vector2(center.x + (top_inner + top_outer) * 0.5, top_probe_y), polygons
		),
		"gap fill reaches the top opening between border ends and medallion"
	)

	# 不含圆牌圆盘、不进入右侧文字列与价格牌。
	assert_false(_inside_any_polygon(center, polygons), "gap fill excludes medallion center")
	assert_false(
		_inside_any_polygon(center + Vector2(ring_outer * 0.5, 0.0), polygons),
		"gap fill excludes medallion interior"
	)
	assert_false(_inside_any_polygon(Vector2(text_x, CARD_H * 0.5), polygons), "gap fill stays off text")
	assert_false(
		_inside_any_polygon(Vector2(rect.end.x - 34.0, CARD_H * 0.5), polygons),
		"gap fill stays off the price seal"
	)
	var max_x := -INF
	for raw in right_points:
		max_x = maxf(max_x, (raw as Vector2).x)
	assert_lt(max_x, text_x, "gap fill rightmost extent stays left of the text column")


func test_gap_fill_is_opaque_over_shop_bg_image() -> void:
	var file := FileAccess.open("res://data/pieces/zoo/monkey_king.json", FileAccess.READ)
	assert_true(file != null, "monkey_king data readable")
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	assert_eq(typeof(parsed), TYPE_DICTIONARY, "monkey data is object")
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var piece: Dictionary = parsed
	assert_true(PieceArtAssets.shop_bg_path(piece) != "", "monkey has a shop_bg image")
	var fill: Color = PieceArt.shop_gap_fill_color()
	assert_ge(fill.a, 0.999, "opaque gap fill hides the shop_bg image inside the gap band")
	var polygons: Array = PieceArt.shop_gap_fill_polygons(Rect2(Vector2.ZERO, Vector2(288.0, CARD_H)))
	var metrics: Dictionary = PieceArt.shop_banner_metrics(CARD_H)
	var center: Vector2 = metrics["center"]
	var mid_r := (float(metrics["ring_outer"]) + float(metrics["crescent_radius"])) * 0.5
	assert_true(_inside_any_polygon(center + Vector2(mid_r, 0.0), polygons), "right gap band filled over bg")
	assert_true(_inside_any_polygon(center - Vector2(mid_r, 0.0), polygons), "left gap band filled over bg")


func _inside_any_polygon(point: Vector2, polygons: Array) -> bool:
	for raw in polygons:
		var polygon: PackedVector2Array = raw
		if _point_in_polygon(point, polygon):
			return true
	return false


func _point_in_polygon(point: Vector2, polygon: PackedVector2Array) -> bool:
	var inside := false
	var count := polygon.size()
	var j := count - 1
	for i in range(count):
		var a := polygon[i]
		var b := polygon[j]
		if (a.y > point.y) != (b.y > point.y):
			var cross_x := (b.x - a.x) * (point.y - a.y) / (b.y - a.y) + a.x
			if point.x < cross_x:
				inside = not inside
		j = i
	return inside


func _min_x_at_mid_height(path: PackedVector2Array, mid_y: float, tolerance: float) -> float:
	var best := INF
	for point in path:
		var p: Vector2 = point
		if absf(p.y - mid_y) <= tolerance:
			best = minf(best, p.x)
	return best


func _max_x_at_mid_height(path: PackedVector2Array, mid_y: float, tolerance: float) -> float:
	var best := -INF
	for point in path:
		var p: Vector2 = point
		if absf(p.y - mid_y) <= tolerance:
			best = maxf(best, p.x)
	return best


func test_head_art_zoom_is_per_piece_opt_in() -> void:
	var plain := {}
	assert_almost_eq(PieceArtAssets.shop_head_zoom(plain), 1.0, 0.001, "unconfigured piece has no zoom")
	assert_true(
		PieceArtAssets.shop_head_focus(plain).is_equal_approx(Vector2(0.5, 0.5)),
		"unconfigured piece focuses texture center"
	)
	var uv := Vector2(0.12, 0.87)
	assert_true(
		PieceArtAssets.shop_head_uv(plain, uv).is_equal_approx(uv),
		"unconfigured piece keeps original cover UV unchanged"
	)

	var file := FileAccess.open("res://data/pieces/zoo/monkey_king.json", FileAccess.READ)
	assert_true(file != null, "monkey_king data readable")
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	assert_eq(typeof(parsed), TYPE_DICTIONARY, "monkey data is object")
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var monkey: Dictionary = parsed
	var zoom := PieceArtAssets.shop_head_zoom(monkey)
	assert_almost_eq(zoom, 1.45, 0.001, "monkey opts into 1.45x head closeup")
	var focus := PieceArtAssets.shop_head_focus(monkey)
	assert_true(focus.is_equal_approx(Vector2(0.52, 0.55)), "monkey focus points at its face")
	var half := 0.5 / zoom
	assert_ge(focus.x - half, 0.0, "zoomed crop stays inside left texture edge")
	assert_le(focus.x + half, 1.0, "zoomed crop stays inside right texture edge")
	assert_ge(focus.y - half, 0.0, "zoomed crop stays inside top texture edge")
	assert_le(focus.y + half, 1.0, "zoomed crop stays inside bottom texture edge")
	assert_true(
		PieceArtAssets.shop_head_uv(monkey, Vector2(0.5, 0.5)).is_equal_approx(focus),
		"texture center maps onto configured focus"
	)

	var bad := {"visual": {"shop_head_zoom": "big", "shop_head_focus": [0.2]}}
	assert_almost_eq(PieceArtAssets.shop_head_zoom(bad), 1.0, 0.001, "bad zoom falls back to cover")
	assert_true(
		PieceArtAssets.shop_head_focus(bad).is_equal_approx(Vector2(0.5, 0.5)),
		"bad focus falls back to center"
	)


func test_gold_lines_are_anchored_outside_the_enlarged_medallion() -> void:
	var metrics: Dictionary = PieceArt.shop_banner_metrics(CARD_H)
	var center: Vector2 = metrics["center"]
	var radius := float(metrics["radius"])
	var ring_w := float(metrics["ring_width"])
	var ring_outer := float(metrics["ring_outer"])
	var contour := float(metrics["crescent_radius"])
	var divider_x := float(metrics["divider_x"])
	var text_x := float(metrics["text_x"])
	# 分隔线锚在月牙轮廓之外，保证月牙到圆牌的留白间隔区不被金线穿过。
	assert_almost_eq(
		divider_x - (center.x + contour),
		CARD_H * PieceArt.SHOP_DIVIDER_GAP,
		0.001,
		"vertical gold divider keeps a fixed gap right of the crescent contour"
	)
	assert_gt(divider_x, center.x + contour, "divider sits outside the crescent contour")
	assert_gt(divider_x - (center.x + contour), CARD_H * 0.05, "divider stays clear of the crescent gap")
	assert_lt(divider_x, text_x, "divider stays left of the text column")
	assert_almost_eq(text_x, CARD_H * ShopSlot.TEXT_X_RATIO, 0.001, "text column x matches slot constant")
	assert_lt(
		contour,
		text_x - center.x,
		"right crescent contour stays clear of the text column"
	)
	assert_gt(text_x - (center.x + contour), CARD_H * 0.10, "right crescent keeps breathing room before text")
	var overhang := ring_outer - CARD_H * 0.5
	assert_almost_eq(overhang / CARD_H, 0.128, 0.001, "ring outer overhang is 0.128h each side")
	assert_gt(overhang, 0.0, "enlarged medallion intentionally overhangs card top/bottom into row gap")
	assert_lt(overhang, CARD_H * 0.14, "vertical overhang stays at about 0.128h for the enlarged medallion")
	assert_lt(center.x - ring_outer, divider_x, "ring stays left of the divider")
	# 间隔区留白：光晕、5 星朱砂弧都不进入 [ring_outer, contour] 的环形带。
	assert_le(float(metrics["halo_radius"]), ring_outer, "halo stays inside ring outer edge")
	var arc_outer := float(metrics["arc_radius"]) + float(metrics["arc_width"]) * 0.5
	assert_lt(arc_outer, radius - ring_w * 0.5, "5-star seal arc sits inside the ring, never in the gap")
	assert_lt(arc_outer, ring_outer, "5-star seal arc outer edge stays well inside ring outer edge")
	assert_lt(
		arc_outer,
		CARD_H * 0.5 + overhang,
		"5-star seal arc stays inside the medallion ring envelope"
	)
	# 右侧淡墨底从月牙轮廓最右处起笔（卡片宽高比 288:83 时 0.30w 落在轮廓左侧）。
	assert_gt(
		center.x + contour,
		0.30 * 288.0,
		"right paper wash starts at the crescent apex, outside the gap"
	)


func test_shop_slot_text_is_larger_and_bolder() -> void:
	var slot = ShopSlot.new()
	slot.setup(0, LobbyTheme.make_font())
	slot.layout_for(Vector2(288.0, CARD_H), 1.0)

	assert_eq(slot._name_label.get_theme_font_size("font_size"), 18, "piece name enlarged")
	assert_eq(slot._sub_label.get_theme_font_size("font_size"), 13, "subtitle enlarged")
	assert_eq(slot._index_label.get_theme_font_size("font_size"), 14, "cost text enlarged")

	var name_font: Font = slot._name_label.get_theme_font("font")
	var sub_font: Font = slot._sub_label.get_theme_font("font")
	assert_true(name_font is FontVariation, "name uses variation font")
	assert_true(sub_font is FontVariation, "subtitle uses variation font")
	if name_font is FontVariation:
		assert_gt((name_font as FontVariation).variation_embolden, 0.0, "name is emboldened")
	if sub_font is FontVariation:
		assert_gt((sub_font as FontVariation).variation_embolden, 0.0, "subtitle is emboldened")

	var name_color: Color = slot._name_label.get_theme_color("font_color")
	var sub_color: Color = slot._sub_label.get_theme_color("font_color")
	assert_ge(name_color.a, 0.85, "name ink is darker for contrast")
	assert_ge(sub_color.a, 0.60, "subtitle ink is darker for contrast")
	slot.free()


func test_scaled_shop_slot_keeps_readable_minimum_sizes() -> void:
	var slot = ShopSlot.new()
	slot.setup(0, LobbyTheme.make_font())
	slot.layout_for(Vector2(221.2, 63.75), 0.768)

	assert_ge(slot._name_label.get_theme_font_size("font_size"), 13, "name readable at 1366x768")
	assert_ge(slot._sub_label.get_theme_font_size("font_size"), 11, "subtitle readable at 1366x768")
	assert_ge(slot._index_label.get_theme_font_size("font_size"), 11, "cost readable at 1366x768")
	slot.free()


func test_right_text_column_fits_between_crescent_and_price_seal() -> void:
	for layout in [
		# 1600×1000 实际卡宽（面板 362.74 减左右 16ui×2）与 1366×768 封顶卡宽 254.976px。
		{"size": Vector2(330.74, 83.0), "ui": 1.0},
		# 1366×768 主场景封顶卡宽 254.976px（面板 364ui×0.768=279.552，减左右 16ui×2）。
		{"size": Vector2(254.976, 63.744), "ui": 0.768},
	]:
		var slot = ShopSlot.new()
		slot.setup(0, LobbyTheme.make_font())
		var piece := {"id": "dummy", "faction": "ink_court", "rarity": 5}
		slot.set_piece_full("墨 渊 龙 将", "稀有度 五 · 1 星", "3 金", "货", piece, Color("#3f493f"))
		var rect_size: Vector2 = layout["size"]
		var ui: float = layout["ui"]
		slot.layout_for(rect_size, ui)
		var h := rect_size.y

		var expected_text_x := h * ShopSlot.TEXT_X_RATIO
		assert_almost_eq(slot._name_label.position.x, expected_text_x, 0.01, "name starts at shifted text column")
		assert_almost_eq(slot._sub_label.position.x, expected_text_x, 0.01, "subtitle starts at shifted text column")

		# 名称/副题文字宽度都不超过标签盒宽，避免被右月牙或价格牌挤压裁切。
		var name_font: Font = slot._name_label.get_theme_font("font")
		var sub_font: Font = slot._sub_label.get_theme_font("font")
		var name_fs: int = int(slot._name_label.get_theme_font_size("font_size"))
		var sub_fs: int = int(slot._sub_label.get_theme_font_size("font_size"))
		var name_w: float = name_font.get_string_size("墨 渊 龙 将", HORIZONTAL_ALIGNMENT_LEFT, -1, name_fs).x
		var sub_w: float = sub_font.get_string_size("稀有度 五 · 1 星", HORIZONTAL_ALIGNMENT_LEFT, -1, sub_fs).x
		assert_le(name_w, slot._name_label.size.x + 0.01, "name fits its label box")
		assert_le(sub_w, slot._sub_label.size.x + 0.01, "subtitle fits its label box")

		# 价格牌整体仍在卡片内，且位于文字列右侧不重叠。
		var seal_left: float = slot._cost_seal.position.x
		var seal_right: float = seal_left + slot._cost_seal.size.x
		var label_right: float = slot._name_label.position.x + slot._name_label.size.x
		assert_le(label_right, seal_left + 0.01, "text column stays left of the price seal")
		assert_le(seal_right, rect_size.x + 0.01, "price seal stays inside the card right edge")
		assert_ge(rect_size.x - seal_right, 2.0, "price seal keeps a small breathing margin from card edge")
		slot.free()


func test_mirrored_slots_are_indices_1_and_3_only() -> void:
	var expected := [false, true, false, true, false]
	for i in ShopLayout.SLOT_COUNT:
		assert_eq(
			ShopLayout.is_mirrored_slot(i),
			bool(expected[i]),
			"slot %d mirror flag follows 2nd/4th slot rule" % i
		)
	assert_eq(ShopLayout.MIRRORED_SLOT_INDICES, [1, 3], "mirrored indices are 1 and 3 (2nd/4th slots)")
	var default_slot = ShopSlot.new()
	default_slot.setup(1, LobbyTheme.make_font())
	assert_false(default_slot._banner_mirror, "default ShopSlot is not mirrored (chest card path)")
	assert_false(default_slot._art.banner_mirrored, "default art view is not mirrored")
	default_slot.free()


func test_mirrored_geometry_is_exact_horizontal_mirror() -> void:
	var rect := Rect2(Vector2.ZERO, Vector2(288.0, CARD_H))
	var corner_radius := float(maxi(2, int(CARD_H * 0.16)))
	var metrics: Dictionary = PieceArt.shop_banner_metrics(CARD_H)
	var w := rect.size.x
	var h := CARD_H
	var normal_center: Vector2 = PieceArt.shop_banner_center(rect, false)
	var mirrored_center: Vector2 = PieceArt.shop_banner_center(rect, true)
	assert_almost_eq(normal_center.x, h * 0.82, 0.001, "normal medallion center is 0.82h")
	assert_almost_eq(mirrored_center.x, w - h * 0.82, 0.001, "mirrored medallion center is w - 0.82h")
	assert_almost_eq(mirrored_center.y, normal_center.y, 0.001, "mirror keeps vertical center")
	var ring_outer := float(metrics["ring_outer"])
	var contour := float(metrics["crescent_radius"])
	assert_almost_eq(mirrored_center.x - contour, w - (normal_center.x + contour), 0.001, "contour left edge mirrors right edge")
	assert_almost_eq(mirrored_center.x + contour, w - (normal_center.x - contour), 0.001, "contour right edge mirrors left edge")

	# 月牙路径：镜像后的点集 = 常规点集关于卡片竖轴 x=w/2 的严格反射。
	var normal_paths: Array = PieceArt.shop_crescent_paths(rect, corner_radius, 1.0, false)
	var mirror_paths: Array = PieceArt.shop_crescent_paths(rect, corner_radius, 1.0, true)
	var normal_points := _collect_points(normal_paths)
	var mirror_points := _collect_points(mirror_paths)
	assert_eq(normal_points.size(), mirror_points.size(), "mirrored crescents keep same sample count")
	for p in normal_points:
		var reflected := Vector2(w - (p as Vector2).x, (p as Vector2).y)
		assert_le(
			_min_point_distance(reflected, mirror_points),
			0.01,
			"mirrored crescent has reflected counterpart for normal point"
		)
	for p in mirror_points:
		var reflected := Vector2(w - (p as Vector2).x, (p as Vector2).y)
		assert_le(
			_min_point_distance(reflected, normal_points),
			0.01,
			"normal crescent has reflected counterpart for mirrored point"
		)

	# 间隔环带：镜像多边形顶点同样严格镜像，且仍不进入镜像圆牌/左侧文字列。
	var normal_polys: Array = PieceArt.shop_gap_fill_polygons(rect, false)
	var mirror_polys: Array = PieceArt.shop_gap_fill_polygons(rect, true)
	var normal_poly_pts := _collect_points(normal_polys)
	var mirror_poly_pts := _collect_points(mirror_polys)
	for p in normal_poly_pts:
		var reflected := Vector2(w - (p as Vector2).x, (p as Vector2).y)
		assert_le(_min_point_distance(reflected, mirror_poly_pts), 0.01, "mirrored gap polygon matches reflection")
	var mid_r := (ring_outer + contour) * 0.5
	assert_true(
		_inside_any_polygon(mirrored_center + Vector2(mid_r, 0.0), mirror_polys),
		"mirrored right gap band is filled"
	)
	assert_true(
		_inside_any_polygon(mirrored_center - Vector2(mid_r, 0.0), mirror_polys),
		"mirrored left gap band is filled"
	)
	assert_false(_inside_any_polygon(mirrored_center, mirror_polys), "mirrored gap fill excludes medallion center")
	var mirrored_text_right := w - h * ShopSlot.TEXT_X_RATIO
	var mirrored_text_left := ShopSlot.TEXT_RIGHT_PAD * 1.0
	assert_lt(
		mirrored_center.x - contour,
		w,
		"mirrored left crescent contour stays inside card"
	)
	# 分隔线镜像位置 w - 1.513h：落在左侧文字右缘之外、圆牌轮廓左缘之内。
	var mirrored_divider_x := w - float(metrics["divider_x"])
	assert_almost_eq(
		mirrored_divider_x,
		mirrored_center.x - (contour + h * PieceArt.SHOP_DIVIDER_GAP),
		0.001,
		"mirrored divider is anchored outside the crescent contour on the left"
	)
	assert_gt(mirrored_divider_x, mirrored_text_right, "mirrored divider stays right of text box")
	assert_lt(mirrored_divider_x, mirrored_center.x - contour, "mirrored divider stays left of crescent contour")
	assert_lt(mirrored_text_left, mirrored_text_right, "mirrored text box has positive width")
	for p in mirror_points:
		assert_ge((p as Vector2).x, rect.position.x - 0.05, "mirrored border inside card left edge")
		assert_le((p as Vector2).x, rect.end.x + 0.05, "mirrored border inside card right edge")


func test_mirrored_slot_right_aligns_text_and_moves_price_seal_left() -> void:
	var layouts := [
		# 1600×1000 实际卡宽 330.74×83（ui=1）与 1366×768 封顶卡宽 254.976×63.744（ui=0.768）。
		{"size": Vector2(330.74, 83.0), "ui": 1.0},
		{"size": Vector2(254.976, 63.744), "ui": 0.768},
	]
	for layout in layouts:
		var rect_size: Vector2 = layout["size"]
		var ui: float = layout["ui"]
		var slot = _make_piece_slot(1, true, rect_size, ui)
		assert_true(slot._banner_mirror, "slot 1 has mirror flag")
		assert_true(slot._is_mirrored_layout(), "mirrored slot with piece uses mirrored layout")
		assert_true(slot._art.visible, "mirrored slot shows banner art")
		assert_true(slot._art.banner_mirrored, "mirror flag propagates to PieceView")
		assert_eq(slot._art.scale, Vector2.ONE, "mirror never scales/flips art view")
		assert_eq(slot._art.position, Vector2.ZERO, "art view covers full card")
		assert_eq(slot._art.size, rect_size, "art view size unchanged")

		var h := rect_size.y
		var pad := ShopSlot.TEXT_RIGHT_PAD * ui
		var expected_text_w := rect_size.x - h * ShopSlot.TEXT_X_RATIO - pad
		var expected_text_right := rect_size.x - h * ShopSlot.TEXT_X_RATIO
		assert_eq(slot._name_label.horizontal_alignment, HORIZONTAL_ALIGNMENT_RIGHT, "mirrored name is right aligned")
		assert_eq(slot._sub_label.horizontal_alignment, HORIZONTAL_ALIGNMENT_RIGHT, "mirrored subtitle is right aligned")
		assert_almost_eq(slot._name_label.position.x, pad, 0.01, "mirrored name box starts at left pad")
		assert_almost_eq(slot._name_label.size.x, expected_text_w, 0.01, "mirrored name box keeps same width")
		assert_almost_eq(slot._name_label.position.x + slot._name_label.size.x, expected_text_right, 0.01, "name box right edge is w - 1.63h")
		assert_almost_eq(slot._sub_label.position.x, pad, 0.01, "mirrored subtitle box starts at left pad")
		assert_almost_eq(slot._sub_label.size.x, expected_text_w, 0.01, "mirrored subtitle box keeps same width")

		var seal_size := minf(h * 0.62, ShopSlot.SEAL_MAX_SIZE * ui)
		assert_almost_eq(slot._cost_seal.position.x, ShopSlot.SEAL_RIGHT_MARGIN * ui, 0.01, "mirrored price seal hugs left edge")
		assert_almost_eq(slot._cost_seal.size.x, seal_size, 0.01, "price seal size unchanged")
		assert_almost_eq(slot._cost_seal.position.y, (h - seal_size) * 0.5, 0.01, "price seal vertical center unchanged")
		assert_true(slot._cost_seal.visible, "piece card shows price seal")
		assert_eq(slot._index_label.horizontal_alignment, HORIZONTAL_ALIGNMENT_CENTER, "cost text stays centered in seal")
		assert_true(slot._index_label.position.is_equal_approx(slot._cost_seal.position), "cost text follows mirrored seal")
		assert_true(slot._index_label.size.is_equal_approx(slot._cost_seal.size), "cost text box follows mirrored seal")
		var seal_right: float = slot._cost_seal.position.x + slot._cost_seal.size.x
		assert_le(seal_right, slot._name_label.position.x, "mirrored seal stays left of text box")

		var name_font: Font = slot._name_label.get_theme_font("font")
		var sub_font: Font = slot._sub_label.get_theme_font("font")
		var name_fs: int = int(slot._name_label.get_theme_font_size("font_size"))
		var sub_fs: int = int(slot._sub_label.get_theme_font_size("font_size"))
		var name_w: float = name_font.get_string_size("墨 渊 龙 将", HORIZONTAL_ALIGNMENT_LEFT, -1, name_fs).x
		var sub_w: float = sub_font.get_string_size("稀有度 五 · 1 星", HORIZONTAL_ALIGNMENT_LEFT, -1, sub_fs).x
		assert_le(name_w, slot._name_label.size.x + 0.01, "mirrored name fits its box")
		assert_le(sub_w, slot._sub_label.size.x + 0.01, "mirrored subtitle fits its box")
		assert_ge(slot._cost_seal.position.x, 0.0, "mirrored seal stays inside card left edge")
		var mirrored_center := PieceArt.shop_banner_center(Rect2(Vector2.ZERO, rect_size), true)
		var metrics: Dictionary = PieceArt.shop_banner_metrics(h)
		var contour := float(metrics["crescent_radius"])
		assert_lt(
			expected_text_right,
			mirrored_center.x - contour,
			"mirrored text box stays left of the medallion crescent contour"
		)
		slot.free()


func test_only_indices_1_and_3_use_mirrored_layout_and_chest_cards_stay_normal() -> void:
	var rect_size := Vector2(288.0, CARD_H)
	for i in ShopLayout.SLOT_COUNT:
		var slot = ShopSlot.new()
		slot.setup(i, LobbyTheme.make_font())
		ShopViewBuild.apply_slot_mirror(slot, i)
		slot.set_piece_full("墨 刀 客", "稀有度 一 · 1 星", "3 金", "货", {"id": "dummy", "rarity": 1}, Color("#3f493f"))
		slot.layout_for(rect_size, 1.0)
		var expect_mirror := ShopLayout.is_mirrored_slot(i)
		assert_eq(slot._banner_mirror, expect_mirror, "slot %d mirror flag follows layout rules" % i)
		assert_eq(slot._art.banner_mirrored, expect_mirror, "slot %d art mirror flag follows rules" % i)
		assert_eq(
			slot._name_label.horizontal_alignment,
			HORIZONTAL_ALIGNMENT_RIGHT if expect_mirror else HORIZONTAL_ALIGNMENT_LEFT,
			"slot %d text alignment" % i
		)
		var seal_size := minf(CARD_H * 0.62, ShopSlot.SEAL_MAX_SIZE)
		var expected_seal_x := (
			ShopSlot.SEAL_RIGHT_MARGIN if expect_mirror
			else rect_size.x - seal_size - ShopSlot.SEAL_RIGHT_MARGIN
		)
		assert_almost_eq(slot._cost_seal.position.x, expected_seal_x, 0.01, "slot %d seal side" % i)
		slot.free()

	# 宝箱候选卡复用 ShopSlot 但未调用 apply_slot_mirror：必须保持原向（即使索引为 1）。
	var chest_card = ShopSlot.new()
	chest_card.setup(1, LobbyTheme.make_font())
	chest_card.set_piece_full("墨 刀 客", "稀有度 一 · 1 星", "取", "取", {"id": "dummy", "rarity": 1}, Color("#3f493f"))
	chest_card.layout_for(rect_size, 1.0)
	assert_false(chest_card._banner_mirror, "chest card keeps default non-mirrored banner")
	assert_false(chest_card._art.banner_mirrored, "chest card art is not mirrored")
	assert_eq(chest_card._name_label.horizontal_alignment, HORIZONTAL_ALIGNMENT_LEFT, "chest card text stays left aligned")
	chest_card.free()


func test_mirrored_slot_empty_and_sold_out_restore_normal_layout() -> void:
	var rect_size := Vector2(288.0, CARD_H)
	var ui := 1.0
	var slot = _make_piece_slot(1, true, rect_size, ui)
	assert_eq(slot._name_label.horizontal_alignment, HORIZONTAL_ALIGNMENT_RIGHT, "precondition: mirrored piece layout")
	assert_almost_eq(slot._cost_seal.position.x, ShopSlot.SEAL_RIGHT_MARGIN, 0.01, "precondition: seal on left")

	# 真实主场景 set_slots 不重跑 layout_for：切换为空位/售罄后由 slot 自身恢复原向。
	slot.set_sold_out()
	assert_false(slot._has_piece, "sold out slot has no piece")
	assert_false(slot._is_mirrored_layout(), "sold out slot never mirrors")
	assert_false(slot._art.visible, "sold out slot hides banner")
	assert_false(slot._art.banner_mirrored, "sold out slot resets art mirror flag")
	assert_true(slot._disc.visible, "sold out slot shows empty disc")
	assert_false(slot._cost_seal.visible, "sold out slot hides price seal")
	assert_eq(slot._name_label.horizontal_alignment, HORIZONTAL_ALIGNMENT_LEFT, "sold out name restores left alignment")
	assert_eq(slot._sub_label.horizontal_alignment, HORIZONTAL_ALIGNMENT_LEFT, "sold out subtitle restores left alignment")
	assert_eq(slot._index_label.horizontal_alignment, HORIZONTAL_ALIGNMENT_RIGHT, "sold out index label restores right alignment")
	assert_almost_eq(slot._index_label.position.x, rect_size.x - 48.0 * ui, 0.01, "sold out index label restores old position")
	var seal_size := minf(CARD_H * 0.62, ShopSlot.SEAL_MAX_SIZE * ui)
	assert_almost_eq(
		slot._cost_seal.position.x,
		rect_size.x - seal_size - ShopSlot.SEAL_RIGHT_MARGIN * ui,
		0.01,
		"sold out resets hidden seal to original right side"
	)
	assert_almost_eq(slot._name_label.position.x, slot._disc.position.x + slot._disc.size.x + 10.0 * ui, 0.01, "sold out text restores empty position")

	slot.layout_for(rect_size, ui)
	assert_eq(slot._name_label.horizontal_alignment, HORIZONTAL_ALIGNMENT_LEFT, "explicit relayout keeps sold out left aligned")
	assert_almost_eq(slot._index_label.position.x, rect_size.x - 48.0 * ui, 0.01, "explicit relayout keeps sold out old index position")

	# 再次放入棋子：镜像布局自动恢复。
	slot.set_piece_full("墨 渊 龙 将", "稀有度 五 · 1 星", "3 金", "货", {"id": "dummy", "rarity": 5}, Color("#3f493f"))
	assert_true(slot._is_mirrored_layout(), "piece refill restores mirrored layout")
	assert_true(slot._art.banner_mirrored, "piece refill restores art mirror flag")
	assert_eq(slot._name_label.horizontal_alignment, HORIZONTAL_ALIGNMENT_RIGHT, "piece refill restores right alignment")
	assert_almost_eq(slot._cost_seal.position.x, ShopSlot.SEAL_RIGHT_MARGIN * ui, 0.01, "piece refill restores left seal")
	slot.free()


func test_mirrored_shop_bg_slot_keeps_opaque_panel_gap() -> void:
	var file := FileAccess.open("res://data/pieces/zoo/monkey_king.json", FileAccess.READ)
	assert_true(file != null, "monkey_king data readable")
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	assert_eq(typeof(parsed), TYPE_DICTIONARY, "monkey data is object")
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var monkey: Dictionary = parsed
	assert_true(PieceArtAssets.shop_bg_path(monkey) != "", "monkey has a shop_bg image")
	var rect := Rect2(Vector2.ZERO, Vector2(288.0, CARD_H))
	var slot = _make_piece_slot(1, true, rect.size, 1.0, monkey, "猴 哥", "稀有度 一 · 1 星")
	assert_true(slot._art.banner_mirrored, "monkey mirrored slot uses mirrored banner")
	assert_eq(slot._art.scale, Vector2.ONE, "shop_bg art view is never flipped by scale")
	assert_almost_eq(slot._art.rotation, 0.0, 0.0001, "shop_bg art view is never rotated")
	var fill: Color = PieceArt.shop_gap_fill_color()
	assert_true(fill.is_equal_approx(ShopStyle.PANEL_BG), "gap fill still uses ShopStyle.PANEL_BG")
	assert_ge(fill.a, 0.999, "opaque gap fill hides shop_bg inside mirrored gap band")
	var polys: Array = PieceArt.shop_gap_fill_polygons(rect, true)
	var center: Vector2 = PieceArt.shop_banner_center(rect, true)
	var metrics: Dictionary = PieceArt.shop_banner_metrics(CARD_H)
	var mid_r := (float(metrics["ring_outer"]) + float(metrics["crescent_radius"])) * 0.5
	assert_true(_inside_any_polygon(center + Vector2(mid_r, 0.0), polys), "mirrored right gap band filled over bg")
	assert_true(_inside_any_polygon(center - Vector2(mid_r, 0.0), polys), "mirrored left gap band filled over bg")
	slot.free()


func test_wide_expanded_cards_keep_medallion_geometry_and_give_width_to_text() -> void:
	var cases := [
		{"screen": Vector2(1600, 1000), "left_x": 1039.26},
		{"screen": Vector2(1366, 768), "left_x": 809.13},
		{"screen": Vector2(1920, 1080), "left_x": 1137.76},
		{"screen": Vector2(2560, 1440), "left_x": 1516.32},
	]
	for cfg in cases:
		var screen: Vector2 = cfg["screen"]
		var ui: float = ShopLayout.ui_for(screen)
		var layout_metrics: Dictionary = ShopLayout.metrics_for(screen, float(cfg["left_x"]))
		var panel: Rect2 = layout_metrics["panel"]
		assert_le(panel.size.x, ShopLayout.PANEL_MAX_WIDTH * ui + 0.01, "panel stays within max width at %s" % str(screen))
		# 面板左右内边距 16ui，货位卡片随面板加宽（封顶后约 4h），卡高仍 83ui。
		var card_size := Vector2(panel.size.x - 32.0 * ui, ShopLayout.SLOT_HEIGHT * ui)
		assert_gt(card_size.x, 288.0 * ui + 1.0, "card widens beyond 288ui at %s" % str(screen))
		var card_ratio := card_size.x / card_size.y
		assert_ge(card_ratio, 3.8, "capped card width/height ratio stays around 4h at %s" % str(screen))
		assert_le(card_ratio, 4.2, "capped card width/height ratio not too wide at %s" % str(screen))
		var w := card_size.x
		var h := card_size.y
		var metrics: Dictionary = PieceArt.shop_banner_metrics(h)
		var normal_center: Vector2 = metrics["center"]
		var ring_outer := float(metrics["ring_outer"])
		var contour := float(metrics["crescent_radius"])
		# 相邻行（第 1/3/5 与第 2/4 格）圆牌左右错开：水平中心距 = w - 2×0.82h > 圆牌外径。
		var alt_horizontal_dist := (w - normal_center.x) - normal_center.x
		assert_gt(alt_horizontal_dist, ring_outer * 2.0, "alternating-row medallions stay horizontally separated at %s" % str(screen))
		# 圆牌尺寸/描金环/月牙间隔只随卡高变化，卡宽不拉伸圆牌。
		assert_almost_eq(float(metrics["radius"]), h * 0.62, 0.001, "medallion radius still 0.62h at %s" % str(screen))
		assert_almost_eq(ring_outer - h * 0.5, h * 0.128, 0.001, "medallion overhang is 0.128h at %s" % str(screen))
		assert_almost_eq(ring_outer / h, 0.628, 0.001, "ring outer edge is 0.628h at %s" % str(screen))
		assert_almost_eq(contour - ring_outer, h * PieceArt.SHOP_CRESCENT_GAP, 0.001, "crescent gap unchanged at %s" % str(screen))

		for mirrored in [false, true]:
			var slot = _make_piece_slot(1 if mirrored else 0, mirrored, card_size, ui)
			assert_eq(slot._art.position, Vector2.ZERO, "banner art covers widened card")
			assert_eq(slot._art.size, card_size, "banner art stretches to widened card")
			var center := PieceArt.shop_banner_center(Rect2(Vector2.ZERO, card_size), mirrored)
			var expected_center_x := w - normal_center.x if mirrored else normal_center.x
			assert_almost_eq(center.x, expected_center_x, 0.01, "medallion stays beside its card edge at %s mirror=%s" % [str(screen), str(mirrored)])

			# 分隔线/月牙仍贴在圆牌轮廓外侧，不会因为加宽飘到卡片中间。
			var divider_x := float(metrics["divider_x"])
			if mirrored:
				divider_x = w - divider_x
				assert_gt(divider_x, w * 0.5, "mirrored divider stays with right medallion at %s" % str(screen))
			else:
				assert_lt(divider_x, w * 0.5, "divider stays with left medallion at %s" % str(screen))
			assert_almost_eq(
				absf(divider_x - center.x),
				contour + h * PieceArt.SHOP_DIVIDER_GAP,
				0.01,
				"divider stays derived from medallion contour at %s mirror=%s" % [str(screen), str(mirrored)]
			)

			# 多出来的宽度全部给文字列：左右边距常量保持不变，文字盒宽 = 卡片宽 - 圆牌起点 - 右边距。
			var pad := ShopSlot.TEXT_RIGHT_PAD * ui
			var text_x := h * ShopSlot.TEXT_X_RATIO
			var expected_text_w := w - text_x - pad
			var old_text_w := 288.0 * ui - text_x - pad
			assert_gt(expected_text_w, old_text_w + 1.0, "text box gains the extra card width at %s" % str(screen))
			assert_almost_eq(slot._name_label.size.x, expected_text_w, 0.01, "name box width grows with card")
			assert_almost_eq(slot._sub_label.size.x, expected_text_w, 0.01, "subtitle box width grows with card")
			if mirrored:
				assert_almost_eq(slot._name_label.position.x, pad, 0.01, "mirrored text box stays at left pad")
				assert_almost_eq(slot._sub_label.position.x, pad, 0.01, "mirrored subtitle box stays at left pad")
				assert_eq(slot._name_label.horizontal_alignment, HORIZONTAL_ALIGNMENT_RIGHT, "mirrored name still right aligned")
				assert_almost_eq(slot._name_label.position.x + slot._name_label.size.x, w - text_x, 0.01, "mirrored text box still ends at w - 1.63h")
				assert_lt(slot._name_label.position.x + slot._name_label.size.x, center.x - contour, "mirrored text box stays clear of right crescent contour")
			else:
				assert_almost_eq(slot._name_label.position.x, text_x, 0.01, "normal text box stays at 1.63h")
				assert_almost_eq(slot._sub_label.position.x, text_x, 0.01, "normal subtitle box stays at 1.63h")
				assert_eq(slot._name_label.horizontal_alignment, HORIZONTAL_ALIGNMENT_LEFT, "normal name still left aligned")
				assert_almost_eq(slot._name_label.position.x + slot._name_label.size.x, w - pad, 0.01, "normal text box ends at right pad")

			var name_font: Font = slot._name_label.get_theme_font("font")
			var sub_font: Font = slot._sub_label.get_theme_font("font")
			var name_fs: int = int(slot._name_label.get_theme_font_size("font_size"))
			var sub_fs: int = int(slot._sub_label.get_theme_font_size("font_size"))
			var name_w: float = name_font.get_string_size("墨 渊 龙 将", HORIZONTAL_ALIGNMENT_LEFT, -1, name_fs).x
			var sub_w: float = sub_font.get_string_size("稀有度 五 · 1 星", HORIZONTAL_ALIGNMENT_LEFT, -1, sub_fs).x
			assert_le(name_w, slot._name_label.size.x + 0.01, "name fits widened text box at %s mirror=%s" % [str(screen), str(mirrored)])
			assert_le(sub_w, slot._sub_label.size.x + 0.01, "subtitle fits widened text box at %s mirror=%s" % [str(screen), str(mirrored)])

			# 价格牌维持原尺寸上限与贴边距（常规贴右 3ui、镜像贴左 3ui），不压文字盒。
			var seal_size := minf(h * 0.62, ShopSlot.SEAL_MAX_SIZE * ui)
			var expected_seal_x := (
				ShopSlot.SEAL_RIGHT_MARGIN * ui if mirrored
				else w - seal_size - ShopSlot.SEAL_RIGHT_MARGIN * ui
			)
			assert_almost_eq(slot._cost_seal.position.x, expected_seal_x, 0.01, "price seal hugs its edge after widening")
			assert_almost_eq(slot._cost_seal.size.x, seal_size, 0.01, "price seal size unchanged after widening")
			var seal_left: float = slot._cost_seal.position.x
			var seal_right: float = seal_left + slot._cost_seal.size.x
			var text_left: float = slot._name_label.position.x
			var text_right: float = text_left + slot._name_label.size.x
			if mirrored:
				assert_le(seal_right, text_left + 0.01, "widened mirrored text box stays clear of price seal")
			else:
				assert_le(text_right, seal_left + 0.01, "widened normal text box stays clear of price seal")

			# 环带填充仍围绕圆牌且不越出新卡边；月牙边框延伸到新卡右缘/左缘。
			var rect := Rect2(Vector2.ZERO, card_size)
			var polys: Array = PieceArt.shop_gap_fill_polygons(rect, mirrored)
			var band_r := (ring_outer + contour) * 0.5
			assert_true(_inside_any_polygon(center + Vector2(band_r, 0.0), polys), "right ring band filled on wide card")
			assert_true(_inside_any_polygon(center - Vector2(band_r, 0.0), polys), "left ring band filled on wide card")
			assert_false(_inside_any_polygon(center, polys), "wide card gap fill excludes medallion center")
			for poly in polys:
				var poly_points: PackedVector2Array = poly
				for raw in poly_points:
					var p: Vector2 = raw
					assert_ge(p.x, -0.05, "wide gap polygon stays inside left edge")
					assert_le(p.x, w + 0.05, "wide gap polygon stays inside right edge")
			var paths: Array = PieceArt.shop_crescent_paths(rect, maxi(2, int(h * 0.16)), 1.0, mirrored)
			for path in paths:
				var path_points: PackedVector2Array = path
				for raw in path_points:
					var p: Vector2 = raw
					assert_ge(p.x, -0.05, "wide crescent stays inside left edge")
					assert_le(p.x, w + 0.05, "wide crescent stays inside right edge")
			if mirrored:
				var long_left_min_x := INF
				var left_path: PackedVector2Array = paths[0]
				for raw in left_path:
					long_left_min_x = minf(long_left_min_x, (raw as Vector2).x)
				assert_lt(long_left_min_x, 2.0, "mirrored long left crescent reaches the widened card left border")
			else:
				var long_right_max_x := -INF
				var right_path: PackedVector2Array = paths[1]
				for raw in right_path:
					long_right_max_x = maxf(long_right_max_x, (raw as Vector2).x)
				assert_gt(long_right_max_x, w - 2.0, "normal long right crescent reaches the widened card right border")
			slot.free()


func test_wide_empty_sold_out_chest_and_hit_regions_follow_new_card_width() -> void:
	var ui := 1.0
	var card_size := Vector2(330.74, CARD_H)
	var w := card_size.x
	# 宝箱候选卡/空位复用 ShopSlot 且不镜像，必须随新卡宽自适应点击区。
	var chest_card = ShopSlot.new()
	chest_card.setup(1, LobbyTheme.make_font())
	chest_card.set_piece_full("墨 刀 客", "稀有度 一 · 1 星", "取", "取", {"id": "dummy", "rarity": 1}, Color("#3f493f"))
	chest_card.layout_for(card_size, ui)
	assert_false(chest_card._banner_mirror, "chest card stays non-mirrored on widened card")
	assert_eq(chest_card._name_label.horizontal_alignment, HORIZONTAL_ALIGNMENT_LEFT, "chest card text stays left aligned")
	assert_eq(chest_card._hit.position, Vector2.ZERO, "hit region starts at card origin")
	assert_eq(chest_card._hit.size, card_size, "hit region covers widened card")
	assert_eq(chest_card._hover.size, card_size, "hover glow covers widened card")
	assert_eq(chest_card._art.size, card_size, "chest card art covers widened card")
	var chest_seal_size := minf(CARD_H * 0.62, ShopSlot.SEAL_MAX_SIZE * ui)
	assert_almost_eq(chest_card._cost_seal.position.x, w - chest_seal_size - ShopSlot.SEAL_RIGHT_MARGIN, 0.01, "chest card seal stays at widened right edge")

	# 售罄/空位同卡宽：空位圆牌贴左，文字列按新宽度展开，索引数字恢复右侧。
	chest_card.set_sold_out()
	assert_true(chest_card._disc.visible, "sold out keeps empty disc")
	assert_false(chest_card._cost_seal.visible, "sold out hides price seal")
	assert_eq(chest_card._disc.position.x, 8.0 * ui, "empty disc still hugs left padding")
	var expected_empty_x: float = chest_card._disc.position.x + chest_card._disc.size.x + 10.0 * ui
	assert_almost_eq(chest_card._name_label.position.x, expected_empty_x, 0.01, "sold out text starts after disc on wide card")
	assert_almost_eq(
		chest_card._name_label.position.x + chest_card._name_label.size.x,
		w - ShopSlot.TEXT_RIGHT_PAD * ui,
		0.01,
		"sold out text box ends at widened right pad"
	)
	assert_almost_eq(chest_card._index_label.position.x, w - 48.0 * ui, 0.01, "sold out index stays at right edge of widened card")
	assert_eq(chest_card._hit.size, card_size, "sold out hit region still covers widened card")
	chest_card.free()


func _make_piece_slot(
	index: int,
	mirrored: bool,
	rect_size: Vector2,
	ui: float,
	piece: Dictionary = {},
	display_name := "墨 渊 龙 将",
	subtitle := "稀有度 五 · 1 星"
):
	var slot = ShopSlot.new()
	slot.setup(index, LobbyTheme.make_font())
	slot.set_banner_mirror(mirrored)
	var p: Dictionary = piece if not piece.is_empty() else {"id": "dummy", "rarity": 5}
	slot.set_piece_full(display_name, subtitle, "3 金", "货", p, Color("#3f493f"))
	slot.layout_for(rect_size, ui)
	return slot


func _collect_points(paths: Array) -> Array:
	var out: Array = []
	for raw in paths:
		var packed: PackedVector2Array = raw
		for p in packed:
			out.append(p)
	return out


func _min_point_distance(point: Vector2, points: Array) -> float:
	var best := INF
	for raw in points:
		var d := point.distance_to(raw as Vector2)
		if d < best:
			best = d
	return best
