extends TestCase

## 英雄右下角生命徽记：满血白字、掉血红字，血滴完整落在棋子视图内。

const HeroPieceView := preload("res://scripts/board/hero_piece_view.gd")


func test_full_hp_uses_white_text() -> void:
	assert_eq(HeroPieceView.hp_text_color(30, 30), HeroPieceView.HP_FULL_COLOR)
	assert_eq(HeroPieceView.hp_text_color(26, 30), HeroPieceView.HP_HURT_COLOR)


func test_missing_or_invalid_max_hp_counts_as_hurt() -> void:
	assert_eq(HeroPieceView.hp_text_color(0, 0), HeroPieceView.HP_HURT_COLOR)
	assert_eq(HeroPieceView.hp_text_color(30, 0), HeroPieceView.HP_HURT_COLOR)


func test_hp_abbreviation_uses_k_m_b() -> void:
	assert_eq(HeroPieceView.format_hp(0), "0")
	assert_eq(HeroPieceView.format_hp(999), "999")
	assert_eq(HeroPieceView.format_hp(1000), "1K")
	assert_eq(HeroPieceView.format_hp(1500), "1.5K")
	assert_eq(HeroPieceView.format_hp(2000), "2K")
	assert_eq(HeroPieceView.format_hp(12345), "12K")
	assert_eq(HeroPieceView.format_hp(1500000), "1.5M")
	assert_eq(HeroPieceView.format_hp(1000000000), "1B")
	assert_eq(HeroPieceView.format_hp(1500000000), "1.5B")
	assert_eq(HeroPieceView.format_hp(1000000000000), "1T")
	assert_eq(HeroPieceView.format_hp(1000000000000000), "1Qa")


func test_hp_abbreviation_rounding_never_overflows_a_suffix() -> void:
	assert_eq(HeroPieceView.format_hp(999999), "1M")
	assert_eq(HeroPieceView.format_hp(999999999), "1B")


func test_set_hp_clamps_and_keeps_full_state() -> void:
	var view = HeroPieceView.new()
	view.set_hp(26, 30)
	assert_eq(view.hp, 26, "hp follows the authoritative value")
	assert_eq(view.max_hp, 30, "max hp follows the authoritative value")

	view.set_hp(99, 30)
	assert_eq(view.hp, 30, "hp never exceeds max hp")
	assert_eq(
		HeroPieceView.hp_text_color(view.hp, view.max_hp),
		HeroPieceView.HP_FULL_COLOR,
		"clamped-to-full hero shows white text"
	)

	view.set_hp(-5, 30)
	assert_eq(view.hp, 0, "hp never goes below zero")
	view.free()


func test_badge_sits_in_the_bottom_right_and_stays_inside() -> void:
	for view_size in [Vector2(64, 64), Vector2(86, 86), Vector2(120, 120)]:
		var center: Vector2 = HeroPieceView.hp_badge_center(view_size)
		var radius: float = HeroPieceView.hp_badge_radius(view_size)
		assert_gt(center.x, view_size.x * 0.5, "badge is on the right half")
		assert_gt(center.y, view_size.y * 0.5, "badge is on the bottom half")
		assert_le(center.x + radius, view_size.x, "drop stays inside the right edge")
		assert_le(center.y + radius, view_size.y, "drop stays inside the bottom edge")
		assert_ge(center.y - radius * 2.28, 0.0, "drop tip stays inside the top edge")
		assert_ge(center.x - radius, 0.0)
