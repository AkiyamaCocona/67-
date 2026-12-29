extends TestCase

## 卵神铜钱两面美术区分（方案 A「卵阳 / 石阴」，纯表现层，不加载主场景）单测：
## - 正面正放方孔 vs 反面 45° 菱形孔；反面残石缺口 / 断环常量；
## - 反面默认变体 stone（灰，2026-12-28 用户拍板）：明度差绝对值 + 色相差拉开的断言，
##   copper / verdigris 仍可切换、未知值回落默认；
## - 两面小字对比度：反面「反」深墨 #12171b + 更深墨描边 #0b0f12（与灰底 ≥ 4.5:1）；
##   正面「正」保持象牙白 + 深墨描边（未擅改，见汇报）；
## - 铜钱内字大小 max(11, r×0.42) + ≈0.05r 描边；squash<0.35 跳过小字；侧壁 rim_alpha 边界；
## - 翻面 D1–D3：heads 4 半圈 / tails 5 半圈、0.35 非结果面、0.485 边立、0.62 结果面全宽、
##   0.10/0.20/0.30 两结果采样一致（不提前泄露）、面切换次数 = 4 / 5、不镜像（纯函数无镜像参数）；
## - 铜钱半径新常量直径 ≤ 0.8 格、coin_state 返回 spin/face 与时间点；
## - 结果组时间轴：DURATION 1.35 / 0.62–0.66 淡入 / 0.66–1.26 全显 0.60s / 1.26–1.35 淡出，
##   铜钱/FX fade_alpha 仍 0.88–1.00 与结果组 alpha 解耦；
## - 结果文字醒目化（coin_flip_result_art.gd，2026-12-29 二次修改）：去掉「正 面 / 反 面」红字，
##   只保留单行倍率字 0.26w + 单行半透明宣纸小牌（核心 α 0.92 + 外沿 4 层羽化 + 1px 细双线）、
##   深版倍率墨色在半透合成后的最坏 5 种底色上仍 ≥ 4.5:1、pop/rise 纯函数。

const FACE := preload("res://scripts/art/coin_flip_face_art.gd")
const ART := preload("res://scripts/art/coin_flip_art.gd")
const FX := preload("res://scripts/board/coin_flip_fx.gd")
const PALETTE := preload("res://scripts/art/coin_flip_tails_palette.gd")
const RIM := preload("res://scripts/art/coin_flip_rim_art.gd")
const RESULT := preload("res://scripts/art/coin_flip_result_art.gd")
const PLACEMENT := preload("res://scripts/art/coin_flip_result_placement.gd")


class FakeViewRect extends RefCounted:
	var rect := Rect2()
	func get_global_rect() -> Rect2:
		return rect
	func is_visible_in_tree() -> bool:
		return true


class FakePlacementBoard extends RefCounted:
	var _unit_views: Dictionary = {}
	var origin := Vector2.ZERO
	var cell_size := 100.0
	func cell_global_rect(cell: Vector2i) -> Rect2:
		return Rect2(origin + Vector2(cell.x, cell.y) * cell_size, Vector2(cell_size, cell_size))
	func cell_global_center(cell: Vector2i) -> Vector2:
		return cell_global_rect(cell).get_center()
	func unit_global_center(unit_id: String) -> Vector2:
		var view = _unit_views.get(unit_id, null)
		return view.get_global_rect().get_center() if view != null else Vector2.ZERO
	func unit_edge_point(unit_id: String, dir: Vector2) -> Vector2:
		return unit_global_center(unit_id) + dir.normalized() * 45.0
	func add_fx(_node) -> void:
		pass


func test_heads_square_hole_vs_tails_diamond_hole() -> void:
	var r := 30.0
	var heads := FACE.heads_hole_points(r)
	var tails := FACE.tails_hole_points(r)
	assert_eq(heads.size(), 4, "square hole has 4 corners")
	assert_eq(tails.size(), 4, "diamond hole has 4 vertices")
	assert_almost_eq(FACE.HEADS_HOLE_HALF, 0.30, 0.0001, "heads square hole half width 0.30r")
	for p in heads:
		assert_almost_eq(absf((p as Vector2).x), r * FACE.HEADS_HOLE_HALF, 0.001)
		assert_almost_eq(absf((p as Vector2).y), r * FACE.HEADS_HOLE_HALF, 0.001)
	assert_almost_eq(FACE.TAILS_HOLE_HALF_DIAG, 0.34, 0.0001, "tails diamond half diagonal 0.34r")
	for p in tails:
		var v: Vector2 = p
		assert_almost_eq(v.length(), r * FACE.TAILS_HOLE_HALF_DIAG, 0.001, "diamond vertex at 0.34r")
		assert_true(
			absf(v.x) < 0.001 or absf(v.y) < 0.001, "diamond vertex lies on an axis (45° rotation)"
		)
	# 形状确实不同：正面顶点在角上（|x|=|y|），反面顶点在轴上、边与轴成 45°。
	assert_true(absf(heads[0].x) > 1.0, "heads corners off-axis")
	var edge: Vector2 = tails[1] - tails[0]
	assert_almost_eq(absf(edge.x), absf(edge.y), 0.001, "diamond edges at 45°")


func test_tails_notches_and_broken_rings_constants() -> void:
	assert_eq(FACE.TAILS_RING_GAP_COUNT, 4, "outer ring broken into 4 arcs")
	assert_almost_eq(FACE.TAILS_RING_ARC_DEG, 70.0, 0.0001, "each arc ~70°")
	assert_true(
		FACE.TAILS_RING_GAP_COUNT * FACE.TAILS_RING_ARC_DEG < 360.0, "gaps exist between arcs"
	)
	assert_eq(FACE.TAILS_NOTCH_COUNT, 8, "8 evenly spaced rim notches")
	assert_true(
		FACE.TAILS_NOTCH_DEPTH >= 0.09 and FACE.TAILS_NOTCH_DEPTH <= 0.11, "notch depth 0.09–0.11r"
	)
	var r := 30.0
	var outline := FACE.tails_outline(r)
	assert_eq(outline.size(), FACE.TAILS_OUTLINE_SEGMENTS)
	var min_r := 1.0e9
	var max_r := 0.0
	for p in outline:
		var d: float = (p as Vector2).length()
		min_r = minf(min_r, d)
		max_r = maxf(max_r, d)
	assert_almost_eq(max_r, r, 0.05, "rim reaches r between notches")
	assert_almost_eq(
		min_r, r * (1.0 - FACE.TAILS_NOTCH_DEPTH), 0.05, "notch bottom = r*(1-0.10)"
	)
	assert_true(min_r < r * 0.93, "outline is visibly chipped (not a perfect circle)")
	# 断环：4 段 × 70° = 280° < 360°，每段缺口 20°。
	assert_almost_eq(360.0 - FACE.TAILS_RING_GAP_COUNT * FACE.TAILS_RING_ARC_DEG, 80.0, 0.001)


func test_brightness_beads_chips_and_cracks() -> void:
	assert_true(
		FACE.HEADS_HIGHLIGHT_ALPHA > 0.0 and FACE.HEADS_HIGHLIGHT_ALPHA <= 0.4,
		"heads-only subtle highlight"
	)
	assert_almost_eq(FACE.HEADS_BEAD_RADIUS, 0.13, 0.0001, "heads raised bead radius 0.13r")
	assert_true(
		FACE.TAILS_CHIP_SIZE >= 0.17 and FACE.TAILS_CHIP_SIZE <= 0.20, "tails chip edge 0.17–0.20r"
	)
	assert_true(FACE.TAILS_CHIP_SIZE != FACE.HEADS_BEAD_RADIUS, "beads vs chips use different size constants")
	assert_eq(FACE.TAILS_CHIP_SHAPES.size(), 4, "4 chipped triangles")
	for shape in FACE.TAILS_CHIP_SHAPES:
		assert_eq((shape as Array).size(), 3, "each chip mark is a triangle")
	assert_eq(FACE.TAILS_CRACK_TOP.size(), 3, "main crack top half 3-segment polyline")
	assert_eq(FACE.TAILS_CRACK_BOTTOM.size(), 3, "main crack bottom half 3-segment polyline")
	assert_eq(FACE.TAILS_BRANCHES.size(), 2, "2 short branch cracks")
	assert_almost_eq(FACE.TAILS_CRACK_WIDTH, 0.09, 0.0001, "main crack ink width ~0.09r")
	assert_almost_eq(FACE.TAILS_BRANCH_WIDTH, 0.055, 0.0001, "branch crack width ~0.055r")
	assert_almost_eq(FACE.TAILS_BRANCH_LENGTH, 0.30, 0.0001, "branch crack length ~0.30r")
	assert_true(FACE.TAILS_CRACK_EDGE_WIDTH > 0.0, "crack light edge exists")


func test_tails_default_variant_is_stone_with_clear_face_separation() -> void:
	assert_eq(PALETTE.DEFAULT_VARIANT, "stone", "user-locked default variant is stone gray")
	assert_eq(PALETTE.variant(), "stone", "runtime default variant is stone")
	var active: Dictionary = PALETTE.palette()
	var heads_l := FACE.luma(FACE.COPPER)
	var tails_l := FACE.luma(active["base"])
	assert_true(
		absf(heads_l - tails_l) >= 12.0, "two faces clearly separated in luma (|diff| >= 12)"
	)
	assert_almost_eq(
		tails_l - heads_l, 15.3, 0.5, "stone gray is +15.3 luma brighter than heads copper"
	)
	var heads_h := PALETTE.hue_deg(FACE.COPPER)
	var heads_hue_diff := absf(wrapf(PALETTE.hue_deg(active["base"]) - heads_h, -180.0, 180.0))
	assert_true(heads_hue_diff >= 90.0, "cool gray vs warm copper hue opposite (>= 90°)")
	# 与语义色（朱砂红 / ×3 暖金 / ÷3 冷灰青）色相拉开：不撞 ×3/朱砂；
	# ÷3 冷灰青同为冷色系（色相差 45°），由深色裂纹/外缘与浅色带描边小字区分。
	var vs_seal := absf(wrapf(PALETTE.hue_deg(active["base"]) - PALETTE.hue_deg(Color("#a64230")), -180.0, 180.0))
	assert_true(vs_seal >= 90.0, "stone gray vs cinnabar red hue separated (>= 90°)")
	var vs_grow := absf(wrapf(PALETTE.hue_deg(active["base"]) - PALETTE.hue_deg(ART.GROW_TINT), -180.0, 180.0))
	assert_true(vs_grow >= 90.0, "stone gray vs ×3 warm gold hue separated (>= 90°)")
	# 变体仍可切换（copper 保留原暗铜、verdigris 铜绿锈），未知值回落默认 stone。
	PALETTE.set_variant("copper")
	assert_eq(PALETTE.palette()["base"], FACE.COPPER_TAILS, "copper variant keeps legacy dark copper")
	assert_almost_eq(PALETTE.luma(PALETTE.palette()["base"]), 111.5, 0.5, "legacy dark copper luma")
	PALETTE.set_variant("verdigris")
	assert_eq(PALETTE.palette()["base"], Color("#5f8f77"), "verdigris variant base")
	assert_true(PALETTE.luma(PALETTE.palette()["base"]) < heads_l, "verdigris darker than heads copper")
	PALETTE.set_variant("bogus")
	assert_eq(PALETTE.variant(), "stone", "unknown variant falls back to default stone")
	PALETTE.reset_variant()
	assert_eq(PALETTE.variant(), "stone", "reset returns to default stone")


func test_glyph_colors_contrast_on_their_faces() -> void:
	var tails_pal: Dictionary = PALETTE.palette()
	# 反面（灰）：「反」= 近黑冷墨 #12171b 填 + 同色系更深 #0b0f12 描边（加粗字重、不与灰底混淆）。
	assert_eq(tails_pal["glyph"], Color("#12171b"), "stone tails glyph uses near-black ink")
	assert_eq(tails_pal["glyph_outline"], Color("#0b0f12"), "stone tails glyph outline is deeper ink")
	assert_almost_eq(float(tails_pal.get("glyph_outline_ratio", 0.0)), 0.06, 0.0001)
	var tails_ratio := PALETTE.contrast_ratio(tails_pal["glyph"], tails_pal["base"])
	assert_true(
		tails_ratio >= 4.5, "tails glyph vs gray base contrast >= 4.5:1 (got %.2f)" % tails_ratio
	)
	assert_almost_eq(tails_ratio, 6.3, 0.2, "measured ~6.3:1 (超过 AA 4.5:1，接近 AAA 7:1)")
	assert_true(
		PALETTE.relative_luminance(tails_pal["glyph_outline"])
			< PALETTE.relative_luminance(tails_pal["glyph"]),
		"outline is a deeper ink than the glyph fill (bolder stroke, no light halo)"
	)
	assert_true(
		tails_ratio > PALETTE.contrast_ratio(FACE.IVORY, tails_pal["base"]),
		"deep ink glyph clearly beats legacy ivory on gray base"
	)
	assert_true(
		tails_ratio > PALETTE.contrast_ratio(Color("#2c3237"), tails_pal["base"]),
		"tails glyph is stronger than user-suggested #2c3237 on gray"
	)
	# 描边加粗：0.06r → 48px(小 r≈24) 1px / 77px(r≈38.5) 2px。
	assert_eq(FACE.glyph_outline(24.0, 0.06), 1, "stone glyph outline 1px at 48px coin")
	assert_eq(FACE.glyph_outline(38.5, 0.06), 2, "stone glyph outline 2px at 77px coin")
	# 正面（亮铜）：保持象牙白 #f3ecd7 填 + 深墨 #242b24 描边（未擅改）。
	var heads_ratio := PALETTE.contrast_ratio(FACE.IVORY, FACE.COPPER)
	assert_almost_eq(heads_ratio, 2.86, 0.1, "heads ivory fill vs copper ~2.86:1 (kept as-is)")
	assert_true(
		PALETTE.contrast_ratio(FACE.INK, FACE.COPPER) >= 4.0,
		"heads ink outline vs copper >= 4:1 (edge separation)"
	)
	# 小字色不与语义色撞：反面无红 / 暖金 / 冷灰青；正面小字保持象牙白（非语义色）。
	assert_true(tails_pal["glyph"] != Color("#a64230") and tails_pal["glyph"] != ART.GROW_TINT)
	assert_true(tails_pal["glyph"] != ART.SHRINK_TINT, "tails glyph is not multiplier shrink tint")


func test_glyph_size_and_outline() -> void:
	assert_almost_eq(FACE.GLYPH_SIZE_RATIO, 0.42, 0.0001, "glyph r×0.42")
	assert_almost_eq(FACE.GLYPH_MIN_SIZE, 11.0, 0.0001, "glyph min 11px")
	assert_almost_eq(FACE.glyph_size(20.0), 11.0, 0.0001, "clamped to min 11px")
	assert_almost_eq(FACE.glyph_size(40.0), 16.8, 0.0001, "r×0.42 = 16.8")
	assert_almost_eq(FACE.glyph_size(48.0), 20.16, 0.0001)
	assert_almost_eq(FACE.GLYPH_OUTLINE_RATIO, 0.05, 0.0001, "outline ≈0.05r")
	assert_eq(FACE.glyph_outline(40.0), 2, "round(0.05r) = 2px")
	assert_eq(FACE.glyph_outline(10.0), 1, "min 1px outline")
	# 铜钱面内小字仍为「正 / 反」；朱砂红字结果标签已按用户决定移除。
	assert_eq(ART.HEADS_GLYPH, "正")
	assert_eq(ART.TAILS_GLYPH, "反")
	var art_script: GDScript = load("res://scripts/art/coin_flip_art.gd")
	var result_script: GDScript = load("res://scripts/art/coin_flip_result_art.gd")
	assert_false(art_script.get_script_constant_map().has("SEAL"), "cinnabar result label constant removed")
	assert_false(result_script.get_script_constant_map().has("SEAL"), "result art has no cinnabar label")
	assert_false(result_script.get_script_constant_map().has("HEADS_LABEL"), "no face label text")
	assert_false(result_script.get_script_constant_map().has("TAILS_LABEL"), "no face label text")
	assert_eq(ART.GROW_TINT, Color("#f2c659"), "multiplier grow tint is separate from faces")
	assert_eq(ART.SHRINK_TINT, Color("#9fb0ab"), "multiplier shrink tint is separate from faces")


func test_coin_radius_fits_inside_cell_and_timeline_points_unchanged() -> void:
	assert_true(
		ART.COIN_RADIUS_RATIO >= 0.36 and ART.COIN_RADIUS_RATIO <= 0.40,
		"coin radius within 0.36–0.40 of cell width"
	)
	assert_true(ART.COIN_RADIUS_RATIO * 2.0 <= 0.8 + 0.0001, "coin diameter ≤ 0.8 cell")
	var cell := 72.0
	var state_h := ART.coin_state(0.62, Vector2(cell, cell), Vector2.ZERO, false, cell, "heads")
	var state_t := ART.coin_state(0.62, Vector2(cell, cell), Vector2.ZERO, false, cell, "tails")
	assert_almost_eq(float(state_h["radius"]), cell * ART.COIN_RADIUS_RATIO, 0.001)
	assert_almost_eq(float(state_h["spin"]), 4.0 * PI, 0.001, "heads lands at 4π (4 half turns)")
	assert_almost_eq(float(state_t["spin"]), 5.0 * PI, 0.001, "tails lands at 5π (5 half turns)")
	assert_eq(str(state_h["face"]), "heads")
	assert_eq(str(state_t["face"]), "tails")
	var early := ART.coin_state(0.0, Vector2(cell, cell), Vector2.ZERO, false, cell)
	assert_almost_eq(
		float(early["radius"]), cell * ART.COIN_RADIUS_RATIO * ART.COIN_LAUNCH_RATIO, 0.001
	)
	# 0.45 角度：P1 匀速 (0.45−0.35)/0.27 = 10/27 圈。
	var expect_h := 3.0 * PI + PI * ((0.45 - 0.35) / (0.62 - 0.35))
	var expect_t := 4.0 * PI + PI * ((0.45 - 0.35) / (0.62 - 0.35))
	assert_almost_eq(ART.spin_angle(0.45, "heads"), expect_h, 0.0001, "P1 constant speed (heads)")
	assert_almost_eq(ART.spin_angle(0.45, "tails"), expect_t, 0.0001, "P1 constant speed (tails)")


func test_flip_constants_spin_face_and_squash() -> void:
	assert_eq(ART.FLIP_HALF_TURNS_HEADS, 4, "heads 2.0 turns")
	assert_eq(ART.FLIP_HALF_TURNS_TAILS, 5, "tails 2.5 turns")
	assert_eq(ART.flip_half_turns("heads"), 4)
	assert_eq(ART.flip_half_turns("tails"), 5)
	assert_almost_eq(ART.COIN_MIN_SQUASH, 0.14, 0.0001, "min squash constant value unchanged")
	for result in ["heads", "tails"]:
		var h := float(ART.flip_half_turns(result))
		assert_almost_eq(ART.spin_angle(0.0, result), 0.0, 0.0001)
		assert_almost_eq(ART.spin_angle(0.35, result), (h - 1.0) * PI, 0.0001, "P0 end")
		assert_almost_eq(ART.spin_angle(0.175, result), (h - 1.0) * PI * 0.5, 0.0001, "P0 linear")
		assert_almost_eq(ART.spin_angle(0.485, result), (h - 0.5) * PI, 0.0001, "edge-on mid P1")
		assert_almost_eq(ART.spin_angle(0.62, result), h * PI, 0.0001, "lands at Hπ")
		assert_almost_eq(ART.spin_angle(0.80, result), h * PI, 0.0001, "holds after 0.62")
		# 0.62 面 = 结果、全宽；0.35 全宽且为非结果面。
		assert_eq(ART.face_at(ART.spin_angle(0.62, result)), result)
		assert_almost_eq(ART.squash_for(ART.spin_angle(0.62, result)), 1.0, 0.0001)
		assert_true(ART.face_at(ART.spin_angle(0.35, result)) != result, "0.35 non-result face")
		assert_almost_eq(ART.squash_for(ART.spin_angle(0.35, result)), 1.0, 0.0001)
		# 0.485 边立：squash 触底（0.14）；0.45 仍为非结果面；结果面只在 0.485–0.62 出现。
		assert_almost_eq(ART.squash_for(ART.spin_angle(0.485, result)), ART.COIN_MIN_SQUASH, 0.0001)
		assert_true(ART.face_at(ART.spin_angle(0.45, result)) != result, "before edge: non-result")
		assert_eq(ART.face_at(ART.spin_angle(0.52, result)), result, "after edge: result face shows")
		# 面切换次数 = H（4 / 5）。
		var flips := 0
		var prev := ART.face_at(ART.spin_angle(0.0, result))
		for i in range(1, 621):
			var now := ART.face_at(ART.spin_angle(float(i) * 0.001, result))
			if now != prev:
				flips += 1
				prev = now
		assert_eq(flips, ART.flip_half_turns(result), "face flips = H half turns")
	# 不提前泄露：0.10 / 0.20 / 0.30 两结果采样到的面与宽度相同。
	for t in [0.10, 0.20, 0.30]:
		var sh := ART.spin_angle(float(t), "heads")
		var st := ART.spin_angle(float(t), "tails")
		assert_eq(ART.face_at(sh), ART.face_at(st), "same visible face at %.2f" % float(t))
		assert_almost_eq(ART.squash_for(sh), ART.squash_for(st), 0.0001, "same width at %.2f" % float(t))
	# 不水平镜像：squash_for 只给正宽度、face_at 只由 cos 定面（无镜像参数）。
	assert_true(ART.squash_for(0.0) > 0.0 and ART.squash_for(PI) > 0.0)
	assert_eq(ART.face_at(0.0), "heads")
	assert_eq(ART.face_at(PI), "tails")


func test_glyph_hidden_when_squeezed_and_rim_alpha() -> void:
	assert_almost_eq(ART.GLYPH_HIDE_SQUASH, 0.35, 0.0001)
	assert_false(ART.glyph_visible(ART.squash_for(ART.spin_angle(0.485, "heads"))), "edge-on hides glyph")
	assert_true(ART.glyph_visible(ART.squash_for(ART.spin_angle(0.62, "heads"))), "landed keeps glyph")
	assert_true(ART.glyph_visible(0.35))
	assert_false(ART.glyph_visible(0.349))
	# D4 侧壁：0.45→0、0.20→1、中间线性；RIM_TICKS=5。
	assert_almost_eq(RIM.RIM_FADE_FROM, 0.45, 0.0001)
	assert_almost_eq(RIM.RIM_FADE_TO, 0.20, 0.0001)
	assert_eq(RIM.RIM_TICKS, 5)
	assert_almost_eq(RIM.rim_alpha(0.50), 0.0, 0.0001, "no rim above 0.45")
	assert_almost_eq(RIM.rim_alpha(0.45), 0.0, 0.0001)
	assert_almost_eq(RIM.rim_alpha(0.325), 0.5, 0.001, "linear midpoint")
	assert_almost_eq(RIM.rim_alpha(0.25), 0.8, 0.001)
	assert_almost_eq(RIM.rim_alpha(0.20), 1.0, 0.0001)
	assert_almost_eq(RIM.rim_alpha(0.14), 1.0, 0.0001)
	assert_almost_eq(
		RIM.rim_alpha(ART.squash_for(ART.spin_angle(0.485, "heads"))), 1.0, 0.0001,
		"edge-on frame full rim"
	)
	assert_true(
		RIM.rim_alpha(ART.squash_for(ART.spin_angle(0.46, "heads"))) > 0.0, "rim ramps in before edge-on"
	)


func test_result_timeline_is_decoupled_from_coin_fade() -> void:
	assert_almost_eq(FX.DURATION, 1.35, 0.0001, "total 1.35s (0.60s full hold)")
	assert_almost_eq(FX.RESULT_FADE_IN_START, 0.62, 0.0001, "result starts at LAND_END")
	assert_almost_eq(FX.RESULT_FADE_IN_END, 0.66, 0.0001)
	assert_almost_eq(FX.RESULT_HOLD_END, 1.26, 0.0001)
	assert_almost_eq(FX.TOSS_END, 0.35, 0.0001)
	assert_almost_eq(FX.LAND_END, 0.62, 0.0001)
	assert_almost_eq(FX.PEAK_END, 0.72, 0.0001)
	assert_almost_eq(FX.MORPH_RESTORE_END, 0.94, 0.0001)
	assert_almost_eq(FX.FADE_START, 0.88, 0.0001)
	assert_almost_eq(FX.FADE_END, 1.0, 0.0001)
	assert_almost_eq(FX.FX_SPAN, 0.15, 0.0001)
	# 0–0.62 全程结果组为 0（不提前泄露）。
	for i in range(0, 63):
		assert_almost_eq(FX.result_alpha(float(i) * 0.01), 0.0, 0.0001, "hidden until landing")
	# 0.62–0.66 线性 0→1；0.66–1.26 恒 1（全显 0.60s）；1.26–1.35 线性 1→0。
	assert_almost_eq(FX.result_alpha(0.62), 0.0, 0.0001)
	assert_almost_eq(FX.result_alpha(0.64), 0.5, 0.001, "fade-in midpoint")
	assert_almost_eq(FX.result_alpha(0.66), 1.0, 0.0001)
	assert_almost_eq(FX.result_alpha(0.80), 1.0, 0.0001)
	assert_almost_eq(FX.result_alpha(1.0), 1.0, 0.0001, "still full after coin fades out")
	assert_almost_eq(FX.result_alpha(1.06), 1.0, 0.0001)
	assert_almost_eq(FX.result_alpha(1.26), 1.0, 0.0001, "full hold ends at 1.26")
	assert_almost_eq(FX.result_alpha(1.305), 0.5, 0.005, "fade-out midpoint")
	assert_almost_eq(FX.result_alpha(1.35), 0.0, 0.0001)
	assert_almost_eq(FX.result_alpha(1.5), 0.0, 0.0001, "stays hidden after release")
	assert_almost_eq(FX.RESULT_HOLD_END - FX.RESULT_FADE_IN_END, 0.60, 0.0001, "0.60s full hold")
	# 铜钱/FX alpha 仍 0.88–1.00 淡出：1.06 铜钱已透明、结果组仍全显（解耦）。
	assert_almost_eq(FX.fade_alpha(0.80), 1.0, 0.0001)
	assert_almost_eq(FX.fade_alpha(1.0), 0.0, 0.0001)
	assert_almost_eq(FX.fade_alpha(1.06), 0.0, 0.0001)
	var fading := FX.result_alpha(1.30)
	assert_true(fading > 0.0 and fading < 1.0, "result group fading at 1.30")


func test_result_ribbon_geometry_colors_contrast_and_pop_rise() -> void:
	# 颜色常量：倍率深版墨 + 亮 TINT 保留给形变 / FX；无朱砂结果红字。
	assert_eq(RESULT.GROW_INK, Color("#8a560c"))
	assert_eq(RESULT.SHRINK_INK, Color("#33605c"))
	assert_eq(RESULT.MULT_FALLBACK_INK, Color("#6b4a1a"))
	assert_eq(RESULT.GROW_OUTLINE_INK, Color("#5c3a06"))
	assert_eq(RESULT.SHRINK_OUTLINE_INK, Color("#1f3e3b"))
	assert_eq(ART.GROW_TINT, Color("#f2c659"), "bright grow tint kept for morph / FX only")
	assert_eq(ART.SHRINK_TINT, Color("#9fb0ab"), "bright shrink tint kept for morph / FX only")
	assert_eq(ART.mult_color(3, 1), RESULT.GROW_INK)
	assert_eq(ART.mult_color(1, 3), RESULT.SHRINK_INK)
	assert_eq(ART.mult_color(1, 1), RESULT.MULT_FALLBACK_INK)
	assert_eq(ART.mult_color(0, 3), RESULT.MULT_FALLBACK_INK)
	assert_eq(ART.mult_color(2, 2), RESULT.MULT_FALLBACK_INK)
	assert_eq(RESULT.mult_outline_color(RESULT.GROW_INK), RESULT.GROW_OUTLINE_INK)
	assert_eq(RESULT.mult_outline_color(RESULT.SHRINK_INK), RESULT.SHRINK_OUTLINE_INK)
	assert_eq(RESULT.mult_outline_color(RESULT.MULT_FALLBACK_INK), RESULT.MULT_FALLBACK_OUTLINE_INK)
	# 半透明纸芯（α 0.92）在最坏 5 种背景上的有效合成对比度：倍率字填充与描边都 ≥ 4.5:1。
	assert_almost_eq(RESULT.RIBBON_CORE_ALPHA, 0.92, 0.0001, "translucent core alpha")
	var backgrounds := [
		Color("#262c31"),  # 最坏暗格
		Color("#c4b795"),  # 亮格
		Color("#efe5cc"),  # 宣纸
		Color("#b04a2e"),  # 敦煌暗格
		Color("#8e938c"),  # 墨框暗格
	]
	for bg in backgrounds:
		var eff: Color = (bg as Color).lerp(RESULT.RIBBON_FILL, RESULT.RIBBON_CORE_ALPHA)
		assert_true(PALETTE.contrast_ratio(RESULT.GROW_INK, eff) >= 4.5,
			"× ink vs translucent card on %s >= 4.5" % (bg as Color).to_html(false))
		assert_true(PALETTE.contrast_ratio(RESULT.SHRINK_INK, eff) >= 4.5,
			"÷ ink vs translucent card on %s >= 4.5" % (bg as Color).to_html(false))
		assert_true(PALETTE.contrast_ratio(RESULT.MULT_FALLBACK_INK, eff) >= 4.5,
			"fallback ink vs translucent card on %s >= 4.5" % (bg as Color).to_html(false))
		assert_true(PALETTE.contrast_ratio(RESULT.GROW_OUTLINE_INK, eff) >= 4.5)
		assert_true(PALETTE.contrast_ratio(RESULT.SHRINK_OUTLINE_INK, eff) >= 4.5)
	var worst_bg: Color = Color("#262c31")
	var worst_eff: Color = worst_bg.lerp(RESULT.RIBBON_FILL, RESULT.RIBBON_CORE_ALPHA)
	var worst_grow := PALETTE.contrast_ratio(RESULT.GROW_INK, worst_eff)
	assert_true(worst_grow >= 4.5, "worst-case grow contrast >= 4.5 (got %.2f)" % worst_grow)
	assert_almost_eq(worst_grow, 4.56, 0.15, "worst-case grow contrast ~4.56:1")
	# 不透明纸面仍 ≥ 4.5（上界 sanity）。
	assert_true(PALETTE.contrast_ratio(RESULT.GROW_INK, RESULT.RIBBON_FILL) >= 4.5)
	# 细边框 / 羽化参数。
	assert_almost_eq(RESULT.RIBBON_BORDER_WIDTH_RATIO, 0.004, 0.0001, "outer ink line thinner")
	assert_almost_eq(RESULT.RIBBON_INNER_LINE_WIDTH_RATIO, 0.005, 0.0001, "inner gold line thinner")
	assert_almost_eq(maxf(1.0, 90.0 * RESULT.RIBBON_BORDER_WIDTH_RATIO), 1.0, 0.0001, "1px floor at small size")
	assert_eq(RESULT.FEATHER_LAYERS.size(), 4, "4 feather layers")
	for i in range(1, RESULT.FEATHER_LAYERS.size()):
		var outer: Dictionary = RESULT.FEATHER_LAYERS[i - 1]
		var inner: Dictionary = RESULT.FEATHER_LAYERS[i]
		assert_true(float(outer["grow"]) > float(inner["grow"]), "feather shrinks inward")
		assert_true(float(outer["alpha"]) < float(inner["alpha"]), "feather alpha rises inward")
	# 单行几何：w=90、center=(200,300) → cell=60。
	var center := Vector2(200.0, 300.0)
	var width := 90.0
	var layout := RESULT.result_text_layout(center, width)
	assert_false(layout.has("label_pos"), "no result label layout")
	assert_false(layout.has("label_size"), "no result label size")
	assert_false(layout.has("divider_y"), "no divider between label and multiplier")
	var ribbon: Rect2 = layout["ribbon"]
	assert_almost_eq(ribbon.position.x, 155.0, 0.0001)
	assert_almost_eq(ribbon.position.y, 332.4, 0.0001, "single-line card top = center.y + 0.36w")
	assert_almost_eq(ribbon.size.x, 90.0, 0.0001)
	assert_almost_eq(ribbon.size.y, 36.0, 0.0001, "single-line card height = 0.40w")
	assert_almost_eq((layout["mult_pos"] as Vector2).y, 358.86, 0.0001, "mult baseline 0.654w")
	assert_almost_eq(float(layout["mult_size"]), 23.4, 0.01, "mult size 0.26w")
	var gc: Vector2 = layout["group_center"]
	assert_almost_eq(gc.x, 200.0, 0.0001)
	assert_almost_eq(gc.y, 350.4, 0.0001, "group center 0.56w")
	# 牌顶 332.4：低于铜钱下缘 322.8（+9.6）且低于单位格底 330.0（+2.4）→ 不压铜钱也不压格底角标。
	var cell := width / 1.5
	var coin_bottom := center.y + 0.38 * cell
	var cell_bottom := center.y + 0.5 * cell
	assert_almost_eq(ribbon.position.y - coin_bottom, 9.6, 0.001, "card sits 0.1067w below coin bottom")
	assert_almost_eq(ribbon.position.y - cell_bottom, 2.4, 0.001, "card top clears cell-bottom badges")
	# 圆角多边形：4 角 × (segments+1) 点，全部落在矩形内。
	var pts := RESULT._rounded_rect(ribbon, width * RESULT.RIBBON_RADIUS)
	assert_eq(pts.size(), 4 * (RESULT.ROUNDED_SEGMENTS + 1))
	for p in pts:
		var v: Vector2 = p
		assert_true(v.x >= ribbon.position.x - 0.001 and v.x <= ribbon.end.x + 0.001)
		assert_true(v.y >= ribbon.position.y - 0.001 and v.y <= ribbon.end.y + 0.001)
	# pop：0.62=0.90、0.70=1.05、0.82=1.00，之后恒 1.00；0.62 前取 0.90。
	assert_almost_eq(RESULT.result_pop_scale(0.62), 0.90, 0.0001)
	assert_almost_eq(RESULT.result_pop_scale(0.70), 1.05, 0.0001)
	assert_almost_eq(RESULT.result_pop_scale(0.82), 1.0, 0.0001)
	assert_almost_eq(RESULT.result_pop_scale(0.90), 1.0, 0.0001)
	assert_almost_eq(RESULT.result_pop_scale(0.50), 0.90, 0.0001)
	assert_true(RESULT.result_pop_scale(0.66) > 0.90 and RESULT.result_pop_scale(0.66) < 1.05)
	# rise：0.62=+0.045w（向下）、0.72=0，之后恒 0；0.67 介于两者之间。
	assert_almost_eq(RESULT.result_rise_offset(0.62, width), width * 0.045, 0.0001)
	assert_almost_eq(RESULT.result_rise_offset(0.72, width), 0.0, 0.0001)
	assert_almost_eq(RESULT.result_rise_offset(0.90, width), 0.0, 0.0001)
	var mid := RESULT.result_rise_offset(0.67, width)
	assert_true(mid > 0.0 and mid < width * 0.045, "rise eases out between 0.62 and 0.72")
	# 传入避让后的 plate_rect：文字/组中心/牌都跟随新牌位（不再固定于铜钱正下方）。
	var plate := Rect2(550.0, 200.0, 90.0, 36.0)
	var placed := RESULT.result_text_layout(center, width, plate)
	assert_eq(placed["ribbon"], plate)
	assert_almost_eq(float(placed["text_x"]), 550.0, 0.0001, "text box left = plate left")
	assert_almost_eq(float(placed["text_width"]), 90.0, 0.0001, "text box width = plate width")
	assert_almost_eq((placed["mult_pos"] as Vector2).y, 200.0 + 36.0 * 0.735, 0.0001)
	assert_eq(placed["group_center"], Vector2(595.0, 218.0), "pop/rise center follows plate center")


func _block(center: Vector2, cell: float) -> Rect2:
	return Rect2(center - Vector2(cell, cell) * 0.5, Vector2(cell, cell))


func test_result_plate_placement_empty_board_defaults_down() -> void:
	var cell := 100.0
	var center := Vector2(400.0, 400.0)
	var board := Rect2(0.0, 0.0, 800.0, 800.0)
	var res := PLACEMENT.place_result_plate(center, cell, [], board)
	assert_eq(str(res["direction"]), "down", "empty board -> default directly below")
	assert_false(bool(res["fallback"]), "primary candidate, not fallback")
	assert_true(bool(res["within_board"]), "inside board")
	assert_almost_eq(float(res["overlap_area"]), 0.0, 0.0001)
	var rect: Rect2 = res["rect"]
	assert_almost_eq(rect.size.x, cell * 1.5, 0.0001, "plate width 1.5 cell")
	assert_almost_eq(rect.size.y, cell * 0.6, 0.0001, "plate height 0.60 cell")
	assert_almost_eq(rect.position.x, center.x - cell * 0.75, 0.0001)
	assert_almost_eq(rect.position.y, center.y + cell * 0.54, 0.0001, "0.04 cell gap below cell edge")
	# 无 board_rect 时同样默认正下、不判出界。
	var no_board := PLACEMENT.place_result_plate(center, cell, [])
	assert_eq(str(no_board["direction"]), "down")
	assert_true(bool(no_board["within_board"]))


func test_result_plate_placement_avoids_adjacent_pieces_like_screenshot() -> void:
	var cell := 100.0
	var board := Rect2(0.0, 0.0, 800.0, 800.0)
	var upper := Vector2(400.0, 300.0)  # coin lands here (attack target/source)
	var lower := Vector2(400.0, 400.0)  # adjacent luan_shen below
	var blocked := [_block(upper, cell), _block(lower, cell)]
	var res := PLACEMENT.place_result_plate(upper, cell, blocked, board)
	var rect: Rect2 = res["rect"]
	assert_eq(str(res["direction"]), "up", "below blocked by adjacent piece -> above")
	assert_false(bool(res["fallback"]))
	assert_almost_eq(float(res["overlap_area"]), 0.0, 0.0001, "does not overlap either piece")
	for b in blocked:
		assert_false(rect.grow(cell * 0.02).intersects(b), "plate clears adjacent pieces")
	# 上/右/左也被占：改用右下对角位（仍不压任何棋子）。
	var extra := [
		_block(Vector2(400.0, 200.0), cell), _block(Vector2(500.0, 300.0), cell),
		_block(Vector2(300.0, 300.0), cell),
	]
	var crowded: Array = blocked.duplicate()
	crowded.append_array(extra)
	var dres := PLACEMENT.place_result_plate(upper, cell, crowded, board)
	var drect: Rect2 = dres["rect"]
	assert_eq(str(dres["direction"]), "down_right", "falls to next priority diagonal")
	assert_false(bool(dres["fallback"]))
	assert_almost_eq(float(dres["overlap_area"]), 0.0, 0.0001)
	for b in crowded:
		assert_false(drect.grow(cell * 0.02).intersects(b), "diagonal plate clears every piece")
	# 180° 翻转视角：遮挡矩形已是翻转后的全局位置（原下方棋子变到上方），仍不遮挡。
	var flipped_upper := Vector2(400.0, 400.0)
	var flipped_below_view := Vector2(400.0, 300.0)  # luan rendered above in flipped view
	var flipped_blocked := [_block(flipped_upper, cell), _block(flipped_below_view, cell)]
	var fres := PLACEMENT.place_result_plate(flipped_upper, cell, flipped_blocked, board)
	assert_eq(str(fres["direction"]), "down", "flipped view: below is clear -> down")
	var frect: Rect2 = fres["rect"]
	for b in flipped_blocked:
		assert_false(frect.grow(cell * 0.02).intersects(b), "flipped view plate still clears pieces")


func test_result_plate_placement_grid_search_and_min_overlap_fallback() -> void:
	var cell := 100.0
	var center := Vector2(400.0, 400.0)
	var big_board := Rect2(-1000.0, -1000.0, 2000.0, 2000.0)
	var size := Vector2(cell * PLACEMENT.PLATE_WIDTH_RATIO, cell * PLACEMENT.PLATE_HEIGHT_RATIO)
	# 把 8 个主候选位置都堵上（用主候选自身作为遮挡）→ 走网格搜索，仍 free 且不重叠。
	var primary := PLACEMENT._primary_candidates(center, cell, size)
	var blocked: Array = []
	for item in primary:
		blocked.append((item["rect"] as Rect2).grow(cell * 0.03))
	var gres := PLACEMENT.place_result_plate(center, cell, blocked, big_board)
	assert_eq(str(gres["direction"]), "grid", "all 8 primary blocked -> grid search")
	assert_false(bool(gres["fallback"]), "grid found a free in-board spot")
	assert_almost_eq(float(gres["overlap_area"]), 0.0, 0.0001)
	var grect: Rect2 = gres["rect"]
	for b in blocked:
		assert_false(grect.grow(cell * 0.02).intersects(b), "grid plate clears all blocked rects")
	# 被完全包围（整个棋盘都是遮挡）→ 兜底选重叠面积最小者，且确定性可复现。
	var full_board := Rect2(0.0, 0.0, 800.0, 800.0)
	var full_block := [Rect2(-100.0, -100.0, 1000.0, 1000.0)]
	var fres := PLACEMENT.place_result_plate(center, cell, full_block, full_board)
	assert_true(bool(fres["fallback"]), "all blocked -> fallback")
	assert_true(float(fres["overlap_area"]) > 0.0, "fallback reports overlap area")
	var fres2 := PLACEMENT.place_result_plate(center, cell, full_block, full_board)
	assert_eq(fres["rect"], fres2["rect"], "fallback deterministic")
	assert_eq(str(fres["direction"]), str(fres2["direction"]))
	assert_almost_eq(
		(fres["rect"] as Rect2).get_area(), size.x * size.y, 0.0001, "plate size unchanged"
	)
	# 棋盘太小且 primary 均出界但 free → 返回首选方位并标 fallback（仍不重叠）。
	var tiny_board := Rect2(48.0, 48.0, 4.0, 4.0)
	var ores := PLACEMENT.place_result_plate(Vector2(50.0, 50.0), 40.0, [], tiny_board)
	assert_true(bool(ores["fallback"]), "free but outside tiny board -> fallback flag")
	assert_false(bool(ores["within_board"]))
	assert_almost_eq(float(ores["overlap_area"]), 0.0, 0.0001)


func test_placement_local_rect_from_global_with_rotation_and_translation() -> void:
	# 180° 旋转 + 平移的 FX 逆变换：矩形两角变换后仍得到正向 Rect2（尺寸不变、位置正确）。
	var inv := Transform2D(PI, Vector2(800.0, 600.0))
	var g := Rect2(10.0, 20.0, 30.0, 40.0)
	var local := PLACEMENT.local_rect_from_global(inv, g)
	assert_almost_eq(local.position.x, 760.0, 0.001, "180° rotated rect x = 800 - (10+30)")
	assert_almost_eq(local.position.y, 540.0, 0.001, "180° rotated rect y = 600 - (20+40)")
	assert_almost_eq(local.size.x, 30.0, 0.001)
	assert_almost_eq(local.size.y, 40.0, 0.001)
	var shift := Transform2D(0.0, Vector2(-100.0, -50.0))
	assert_eq(PLACEMENT.local_rect_from_global(shift, g), Rect2(-90.0, -30.0, 30.0, 40.0),
		"translation maps both corners then normalizes")
	# 正变换 + 逆变换往返回到原矩形。
	var back := PLACEMENT.local_rect_from_global(inv, PLACEMENT.local_rect_from_global(inv.affine_inverse(), g))
	assert_almost_eq(back.position.x, g.position.x, 0.001)
	assert_almost_eq(back.position.y, g.position.y, 0.001)
	assert_almost_eq(back.size.x, g.size.x, 0.001)
	assert_almost_eq(back.size.y, g.size.y, 0.001)


func test_fx_play_collects_unit_views_and_places_plate_without_overlap() -> void:
	var cell := 100.0
	var board := FakePlacementBoard.new()
	board.origin = Vector2(100.0, 100.0)
	board.cell_size = cell
	var upper_cell := Vector2i(3, 4)
	var lower_cell := Vector2i(3, 5)
	var upper_rect := board.cell_global_rect(upper_cell).grow(-2.0)
	var lower_rect := board.cell_global_rect(lower_cell).grow(-2.0)
	var v_upper := FakeViewRect.new()
	v_upper.rect = upper_rect
	var v_lower := FakeViewRect.new()
	v_lower.rect = lower_rect
	board._unit_views = {"enemy": v_upper, "luan": v_lower}
	var fx = FX.new()
	fx.play(board, board.cell_global_center(upper_cell), cell, "heads", "×3",
		board.unit_edge_point("luan", Vector2.UP),
		{"morph_unit_id": "luan", "morph_kind": "grow", "num": 3, "den": 1})
	assert_eq(fx._blocked_rects.size(), 2, "both unit view rects collected")
	var expected_board := board.cell_global_rect(Vector2i(0, 0)).merge(
		board.cell_global_rect(Vector2i(7, 7)))
	assert_eq(fx._board_rect, expected_board, "board rect = corner cells union")
	var expected: Dictionary = PLACEMENT.place_result_plate(
		fx._center, cell, fx._blocked_rects, fx._board_rect)
	assert_eq(fx._plate_rect, expected["rect"], "FX plate_rect equals placement result")
	assert_eq(str(expected["direction"]), "up", "adjacent luan below blocks default down -> up")
	for b in [upper_rect, lower_rect]:
		assert_false((fx._plate_rect as Rect2).grow(cell * 0.02).intersects(b),
			"plate clears real unit view rect")
	fx.cancel_play()
	fx.free()
	# 180° 翻转视角：视图矩形位于翻转后的全局格位（另一枚在上、落点在下）→ 牌落到下方空位不压棋子。
	var board2 := FakePlacementBoard.new()
	board2.origin = Vector2(100.0, 100.0)
	board2.cell_size = cell
	var top_rect := board2.cell_global_rect(Vector2i(3, 3)).grow(-2.0)
	var bottom_rect := board2.cell_global_rect(upper_cell).grow(-2.0)
	var vt := FakeViewRect.new()
	vt.rect = top_rect
	var vb := FakeViewRect.new()
	vb.rect = bottom_rect
	board2._unit_views = {"luan": vt, "enemy": vb}
	var fx2 = FX.new()
	fx2.play(board2, board2.cell_global_center(upper_cell), cell, "tails", "÷3",
		board2.unit_edge_point("enemy", Vector2.UP),
		{"morph_unit_id": "luan", "morph_kind": "shrink", "num": 1, "den": 3})
	assert_eq(fx2._blocked_rects.size(), 2)
	assert_eq(fx2._plate_rect,
		PLACEMENT.place_result_plate(fx2._center, cell, fx2._blocked_rects, fx2._board_rect)["rect"])
	assert_true((fx2._plate_rect as Rect2).position.y > board2.cell_global_rect(upper_cell).end.y,
		"flipped view: plate placed below the lower piece")
	for b in [top_rect, bottom_rect]:
		assert_false((fx2._plate_rect as Rect2).grow(cell * 0.02).intersects(b),
			"flipped view plate clears both pieces")
	fx2.cancel_play()
	fx2.free()


func test_result_plate_not_drawn_when_mult_empty() -> void:
	assert_eq(ART.multiplier_text(1, 1), "", "1:1 has no multiplier text")
	assert_eq(ART.multiplier_text(0, 3), "", "invalid has no multiplier text")
	# mult 为空时应在画任何牌/字前早退：传 null canvas 不报错（若仍画牌会访问 canvas 报错）。
	RESULT.draw_result(null, Vector2(200.0, 300.0), 90.0, "heads", "", 1.0, ART.coin_font())
	ART.draw_result(null, Vector2(200.0, 300.0), 90.0, "heads", "", 1.0, ART.coin_font())
	# 有字时布局仍可用（负面对照：先确认参数可被调用）。
	var layout := RESULT.result_text_layout(Vector2(200.0, 300.0), 90.0)
	assert_true(layout["ribbon"] is Rect2)
