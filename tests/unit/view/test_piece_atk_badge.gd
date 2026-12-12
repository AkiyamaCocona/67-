extends TestCase

## 普通棋子左下角攻击力徽记：圆形金盾 + 斜插的剑 + ATK 数字。
## 验证位置与视图内收（剑柄、剑尖都不越界），以及视图能接收并钳制 ATK。

const PieceView := preload("res://scripts/art/piece_view.gd")
const AtkBadge := preload("res://scripts/art/atk_badge.gd")
const HpBadge := preload("res://scripts/art/hp_badge.gd")


func test_atk_badge_sits_in_the_bottom_left_and_stays_inside() -> void:
	for view_size in [Vector2(64, 64), Vector2(86, 86), Vector2(120, 120)]:
		var center: Vector2 = AtkBadge.atk_shield_center(view_size)
		var radius: float = AtkBadge.atk_shield_radius(view_size)
		assert_lt(center.x, view_size.x * 0.5, "badge is on the left half")
		assert_gt(center.y, view_size.y * 0.5, "badge is on the bottom half")
		assert_ge(
			center.x - radius * AtkBadge.SHIELD_OUTER_SCALE,
			-view_size.x * 0.02,
			"shield only overhangs the left edge by a hair"
		)
		assert_le(
			center.y + radius * AtkBadge.SHIELD_OUTER_SCALE,
			view_size.y,
			"shield stays inside the bottom edge"
		)
		assert_lt(
			center.x + radius * AtkBadge.SHIELD_OUTER_SCALE,
			view_size.x * 0.5,
			"shield does not reach the center emblem"
		)


func test_atk_shield_keeps_its_bottom_edge() -> void:
	for view_size in [Vector2(64, 64), Vector2(86, 86), Vector2(120, 120)]:
		var number_center: Vector2 = AtkBadge.atk_badge_center(view_size)
		var nominal: float = AtkBadge.atk_badge_radius(view_size)
		var shield_center: Vector2 = AtkBadge.atk_shield_center(view_size)
		var shield_radius: float = AtkBadge.atk_shield_radius(view_size)
		assert_almost_eq(
			shield_center.y + shield_radius * AtkBadge.SHIELD_OUTER_SCALE,
			number_center.y + nominal * AtkBadge.SHIELD_OUTER_SCALE,
			0.01,
			"outer shield bottom edge stays exactly where it was"
		)
		assert_lt(shield_center.y, number_center.y, "shield center moves up")
		assert_lt(shield_center.x, number_center.x, "shield center moves left")
		assert_gt(shield_radius, nominal, "radius grows to keep the bottom pinned")


func test_atk_number_mirrors_hp_number_across_the_vertical_axis() -> void:
	for view_size in [Vector2(64, 64), Vector2(86, 86), Vector2(120, 120)]:
		var atk_center: Vector2 = AtkBadge.atk_badge_center(view_size)
		var hp_center: Vector2 = HpBadge.badge_center(view_size)
		assert_almost_eq(
			atk_center.x + hp_center.x, view_size.x, 0.01,
			"atk number is the horizontal mirror of the hp number"
		)
		assert_almost_eq(
			atk_center.y, hp_center.y, 0.01,
			"atk number sits on the same baseline as the hp number"
		)


func test_atk_badge_sword_overhang_stays_small() -> void:
	for view_size in [Vector2(64, 64), Vector2(86, 86), Vector2(120, 120)]:
		var center: Vector2 = AtkBadge.atk_shield_center(view_size)
		var radius: float = AtkBadge.atk_shield_radius(view_size)
		var dir: Vector2 = AtkBadge.SWORD_DIR.normalized()
		var pommel: Vector2 = center - dir * (radius * 2.16)
		var tip: Vector2 = center + dir * (radius * 1.72)
		assert_ge(tip.x, 0.0, "sword tip stays inside the left edge")
		assert_le(tip.x, view_size.x, "sword tip stays inside the right edge")
		assert_le(tip.y, view_size.y * 1.02, "sword tip overhang stays within 2%")
		assert_ge(pommel.y, 0.0, "sword hilt stays inside the top edge")
		assert_ge(
			pommel.x, -view_size.x * 0.06,
			"sword hilt overhang at the corner stays small"
		)


func test_atk_uses_same_number_format_as_hp() -> void:
	assert_eq(AtkBadge.format_atk(0), "0")
	assert_eq(AtkBadge.format_atk(12), "12")
	assert_eq(AtkBadge.format_atk(1500), "1.5K")
	assert_eq(AtkBadge.format_atk(1500000), "1.5M")


func test_atk_turns_green_only_above_default() -> void:
	assert_eq(
		AtkBadge.atk_text_color(14, 12), AtkBadge.NUMBER_BADGE.BADGE_BUFF_COLOR,
		"atk above the default shows green"
	)
	assert_eq(
		AtkBadge.atk_text_color(12, 12), AtkBadge.TEXT_COLOR,
		"atk equal to the default stays white"
	)
	assert_eq(
		AtkBadge.atk_text_color(12, -1), AtkBadge.TEXT_COLOR,
		"unknown default never shows green"
	)


func test_piece_view_keeps_baseline_and_current_stats_apart() -> void:
	var view = PieceView.new()
	view.setup({"stats": {"hp": 70, "atk": 12}}, Color("#3f493f"))
	view.set_stat_baseline(70, 12)
	view.set_hp(90, 90)
	view.set_atk(16)
	assert_eq(view.base_hp, 70, "view keeps the default hp")
	assert_eq(view.base_atk, 12, "view keeps the default atk")
	assert_eq(view.max_hp, 90, "view keeps the buffed hp")
	assert_eq(view.atk, 16, "view keeps the buffed atk")
	view.free()


func test_atk_number_uses_hp_font_size() -> void:
	for view_size in [Vector2(64, 64), Vector2(86, 86), Vector2(120, 120)]:
		var expected := maxi(8, int(round(minf(view_size.x, view_size.y) * 0.20)))
		assert_eq(
			AtkBadge.atk_font_size(view_size), expected,
			"atk digits use the same 0.20x font size as hp"
		)


func test_atk_number_uses_the_same_bold_font_as_hp() -> void:
	var view = PieceView.new()
	var font: SystemFont = view._badge_font()
	assert_eq(font.font_weight, 700, "atk digits share the bold badge font")
	view.free()


func test_piece_view_atk_clamps_and_tracks_state() -> void:
	var view = PieceView.new()
	view.set_atk(12)
	assert_eq(view.atk, 12, "normal piece atk follows authored value")
	assert_true(view.atk_known, "explicit set_atk marks the badge visible")
	view.set_atk(-5)
	assert_eq(view.atk, 0, "atk never goes below zero")
	view.free()


func test_piece_view_reads_base_stats_from_piece() -> void:
	var view = PieceView.new()
	view.setup({"stats": {"hp": 70, "atk": 12}}, Color("#3f493f"))
	assert_eq(view.atk, 12, "setup picks up stats.atk")
	assert_true(view.atk_known, "piece with stats.atk shows the atk badge")
	assert_eq(view.max_hp, 70, "setup picks up stats.hp for bench/drag views")
	assert_eq(view.hp, 70, "bench/drag views show the piece at full hp")
	view.free()


func test_piece_view_without_stats_hides_badges() -> void:
	var view = PieceView.new()
	view.setup({}, Color("#3f493f"))
	assert_eq(view.atk, 0, "empty piece has no atk")
	assert_false(view.atk_known, "empty piece hides the atk badge")
	assert_eq(view.max_hp, 0, "empty piece has no hp")
	view.free()


func test_set_piece_refreshes_hp_and_atk() -> void:
	var view = PieceView.new()
	view.setup({}, Color("#3f493f"))
	view.set_piece({"stats": {"hp": 110, "atk": 24}}, Color("#3f493f"))
	assert_eq(view.max_hp, 110, "set_piece refreshes base hp")
	assert_eq(view.hp, 110, "set_piece keeps the preview at full hp")
	assert_eq(view.atk, 24, "set_piece refreshes base atk")
	view.free()
