extends TestCase

## 技能描述框视图：显示内容、默认「暂无」、切换不闪烁、手动收起。

const Tooltip := preload("res://scripts/ui/skill_desc_tooltip.gd")


func _font() -> SystemFont:
	return SystemFont.new()


func _make() -> Control:
	var tip = Tooltip.new()
	tip.setup(_font())
	tip.auto_hide = false
	return tip


func test_shows_description_next_to_the_row() -> void:
	var tip = _make()
	tip.show_for(
		"墨 锋", "占位英雄技能；具体效果待确认。",
		Rect2(300.0, 300.0, 180.0, 50.0), Vector2(1600, 1000), 1.0, "right"
	)
	assert_true(tip.is_tip_showing(), "tooltip is showing")
	assert_true(tip.visible, "tooltip node is visible")
	assert_eq(tip.tip_title(), "墨 锋", "title")
	assert_eq(tip.tip_text(), "占位英雄技能；具体效果待确认。", "description")
	var rect: Rect2 = tip.tip_rect()
	assert_gt(rect.position.x, 480.0, "tooltip opens right of the row")
	assert_le(rect.end.x, 1592.0, "tooltip stays on screen")
	tip.hide_tip(false)
	assert_false(tip.is_tip_showing(), "hidden after hide_tip")
	assert_false(tip.visible, "node hidden after hide_tip")
	tip.free()


func test_empty_description_falls_back_to_default() -> void:
	var tip = _make()
	tip.show_for(
		"玉 鸣", "   ",
		Rect2(200.0, 200.0, 180.0, 50.0), Vector2(1600, 1000), 1.0, "right"
	)
	assert_eq(tip.tip_text(), "暂无", "blank description shows the default")
	tip.hide_tip(false)
	tip.free()


func test_switching_rows_keeps_the_box_shown() -> void:
	var tip = _make()
	tip.show_for(
		"墨 锋", "第一段。",
		Rect2(200.0, 200.0, 180.0, 50.0), Vector2(1600, 1000), 1.0, "right"
	)
	var first_home: Vector2 = tip._box.position
	tip.show_for(
		"墨 影", "第二段。",
		Rect2(200.0, 500.0, 180.0, 50.0), Vector2(1600, 1000), 1.0, "right"
	)
	assert_true(tip.is_tip_showing(), "still showing after switching")
	assert_eq(tip.tip_title(), "墨 影", "title switched")
	assert_eq(tip.tip_text(), "第二段。", "description switched")
	assert_ne(tip._box.position, first_home, "box follows the new row")
	tip.hide_tip(false)
	tip.free()
