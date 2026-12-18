extends TestCase

## 召唤失调沙漏几何：中心更贴右上角、半径缩小 10%，含描边整体收在令牌金框外缘内，
## 且不与星级徽记、关键词印章、HP/ATK 徽记重叠。只测纯几何。

const MARKS := preload("res://scripts/art/piece_art_marks.gd")
const STAMPS := preload("res://scripts/art/keyword_stamps.gd")

## 令牌金框（piece_art.draw_board_token 的 plaque 与圆角）。
const PLAQUE_INSET := 0.02
const PLAQUE_RADIUS := 0.145
## 改动前基线。
const OLD_CENTER := Vector2(0.815, 0.185)
const OLD_RADIUS := 0.135
## 典型令牌尺寸：小屏物理 84.75、介绍框预览 96、1600 棋盘 110.35，另加极小/放大值。
const SIZES := [40.0, 48.0, 64.0, 84.75, 96.0, 110.35, 160.0, 220.0]


func test_hourglass_shrinks_ten_percent_and_moves_to_corner() -> void:
	assert_almost_eq(
		float(MARKS.HOURGLASS_RADIUS), OLD_RADIUS * 0.9, 0.0001,
		"radius is 10% smaller than before"
	)
	assert_gt(MARKS.HOURGLASS_CENTER.x, OLD_CENTER.x, "hourglass moved right")
	assert_lt(MARKS.HOURGLASS_CENTER.y, OLD_CENTER.y, "hourglass moved up")


func test_hourglass_outer_circle_stays_inside_the_gold_frame() -> void:
	for raw_s in SIZES:
		var s := float(raw_s)
		var token := Rect2(0.0, 0.0, s, s)
		var plaque := Rect2(
			Vector2(s, s) * PLAQUE_INSET,
			Vector2(s, s) * (1.0 - PLAQUE_INSET * 2.0)
		)
		var center := MARKS.hourglass_center(token, s)
		var outer := MARKS.hourglass_outer_radius(s)
		assert_gt(outer, s * MARKS.HOURGLASS_RADIUS, "outer radius includes the ring stroke")
		assert_true(
			_circle_inside_rounded_rect(center, outer, plaque, s * PLAQUE_RADIUS),
			"s=%s hourglass (with stroke) stays inside the yellow frame" % str(s)
		)
		# 贴角但不越界：直边净空在 0 ~ 1.5% 边长以内。
		var right_gap := plaque.end.x - (center.x + outer)
		var top_gap := (center.y - outer) - plaque.position.y
		assert_ge(right_gap, 0.0, "s=%s right edge stays inside frame" % str(s))
		assert_ge(top_gap, 0.0, "s=%s top edge stays inside frame" % str(s))
		assert_le(right_gap, s * 0.015, "s=%s hourglass hugs the right frame" % str(s))
		assert_le(top_gap, s * 0.015, "s=%s hourglass hugs the top frame" % str(s))


func test_hourglass_clears_star_badge_for_all_star_levels() -> void:
	var s := 110.35
	var token := Rect2(0.0, 0.0, s, s)
	var center := MARKS.hourglass_center(token, s)
	var outer := MARKS.hourglass_outer_radius(s)
	for count in [1, 2, 3]:
		var star_radius := s * 0.042
		var gap := s * 0.078
		var plate_w := gap * float(count) + star_radius * 2.0
		var plate := Rect2(
			Vector2(s * 0.5 - plate_w * 0.5, s * 0.128 - star_radius * 1.35),
			Vector2(plate_w, star_radius * 2.7)
		)
		assert_gt(
			_rect_circle_gap(plate, center, outer), 0.0,
			"hourglass clears the %d-star badge plate" % count
		)


func test_hourglass_clears_keyword_stamps_and_number_badges() -> void:
	for raw_s in [84.75, 96.0, 110.35]:
		var s := float(raw_s)
		var token := Rect2(0.0, 0.0, s, s)
		var center := MARKS.hourglass_center(token, s)
		var outer := MARKS.hourglass_outer_radius(s)
		for i in STAMPS.max_stamps(true):
			# 新菱形半对角线 0.137s，红框可能轻微压到沙漏描边（<0.7% 边长），
			# 但汉字与上标仍完整避开沙漏。
			assert_ge(
				_rect_circle_gap(STAMPS.stamp_rect(token, s, i, true), center, outer),
				-s * 0.007,
				"s=%s hourglass only grazes seal %d (sick mode)" % [str(s), i]
			)
			for has_value in [false, true]:
				assert_gt(
					_rect_circle_gap(
						STAMPS.glyph_rect(token, s, i, has_value, true), center, outer
					), 0.0,
					"s=%s hourglass clears glyph %d" % [str(s), i]
				)
			assert_gt(
				_rect_circle_gap(STAMPS.value_rect(token, s, i, true), center, outer), 0.0,
				"s=%s hourglass clears superscript %d" % [str(s), i]
			)
		var hp_zone := Rect2(Vector2(s * 0.79, s * 0.79), Vector2(s * 0.21, s * 0.21))
		var atk_zone := Rect2(Vector2(0.0, s * 0.79), Vector2(s * 0.21, s * 0.21))
		assert_gt(_rect_circle_gap(hp_zone, center, outer), 0.0, "hourglass clears HP badge")
		assert_gt(_rect_circle_gap(atk_zone, center, outer), 0.0, "hourglass clears ATK badge")


func _circle_inside_rounded_rect(
	center: Vector2,
	radius: float,
	rect: Rect2,
	corner: float
) -> bool:
	if corner <= radius:
		return false
	var inner := rect.grow(-radius)
	if center.x < inner.position.x or center.x > inner.end.x:
		return false
	if center.y < inner.position.y or center.y > inner.end.y:
		return false
	var inner_corner := corner - radius
	var corners := [
		[Vector2(inner.position.x + inner_corner, inner.position.y + inner_corner), -1.0, -1.0],
		[Vector2(inner.end.x - inner_corner, inner.position.y + inner_corner), 1.0, -1.0],
		[Vector2(inner.position.x + inner_corner, inner.end.y - inner_corner), -1.0, 1.0],
		[Vector2(inner.end.x - inner_corner, inner.end.y - inner_corner), 1.0, 1.0],
	]
	for spec in corners:
		var corner_center: Vector2 = spec[0]
		if (center.x - corner_center.x) * float(spec[1]) > 0.0 \
			and (center.y - corner_center.y) * float(spec[2]) > 0.0:
			if center.distance_to(corner_center) > inner_corner + 0.000001:
				return false
	return true


func _rect_circle_gap(rect: Rect2, center: Vector2, radius: float) -> float:
	var nearest := Vector2(
		clampf(center.x, rect.position.x, rect.end.x),
		clampf(center.y, rect.position.y, rect.end.y)
	)
	return nearest.distance_to(center) - radius
