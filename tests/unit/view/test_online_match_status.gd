extends TestCase

## 联机状态条几何：必须在结束回合按钮左侧、与按钮同一顶边，且不压到下面的回合标签。

const StatusScript := preload("res://scenes/match/online_match_status.gd")


func test_status_bar_sits_left_of_end_turn_at_1600x1000() -> void:
	var metrics: Dictionary = StatusScript.metrics_for(Vector2(1600, 1000))
	var panel: Rect2 = metrics["panel"]
	var button_left: float = metrics["button_left"]
	assert_almost_eq(panel.position.y, 22.0, 0.01, "same top as end-turn")
	assert_almost_eq(panel.size.y, 42.0, 0.01, "compact height")
	assert_lt(panel.end.x, button_left, "must end before the end-turn button")
	assert_almost_eq(panel.end.x, button_left - 16.0, 0.01, "16px gap")
	assert_lt(panel.end.y, 66.0, "must not overlap the round label")
	assert_gt(panel.position.x, 1000.0, "should stay in the right half")


func test_status_bar_scales_on_small_screen() -> void:
	var metrics: Dictionary = StatusScript.metrics_for(Vector2(1366, 768))
	var panel: Rect2 = metrics["panel"]
	var button_left: float = metrics["button_left"]
	assert_lt(panel.end.x, button_left, "must stay left of the button")
	assert_lt(panel.end.y, 66.0 * 0.768, "must not overlap the round label")
	assert_gt(panel.size.x, 240.0, "must remain readable")


func test_status_bar_fits_ultrawide() -> void:
	var metrics: Dictionary = StatusScript.metrics_for(Vector2(2560, 1440))
	var panel: Rect2 = metrics["panel"]
	assert_lt(panel.end.x, 2560.0, "must stay on screen")
	assert_lt(panel.end.y, 1440.0, "must stay on screen")
