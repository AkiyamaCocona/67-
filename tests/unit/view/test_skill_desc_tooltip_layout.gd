extends TestCase

## 技能描述框几何：尺寸、优先侧/翻边、屏幕夹取、尾巴位置。

const LAYOUT := preload("res://scripts/ui/skill_desc_tooltip_layout.gd")


func _font() -> SystemFont:
	return SystemFont.new()


func test_box_size_is_positive_and_wraps_long_text() -> void:
	var font := _font()
	var short_box: Vector2 = LAYOUT.box_size(font, "暂无", 1.0)
	var long_box: Vector2 = LAYOUT.box_size(
		font,
		"这是一段很长的技能描述，用来确认描述框会在固定宽度内换行并随行数增加高度。",
		1.0
	)
	assert_gt(short_box.x, 0.0, "box width")
	assert_gt(short_box.y, 0.0, "box height")
	assert_almost_eq(long_box.x, short_box.x, 0.001, "width is fixed by ui scale")
	assert_gt(long_box.y, short_box.y, "wrapped text grows the box height")


func test_ui_scale_grows_the_box() -> void:
	var font := _font()
	var small: Vector2 = LAYOUT.box_size(font, "暂无", 0.8)
	var large: Vector2 = LAYOUT.box_size(font, "暂无", 1.6)
	assert_gt(large.x, small.x, "larger ui makes a wider box")
	assert_gt(large.y, small.y, "larger ui makes a taller box")


func test_prefers_right_then_flips_near_screen_edge() -> void:
	var box := Vector2(250.0, 90.0)
	var anchor := Rect2(100.0, 200.0, 170.0, 50.0)
	var right: Dictionary = LAYOUT.rect_for(anchor, box, Vector2(1600, 1000), 1.0, "right")
	assert_eq(str(right["side"]), "right", "opens right when there is room")
	assert_gt(float(right["rect"].position.x), anchor.end.x, "box starts right of the row")

	var edge_anchor := Rect2(1450.0, 200.0, 130.0, 50.0)
	var left: Dictionary = LAYOUT.rect_for(edge_anchor, box, Vector2(1600, 1000), 1.0, "right")
	assert_eq(str(left["side"]), "left", "flips left near the right edge")
	assert_lt(float(left["rect"].end.x), edge_anchor.position.x, "box ends left of the row")


func test_stays_inside_screen_margins() -> void:
	var box := Vector2(250.0, 120.0)
	var screen := Vector2(420.0, 260.0)
	var anchor := Rect2(180.0, 120.0, 80.0, 40.0)
	var placement: Dictionary = LAYOUT.rect_for(anchor, box, screen, 1.0, "right")
	var rect: Rect2 = placement["rect"]
	assert_ge(rect.position.x, 7.9, "left margin")
	assert_ge(rect.position.y, 7.9, "top margin")
	assert_le(rect.end.x, screen.x - 7.9, "right margin")
	assert_le(rect.end.y, screen.y - 7.9, "bottom margin")


func test_tail_stays_inside_the_box() -> void:
	var box := Vector2(250.0, 80.0)
	var placement: Dictionary = LAYOUT.rect_for(
		Rect2(100.0, 500.0, 170.0, 50.0), box, Vector2(1600, 1000), 1.0, "right"
	)
	var tail_y := float(placement["tail_y"])
	assert_ge(tail_y, 13.9, "tail is inset from the top")
	assert_le(tail_y, box.y - 13.9, "tail is inset from the bottom")
