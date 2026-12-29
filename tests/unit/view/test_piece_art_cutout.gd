extends TestCase

## 外部插画透明抠图守卫：
## 1) 透明图位（head / token / full）必须带真实透明区域，避免整张不透明/忘记导 alpha；
## 2) 猴哥翎子与头冠围出的封闭白底（只从画布边缘泛洪会漏掉的白色口袋）必须保持透明；
## 3) 保安 bao_an 举棍/持盾/手臂贴身围出的封闭白底口袋（令牌为上半身特写，仅左臂与躯干口袋在画面内）必须保持透明。
## 只读本地图片资源，不涉及规则、网络或隐藏信息。

const ART_ROOT := "res://assets/art/pieces"
const TRANSPARENT_SLOT_FILES := ["head.png", "token.png", "full.png"]
const MONKEY_DIR := "res://assets/art/pieces/zoo/monkey_king/"
## 封闭白底种子点（原始像素坐标）：位于翎子与头冠围出的空隙中心。
const MONKEY_GAP_SEEDS := [
	{"file": "head.png", "seed": Vector2i(130, 45)},
	{"file": "token.png", "seed": Vector2i(240, 102)},
	{"file": "full.png", "seed": Vector2i(485, 190)},
]
const BAO_AN_DIR := "res://assets/art/pieces/ink_court/bao_an/"
## 保安封闭白底种子点（处理后成品像素坐标）：令牌=上半身特写里的左臂与躯干口袋（腿间 / 警棍头光晕
## 随上半身取景裁出可见窗，不再保留对应种子）；立绘=左右臂与躯干口袋 / 双腿之间 / 枪套旁 / 右臂与胸侧。
## head.png 无封闭口袋。
const BAO_AN_GAP_SEEDS := [
	{"file": "token.png", "seed": Vector2i(212, 300)},
	{"file": "full.png", "seed": Vector2i(415, 400)},
	{"file": "full.png", "seed": Vector2i(612, 409)},
	{"file": "full.png", "seed": Vector2i(518, 640)},
	{"file": "full.png", "seed": Vector2i(378, 600)},
	{"file": "full.png", "seed": Vector2i(646, 250)},
]
const GAP_RADIUS := 2
const ALPHA_EPSILON := 0.02
const SAMPLE_STEP := 13
const MIN_TRANSPARENT_RATIO := 0.02


func test_monkey_headdress_gap_is_transparent() -> void:
	for entry in MONKEY_GAP_SEEDS:
		var file_name := str(entry["file"])
		var seed: Vector2i = entry["seed"]
		var image := _load_image(MONKEY_DIR + file_name)
		assert_true(image != null, "%s loadable" % file_name)
		if image == null:
			continue
		assert_true(
			image.detect_alpha() != Image.ALPHA_NONE,
			"%s uses real alpha transparency" % file_name
		)
		for dy in range(-GAP_RADIUS, GAP_RADIUS + 1):
			for dx in range(-GAP_RADIUS, GAP_RADIUS + 1):
				var point := seed + Vector2i(dx, dy)
				if not Rect2i(Vector2i.ZERO, image.get_size()).has_point(point):
					continue
				var alpha := image.get_pixelv(point).a
				assert_lt(
					alpha,
					ALPHA_EPSILON,
					"%s gap pixel %s should be transparent (alpha=%.3f)" % [
						file_name, str(point), alpha
					]
				)


func test_bao_an_enclosed_paper_gaps_are_transparent() -> void:
	_assert_gap_seeds(BAO_AN_DIR, BAO_AN_GAP_SEEDS)


func _assert_gap_seeds(dir_path: String, seeds: Array) -> void:
	for entry in seeds:
		var file_name := str(entry["file"])
		var seed: Vector2i = entry["seed"]
		var image := _load_image(dir_path + file_name)
		assert_true(image != null, "%s loadable" % file_name)
		if image == null:
			continue
		assert_true(
			image.detect_alpha() != Image.ALPHA_NONE,
			"%s uses real alpha transparency" % file_name
		)
		for dy in range(-GAP_RADIUS, GAP_RADIUS + 1):
			for dx in range(-GAP_RADIUS, GAP_RADIUS + 1):
				var point := seed + Vector2i(dx, dy)
				if not Rect2i(Vector2i.ZERO, image.get_size()).has_point(point):
					continue
				var alpha := image.get_pixelv(point).a
				assert_lt(
					alpha,
					ALPHA_EPSILON,
					"%s gap pixel %s should be transparent (alpha=%.3f)" % [
						file_name, str(point), alpha
					]
				)


func test_transparent_slots_have_alpha_channel() -> void:
	var images: Array[String] = []
	_collect_slot_images(ART_ROOT, images)
	assert_gt(float(images.size()), 0.0, "at least one transparent slot image found")
	for path in images:
		var image := _load_image(path)
		assert_true(image != null, "%s loadable" % path)
		if image == null:
			continue
		assert_true(
			image.detect_alpha() != Image.ALPHA_NONE,
			"%s has transparent alpha data" % path
		)
		assert_gt(
			_transparent_ratio(image),
			MIN_TRANSPARENT_RATIO,
			"%s keeps transparent background pixels" % path
		)


func _load_image(res_path: String) -> Image:
	var abs_path := ProjectSettings.globalize_path(res_path)
	if not FileAccess.file_exists(abs_path):
		return null
	return Image.load_from_file(abs_path)


func _collect_slot_images(dir_path: String, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if entry.begins_with("."):
			entry = dir.get_next()
			continue
		var full_path := dir_path.path_join(entry)
		if dir.current_is_dir():
			_collect_slot_images(full_path, out)
		elif TRANSPARENT_SLOT_FILES.has(entry):
			out.append(full_path)
		entry = dir.get_next()
	dir.list_dir_end()


func _transparent_ratio(image: Image) -> float:
	var width := image.get_width()
	var height := image.get_height()
	if width <= 0 or height <= 0:
		return 0.0
	var total := 0
	var transparent := 0
	var y := 0
	while y < height:
		var x := 0
		while x < width:
			total += 1
			if image.get_pixel(x, y).a < ALPHA_EPSILON:
				transparent += 1
			x += SAMPLE_STEP
		y += SAMPLE_STEP
	if total == 0:
		return 0.0
	return float(transparent) / float(total)
