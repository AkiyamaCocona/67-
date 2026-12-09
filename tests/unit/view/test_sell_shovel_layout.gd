extends TestCase

## 出售铲子纯几何：优先金币牌左侧空档；窄屏/紧空档退到备战席右侧等位置。

const SellShovelLayout := preload("res://scripts/shop/sell_shovel_layout.gd")


func test_sits_left_of_gold_in_clean_board_notch() -> void:
	var screen := Vector2(1920, 1080)
	var shop := Rect2(Vector2(1137.0, 73.4), Vector2(345.6, 632.9))
	var bench := Rect2(Vector2(1137.0, 769.3), Vector2(520.0, 274.3))
	var gold := Rect2(Vector2(1303.5, 717.3), Vector2(345.6, 41.0))
	var rect: Rect2 = SellShovelLayout.rect_for(gold, shop, bench, screen, 1.08)

	assert_gt(rect.size.x, 0.0, "shovel should be visible")
	assert_gt(rect.size.x, 24.0, "shovel should be tappable")
	assert_le(rect.end.x, gold.position.x - 4.0, "shovel stays left of the gold plaque")
	assert_ge(rect.position.y, shop.end.y - 1.0, "shovel stays below the shop")
	assert_le(rect.end.y, bench.position.y + 1.0, "shovel stays above the bench")
	assert_almost_eq(rect.size.y, gold.size.y, 0.01, "shovel matches gold plaque height")
	assert_false(rect.intersects(shop), "shovel must not cover the shop")
	assert_false(rect.intersects(bench), "shovel must not cover the bench")
	assert_false(rect.intersects(gold), "shovel must not cover the gold plaque")
	assert_lt(rect.end.x, screen.x, "shovel stays on screen")


func test_falls_back_to_bench_right_when_notch_is_empty() -> void:
	var screen := Vector2(1600, 1000)
	var shop := Rect2(Vector2(1000.0, 100.0), Vector2(300.0, 500.0))
	var bench := Rect2(Vector2(1000.0, 610.0), Vector2(400.0, 200.0))
	var rect: Rect2 = SellShovelLayout.rect_for(Rect2(), shop, bench, screen, 1.0)

	assert_gt(rect.size.x, 0.0, "fallback keeps shovel visible")
	assert_gt(rect.position.x, bench.end.x, "fallback sits right of the bench")
	assert_false(rect.intersects(shop), "fallback must not cover the shop")
	assert_false(rect.intersects(bench), "fallback must not cover the bench")
	assert_lt(rect.end.x, screen.x, "fallback stays on screen")
	assert_lt(rect.end.y, screen.y, "fallback stays on screen vertically")


func test_stays_visible_on_a_narrow_screen() -> void:
	var screen := Vector2(1024, 640)
	var shop := Rect2(Vector2(760.0, 60.0), Vector2(236.0, 500.0))
	var bench := Rect2(Vector2(760.0, 575.0), Vector2(250.0, 60.0))
	var rect: Rect2 = SellShovelLayout.rect_for(Rect2(), shop, bench, screen, 0.7)

	assert_gt(rect.size.x, 0.0, "shovel should still be visible")
	assert_ge(rect.position.x, 0.0)
	assert_ge(rect.position.y, 0.0)
	assert_le(rect.end.x, screen.x)
	assert_le(rect.end.y, screen.y)


func test_empty_screen_returns_empty_rect() -> void:
	assert_eq(
		SellShovelLayout.rect_for(Rect2(), Rect2(), Rect2(), Vector2.ZERO, 1.0),
		Rect2(),
		"no screen means no shovel"
	)
