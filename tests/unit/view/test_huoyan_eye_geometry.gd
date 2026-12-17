extends TestCase

## 火眼金睛双眼位置：从猴哥 token.png 自动识别双眼并换算为令牌视图偏移；
## 只测纯视图几何，不涉及规则或联机。

const Geometry := preload("res://scripts/board/huoyan_eye_geometry.gd")
const PieceArtAssets := preload("res://scripts/art/piece_art_assets.gd")
const PieceArt := preload("res://scripts/art/piece_art.gd")
const MONKEY_TOKEN := "res://assets/art/pieces/zoo/monkey_king/token.png"


func _monkey_piece() -> Dictionary:
	return {"id": "monkey_king", "faction": "zoo", "visual": {"token": MONKEY_TOKEN}}


func test_detects_two_eyes_from_monkey_token_image() -> void:
	Geometry.clear_cache()
	var texture := PieceArtAssets.texture_for_path(MONKEY_TOKEN)
	assert_true(texture != null, "monkey token texture loads")
	if texture == null:
		return
	var uv: Dictionary = Geometry.eye_uv(texture)
	var left: Vector2 = uv["left"]
	var right: Vector2 = uv["right"]
	assert_true(left.x < right.x, "left eye sits left of right eye")
	assert_true(left.x > 0.42 and left.x < 0.54, "left eye inside face ROI: %f" % left.x)
	assert_true(right.x > 0.51 and right.x < 0.62, "right eye inside face ROI: %f" % right.x)
	assert_true(left.y > 0.38 and left.y < 0.48, "left eye below brow / above mouth")
	assert_true(right.y > 0.38 and right.y < 0.48, "right eye below brow / above mouth")
	assert_true(absf(left.y - right.y) < 0.02, "both eyes roughly level")
	var gap := right.x - left.x
	assert_true(gap > 0.035 and gap < 0.09, "eye separation plausible: %f" % gap)
	assert_true(_patch_luminance(texture, left) < 0.45, "left eye lands on dark iris/pupil")
	assert_true(_patch_luminance(texture, right) < 0.45, "right eye lands on dark iris/pupil")


func test_view_offsets_follow_external_token_art_placement() -> void:
	var uv := {
		"left": Vector2(0.497, 0.435),
		"right": Vector2(0.556, 0.436),
	}
	var offsets: Dictionary = Geometry.view_offsets_from_uv(uv)
	var ratio: float = PieceArt.TOKEN_ART_RATIO
	var shift: float = PieceArt.TOKEN_ART_Y_SHIFT
	assert_almost_eq(offsets["left"].x, (0.497 - 0.5) * ratio, 0.0001)
	assert_almost_eq(offsets["right"].x, (0.556 - 0.5) * ratio, 0.0001)
	assert_almost_eq(offsets["left"].y, shift + (0.435 - 0.5) * ratio, 0.0001)
	# 外部插画整体放大 1.7 倍并略上移：脸在画面中偏下，双眼相对视图中心明显偏下。
	assert_lt(offsets["left"].y, -0.10, "eyes sit below view center")
	assert_gt(offsets["right"].x, 0.05, "right eye offset keeps face asymmetry")


func test_missing_texture_falls_back_to_measured_monkey_eyes() -> void:
	Geometry.clear_cache()
	var uv: Dictionary = Geometry.eye_uv(null)
	assert_eq(uv, Geometry.FALLBACK_UV, "missing texture uses fallback")
	var offsets: Dictionary = Geometry.view_offsets({})
	assert_almost_eq(offsets["left"].x, -0.0019, 0.001)
	assert_almost_eq(offsets["left"].y, -0.1270, 0.001)
	assert_almost_eq(offsets["right"].x, 0.0911, 0.001)
	assert_almost_eq(offsets["right"].y, -0.1281, 0.001)


func test_piece_lookup_uses_monkey_token_and_cache() -> void:
	Geometry.clear_cache()
	var offsets: Dictionary = Geometry.view_offsets(_monkey_piece())
	var first_left: Vector2 = offsets["left"]
	assert_true(first_left.y < -0.10, "real monkey token offsets are detected, not fallback")
	var cached: Dictionary = Geometry.view_offsets(_monkey_piece())
	assert_eq(cached, offsets, "second lookup returns identical cached offsets")


func _patch_luminance(texture: Texture2D, uv: Vector2) -> float:
	var img := texture.get_image()
	if img == null or img.is_empty():
		return 1.0
	if img.is_compressed():
		img.decompress()
	var cx := clampi(int(uv.x * img.get_width()), 0, img.get_width() - 1)
	var cy := clampi(int(uv.y * img.get_height()), 0, img.get_height() - 1)
	var total := 0.0
	var count := 0
	for y in range(cy - 2, cy + 3):
		for x in range(cx - 2, cx + 3):
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
				continue
			var c := img.get_pixel(x, y)
			total += c.r * 0.3 + c.g * 0.6 + c.b * 0.1
			count += 1
	return total / maxf(1.0, float(count))
