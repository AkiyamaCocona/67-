extends TestCase

## 关键词印章：固定顺序、槽位上限、溢出省略号、印章留在令牌内且互不重叠。只测纯几何。

const Stamps := preload("res://scripts/art/keyword_stamps.gd")
const MARKS := preload("res://scripts/art/piece_art_marks.gd")


func test_stamp_frame_grew_ten_percent_twice() -> void:
	# 红框边长 0.16 → 0.176 → 0.1936（连续两次 +10%），菱形对角线 = 0.1936√2 ≈ 0.2738s。
	assert_ge(Stamps.STAMP_SIZE, 0.19, "stamp side grew ten percent again from 0.176")
	assert_le(Stamps.STAMP_SIZE, 0.196, "stamp side stays near 0.1936")
	assert_almost_eq(
		Stamps.STAMP_SIZE * sqrt(2.0), 0.2738, 0.001,
		"diamond diagonal follows the larger square side"
	)


func test_visible_keywords_follow_fixed_order() -> void:
	var shown := Stamps.visible_keywords({"thorns": 2, "taunt": 1, "divine_shield": 1})
	assert_eq(shown, ["divine_shield", "taunt", "thorns"], "ordered by ORDER")


func test_visible_keywords_ignore_zero_and_unknown() -> void:
	var shown := Stamps.visible_keywords({"taunt": 0, "mystery": 3, "windfury": 1})
	assert_eq(shown, ["windfury"], "zero layers and unknown ids are skipped")


func test_visible_keywords_cap_at_max() -> void:
	assert_eq(
		Stamps.MAX_STAMPS,
		int(Stamps.COLUMN_CAPACITY[0]) + int(Stamps.COLUMN_CAPACITY[1]),
		"cap equals the two column capacities"
	)
	var everything: Dictionary = {}
	for keyword_id in Stamps.ORDER:
		everything[keyword_id] = 1
	var shown := Stamps.visible_keywords(everything)
	assert_eq(
		shown.size(), Stamps.MAX_STAMPS - 1,
		"overflow keeps one slot free for the ellipsis"
	)


func test_overflow_only_above_max() -> void:
	var five := {
		"divine_shield": 1, "taunt": 1, "windfury": 1,
		"lifesteal": 1, "thorns": 2,
	}
	assert_false(Stamps.has_overflow(five), "exactly five fits")
	five["first_strike"] = 1
	assert_true(Stamps.has_overflow(five), "six triggers the ellipsis")
	assert_false(
		Stamps.has_overflow({"divine_shield": 0, "taunt": 1}),
		"zero layers do not count"
	)


func test_sick_mode_caps_at_four_and_ellipsis_uses_right_top_slot() -> void:
	assert_eq(Stamps.max_stamps(false), Stamps.MAX_STAMPS, "no hourglass keeps five")
	assert_eq(Stamps.max_stamps(true), Stamps.SICK_MAX_STAMPS, "hourglass caps at four")
	assert_eq(Stamps.overflow_slot(false), 4, "plain overflow sits in the right-bottom slot")
	assert_eq(Stamps.overflow_slot(true), 3, "sick overflow sits in the right-top slot")
	var four := {
		"divine_shield": 1, "taunt": 1, "windfury": 1, "lifesteal": 1,
	}
	assert_false(Stamps.has_overflow(four, true), "four fits with the hourglass")
	assert_eq(Stamps.visible_keywords(four, true).size(), 4, "four stamps are shown")
	four["thorns"] = 2
	assert_true(Stamps.has_overflow(four, true), "five overflows with the hourglass")
	assert_eq(
		Stamps.visible_keywords(four, true),
		["windfury", "lifesteal", "thorns"],
		"recent three survive; the right-top slot becomes the ellipsis"
	)
	assert_false(
		Stamps.has_overflow({"taunt": 0, "windfury": 1}, true),
		"zero layers still do not count with the hourglass"
	)


func test_right_column_y_depends_on_the_hourglass() -> void:
	var s := 100.0
	var token := Rect2(0.0, 0.0, s, s)
	assert_almost_eq(
		Stamps.stamp_center(token, s, 3, false).y / s, 0.27, 0.0001,
		"without hourglass the first right stamp sits at 0.27"
	)
	assert_almost_eq(
		Stamps.stamp_center(token, s, 4, false).y / s, 0.525, 0.0001,
		"without hourglass the second right stamp sits at 0.525"
	)
	assert_almost_eq(
		Stamps.stamp_center(token, s, 3, true).y / s, 0.42, 0.0001,
		"with hourglass the single right stamp stays at 0.42"
	)
	var hourglass_center := MARKS.hourglass_center(token, s)
	var hourglass_radius := MARKS.hourglass_outer_radius(s)
	var sick_rect := Stamps.stamp_rect(token, s, Stamps.overflow_slot(true), true)
	assert_ge(
		_rect_circle_gap(sick_rect, hourglass_center, hourglass_radius), -s * 0.007,
		"sick-mode right slot only grazes the hourglass"
	)
	var hp_zone := Rect2(Vector2(s * 0.79, s * 0.79), Vector2(s * 0.21, s * 0.21))
	assert_false(
		Stamps.stamp_rect(token, s, 4, false).intersects(hp_zone),
		"moved-up right-bottom stamp clears the HP digit zone"
	)


func test_overflow_dots_stay_inside_the_seal() -> void:
	assert_eq(Stamps.OVERFLOW_DOT_OFFSETS.size(), 3, "a vertical ellipsis has three dots")
	var total := 0.0
	for offset in Stamps.OVERFLOW_DOT_OFFSETS:
		total += float(offset)
		assert_le(
			absf(float(offset)) + float(Stamps.OVERFLOW_DOT_RADIUS), 0.40,
			"upright dot column stays inside the diamond frame"
		)
	assert_almost_eq(total, 0.0, 0.0001, "dots are stacked around the center")


func test_glyph_pixels_hold_steady_while_the_frame_grows() -> void:
	# 边长再 +10% 后比例由 1.40 下调到 1.273，汉字像素大小与上一版基本不变，
	# 避免行距缩小后汉字互压、上标探出令牌。带数值与单字共用居中基准。
	for raw_s in [84.75, 96.0, 110.35, 160.0]:
		var s := float(raw_s)
		var side := Stamps.STAMP_SIZE * s
		var glyph_px := Stamps.glyph_font_size(side)
		var previous_px := int(round(0.176 * 1.40 * s))
		assert_le(
			absf(float(glyph_px - previous_px)), 1.0,
			"s=%s glyph pixel size holds steady with the larger frame" % str(s)
		)
		var single := Stamps.glyph_anchor(false, side)
		var valued := Stamps.glyph_anchor(true, side)
		assert_almost_eq(single.length(), 0.0, 0.0001, "single glyph centered in diamond")
		assert_almost_eq(
			valued.length(), 0.0, 0.0001,
			"value keyword glyph stays centered in the diamond too"
		)
		assert_almost_eq(
			(valued - single).length(), 0.0, 0.0001,
			"single and value glyphs share the same centered baseline"
		)


func test_diamond_frame_rotates_45_degrees_while_glyphs_stay_upright() -> void:
	assert_almost_eq(Stamps.DIAMOND_ANGLE, PI * 0.25, 0.0001, "frame rotates 45 degrees")
	var s := 100.0
	var token := Rect2(0.0, 0.0, s, s)
	var side := Stamps.STAMP_SIZE * s
	for i in Stamps.MAX_STAMPS:
		assert_almost_eq(
			Stamps.stamp_angle(i) - Stamps.DIAMOND_ANGLE, Stamps.stamp_tilt(i), 0.0001,
			"diamond keeps the subtle hand tilt"
		)
		var corners := Stamps.stamp_corners(token, s, i)
		assert_eq(corners.size(), 4, "diamond has four corners")
		assert_almost_eq(
			corners[1].distance_to(corners[0]), side, 0.001,
			"diamond keeps the square side length"
		)
		assert_almost_eq(
			corners[2].distance_to(corners[0]), side * sqrt(2.0), 0.001,
			"diagonal equals side × √2"
		)
		var bounds := Stamps.stamp_rect(token, s, i)
		for corner in corners:
			assert_true(bounds.grow(0.001).has_point(corner), "stamp_rect bounds diamond corners")
		var center := Stamps.stamp_center(token, s, i)
		assert_almost_eq(
			Stamps.glyph_rect(token, s, i, true).get_center().distance_to(center), 0.0,
			0.0001, "glyph stays upright and centered (not rotated with the diamond)"
		)


func test_value_is_a_smaller_superscript_at_upper_right() -> void:
	assert_ge(Stamps.VALUE_SCALE, 0.5, "superscript is not tiny")
	assert_le(Stamps.VALUE_SCALE, 0.6, "superscript is clearly smaller than the glyph")
	for raw_s in [84.75, 110.35]:
		var s := float(raw_s)
		var side := Stamps.STAMP_SIZE * s
		var glyph := Stamps.glyph_font_size(side)
		var digit := Stamps.value_font_size(side)
		assert_lt(float(digit), float(glyph), "digit is smaller than the glyph")
		assert_le(
			float(digit) / float(glyph), 0.65,
			"rounding keeps the digit clearly smaller than the glyph"
		)
		var anchor := Stamps.glyph_anchor(true, side)
		var sup := Stamps.value_anchor(side)
		assert_gt(sup.x, anchor.x, "superscript sits to the right of the glyph")
		assert_lt(sup.y, anchor.y, "superscript sits above the glyph")
		assert_lt(sup.y, 0.0, "superscript sits above the seal center")
		var lift := (anchor.y - sup.y) / float(glyph)
		assert_ge(lift, 0.10, "superscript lifts clear of the glyph center")
		assert_le(lift, 0.35, "superscript stays near the glyph, not high above it")
		var zero_token := Rect2(0.0, 0.0, s, s)
		var sup_rect := Stamps.value_rect(zero_token, s, 0)
		var glyph_rect := Stamps.glyph_rect(zero_token, s, 0, true)
		var seal_center := Stamps.stamp_center(zero_token, s, 0)
		assert_almost_eq(
			glyph_rect.get_center().x, seal_center.x, 0.0001,
			"value glyph is horizontally centered in the seal"
		)
		assert_almost_eq(
			glyph_rect.get_center().y, seal_center.y, 0.0001,
			"value glyph is vertically centered in the seal"
		)
		assert_ge(
			sup_rect.position.y, glyph_rect.position.y - 0.05 * float(glyph),
			"digit top does not rise far above the glyph top"
		)


func test_glyph_and_superscript_stay_inside_the_token() -> void:
	for raw_s in [84.75, 96.0, 110.35]:
		var s := float(raw_s)
		var token := Rect2(0.0, 0.0, s, s)
		var plaque := Rect2(Vector2(s, s) * 0.02, Vector2(s, s) * 0.96)
		var diamond_half := Stamps.STAMP_SIZE * s / sqrt(2.0)
		for i in Stamps.MAX_STAMPS:
			var plain := Stamps.glyph_rect(token, s, i, false)
			var valued := Stamps.glyph_rect(token, s, i, true)
			var sup := Stamps.value_rect(token, s, i)
			assert_true(token.encloses(plain), "plain glyph %d stays in token" % i)
			assert_true(token.encloses(valued), "value glyph %d stays in token" % i)
			assert_true(token.encloses(sup), "superscript %d stays in token" % i)
			# 汉字仍收在金框内；右列上标按新口径允许压金框线/少量探出，只要求留在令牌内。
			assert_true(plaque.encloses(plain), "plain glyph %d stays in the gold frame" % i)
			assert_true(plaque.encloses(valued), "value glyph %d stays in the gold frame" % i)
			var center := Stamps.stamp_center(token, s, i)
			var corner := valued.end - center
			assert_gt(
				absf(corner.x) + absf(corner.y), diamond_half,
				"glyph %d is allowed to overflow the diamond frame" % i
			)


func test_columns_hug_outer_frame_and_rows_are_spaced() -> void:
	# 列保持对称外移；新菱形对角线 0.2738s 大于两列行距（0.243 / 0.255），
	# 相邻红框允许纵向交叠，但汉字墨迹仍必须互不重叠。跨列红框永不重叠。
	assert_lt(float(Stamps.COLUMN_X[0]), 0.16, "left column moves outward")
	assert_gt(float(Stamps.COLUMN_X[1]), 0.84, "right column moves outward")
	assert_almost_eq(
		float(Stamps.COLUMN_X[0]) + float(Stamps.COLUMN_X[1]), 1.0, 0.0001,
		"two columns stay symmetric around the token center"
	)
	assert_almost_eq(float(Stamps.STAMP_PITCH[0]), 0.25, 0.0001, "left pitch is 0.25")
	assert_almost_eq(float(Stamps.STAMP_PITCH[1]), 0.255, 0.0001, "right pitch held")
	assert_gt(
		Stamps.STAMP_SIZE * sqrt(2.0), float(Stamps.STAMP_PITCH[0]),
		"diamond diagonal now exceeds the row pitch"
	)
	for raw_s in [84.75, 96.0, 110.35]:
		var s := float(raw_s)
		var token := Rect2(0.0, 0.0, s, s)
		var plaque := Rect2(Vector2(s, s) * 0.02, Vector2(s, s) * 0.96)
		var left_min := INF
		var right_max := -INF
		var pokes_frame := false
		var frames_overlap := false
		for i in Stamps.MAX_STAMPS:
			var diamond := Stamps.stamp_rect(token, s, i)
			assert_true(
				token.grow(s * 0.01).encloses(diamond),
				"s=%s diamond %d stays in/near the token" % [str(s), i]
			)
			if not plaque.encloses(diamond):
				pokes_frame = true
			if Stamps.stamp_slot(i).x == 0:
				left_min = minf(left_min, diamond.position.x)
			else:
				right_max = maxf(right_max, diamond.end.x)
		assert_true(pokes_frame, "s=%s larger frames may press/exceed the gold frame" % str(s))
		assert_lt(
			left_min, plaque.position.x + s * 0.04,
			"s=%s left column hugs the outer frame" % str(s)
		)
		assert_gt(
			right_max, plaque.end.x - s * 0.04,
			"s=%s right column hugs the outer frame" % str(s)
		)
		for col in 2:
			var prev_diamond := Rect2()
			var prev_glyph := Rect2()
			for i in Stamps.MAX_STAMPS:
				if Stamps.stamp_slot(i).x != col:
					continue
				var diamond := Stamps.stamp_rect(token, s, i)
				var glyph := Stamps.glyph_rect(token, s, i, i == 2 or i == 4)
				if prev_diamond.size.x > 0.0:
					if prev_diamond.intersects(diamond):
						frames_overlap = true
					assert_false(
						prev_glyph.intersects(glyph),
						"s=%s column %d adjacent glyphs do not overlap" % [str(s), col]
					)
					assert_ge(
						glyph.position.y - prev_glyph.end.y, s * 0.008,
						"s=%s column %d keeps a visible glyph gap" % [str(s), col]
					)
				prev_diamond = diamond
				prev_glyph = glyph
		assert_true(frames_overlap, "s=%s adjacent diamonds intentionally overlap" % str(s))
		for i in Stamps.MAX_STAMPS:
			for j in range(i + 1, Stamps.MAX_STAMPS):
				if Stamps.stamp_slot(i).x == Stamps.stamp_slot(j).x:
					continue
				assert_false(
					Stamps.stamp_rect(token, s, i).intersects(Stamps.stamp_rect(token, s, j)),
					"s=%s cross-column diamonds %d and %d never overlap" % [str(s), i, j]
				)


func test_superscript_clears_previous_stamp_in_same_column() -> void:
	# 同列第二/三枚的上标紧贴本字右上角，但仍不能与上一枚印章的汉字重叠。
	for raw_s in [84.75, 110.35]:
		var s := float(raw_s)
		var token := Rect2(0.0, 0.0, s, s)
		for i in [2, 4]:
			var sup := Stamps.value_rect(token, s, i)
			for above_has_value in [false, true]:
				var above := Stamps.glyph_rect(token, s, i - 1, above_has_value)
				assert_false(
					above.intersects(sup),
					"slot %d superscript clears the glyph above (valued=%s)" % [
						i, str(above_has_value)
					]
				)


func test_diamonds_text_clear_badges_star_and_hourglass() -> void:
	# 沙漏存在即 sick 模式：只显示 4 印（左 3 右 1），右列停在 0.42s 避开沙漏。
	# 新口径：红框可以压金框线、压 HP/ATK 徽记底图（徽记绘制在印章上层，数字仍清晰），
	# 但汉字/上标不能盖住 HP/ATK 数字区与召唤失调沙漏；星牌可轻压、汉字不盖。
	for raw_s in [84.75, 96.0, 110.35]:
		var s := float(raw_s)
		var token := Rect2(0.0, 0.0, s, s)
		var hp_zone := Rect2(Vector2(s * 0.79, s * 0.79), Vector2(s * 0.21, s * 0.21))
		var atk_zone := Rect2(Vector2(0.0, s * 0.79), Vector2(s * 0.21, s * 0.21))
		var hourglass_center := MARKS.hourglass_center(token, s)
		var hourglass_radius := MARKS.hourglass_outer_radius(s)
		var star_radius := s * 0.042
		var star_gap := s * 0.078
		for i in Stamps.max_stamps(true):
			var diamond := Stamps.stamp_rect(token, s, i, true)
			# 沙漏绘制在印章下层：新菱形半对角线 0.137s 后红框与沙漏描边最多相切约 0.006s，
			# 允许红框轻微压到沙漏边（按指示 sick 单印 y 保持 0.42 不动）；
			# 汉字/上标仍必须完全避开沙漏。星牌在中央、两列远离，不重叠。
			assert_ge(
				_diamond_circle_gap(token, s, i, hourglass_center, hourglass_radius, true),
				-s * 0.007,
				"s=%s diamond %d only grazes the hourglass" % [str(s), i]
			)
			for count in [1, 2, 3]:
				var plate_w := star_gap * float(count) + star_radius * 2.0
				var plate := Rect2(
					Vector2(s * 0.5 - plate_w * 0.5, s * 0.128 - star_radius * 1.35),
					Vector2(plate_w, star_radius * 2.7)
				)
				assert_false(
					diamond.intersects(plate),
					"s=%s diamond %d clears the %d-star plate" % [str(s), i, count]
				)
			for has_value in [false, true]:
				var glyph := Stamps.glyph_rect(token, s, i, has_value, true)
				assert_false(glyph.intersects(hp_zone), "glyph %d clears HP digits" % i)
				assert_false(glyph.intersects(atk_zone), "glyph %d clears ATK digits" % i)
				assert_gt(
					_rect_circle_gap(glyph, hourglass_center, hourglass_radius), 0.0,
					"s=%s glyph %d clears the hourglass circle" % [str(s), i]
				)
				for count in [1, 2, 3]:
					var plate_w2 := star_gap * float(count) + star_radius * 2.0
					var plate2 := Rect2(
						Vector2(s * 0.5 - plate_w2 * 0.5, s * 0.128 - star_radius * 1.35),
						Vector2(plate_w2, star_radius * 2.7)
					)
					assert_false(glyph.intersects(plate2), "glyph %d clears star plate" % i)
			var sup := Stamps.value_rect(token, s, i, true)
			assert_false(sup.intersects(hp_zone), "superscript %d clears HP digits" % i)
			assert_false(sup.intersects(atk_zone), "superscript %d clears ATK digits" % i)
			assert_gt(
				_rect_circle_gap(sup, hourglass_center, hourglass_radius), 0.0,
				"s=%s superscript %d clears the hourglass circle" % [str(s), i]
			)


func _rect_circle_gap(rect: Rect2, center: Vector2, radius: float) -> float:
	var nearest := Vector2(
		clampf(center.x, rect.position.x, rect.end.x),
		clampf(center.y, rect.position.y, rect.end.y)
	)
	return nearest.distance_to(center) - radius


func _diamond_circle_gap(
	token: Rect2,
	s: float,
	index: int,
	center: Vector2,
	radius: float,
	sick := false
) -> float:
	var corners := Stamps.stamp_corners(token, s, index, sick)
	var best := INF
	for i in corners.size():
		best = minf(
			best,
			_point_segment_distance(center, corners[i], corners[(i + 1) % corners.size()])
		)
	return best - radius


func _point_segment_distance(point: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var denom := ab.length_squared()
	if denom <= 0.000001:
		return point.distance_to(a)
	var t := clampf((point - a).dot(ab) / denom, 0.0, 1.0)
	return point.distance_to(a + ab * t)


func test_visible_keywords_keep_the_most_recent() -> void:
	# 字典插入顺序 = 获得顺序：先攻最旧、荆棘最新。
	# 溢出时最后一格是省略号，所以只留最近 4 枚。
	var keywords := {
		"first_strike": 1,
		"divine_shield": 1,
		"taunt": 1,
		"windfury": 1,
		"lifesteal": 1,
		"thorns": 2,
	}
	var shown := Stamps.visible_keywords(keywords)
	assert_eq(shown.size(), Stamps.MAX_STAMPS - 1, "overflow reserves the last slot")
	assert_false(shown.has("first_strike"), "the oldest keyword is dropped")
	assert_false(shown.has("divine_shield"), "the second oldest is dropped too")
	assert_true(shown.has("thorns"), "the newest keyword stays")
	assert_eq(
		shown,
		["taunt", "windfury", "lifesteal", "thorns"],
		"kept keywords still use the fixed display order"
	)


func test_visible_keywords_keep_all_under_the_cap() -> void:
	var keywords := {
		"first_strike": 1, "divine_shield": 1, "taunt": 1,
		"windfury": 1, "lifesteal": 1,
	}
	assert_eq(
		Stamps.visible_keywords(keywords).size(), Stamps.MAX_STAMPS,
		"exactly the cap keeps everything"
	)


func test_sick_mode_keeps_the_most_recent_three_and_the_ellipsis() -> void:
	var keywords := {
		"first_strike": 1, "divine_shield": 1, "taunt": 1,
		"windfury": 1, "lifesteal": 1,
	}
	var shown := Stamps.visible_keywords(keywords, true)
	assert_eq(shown.size(), Stamps.SICK_MAX_STAMPS - 1, "sick overflow reserves the right slot")
	assert_eq(
		shown,
		["taunt", "windfury", "lifesteal"],
		"recent keywords keep the fixed order (oldest first_strike dropped)"
	)
	assert_false(shown.has("first_strike"), "the oldest keyword is dropped")


func test_stamp_slots_fill_left_then_right() -> void:
	assert_eq(Stamps.stamp_slot(0), Vector2i(0, 0), "first slot is left top")
	assert_eq(Stamps.stamp_slot(2), Vector2i(0, 2), "third slot is left bottom")
	assert_eq(Stamps.stamp_slot(3), Vector2i(1, 0), "fourth slot starts the right column")
	assert_eq(Stamps.stamp_slot(4), Vector2i(1, 1), "fifth slot is right second")
	for i in Stamps.MAX_STAMPS:
		var slot := Stamps.stamp_slot(i)
		assert_le(
			slot.y, int(Stamps.COLUMN_CAPACITY[slot.x]) - 1,
			"slot %d stays inside its column" % i
		)


func test_every_ordered_keyword_has_a_unique_glyph() -> void:
	var expected := {
		"divine_shield": "盾", "taunt": "嘲", "dodge": "闪", "windfury": "风",
		"lifesteal": "吸", "thorns": "棘", "damage_cut": "减",
		"counterattack": "反", "first_strike": "先",
	}
	assert_eq(expected.size(), 9, "expected glyph table lists nine keywords")
	var seen: Dictionary = {}
	for keyword_id in Stamps.ORDER:
		assert_true(Stamps.GLYPHS.has(keyword_id), "%s has a glyph" % keyword_id)
		var glyph := str(Stamps.GLYPHS.get(keyword_id, ""))
		assert_ne(glyph, "", "%s glyph is not empty" % keyword_id)
		assert_false(seen.has(glyph), "%s glyph is unique" % keyword_id)
		assert_eq(glyph, str(expected.get(keyword_id, "")), "%s glyph matches the mapping" % keyword_id)
		seen[glyph] = keyword_id
	assert_eq(seen.size(), 9, "all nine glyphs are distinct")
	assert_eq(str(Stamps.GLYPHS.get("dodge", "")), "闪", "dodge glyph is 闪")
	assert_eq(str(Stamps.GLYPHS.get("counterattack", "")), "反", "counterattack glyph is 反")
	assert_ne(
		str(Stamps.GLYPHS.get("counterattack", "")),
		str(Stamps.GLYPHS.get("thorns", "")),
		"counterattack 反 differs from thorns 棘"
	)
	assert_ne(str(Stamps.GLYPHS.get("counterattack", "")), "击", "counterattack no longer uses 击")
	assert_eq(str(Stamps.GLYPHS.get("windfury", "")), "风", "windfury glyph is 风")
	assert_ne(str(Stamps.GLYPHS.get("windfury", "")), "怒", "windfury no longer uses 怒")


func test_stamp_rects_stay_inside_the_token() -> void:
	var token := Rect2(Vector2(10, 20), Vector2(100, 100))
	# 新口径：菱形放大后可压金框线/少量探出金框；左上菱形顶缘约 -0.002s（亚像素）
	# 微越令牌上沿，按指示中心 (0.155,0.135) 不动；汉字/上标仍严格在令牌内。
	var plaque := Rect2(token.position + Vector2(2, 2), token.size - Vector2(4, 4))
	var pokes_frame := false
	for i in Stamps.MAX_STAMPS:
		var stamp := Stamps.stamp_rect(token, 100.0, i)
		assert_true(token.grow(1.0).encloses(stamp), "diamond %d stays inside/near the token" % i)
		if not plaque.encloses(stamp):
			pokes_frame = true
	assert_true(pokes_frame, "the larger top-left diamond pokes past the gold frame")


func test_stamp_glyphs_do_not_overlap() -> void:
	var token := Rect2(Vector2(10, 20), Vector2(100, 100))
	# 菱形红框允许纵向交叠；真正不能糊在一起的是汉字/上标。
	for i in Stamps.MAX_STAMPS:
		for j in range(i + 1, Stamps.MAX_STAMPS):
			if Stamps.stamp_slot(i).x == Stamps.stamp_slot(j).x \
				and absf(float(i - j)) != 1:
				continue
			for value_i in [false, true]:
				for value_j in [false, true]:
					assert_false(
						Stamps.glyph_rect(token, 100.0, i, value_i).intersects(
							Stamps.glyph_rect(token, 100.0, j, value_j)
						),
						"glyphs %d and %d do not overlap" % [i, j]
					)


func test_sick_mode_four_stamps_stay_inside_and_glyphs_clear() -> void:
	var token := Rect2(Vector2(10, 20), Vector2(100, 100))
	for i in Stamps.max_stamps(true):
		var stamp := Stamps.stamp_rect(token, 100.0, i, true)
		assert_true(token.grow(1.0).encloses(stamp), "sick stamp %d stays in/near the token" % i)
		for j in range(i + 1, Stamps.max_stamps(true)):
			assert_false(
				Stamps.glyph_rect(token, 100.0, i, false, true).intersects(
					Stamps.glyph_rect(token, 100.0, j, false, true)
				),
				"sick glyphs %d and %d do not overlap" % [i, j]
			)


func test_stamp_text_clears_the_hp_and_atk_digits() -> void:
	var token := Rect2(Vector2(10, 20), Vector2(100, 100))
	# 右下 HP、左下 ATK 的数字区（相对令牌）：红框可压徽记底图，但汉字/上标不能盖数字。
	var hp_zone := Rect2(token.position + Vector2(79.0, 79.0), Vector2(21.0, 21.0))
	var atk_zone := Rect2(token.position + Vector2(0.0, 79.0), Vector2(21.0, 21.0))
	for i in Stamps.MAX_STAMPS:
		for has_value in [false, true]:
			var glyph := Stamps.glyph_rect(token, 100.0, i, has_value)
			assert_false(glyph.intersects(hp_zone), "glyph %d clears HP digits" % i)
			assert_false(glyph.intersects(atk_zone), "glyph %d clears ATK digits" % i)
		var sup := Stamps.value_rect(token, 100.0, i)
		assert_false(sup.intersects(hp_zone), "superscript %d clears HP digits" % i)
		assert_false(sup.intersects(atk_zone), "superscript %d clears ATK digits" % i)


func test_right_column_clears_the_hourglass() -> void:
	var token := Rect2(Vector2(10, 20), Vector2(100, 100))
	var s := 100.0
	# 召唤失调沙漏只在 sick 模式出现：右列只剩 1 格（index 3），停在 0.42s 避开沙漏。
	var hourglass_center := MARKS.hourglass_center(token, s)
	var hourglass_radius := MARKS.hourglass_outer_radius(s)
	var hourglass := Rect2(
		hourglass_center - Vector2.ONE * hourglass_radius,
		Vector2.ONE * hourglass_radius * 2.0
	)
	for i in Stamps.max_stamps(true):
		if Stamps.stamp_slot(i).x != 1:
			continue
		var stamp := Stamps.stamp_rect(token, s, i, true)
		assert_ge(
			_rect_circle_gap(stamp, hourglass_center, hourglass_radius), -s * 0.007,
			"right stamp %d only grazes the hourglass" % i
		)


func test_stamp_tilt_is_deterministic_and_small() -> void:
	for i in Stamps.MAX_STAMPS:
		assert_eq(Stamps.stamp_tilt(i), Stamps.stamp_tilt(i), "same index same tilt")
		assert_le(absf(Stamps.stamp_tilt(i)), 0.1, "tilt stays subtle")
	assert_eq(
		Stamps.stamp_tilt(0), Stamps.stamp_tilt(Stamps.TILTS.size()),
		"tilt wraps for more stamps"
	)


func test_stamp_centers_scale_with_the_token() -> void:
	var small := Stamps.stamp_center(Rect2(Vector2.ZERO, Vector2(50, 50)), 50.0, 1)
	var large := Stamps.stamp_center(Rect2(Vector2.ZERO, Vector2(100, 100)), 100.0, 1)
	assert_almost_eq(large.x, small.x * 2.0, 0.0001, "x scales linearly")
	assert_almost_eq(large.y, small.y * 2.0, 0.0001, "y scales linearly")


func test_damage_cut_uses_its_own_glyph_and_slot() -> void:
	assert_eq(str(Stamps.GLYPHS.get("damage_cut", "")), "减", "damage_cut seal glyph")
	assert_true(Stamps.ORDER.has("damage_cut"), "damage_cut is in the fixed order")
	assert_lt(
		Stamps.ORDER.find("damage_cut"), Stamps.ORDER.find("first_strike"),
		"damage_cut sits before the first_strike trait"
	)
	assert_eq(
		Stamps.visible_keywords({"damage_cut": 2, "taunt": 1}),
		["taunt", "damage_cut"],
		"damage_cut follows the fixed order"
	)


func test_damage_cut_shows_its_value_like_thorns() -> void:
	assert_true(Stamps.shows_value("damage_cut", 2), "1★ damage_cut 2 shows the value")
	assert_true(Stamps.shows_value("damage_cut", 4), "2★ damage_cut 4 shows the value")
	assert_true(Stamps.shows_value("damage_cut", 6), "3★ damage_cut 6 shows the value")
	assert_false(Stamps.shows_value("damage_cut", 1), "value 1 stays a single glyph")
	assert_true(Stamps.shows_value("thorns", 2), "thorns keeps its numeric suffix")
	assert_false(Stamps.shows_value("thorns", 1), "thorns 1 has no suffix")
	assert_false(Stamps.shows_value("taunt", 5), "other keywords never show a number")


func test_eight_keywords_keep_the_most_recent_four_and_overflow() -> void:
	var keywords := {}
	for keyword_id in Stamps.ORDER:
		keywords[keyword_id] = 2 if keyword_id == "damage_cut" else 1
	assert_eq(Stamps.ORDER.size(), 9, "order now lists nine keywords (dodge added)")
	assert_true(Stamps.has_overflow(keywords), "nine keywords trigger the ellipsis")
	var shown := Stamps.visible_keywords(keywords)
	assert_eq(shown.size(), Stamps.MAX_STAMPS - 1, "overflow keeps four stamps")
	assert_false(shown.has("divine_shield"), "oldest dropped")
	assert_false(shown.has("taunt"), "second oldest dropped")
	assert_false(shown.has("dodge"), "third oldest dropped")
	assert_false(shown.has("windfury"), "fourth oldest dropped")
	assert_false(shown.has("lifesteal"), "fifth oldest dropped")
	assert_true(shown.has("counterattack"), "counterattack stays among the recent keywords")
	assert_eq(
		shown,
		["thorns", "damage_cut", "counterattack", "first_strike"],
		"recent keywords keep the fixed order"
	)


func test_counterattack_sits_between_damage_cut_and_first_strike() -> void:
	var cut_at := Stamps.ORDER.find("damage_cut")
	var counter_at := Stamps.ORDER.find("counterattack")
	var first_at := Stamps.ORDER.find("first_strike")
	assert_ge(cut_at, 0, "damage_cut is in ORDER")
	assert_eq(counter_at, cut_at + 1, "counterattack follows damage_cut")
	assert_eq(first_at, counter_at + 1, "first_strike follows counterattack")
	assert_eq(str(Stamps.GLYPHS.get("counterattack", "")), "反", "counterattack seal glyph is 反")
	assert_eq(str(Stamps.GLYPHS.get("thorns", "")), "棘", "thorns seal glyph is 棘")
	assert_ne(
		str(Stamps.GLYPHS.get("counterattack", "")),
		str(Stamps.GLYPHS.get("thorns", "")),
		"counterattack must not reuse the thorns glyph 棘"
	)
	assert_false(Stamps.VALUE_KEYWORDS.has("counterattack"), "counterattack carries no value")
	assert_false(Stamps.shows_value("counterattack", 3), "counterattack never shows a superscript")
	assert_eq(
		Stamps.visible_keywords({"first_strike": 1, "counterattack": 1, "damage_cut": 2}),
		["damage_cut", "counterattack", "first_strike"],
		"counterattack follows damage_cut and precedes first_strike"
	)


func test_thorns_glyph_is_ji() -> void:
	# 2026-12-28：thorns 中文显示名「荆棘」、单字「棘」；counterattack 单字「反」，两者不同；
	# id/顺序/数值上标口径全部不变。
	assert_eq(str(Stamps.GLYPHS.get("thorns", "")), "棘", "thorns seal glyph is 棘")
	assert_eq(str(Stamps.GLYPHS.get("counterattack", "")), "反", "counterattack seal glyph is 反")
	assert_ne(
		str(Stamps.GLYPHS.get("counterattack", "")),
		str(Stamps.GLYPHS.get("thorns", "")),
		"counterattack 反 and thorns 棘 stay distinct"
	)
	assert_eq(Stamps.ORDER.find("thorns"), 5, "thorns sits sixth in the fixed ORDER (after dodge)")
	assert_true(Stamps.VALUE_KEYWORDS.has("thorns"), "thorns keeps its numeric superscript")
	assert_eq(
		Stamps.visible_keywords({"thorns": 2, "counterattack": 1}),
		["thorns", "counterattack"],
		"thorns stays ahead of counterattack in the fixed order"
	)


func test_column_keyword_ids_lists_all_eight_in_order() -> void:
	var keywords := {}
	for keyword_id in Stamps.ORDER:
		keywords[keyword_id] = 1
	var ids := Stamps.column_keyword_ids(keywords)
	assert_eq(ids.size(), 9, "fatian column lists all nine keywords")
	assert_eq(ids, Stamps.ORDER, "column order follows the fixed ORDER")
	var centers: Array = Stamps.column_centers(Vector2.ZERO, 100.0, ids.size())
	assert_eq(centers.size(), 9, "nine centers stack in the column")
	assert_lt((centers[8] as Vector2).y, 300.0, "nine stamps still fit the 3x3 box height")


func test_dodge_glyph_shan_sits_after_taunt_without_value() -> void:
	assert_eq(Stamps.ORDER.size(), 9, "ORDER lists nine keywords")
	var taunt_at := Stamps.ORDER.find("taunt")
	var dodge_at := Stamps.ORDER.find("dodge")
	var wind_at := Stamps.ORDER.find("windfury")
	assert_eq(taunt_at, 1, "taunt stays second")
	assert_eq(dodge_at, taunt_at + 1, "dodge follows taunt")
	assert_eq(wind_at, dodge_at + 1, "windfury follows dodge")
	assert_eq(str(Stamps.GLYPHS.get("dodge", "")), "闪", "dodge seal glyph is 闪")
	assert_false(Stamps.VALUE_KEYWORDS.has("dodge"), "dodge carries no numeric superscript")
	assert_true(Stamps.VALUE_KEYWORDS.has("thorns"), "thorns keeps its value")
	assert_true(Stamps.VALUE_KEYWORDS.has("damage_cut"), "damage_cut keeps its value")
	assert_eq(Stamps.VALUE_KEYWORDS.size(), 2, "VALUE_KEYWORDS stays [thorns, damage_cut]")
	assert_false(Stamps.shows_value("dodge", 30), "dodge 30 never draws a superscript")
	assert_eq(
		Stamps.visible_keywords({"dodge": 30, "taunt": 1}),
		["taunt", "dodge"],
		"dodge follows the fixed order after taunt"
	)
	assert_eq(
		Stamps.column_keyword_ids({"dodge": 30, "divine_shield": 1}),
		["divine_shield", "dodge"],
		"fatian column lists dodge after divine_shield/taunt"
	)
	# 槽位上限 / 省略号逻辑不变。
	assert_eq(Stamps.MAX_STAMPS, 5, "five stamps without hourglass")
	assert_eq(Stamps.SICK_MAX_STAMPS, 4, "four stamps with hourglass")
