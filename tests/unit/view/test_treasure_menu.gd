extends TestCase

## 宝器栏视图与布局：默认贴棋子左侧；左侧放不下时叠在技能栏上面/下面；
## 只展示名称/描述/状态，打开和关闭不修改任何规则状态。

const TreasureMenu := preload("res://scripts/ui/treasure_menu.gd")
const Layout := preload("res://scripts/ui/treasure_menu_layout.gd")
const UiLayers := preload("res://scripts/ui/ui_layers.gd")


func _font() -> SystemFont:
	return SystemFont.new()


func _treasure() -> Dictionary:
	return {
		"id": "dinghai_shenzhen",
		"name": "定海神针",
		"desc": "东海定海神针，重一万三千五百斤。",
		"status": "已装备",
		"suspended": false,
	}


func test_default_sits_left_of_piece() -> void:
	var menu = TreasureMenu.new()
	menu.setup(_font())
	var anchor := Rect2(700.0, 420.0, 80.0, 80.0)
	menu.show_for(_treasure(), anchor, Rect2(), false, Vector2(1600, 1000), 1.0)
	assert_true(menu.is_showing(), "treasure menu shows")
	assert_eq(menu.side(), "left", "default side is left")
	assert_true(menu.panel_global_rect().end.x <= anchor.position.x, "panel left of anchor")
	assert_eq(menu.treasure_name_text(), "定海神针", "treasure name shown")
	assert_eq(menu.status_text(), "已装备", "status shown")
	assert_true(menu.desc_text().find("一万三千五百斤") >= 0, "description shown")
	assert_true(menu.contains_global_point(menu.panel_global_rect().get_center()),
		"contains panel centre")
	assert_eq(menu.z_index, UiLayers.SKILL_MENU, "same layer as skill menu")
	menu.hide_menu(false)
	assert_false(menu.is_showing(), "hidden after close")
	menu.free()


func test_wide_footprint_anchor_no_overlap_with_skill_panel() -> void:
	# 法天象地 3×3 footprint 作为 anchor（3 格宽）：宝器栏贴其左侧，不压大图；
	# 技能栏同开时两面板互不相压（布局入口保持原样，只换更宽的 anchor）。
	var anchor := Rect2(500.0, 360.0, 270.0, 270.0)
	var metrics: Dictionary = Layout.metrics(anchor, Vector2(1600, 1000), 1.0)
	var panel: Rect2 = metrics["panel"]
	assert_false(panel.intersects(anchor), "treasure panel must not overlap the 3-cell footprint")
	assert_eq(str(metrics["side"]), "left", "wide anchor still opens treasure panel to the left")
	# 技能栏按同一 footprint anchor 落到右侧；宝器栏在左侧，两者不重叠。
	var skill_rect := Rect2(782.0, 340.0, 210.0, 220.0)
	var both: Dictionary = Layout.metrics(anchor, Vector2(1600, 1000), 1.0, skill_rect, true)
	assert_false((both["panel"] as Rect2).intersects(skill_rect),
		"treasure and skill panels must not overlap when both open")
	assert_false((both["panel"] as Rect2).intersects(anchor),
		"treasure panel still clear of the footprint with skill panel open")


func test_left_edge_stacks_above_skill_panel() -> void:
	var anchor := Rect2(20.0, 420.0, 80.0, 80.0)
	var skill_rect := Rect2(112.0, 370.0, 210.0, 180.0)
	var metrics: Dictionary = Layout.metrics(anchor, Vector2(1600, 1000), 1.0, skill_rect, true)
	var panel: Rect2 = metrics["panel"]
	assert_eq(str(metrics["side"]), "above", "no room on left -> above skill panel")
	assert_true(panel.end.y <= skill_rect.position.y, "treasure panel above skill panel")
	assert_false(panel.intersects(skill_rect), "no overlap with skill panel")
	assert_true(panel.position.y >= 0.0, "stays on screen")


func test_left_edge_stacks_below_skill_panel_when_top_is_full() -> void:
	var anchor := Rect2(20.0, 100.0, 80.0, 80.0)
	var skill_rect := Rect2(112.0, 40.0, 210.0, 220.0)
	var metrics: Dictionary = Layout.metrics(anchor, Vector2(1600, 1000), 1.0, skill_rect, true)
	var panel: Rect2 = metrics["panel"]
	assert_eq(str(metrics["side"]), "below", "falls to below when above does not fit")
	assert_true(panel.position.y >= skill_rect.end.y, "treasure panel below skill panel")
	assert_false(panel.intersects(skill_rect), "no overlap with skill panel")
	assert_true(panel.end.y <= 1000.0, "stays on screen")


func test_skill_flipped_left_near_right_edge_does_not_overlap() -> void:
	var anchor := Rect2(1480.0, 420.0, 80.0, 80.0)
	var skill_rect := Rect2(1258.0, 370.0, 210.0, 180.0)
	var metrics: Dictionary = Layout.metrics(anchor, Vector2(1600, 1000), 1.0, skill_rect, true)
	var panel: Rect2 = metrics["panel"]
	assert_false(panel.intersects(skill_rect), "treasure panel must dodge a left-flipped skill panel")
	assert_true(str(metrics["side"]) in ["above", "below"], "stacks above/below flipped skill panel")
	assert_true(panel.position.x >= 0.0 and panel.end.x <= 1600.0, "stays on screen")


func test_tiny_screen_still_fits_on_screen() -> void:
	var anchor := Rect2(10.0, 90.0, 60.0, 60.0)
	var skill_rect := Rect2(78.0, 70.0, 190.0, 300.0)
	var metrics: Dictionary = Layout.metrics(anchor, Vector2(360, 420), 1.0, skill_rect, true)
	var panel: Rect2 = metrics["panel"]
	assert_true(panel.position.x >= 0.0 and panel.position.y >= 0.0,
		"panel clamped to screen top-left")
	assert_true(panel.end.x <= 360.0 and panel.end.y <= 420.0,
		"panel clamped to screen bottom-right")


func test_no_skill_falls_back_to_right_of_piece() -> void:
	var anchor := Rect2(20.0, 420.0, 80.0, 80.0)
	var metrics: Dictionary = Layout.metrics(anchor, Vector2(1600, 1000), 1.0, Rect2(), false)
	var panel: Rect2 = metrics["panel"]
	assert_eq(str(metrics["side"]), "right", "without skill panel uses right side")
	assert_true(panel.position.x >= anchor.end.x, "panel right of anchor")


func test_suspended_status_text_is_shown() -> void:
	var menu = TreasureMenu.new()
	menu.setup(_font())
	var treasure := _treasure()
	treasure["suspended"] = true
	treasure["status"] = "变身中 · 挂起"
	menu.show_for(treasure, Rect2(700, 420, 80, 80), Rect2(), false, Vector2(1600, 1000), 1.0)
	assert_eq(menu.status_text(), "变身中 · 挂起", "suspended status shown")
	menu.hide_menu(false)
	menu.free()
