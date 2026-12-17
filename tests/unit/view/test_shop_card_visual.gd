extends TestCase

## 商店宽卡可读性：圆牌放大 20% 且描金环收细，金线锚点从圆牌派生；货位文字放大加粗。
## 纯表现层/几何测试，不涉及规则，也不依赖场景树。

const PieceArt := preload("res://scripts/art/piece_art.gd")
const PieceArtAssets := preload("res://scripts/art/piece_art_assets.gd")
const ShopSlot := preload("res://scripts/shop/shop_slot_view.gd")
const ShopStyle := preload("res://scripts/shop/shop_style.gd")
const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")

const CARD_H := 83.0


func test_medallion_is_twenty_percent_wider_and_ring_is_thinner() -> void:
	var metrics: Dictionary = PieceArt.shop_banner_metrics(CARD_H)
	var radius := float(metrics["radius"])
	assert_almost_eq(
		radius,
		CARD_H * 0.34 * 1.2 * 1.2,
		0.001,
		"medallion diameter grows another 20 percent from the 0.408h radius"
	)
	assert_gt(PieceArt.SHOP_HEAD_FILL, 0.86, "head art covers more of the ring")
	assert_lt(PieceArt.SHOP_RING_WIDTH, 0.024, "outer gold stroke is thinner again to fit enlarged medallion")
	assert_lt(PieceArt.SHOP_RING_INNER_WIDTH, 0.016, "inner highlight is thinner")

	var head_radius := radius * PieceArt.SHOP_HEAD_FILL
	var new_thickness := float(metrics["ring_outer"]) - head_radius
	var old_thickness := CARD_H * 0.34 + CARD_H * 0.045 * 0.5 - CARD_H * 0.34 * 0.86
	assert_lt(new_thickness, old_thickness, "visible ring band is thinner than before")
	assert_gt(new_thickness, 0.0, "ring band stays positive")

	# 放大后圆环外缘（含描金环）与光晕都不能溢出卡片上下边。
	var center: Vector2 = metrics["center"]
	var ring_outer := float(metrics["ring_outer"])
	assert_ge(center.y - ring_outer, 0.0, "ring stays inside the card top")
	assert_le(center.y + ring_outer, CARD_H, "ring stays inside the card bottom")
	assert_le(float(metrics["halo_radius"]), ring_outer, "halo never spills past the ring outer edge")
	assert_gt(center.x, CARD_H * 0.64, "medallion center keeps shifting right on 2026-12-17")
	assert_gt(center.x - ring_outer, CARD_H * 0.10, "left edge keeps breathing room inside card")
	assert_almost_eq(
		PieceArt.SHOP_TEXT_X,
		ShopSlot.TEXT_X_RATIO,
		0.0001,
		"banner text column ratio stays in sync with shop slot layout"
	)
	assert_gt(PieceArt.SHOP_TEXT_X, 1.34, "text column shifts right together with the medallion")
	assert_almost_eq(
		PieceArt.SHOP_CRESCENT_GAP,
		0.06,
		0.0001,
		"crescent gap is enlarged from 0.024h into the 0.05-0.08h range"
	)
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
	assert_ge(contour - ring_outer, CARD_H * 0.05, "gap between ring and crescent is visibly enlarged")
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
	assert_true(
		_inside_any_polygon(Vector2(center.x + CARD_H * 0.2, CARD_H * 0.02), polygons),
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
	assert_gt(text_x - (center.x + contour), CARD_H * 0.15, "right crescent keeps breathing room before text")
	assert_ge(center.y - ring_outer, 0.0, "ring stays inside the card top")
	assert_le(center.y + ring_outer, CARD_H, "ring stays inside the card bottom")
	assert_lt(center.x - ring_outer, divider_x, "ring stays left of the divider")
	# 间隔区留白：光晕、5 星朱砂弧都不进入 [ring_outer, contour] 的环形带。
	assert_le(float(metrics["halo_radius"]), ring_outer, "halo stays inside ring outer edge")
	var arc_outer := float(metrics["arc_radius"]) + float(metrics["arc_width"]) * 0.5
	assert_lt(arc_outer, radius - ring_w * 0.5, "5-star seal arc sits inside the ring, never in the gap")
	assert_lt(arc_outer, ring_outer, "5-star seal arc outer edge stays well inside ring outer edge")
	assert_le(
		float(metrics["arc_radius"]) + float(metrics["arc_width"]) * 0.5,
		CARD_H * 0.5,
		"5-star seal arc fits inside the card height"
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
		{"size": Vector2(288.0, CARD_H), "ui": 1.0},
		{"size": Vector2(221.2, 63.75), "ui": 0.768},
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
