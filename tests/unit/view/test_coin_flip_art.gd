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
## - 红字独立时间轴（D5）：DURATION 1.15 / 0.62–0.66 淡入 / 0.66–1.06 全显 0.40s / 1.06–1.15 淡出，
##   铜钱/FX fade_alpha 仍 0.88–1.00 与红字 alpha 解耦。

const FACE := preload("res://scripts/art/coin_flip_face_art.gd")
const ART := preload("res://scripts/art/coin_flip_art.gd")
const FX := preload("res://scripts/board/coin_flip_fx.gd")
const PALETTE := preload("res://scripts/art/coin_flip_tails_palette.gd")
const RIM := preload("res://scripts/art/coin_flip_rim_art.gd")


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
	var vs_seal := absf(wrapf(PALETTE.hue_deg(active["base"]) - PALETTE.hue_deg(ART.SEAL), -180.0, 180.0))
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
	assert_true(tails_pal["glyph"] != ART.SEAL and tails_pal["glyph"] != ART.GROW_TINT)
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
	# 正/反两字仍为既有的「正 / 反」，大字标签朱砂不变。
	assert_eq(ART.HEADS_GLYPH, "正")
	assert_eq(ART.TAILS_GLYPH, "反")
	assert_eq(ART.SEAL, Color("#a64230"), "positive/negative label stays cinnabar")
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
	assert_almost_eq(FX.DURATION, 1.15, 0.0001, "total 1.15s unchanged")
	assert_almost_eq(FX.RESULT_FADE_IN_START, 0.62, 0.0001, "D5: result starts at LAND_END")
	assert_almost_eq(FX.RESULT_FADE_IN_END, 0.66, 0.0001)
	assert_almost_eq(FX.RESULT_HOLD_END, 1.06, 0.0001)
	assert_almost_eq(FX.TOSS_END, 0.35, 0.0001)
	assert_almost_eq(FX.LAND_END, 0.62, 0.0001)
	assert_almost_eq(FX.PEAK_END, 0.72, 0.0001)
	assert_almost_eq(FX.MORPH_RESTORE_END, 0.94, 0.0001)
	assert_almost_eq(FX.FADE_START, 0.88, 0.0001)
	assert_almost_eq(FX.FADE_END, 1.0, 0.0001)
	assert_almost_eq(FX.FX_SPAN, 0.15, 0.0001)
	# 0–0.62 全程红字为 0（0.35 / 0.61 不可见）。
	for i in range(0, 63):
		assert_almost_eq(FX.result_alpha(float(i) * 0.01), 0.0, 0.0001, "hidden until landing")
	# 0.62–0.66 线性 0→1；0.66–1.06 恒 1（全显 0.40s）；1.06–1.15 线性 1→0。
	assert_almost_eq(FX.result_alpha(0.62), 0.0, 0.0001)
	assert_almost_eq(FX.result_alpha(0.64), 0.5, 0.001, "fade-in midpoint")
	assert_almost_eq(FX.result_alpha(0.66), 1.0, 0.0001)
	assert_almost_eq(FX.result_alpha(0.80), 1.0, 0.0001)
	assert_almost_eq(FX.result_alpha(1.06), 1.0, 0.0001, "full hold ends at 1.06")
	assert_almost_eq(FX.result_alpha(1.105), 0.5, 0.005, "fade-out midpoint")
	assert_almost_eq(FX.result_alpha(1.15), 0.0, 0.0001)
	assert_almost_eq(FX.RESULT_HOLD_END - FX.RESULT_FADE_IN_END, 0.40, 0.0001, "0.40s full hold")
	# 铜钱/FX alpha 仍 0.88–1.00 淡出：1.06 铜钱已透明、红字仍全显（解耦）。
	assert_almost_eq(FX.fade_alpha(0.80), 1.0, 0.0001)
	assert_almost_eq(FX.fade_alpha(1.0), 0.0, 0.0001)
	assert_almost_eq(FX.fade_alpha(1.06), 0.0, 0.0001)
	var fading := FX.result_alpha(1.12)
	assert_true(fading > 0.0 and fading < 1.0, "red label fading at 1.12")
