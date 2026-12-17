extends TestCase

## 金币牌纯几何：验证它落在商店下沿与备战席上沿之间，右对齐且不出屏。

const GoldPurseLayout := preload("res://scripts/shop/gold_purse_layout.gd")


func test_sits_between_shop_and_bench_at_1600x1000() -> void:
	var screen := Vector2(1600, 1000)
	var shop := Rect2(Vector2(1039.0, 94.0), Vector2(320.0, 560.0))
	var bench := Rect2(Vector2(1039.0, 712.0), Vector2(481.0, 254.0))
	var rect: Rect2 = GoldPurseLayout.rect_for(shop, bench, screen, 1.0)

	assert_gt(rect.size.x, 0.0, "gold purse should be visible")
	assert_ge(rect.position.y, shop.end.y, "gold purse must start below the shop")
	assert_le(rect.end.y, bench.position.y, "gold purse must stay above the bench")
	assert_le(rect.end.x, bench.end.x, "gold purse must not pass the bench right edge")
	assert_gt(rect.position.x, shop.position.x, "gold purse should hug the right side")
	assert_lt(rect.end.x, screen.x, "gold purse must stay inside the screen")
	assert_almost_eq(rect.size.x, 320.0, 0.01, "gold purse width")


func test_scales_down_at_1366x768_and_stays_inside() -> void:
	var screen := Vector2(1366, 768)
	var shop := Rect2(Vector2(809.0, 72.0), Vector2(246.0, 430.0))
	var bench := Rect2(Vector2(809.0, 547.0), Vector2(370.0, 195.0))
	var rect: Rect2 = GoldPurseLayout.rect_for(shop, bench, screen, 0.768)

	assert_gt(rect.size.x, 0.0, "gold purse should be visible at 1366x768")
	assert_ge(rect.position.y, shop.end.y)
	assert_le(rect.end.y, bench.position.y)
	assert_lt(rect.end.x, screen.x, "gold purse must not overflow right")
	assert_gt(rect.size.y, 18.0, "gold purse should remain readable")


func test_keeps_right_alignment_at_1920x1080() -> void:
	var screen := Vector2(1920, 1080)
	var shop := Rect2(Vector2(1137.0, 101.0), Vector2(346.0, 605.0))
	var bench := Rect2(Vector2(1137.0, 769.0), Vector2(520.0, 275.0))
	var rect: Rect2 = GoldPurseLayout.rect_for(shop, bench, screen, 1.08)

	assert_gt(rect.size.x, 0.0)
	assert_le(rect.end.x, bench.end.x + 0.01, "right edge follows the bench")
	assert_almost_eq(bench.end.x - rect.end.x, 8.0 * 1.08, 0.01, "right inset")
	assert_le(rect.end.y, bench.position.y)


func test_falls_back_to_the_shop_right_when_the_gap_is_tight() -> void:
	var shop := Rect2(Vector2(1000.0, 100.0), Vector2(300.0, 500.0))
	var bench := Rect2(Vector2(1000.0, 610.0), Vector2(400.0, 200.0))
	var rect: Rect2 = GoldPurseLayout.rect_for(shop, bench, Vector2(1600, 1000), 1.0)

	assert_gt(rect.size.x, 0.0, "fallback keeps the purse visible")
	assert_gt(rect.position.x, shop.end.x, "fallback sits to the right of the shop")
	assert_false(rect.intersects(shop), "fallback must not cover the shop")
	assert_false(rect.intersects(bench), "fallback must not cover the bench")
	assert_lt(rect.end.x, 1600.0, "fallback must stay on screen")


func test_fallback_shrinks_into_narrow_strip_beside_capped_shop() -> void:
	# 商店面板封顶 364ui 后，墨框等紧贴盘面仍走后备位：
	# 金币牌缩到面板右侧约 198px 窄条仍可见，不压面板/备战席/出屏。
	var screen := Vector2(1600, 1000)
	var ui := 1.2
	var shop := Rect2(Vector2(1018.56, 16.0), Vector2(364.0, 638.0))
	var bench := Rect2(Vector2(1018.56, 663.75), Vector2(434.98, 243.36))
	var rect: Rect2 = GoldPurseLayout.rect_for(shop, bench, screen, ui)

	assert_gt(rect.size.x, 0.0, "widened-shop fallback keeps the purse visible")
	assert_gt(rect.position.x, shop.end.x, "fallback sits right of the widened shop")
	assert_false(rect.intersects(shop), "fallback does not cover widened shop")
	assert_false(rect.intersects(bench), "fallback does not cover bench")
	assert_le(rect.end.x, screen.x - 8.0 * ui + 0.01, "fallback stays inside right margin")
	assert_lt(rect.end.x, screen.x, "fallback stays on screen")
	assert_lt(rect.end.y, bench.position.y, "fallback stays above the bench")
	assert_lt(rect.size.x, 320.0 * ui, "fallback shrinks to the narrow strip")
	assert_gt(rect.size.x, 190.0, "capped-shop fallback keeps about 198px")
	assert_ge(rect.size.x, 140.0 * ui - 0.01, "fallback stays above minimum readable width")


func test_hides_when_there_is_no_room_at_all() -> void:
	var shop := Rect2(Vector2(1000.0, 100.0), Vector2(580.0, 500.0))
	var bench := Rect2(Vector2(1000.0, 610.0), Vector2(400.0, 200.0))
	assert_eq(
		GoldPurseLayout.rect_for(shop, bench, Vector2(1600, 1000), 1.0),
		Rect2(),
		"no room means hidden"
	)


func test_pips_only_for_small_caps() -> void:
	assert_false(GoldPurseLayout.uses_pips(0), "zero cap has no coins")
	assert_true(GoldPurseLayout.uses_pips(3), "standard early turn uses coins")
	assert_true(GoldPurseLayout.uses_pips(10), "standard cap uses coins")
	assert_true(GoldPurseLayout.uses_pips(12), "max coin count")
	assert_false(GoldPurseLayout.uses_pips(13), "above max falls back to a bar")
	assert_false(GoldPurseLayout.uses_pips(100), "test economy uses a bar")
