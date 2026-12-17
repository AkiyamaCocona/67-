extends TestCase

## 地面宝器令牌外部图片（纯表现层）：路径约定、缺图回退矢量、cover 几何与圆角裁剪。
## 不涉及规则；联机不需要新命令或快照字段（客机按公开 treasure_id 本地加载同一资源）。

const View := preload("res://scripts/board/ground_treasure_view.gd")
const Assets := preload("res://scripts/art/treasure_art_assets.gd")
const Clip := preload("res://scripts/art/piece_art_clip.gd")


func test_ground_path_convention() -> void:
	assert_eq(
		Assets.ground_path("dinghai_shenzhen"),
		"res://assets/art/treasures/dinghai_shenzhen/ground.png",
		"convention path"
	)
	assert_eq(Assets.ground_path("  "), "", "blank id has no path")


func test_missing_image_falls_back_to_vector() -> void:
	Assets.clear_cache()
	assert_eq(Assets.ground_texture("no_such_treasure_xyz"), null, "missing file -> null")
	var view = View.new()
	view.size = Vector2(200, 200)
	view.set_content("no_such_treasure_xyz", [])
	assert_false(view.uses_texture(), "missing image -> vector fallback")
	assert_gt(view.staff_tip_half_width(), view.staff_base_half_width(), "vector metrics still available")
	view.free()


func test_texture_cover_crops_to_square_token() -> void:
	var view = View.new()
	view.size = Vector2(200, 200)
	view.set_content("dinghai_shenzhen", [])
	view._art_texture = ImageTexture.create_from_image(Image.create(3, 4, false, Image.FORMAT_RGBA8))
	view._art_resolved = true
	assert_true(view.uses_texture(), "injected texture is used")
	var clip: Rect2 = view.plaque_rect_local().grow(-6.0)
	var image: Rect2 = view.cover_image_rect(Vector2(3, 4), clip)
	assert_almost_eq(image.size.x / image.size.y, 0.75, 0.001, "keeps 3:4 aspect")
	assert_true(image.grow(0.001).encloses(clip), "cover fully covers the clip rect")
	assert_almost_eq(image.get_center().x, clip.get_center().x, 0.001, "centered horizontally")
	assert_almost_eq(image.get_center().y, clip.get_center().y, 0.001, "centered vertically")
	var clipped := Clip.clip_texture_rect(image, clip, 10.0)
	var points: PackedVector2Array = clipped["points"]
	assert_ge(points.size(), 4, "clipped polygon non-empty")
	for p in points:
		assert_true(clip.grow(0.01).has_point(p), "texture stays inside the plaque")
	view.free()


func test_dinghai_ground_image_is_imported_and_used() -> void:
	Assets.clear_cache()
	var texture := Assets.ground_texture("dinghai_shenzhen")
	assert_true(texture != null, "dinghai ground.png is imported and loadable")
	if texture == null:
		return
	assert_eq(texture.get_width(), 1176, "ground art width")
	assert_eq(texture.get_height(), 1568, "ground art height")
	assert_true(Assets.ground_texture("dinghai_shenzhen") == texture, "second lookup hits the cache")
	var view = View.new()
	view.size = Vector2(200, 200)
	view.set_content("dinghai_shenzhen", ["monkey_enhance_yinshen"])
	assert_true(view.uses_texture(), "dinghai uses the external image on the board token")
	view.free()
