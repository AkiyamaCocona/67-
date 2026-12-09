extends TestCase

## 联机状态条几何：只保留“其余内容”，贴在画面右下角，不占用顶部 HUD。

const StatusScript := preload("res://scenes/match/online_match_status.gd")


func test_status_bar_sits_in_bottom_right_at_1600x1000() -> void:
	var metrics: Dictionary = StatusScript.metrics_for(Vector2(1600, 1000))
	var panel: Rect2 = metrics["panel"]
	assert_almost_eq(panel.end.x, 1600.0 - 28.0, 0.01, "right margin")
	assert_almost_eq(panel.end.y, 1000.0 - 2.0, 0.01, "bottom margin")
	assert_almost_eq(panel.size.y, 32.0, 0.01, "compact height")
	assert_gt(panel.position.x, 1000.0, "should stay in the right half")
	assert_lt(panel.position.y, 1000.0, "must stay on screen")
	assert_gt(panel.position.y, 700.0, "must sit in the bottom area")


func test_status_bar_scales_on_small_screen() -> void:
	var metrics: Dictionary = StatusScript.metrics_for(Vector2(1366, 768))
	var panel: Rect2 = metrics["panel"]
	assert_lt(panel.end.x, 1366.0, "must stay on screen")
	assert_lt(panel.end.y, 768.0, "must stay on screen")
	assert_gt(panel.size.x, 240.0, "must remain readable")
	assert_gt(panel.position.y, 600.0, "must sit in the bottom area")


func test_status_bar_fits_ultrawide() -> void:
	var metrics: Dictionary = StatusScript.metrics_for(Vector2(2560, 1440))
	var panel: Rect2 = metrics["panel"]
	assert_lt(panel.end.x, 2560.0, "must stay on screen")
	assert_lt(panel.end.y, 1440.0, "must stay on screen")
	assert_gt(panel.position.x, 1900.0, "should hug the bottom-right corner")
