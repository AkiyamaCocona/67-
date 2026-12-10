extends TestCase

## 商店 UI 的纯几何/显示规则：不依赖场景树，验证不同分辨率下面板位置与星级钳制。

const ShopLayoutScript := preload("res://scripts/shop/shop_layout.gd")


func test_panel_sits_in_right_column_at_1600x1000() -> void:
	var metrics: Dictionary = ShopLayoutScript.metrics_for(Vector2(1600, 1000))
	var panel: Rect2 = metrics["panel"]
	assert_almost_eq(panel.position.x, 1252.0, 0.01, "panel left")
	assert_almost_eq(panel.position.y, 16.0, 0.01, "panel top")
	assert_almost_eq(panel.size.x, 320.0, 0.01, "panel width")
	assert_almost_eq(panel.size.y, 638.0, 0.01, "panel height")
	assert_almost_eq(panel.end.y, 654.0, 0.01, "panel bottom stays above the bench")
	assert_lt(panel.end.x, 1600.0, "panel must stay inside the screen")
	assert_lt(panel.end.y, 1000.0, "panel must stay inside the screen")
	assert_lt(panel.position.y, 26.0, "panel should start near the top of the screen")
	assert_gt(panel.position.y, 8.0, "panel keeps a small top margin for its shadow")


func test_panel_keeps_bench_clear_at_1366x768() -> void:
	var metrics: Dictionary = ShopLayoutScript.metrics_for(Vector2(1366, 768))
	var panel: Rect2 = metrics["panel"]
	assert_gt(panel.position.x, 1000.0, "panel should stay in the right column")
	assert_lt(panel.end.x, 1366.0, "panel must not overflow right")
	assert_lt(panel.end.y, 768.0, "panel must not overflow bottom")
	assert_gt(panel.size.x, 236.0, "panel should remain readable")
	assert_gt(panel.size.y, 480.0, "panel should keep room for five taller slots")


func test_panel_keeps_right_margin_at_1920x1080() -> void:
	var metrics: Dictionary = ShopLayoutScript.metrics_for(Vector2(1920, 1080))
	var panel: Rect2 = metrics["panel"]
	var ui: float = metrics["ui"]
	assert_almost_eq(panel.end.x, 1920.0 - 28.0 * ui, 0.01, "right margin")
	assert_lt(panel.end.y, 1080.0, "panel must fit vertically")


func test_explicit_left_x_places_panel_next_to_board() -> void:
	var metrics: Dictionary = ShopLayoutScript.metrics_for(Vector2(1600, 1000), 1040.0)
	var panel: Rect2 = metrics["panel"]
	assert_almost_eq(panel.position.x, 1040.0, 0.01, "explicit left x")
	assert_almost_eq(panel.end.x, 1360.0, 0.01, "panel width stays 320")
	assert_almost_eq(panel.position.y, 16.0, 0.01, "top hugs the screen top")
	assert_almost_eq(panel.end.y, 654.0, 0.01, "bottom stays clear of the bench")


func test_ui_scale_matches_shop_layout() -> void:
	assert_almost_eq(ShopLayoutScript.ui_for(Vector2(1600, 1000)), 1.0, 0.001, "reference ui")
	assert_almost_eq(ShopLayoutScript.ui_for(Vector2(1920, 1080)), 1.08, 0.001, "scaled ui")
	assert_almost_eq(ShopLayoutScript.ui_for(Vector2(640, 480)), 0.62, 0.001, "ui clamps low")


func test_star_level_is_clamped_to_one_and_five() -> void:
	assert_eq(ShopLayoutScript.star_count(0, 5), 1, "level below 1 clamps up")
	assert_eq(ShopLayoutScript.star_count(1, 5), 1, "level 1")
	assert_eq(ShopLayoutScript.star_count(3, 5), 3, "level 3")
	assert_eq(ShopLayoutScript.star_count(8, 5), 5, "level above cap clamps down")


func test_level_chinese_numeral() -> void:
	assert_eq(ShopLayoutScript.level_char_for(1), "一")
	assert_eq(ShopLayoutScript.level_char_for(5), "五")
	assert_eq(ShopLayoutScript.level_char_for(99), "八", "out of range falls back to last known numeral")
