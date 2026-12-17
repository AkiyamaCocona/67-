extends TestCase

## 关键词印章：固定顺序、槽位上限、溢出省略号、印章留在令牌内且互不重叠。只测纯几何。

const Stamps := preload("res://scripts/art/keyword_stamps.gd")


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


func test_overflow_dots_stay_inside_the_seal() -> void:
	assert_eq(Stamps.OVERFLOW_DOT_OFFSETS.size(), 3, "a vertical ellipsis has three dots")
	var total := 0.0
	for offset in Stamps.OVERFLOW_DOT_OFFSETS:
		total += float(offset)
		assert_le(
			absf(float(offset)) + float(Stamps.OVERFLOW_DOT_RADIUS), 0.40,
			"dot stays inside the seal inner border"
		)
	assert_almost_eq(total, 0.0, 0.0001, "dots are stacked around the center")


func test_glyph_width_uses_the_seal_but_stays_inside() -> void:
	assert_gt(Stamps.GLYPH_MAX_WIDTH, 0.70, "glyph uses most of the seal")
	assert_le(Stamps.GLYPH_MAX_WIDTH, 0.80, "glyph never leaves the inner square")


func test_single_glyph_scales_but_multi_character_value_stays() -> void:
	assert_almost_eq(Stamps.glyph_scale(false), 1.10, 0.0001, "single glyph is 10% larger")
	assert_almost_eq(Stamps.glyph_scale(true), 1.0, 0.0001, "thorns value keeps original size")
	assert_le(
		Stamps.GLYPH_MAX_WIDTH * Stamps.glyph_scale(false), 0.88,
		"enlarged single glyph still stays inside the seal"
	)


func test_visible_keywords_keep_the_most_recent() -> void:
	# 字典插入顺序 = 获得顺序：先攻最旧、反伤最新。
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
	var seen: Dictionary = {}
	for keyword_id in Stamps.ORDER:
		assert_true(Stamps.GLYPHS.has(keyword_id), "%s has a glyph" % keyword_id)
		var glyph := str(Stamps.GLYPHS.get(keyword_id, ""))
		assert_ne(glyph, "", "%s glyph is not empty" % keyword_id)
		assert_false(seen.has(glyph), "%s glyph is unique" % keyword_id)
		seen[glyph] = keyword_id


func test_stamp_rects_stay_inside_the_plaque() -> void:
	var token := Rect2(Vector2(10, 20), Vector2(100, 100))
	var inner := Rect2(token.position + Vector2(6, 6), token.size - Vector2(12, 12))
	for i in Stamps.MAX_STAMPS:
		var stamp := Stamps.stamp_rect(token, 100.0, i)
		assert_true(inner.encloses(stamp), "stamp %d stays inside the plaque" % i)


func test_stamp_rects_do_not_overlap() -> void:
	var token := Rect2(Vector2(10, 20), Vector2(100, 100))
	for i in Stamps.MAX_STAMPS:
		for j in range(i + 1, Stamps.MAX_STAMPS):
			assert_false(
				Stamps.stamp_rect(token, 100.0, i).intersects(Stamps.stamp_rect(token, 100.0, j)),
				"stamps %d and %d do not overlap" % [i, j]
			)


func test_stamp_rects_clear_the_hp_and_atk_badges() -> void:
	var token := Rect2(Vector2(10, 20), Vector2(100, 100))
	# 右下 HP、左下 ATK 徽记的近似包围盒（相对令牌）：印章不能压住数值。
	var hp_zone := Rect2(token.position + Vector2(79.0, 79.0), Vector2(21.0, 21.0))
	var atk_zone := Rect2(token.position + Vector2(0.0, 79.0), Vector2(21.0, 21.0))
	for i in Stamps.MAX_STAMPS:
		var stamp := Stamps.stamp_rect(token, 100.0, i)
		assert_false(stamp.intersects(hp_zone), "stamp %d clears HP badge" % i)
		assert_false(stamp.intersects(atk_zone), "stamp %d clears ATK badge" % i)


func test_right_column_clears_the_hourglass() -> void:
	var token := Rect2(Vector2(10, 20), Vector2(100, 100))
	var s := 100.0
	# 召唤失调沙漏：中心 (0.815, 0.185)、半径 0.135（与 piece_art_marks 同口径）。
	var hourglass := Rect2(
		token.position + Vector2(s * 0.815 - s * 0.135, s * 0.185 - s * 0.135),
		Vector2(s * 0.27, s * 0.27)
	)
	for i in Stamps.MAX_STAMPS:
		if Stamps.stamp_slot(i).x != 1:
			continue
		var stamp := Stamps.stamp_rect(token, s, i)
		assert_false(stamp.intersects(hourglass), "right stamp %d clears the hourglass" % i)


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


func test_seven_keywords_keep_the_most_recent_four_and_overflow() -> void:
	var keywords := {}
	for keyword_id in Stamps.ORDER:
		keywords[keyword_id] = 2 if keyword_id == "damage_cut" else 1
	assert_true(Stamps.has_overflow(keywords), "seven keywords trigger the ellipsis")
	var shown := Stamps.visible_keywords(keywords)
	assert_eq(shown.size(), Stamps.MAX_STAMPS - 1, "overflow keeps four stamps")
	assert_false(shown.has("divine_shield"), "oldest dropped")
	assert_false(shown.has("taunt"), "second oldest dropped")
	assert_false(shown.has("windfury"), "third oldest dropped")
	assert_true(shown.has("damage_cut"), "damage_cut stays among the recent keywords")
	assert_eq(
		shown,
		["lifesteal", "thorns", "damage_cut", "first_strike"],
		"recent keywords keep the fixed order"
	)
