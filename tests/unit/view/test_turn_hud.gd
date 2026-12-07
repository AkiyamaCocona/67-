extends TestCase

## 结束回合 HUD 几何：「ESC 设置 + 齿轮」必须贴在按钮下方、同一右边缘，且不压回合标签。

const TurnHudScript := preload("res://scripts/match/turn_hud.gd")


func test_hint_row_sits_under_end_turn_at_1600x1000() -> void:
	var metrics: Dictionary = TurnHudScript.metrics_for(Vector2(1600, 1000))
	var button: Rect2 = metrics["button"]
	var round_label: Rect2 = metrics["round_label"]
	var hint_row: Rect2 = metrics["hint_row"]

	assert_almost_eq(hint_row.position.x, button.position.x, 0.01, "aligned with button left")
	assert_almost_eq(hint_row.end.x, button.end.x, 0.01, "aligned with button right")
	assert_gt(hint_row.position.y, round_label.end.y, "must sit below the round label")
	assert_almost_eq(hint_row.size.y, 20.0, 0.01, "one-line hint height")
	assert_lt(hint_row.end.y, 1000.0, "must stay on screen")


func test_hint_row_scales_on_small_screen() -> void:
	var metrics: Dictionary = TurnHudScript.metrics_for(Vector2(1366, 768))
	var button: Rect2 = metrics["button"]
	var round_label: Rect2 = metrics["round_label"]
	var hint_row: Rect2 = metrics["hint_row"]

	assert_almost_eq(hint_row.end.x, button.end.x, 0.01, "aligned with button right")
	assert_gt(hint_row.position.y, round_label.end.y, "must sit below the round label")
	assert_lt(hint_row.end.x, 1366.0, "must stay on screen")
	assert_lt(hint_row.end.y, 768.0, "must stay on screen")


func test_hint_row_fits_ultrawide() -> void:
	var metrics: Dictionary = TurnHudScript.metrics_for(Vector2(2560, 1440))
	var hint_row: Rect2 = metrics["hint_row"]

	assert_lt(hint_row.end.x, 2560.0, "must stay on screen")
	assert_lt(hint_row.end.y, 1440.0, "must stay on screen")
	assert_gt(hint_row.size.x, 150.0, "must remain readable")
