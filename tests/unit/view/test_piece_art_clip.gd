extends TestCase

## 中央插画裁剪几何：超出令牌内框的部分被圆角矩形裁掉，框内纹理 UV 保持一一对应。
const Clip := preload("res://scripts/art/piece_art_clip.gd")


func _bounds(points: PackedVector2Array) -> Rect2:
	var min_p := points[0]
	var max_p := points[0]
	for p in points:
		min_p = Vector2(minf(min_p.x, p.x), minf(min_p.y, p.y))
		max_p = Vector2(maxf(max_p.x, p.x), maxf(max_p.y, p.y))
	return Rect2(min_p, max_p - min_p)


func test_rounded_rect_points_stay_inside_rect() -> void:
	var rect := Rect2(10, 20, 100, 100)
	var pts := Clip.rounded_rect_points(rect, 14.0, 6)
	assert_eq(pts.size(), 28, "4 corners x (segments + 1)")
	for p in pts:
		assert_true(rect.grow(0.001).has_point(p), "rounded rect vertex stays inside rect")


func test_oversized_image_is_clipped_to_inner_frame() -> void:
	var clip_rect := Rect2(65, 65, 870, 870)
	var clip_radius := 100.0
	# TOKEN_ART_RATIO = 1.7：图片 1700 宽，远超 870 内框
	var image_rect := Rect2(150 - 850, 150 - 850, 1700, 1700)
	var result := Clip.clip_texture_rect(image_rect, clip_rect, clip_radius, 6)
	var points: PackedVector2Array = result["points"]
	var uvs: PackedVector2Array = result["uvs"]
	assert_ge(points.size(), 4, "clipped polygon is non-empty")
	assert_eq(points.size(), uvs.size(), "uvs match vertices")
	var b := _bounds(points)
	assert_true(clip_rect.grow(0.01).encloses(b), "clipped polygon stays within inner frame")
	assert_almost_eq(b.position.x, clip_rect.position.x, 0.5, "covers frame left edge")
	assert_almost_eq(b.position.y, clip_rect.position.y, 0.5, "covers frame top edge")
	assert_almost_eq(b.end.x, clip_rect.end.x, 0.5, "covers frame right edge")
	assert_almost_eq(b.end.y, clip_rect.end.y, 0.5, "covers frame bottom edge")
	for uv in uvs:
		assert_true(uv.x >= -0.001 and uv.x <= 1.001, "u inside texture")
		assert_true(uv.y >= -0.001 and uv.y <= 1.001, "v inside texture")


func test_corner_pixels_outside_rounded_corner_are_removed() -> void:
	var clip_rect := Rect2(0, 0, 100, 100)
	var image_rect := Rect2(-50, -50, 200, 200)
	var result := Clip.clip_texture_rect(image_rect, clip_rect, 20.0, 8)
	var points: PackedVector2Array = result["points"]
	# 圆角处不能出现矩形的直角顶点
	for p in points:
		assert_false(p.is_equal_approx(Vector2(0, 0)), "top-left square corner clipped")
		assert_false(p.is_equal_approx(Vector2(100, 0)), "top-right square corner clipped")
		assert_false(p.is_equal_approx(Vector2(100, 100)), "bottom-right square corner clipped")
		assert_false(p.is_equal_approx(Vector2(0, 100)), "bottom-left square corner clipped")


func test_image_inside_frame_keeps_its_full_rect() -> void:
	var clip_rect := Rect2(65, 65, 870, 870)
	var image_rect := Rect2(300, 310, 400, 400)
	var result := Clip.clip_texture_rect(image_rect, clip_rect, 100.0, 6)
	var b := _bounds(result["points"])
	assert_almost_eq(b.position.x, image_rect.position.x, 0.01, "uncut left")
	assert_almost_eq(b.position.y, image_rect.position.y, 0.01, "uncut top")
	assert_almost_eq(b.end.x, image_rect.end.x, 0.01, "uncut right")
	assert_almost_eq(b.end.y, image_rect.end.y, 0.01, "uncut bottom")
	assert_eq((result["points"] as PackedVector2Array).size(), 4, "no extra vertices when unclipped")


func test_fully_outside_image_returns_empty() -> void:
	var clip_rect := Rect2(0, 0, 50, 50)
	var image_rect := Rect2(100, 100, 40, 40)
	var result := Clip.clip_texture_rect(image_rect, clip_rect, 8.0, 6)
	assert_eq((result["points"] as PackedVector2Array).size(), 0, "disjoint image draws nothing")
	assert_eq((result["uvs"] as PackedVector2Array).size(), 0, "no uvs for disjoint image")


func test_uv_mapping_tracks_zoom_center() -> void:
	# 图片中心与裁剪框中心重合：裁剪框中心像素应映射到纹理 (0.5, 0.5)
	var image_rect := Rect2(-200, -200, 800, 800)
	var center_px := Vector2(200, 200)
	var uv := (center_px - image_rect.position) / image_rect.size
	assert_almost_eq(uv.x, 0.5, 0.0001, "center u")
	assert_almost_eq(uv.y, 0.5, 0.0001, "center v")
