extends TestCase

## 隐身烟雾：烟带参数范围、锥形衰减与贝塞尔端点。只测纯几何，不加载场景。

const PieceArt := preload("res://scripts/art/piece_art.gd")


func test_stealth_wisps_stay_inside_the_token() -> void:
	for spec in PieceArt.STEALTH_WISPS:
		var width := float(spec["width"])
		assert_le(width, 0.09, "wisp head stays thin")
		for key in ["p0", "c1", "c2", "p3"]:
			var point: Vector2 = spec[key]
			assert_le(absf(point.x) + width, 0.42, "%s x stays inside" % key)
			assert_le(absf(point.y) + width, 0.42, "%s y stays inside" % key)


func test_stealth_clouds_stay_inside_the_token() -> void:
	assert_eq(PieceArt.STEALTH_CLOUD_COUNT, 8, "fine cloud layer keeps 8 clusters")
	for i in range(PieceArt.STEALTH_CLOUD_COUNT):
		var spec := PieceArt.stealth_cloud_at(i)
		var radius := float(spec["radius"])
		var offset: Vector2 = spec["offset"]
		assert_le(absf(offset.x) + radius, 0.44, "cloud %d x stays inside" % i)
		assert_le(absf(offset.y) + radius, 0.44, "cloud %d y stays inside" % i)
		assert_gt(float(spec["alpha"]), 0.0, "cloud %d is visible" % i)


func test_stealth_rim_clouds_stay_inside_the_token() -> void:
	for group in [
		PieceArt.STEALTH_CORNER_CLOUDS,
		PieceArt.STEALTH_EDGE_CLOUDS,
		PieceArt.STEALTH_MIDPOINT_CLOUDS,
	]:
		for spec in group:
			var offset: Vector2 = spec["offset"]
			var radius := float(spec["radius"])
			assert_le(absf(offset.x) + radius, 0.44, "rim cloud x stays inside")
			assert_le(absf(offset.y) + radius, 0.44, "rim cloud y stays inside")


func test_stealth_smoke_contrasts_with_face() -> void:
	for face in [Color("#1e231e"), Color("#344a3d"), Color("#54421e"), Color("#d8cfae")]:
		var smoke := PieceArt.stealth_smoke_color(face)
		assert_gt(
			absf(smoke.get_luminance() - face.get_luminance()),
			0.15,
			"smoke contrasts with face %s" % face
		)


func test_stealth_wisp_width_taper_is_monotonic() -> void:
	var previous := PieceArt.stealth_wisp_width(0.08, 0.0)
	assert_almost_eq(previous, 0.08, 0.0001, "head keeps the full width")
	for i in range(1, 11):
		var t := float(i) / 10.0
		var current := PieceArt.stealth_wisp_width(0.08, t)
		assert_le(current, previous + 0.0001, "width never grows at t=%f" % t)
		previous = current
	assert_almost_eq(PieceArt.stealth_wisp_width(0.08, 1.0), 0.0, 0.0001, "tail collapses")


func test_stealth_wisp_alpha_fades_to_zero() -> void:
	assert_almost_eq(PieceArt.stealth_wisp_alpha(0.2, 0.0), 0.2, 0.0001, "head alpha")
	assert_almost_eq(PieceArt.stealth_wisp_alpha(0.2, 1.0), 0.0, 0.0001, "tail fades out")


func test_stealth_curve_hits_both_endpoints() -> void:
	var p0 := Vector2(-0.30, 0.30)
	var c1 := Vector2(-0.12, 0.16)
	var c2 := Vector2(0.08, 0.10)
	var p3 := Vector2(0.30, -0.22)
	assert_eq(PieceArt.stealth_curve_point(p0, c1, c2, p3, 0.0), p0, "starts at the head")
	assert_eq(PieceArt.stealth_curve_point(p0, c1, c2, p3, 1.0), p3, "ends at the tail")
	assert_eq(
		PieceArt.stealth_curve_point(p0, c1, c2, p3, 0.5),
		PieceArt.stealth_curve_point(p0, c1, c2, p3, 0.5),
		"same input draws the same curve"
	)
