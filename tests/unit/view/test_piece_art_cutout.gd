extends TestCase

## 外部插画透明抠图守卫：
## 1) 透明图位（head / token / full）必须带真实透明区域，避免整张不透明/忘记导 alpha；
## 2) 猴哥翎子与头冠围出的封闭白底（只从画布边缘泛洪会漏掉的白色口袋）必须保持透明；
## 3) 保安 bao_an 举棍/持盾/手臂贴身围出的封闭白底口袋（令牌为上半身特写，仅左臂与躯干口袋在画面内）必须保持透明；
## 4) 小雪 xiaoxue：head 原图为白底圆形（圆内不透明白底泛洪 + white-to-alpha，雪点保留）；
##    token / full 上游已带透明通道、仅做 white-to-alpha；抬鳍雪花/雪雾与脚边积雪的透明缺口必须保持透明；
##    白肚 / 白脸必须保留不透明（白肚红线由 `XIAOXUE_BELLY_SAMPLES` 采样点守卫，透明占比范围只做辅助）。
## 5) 肾王 shen_wang：上游三张透明图已带干净 alpha（仅 head 1024→512 重排 / token 缩放取景到可见窗），
##    未做白底泛洪；手臂/水瓶、双腿之间的封闭透明缺口必须保持透明（`SHEN_WANG_GAP_SEEDS`）；
##    眼白 / 牙齿 / 水瓶高光 / 排球白块 / 球鞋白边 / 水花白必须保留不透明（`SHEN_WANG_WHITE_SAMPLES`）。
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

## 小雪 xiaoxue：token / full 上游已带透明通道，成品仅做 white-to-alpha 白色边缘解混；
## head 原图是白底圆形（圆外透明、圆内不透明白底），成品圆内白底泛洪（按色距停在暖白肚皮/脸外）
## + white-to-alpha + 去 <4px 碎点。抬鳍雪花 / 雪雾与两脚间积雪的封闭透明缺口必须保持透明；
## 白肚皮 / 白脸颊必须保持不透明（红线：不能把白肚抠掉，由 XIAOXUE_BELLY_SAMPLES 守卫）。
const XIAOXUE_DIR := "res://assets/art/pieces/zoo/xiaoxue/"
## 封闭透明缺口种子点（成品像素坐标，5×5 邻域 α<0.02）：
## token (327,221) = 抬鳍上雪花 / 雪雾中心透明洞；full (746,296) = 抬鳍雪雾洞、
## full (543,844) / (536,866) = 两脚间积雪洞。不是白底口袋，也不是白肚（白肚由 BELLY_SAMPLES 守护）。
const XIAOXUE_GAP_SEEDS := [
	{"file": "token.png", "seed": Vector2i(327, 221)},
	{"file": "full.png", "seed": Vector2i(746, 296)},
	{"file": "full.png", "seed": Vector2i(543, 844)},
	{"file": "full.png", "seed": Vector2i(536, 866)},
]
const XIAOXUE_BELLY_SAMPLES := [
	{"file": "head.png", "point": Vector2i(256, 460), "label": "chest"},
	{"file": "head.png", "point": Vector2i(231, 415), "label": "belly"},
	{"file": "head.png", "point": Vector2i(290, 470), "label": "belly"},
	{"file": "head.png", "point": Vector2i(200, 190), "label": "left face"},
	{"file": "head.png", "point": Vector2i(220, 200), "label": "left cheek"},
	{"file": "head.png", "point": Vector2i(300, 210), "label": "right cheek"},
	{"file": "head.png", "point": Vector2i(280, 215), "label": "right face"},
	{"file": "token.png", "point": Vector2i(256, 280), "label": "belly"},
	{"file": "token.png", "point": Vector2i(240, 320), "label": "belly"},
	{"file": "token.png", "point": Vector2i(275, 330), "label": "belly"},
	{"file": "token.png", "point": Vector2i(256, 350), "label": "lower belly"},
	{"file": "token.png", "point": Vector2i(235, 220), "label": "left face"},
	{"file": "token.png", "point": Vector2i(240, 290), "label": "belly"},
	{"file": "full.png", "point": Vector2i(500, 600), "label": "belly"},
	{"file": "full.png", "point": Vector2i(450, 500), "label": "belly"},
	{"file": "full.png", "point": Vector2i(560, 500), "label": "belly"},
	{"file": "full.png", "point": Vector2i(530, 700), "label": "belly"},
	{"file": "full.png", "point": Vector2i(490, 650), "label": "belly"},
	{"file": "full.png", "point": Vector2i(460, 280), "label": "left face"},
	{"file": "full.png", "point": Vector2i(570, 320), "label": "right face"},
	{"file": "full.png", "point": Vector2i(600, 350), "label": "right cheek"},
]
## 透明占比范围（SAMPLE_STEP=13、a/255<0.02 同口径，实测见注释）：
## - head 实测 0.5719（白底圆形已去，落在 [0.50, 0.65]）；
## - full 实测 0.7206（上游透明 + white-to-alpha，落在 [0.66, 0.78]）；
## - token 实测 0.9131（上游透明 + 163px 取景）；全图亮白像素仅约 4%，即使白肚整片被误抠也只到
##   ~0.953，所以上界收紧到 0.935 —— 上界只防「整片主体被误删」，token 白肚红线实际由
##   XIAOXUE_BELLY_SAMPLES（6 个 token 采样点）守住；下界 0.86 守「不残留大片白底」。
const XIAOXUE_TRANSPARENT_RANGES := {
	"head.png": Vector2(0.50, 0.65),
	"token.png": Vector2(0.86, 0.935),
	"full.png": Vector2(0.66, 0.78),
}

## 肾王 shen_wang：上游 3 张透明图已带干净 alpha（无白底泛洪 / 无 white-to-alpha）；head 1024→512 等比缩
## （内容水平居中、源图底边对齐画布底边，圆形圆牌裁切肩部外缘），token 按 TOKEN_ART_RATIO=1.70 可见窗
## 重排（bbox 行 170..388、水平居中 x=256），full 保留原 1024×1024。封闭透明缺口（5×5 邻域 α<0.02）：
## - head (390,281) = 水瓶提手环内洞（水雾卷曲小洞 bbox 15×9 过窄容不下 5×5，不登记种子）；
## - token (278,203) = 举瓶手臂与头/瓶之间洞、token (251,349) = 双腿之间洞（抱球臂与躯干小洞 63px 容不下 5×5）；
## - full (430,212) = 举瓶臂与头之间洞、(647,387) = 右臂与躯干之间洞、(527,795) = 双腿之间洞。
const SHEN_WANG_DIR := "res://assets/art/pieces/juan_wang/shen_wang/"
const SHEN_WANG_GAP_SEEDS := [
	{"file": "head.png", "seed": Vector2i(390, 281)},
	{"file": "token.png", "seed": Vector2i(278, 203)},
	{"file": "token.png", "seed": Vector2i(251, 349)},
	{"file": "full.png", "seed": Vector2i(430, 212)},
	{"file": "full.png", "seed": Vector2i(647, 387)},
	{"file": "full.png", "seed": Vector2i(527, 795)},
]
## 白色主体/高光守卫（3×3 邻域 α≥0.98，成品像素坐标）：
## head：牙齿 / 左右眼白 / 水瓶高光 ×2 / 胸前水滴高光 / 球衣亮斑；token：排球白块 ×2 / 水瓶高光 /
## 球鞋白边 ×3 / 鞋带亮边；full：水瓶高光 ×2 / 排球白块 / 左侧水花 / 底部水花 ×2。
const SHEN_WANG_WHITE_SAMPLES := [
	{"file": "head.png", "point": Vector2i(227, 228), "label": "teeth"},
	{"file": "head.png", "point": Vector2i(204, 168), "label": "left eye sclera"},
	{"file": "head.png", "point": Vector2i(246, 165), "label": "right eye sclera"},
	{"file": "head.png", "point": Vector2i(352, 288), "label": "bottle highlight"},
	{"file": "head.png", "point": Vector2i(344, 297), "label": "bottle highlight"},
	{"file": "head.png", "point": Vector2i(207, 368), "label": "chest droplet highlight"},
	{"file": "head.png", "point": Vector2i(211, 453), "label": "jersey highlight"},
	{"file": "token.png", "point": Vector2i(237, 260), "label": "volleyball white panel"},
	{"file": "token.png", "point": Vector2i(228, 263), "label": "volleyball white panel"},
	{"file": "token.png", "point": Vector2i(290, 182), "label": "water bottle highlight"},
	{"file": "token.png", "point": Vector2i(290, 378), "label": "right shoe sole"},
	{"file": "token.png", "point": Vector2i(281, 380), "label": "right shoe sole"},
	{"file": "token.png", "point": Vector2i(232, 385), "label": "left shoe sole"},
	{"file": "token.png", "point": Vector2i(273, 369), "label": "shoelace highlight"},
	{"file": "full.png", "point": Vector2i(381, 122), "label": "bottle highlight"},
	{"file": "full.png", "point": Vector2i(462, 143), "label": "bottle highlight"},
	{"file": "full.png", "point": Vector2i(640, 434), "label": "volleyball white panel"},
	{"file": "full.png", "point": Vector2i(327, 225), "label": "left splash"},
	{"file": "full.png", "point": Vector2i(378, 952), "label": "bottom splash"},
	{"file": "full.png", "point": Vector2i(630, 974), "label": "bottom splash"},
]
## 透明占比范围（SAMPLE_STEP=13、a/255<0.02 同口径，实测见注释）：
## - head 实测 0.5744（1024→512 圆形裁掉肩部外缘，落在 [0.50, 0.65]）；
## - token 实测 0.9569（全身立姿缩到可见窗 106×219，主体仅占小窗；落在 [0.90, 0.975]）；
## - full 实测 0.7619（保留原 1024×1024 透明，落在 [0.70, 0.82]）。
const SHEN_WANG_TRANSPARENT_RANGES := {
	"head.png": Vector2(0.50, 0.65),
	"token.png": Vector2(0.90, 0.975),
	"full.png": Vector2(0.70, 0.82),
}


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


func test_xiaoxue_snowflake_and_snow_ground_gaps_stay_transparent() -> void:
	_assert_gap_seeds(XIAOXUE_DIR, XIAOXUE_GAP_SEEDS)


func test_xiaoxue_belly_and_face_stay_opaque() -> void:
	for entry in XIAOXUE_BELLY_SAMPLES:
		var file_name := str(entry["file"])
		var point: Vector2i = entry["point"]
		var label := str(entry["label"])
		var image := _load_image(XIAOXUE_DIR + file_name)
		assert_true(image != null, "%s loadable" % file_name)
		if image == null:
			continue
		var min_alpha := 1.0
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				min_alpha = minf(min_alpha, image.get_pixelv(point + Vector2i(dx, dy)).a)
		assert_ge(
			min_alpha, 0.98,
			"%s %s at %s must stay opaque (min alpha=%.3f)" % [file_name, label, str(point), min_alpha]
		)


func test_xiaoxue_transparent_coverage_stays_in_range() -> void:
	for file_name in XIAOXUE_TRANSPARENT_RANGES:
		var bounds: Vector2 = XIAOXUE_TRANSPARENT_RANGES[file_name]
		var image := _load_image(XIAOXUE_DIR + str(file_name))
		assert_true(image != null, "%s loadable" % str(file_name))
		if image == null:
			continue
		assert_true(
			image.detect_alpha() != Image.ALPHA_NONE,
			"%s uses real alpha transparency" % str(file_name)
		)
		var ratio := _transparent_ratio(image)
		assert_ge(
			ratio, bounds.x,
			"%s transparent coverage too low (leftover white background?)" % str(file_name)
		)
		assert_le(
			ratio, bounds.y,
			"%s transparent coverage too high (mass over-erasure? belly/face red line is guarded by XIAOXUE_BELLY_SAMPLES)" % str(file_name)
		)


func test_shen_wang_enclosed_gaps_stay_transparent() -> void:
	_assert_gap_seeds(SHEN_WANG_DIR, SHEN_WANG_GAP_SEEDS)


func test_shen_wang_white_highlights_stay_opaque() -> void:
	for entry in SHEN_WANG_WHITE_SAMPLES:
		var file_name := str(entry["file"])
		var point: Vector2i = entry["point"]
		var label := str(entry["label"])
		var image := _load_image(SHEN_WANG_DIR + file_name)
		assert_true(image != null, "%s loadable" % file_name)
		if image == null:
			continue
		var min_alpha := 1.0
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				min_alpha = minf(min_alpha, image.get_pixelv(point + Vector2i(dx, dy)).a)
		assert_ge(
			min_alpha, 0.98,
			"%s %s at %s must stay opaque (min alpha=%.3f)" % [file_name, label, str(point), min_alpha]
		)


func test_shen_wang_transparent_coverage_stays_in_range() -> void:
	for file_name in SHEN_WANG_TRANSPARENT_RANGES:
		var bounds: Vector2 = SHEN_WANG_TRANSPARENT_RANGES[file_name]
		var image := _load_image(SHEN_WANG_DIR + str(file_name))
		assert_true(image != null, "%s loadable" % str(file_name))
		if image == null:
			continue
		assert_true(
			image.detect_alpha() != Image.ALPHA_NONE,
			"%s uses real alpha transparency" % str(file_name)
		)
		var ratio := _transparent_ratio(image)
		assert_ge(
			ratio, bounds.x,
			"%s transparent coverage too low (leftover white background?)" % str(file_name)
		)
		assert_le(
			ratio, bounds.y,
			"%s transparent coverage too high (mass over-erasure? white highlights are guarded by SHEN_WANG_WHITE_SAMPLES)" % str(file_name)
		)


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
