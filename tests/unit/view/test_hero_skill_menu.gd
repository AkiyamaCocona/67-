extends TestCase

## 英雄技能菜单视图：构建、右侧弹出/靠右翻转、技能名与金币、关闭状态。

const HeroSkillMenu := preload("res://scripts/ui/hero_skill_menu.gd")


func _font() -> SystemFont:
	return SystemFont.new()


func _skills() -> Array:
	return [
		{"id": "s1", "name": "墨 锋", "cost": 3, "desc": ""},
		{"id": "s2", "name": "墨 影", "cost": 7, "desc": ""},
	]


func test_show_on_right_with_name_and_cost() -> void:
	var menu = HeroSkillMenu.new()
	menu.setup(_font())
	var hero_rect := Rect2(100.0, 100.0, 80.0, 80.0)
	menu.show_for(hero_rect, "墨 将", _skills(), 10, true, Vector2(1600, 1000), 1.0)

	assert_true(menu.is_showing(), "menu is showing")
	assert_true(menu.visible, "root visible")
	assert_eq(menu.skill_button_count(), 2, "two skill rows")
	assert_eq(menu.skill_name_at(0), "墨 锋", "first skill name")
	assert_eq(menu.skill_cost_at(0), 3, "first skill cost")
	assert_eq(menu.skill_cost_at(1), 7, "second skill cost")
	assert_true(menu._panel_home.x > hero_rect.end.x, "panel opens to the right")
	assert_true(
		menu.contains_global_point(menu._panel_view.position + menu._panel_view.size * 0.5),
		"panel centre is inside the menu"
	)
	assert_false(
		menu.contains_global_point(Vector2(20.0, 20.0)),
		"outside point is not inside the menu"
	)

	menu.hide_menu(false)
	assert_false(menu.is_showing(), "hidden after close")
	assert_false(menu.visible, "root hidden after close")
	menu.free()


func test_flips_left_near_right_screen_edge() -> void:
	var menu = HeroSkillMenu.new()
	menu.setup(_font())
	var hero_rect := Rect2(1480.0, 400.0, 80.0, 80.0)
	menu.show_for(hero_rect, "玉 主", _skills(), 2, false, Vector2(1600, 1000), 1.0)

	assert_true(menu.is_showing(), "menu is showing")
	assert_true(menu._panel_home.x < hero_rect.position.x, "panel flips to the left")
	assert_eq(menu.footer_text(), "本 回 合 已 行 动", "acted hero shows footer note")
	assert_true(menu._panel_home.y >= 0.0, "panel stays on screen")

	menu.hide_menu(false)
	menu.free()


func test_hovering_skill_row_shows_the_desc_tooltip() -> void:
	var menu = HeroSkillMenu.new()
	menu.setup(_font())
	var skills := [
		{"id": "s1", "name": "墨 锋", "cost": 3, "desc": "第一段。"},
		{"id": "s2", "name": "墨 影", "cost": 7, "desc": ""},
	]
	menu.show_for(
		Rect2(100, 100, 80, 80), "墨 将", skills, 10, true, Vector2(1600, 1000), 1.0
	)

	menu._rows[0].mouse_entered.emit()
	assert_true(menu._desc_tooltip.is_tip_showing(), "hover shows the tooltip")
	assert_eq(menu._desc_tooltip.tip_text(), "第一段。", "first skill description")

	menu._rows[1].mouse_entered.emit()
	assert_eq(menu._desc_tooltip.tip_text(), "暂无", "empty description falls back")

	menu.hide_menu(false)
	assert_false(menu._desc_tooltip.is_tip_showing(), "closing the menu hides the tooltip")
	menu.free()


## 长状态文案在行内一列放不下时，悬停描述框补齐全文（不再靠撑开文字列压铜钱）。
func test_truncated_detail_is_completed_in_hover_tooltip() -> void:
	var menu = HeroSkillMenu.new()
	menu.setup(_font())
	var full_detail := "本 回 合 已 用 过 主 动 技 能"
	var skills := [
		{"id": "s1", "name": "身外化身", "cost": 1, "desc": "召唤分身", "detail": full_detail},
	]
	menu.show_for(Rect2(100, 100, 80, 80), "猴 哥", skills, 10, true, Vector2(1600, 1000), 1.0)

	menu._rows[0].mouse_entered.emit()
	assert_true(
		menu._desc_tooltip.is_tip_showing(),
		"hover opens the description tooltip"
	)
	assert_true(
		menu._desc_tooltip.tip_text().contains(full_detail),
		"full status text is available in the tooltip when the row ellipsizes it"
	)

	menu.hide_menu(false)
	menu.free()


func test_cost_turns_red_when_gold_is_short() -> void:
	var menu = HeroSkillMenu.new()
	menu.setup(_font())
	menu.show_for(Rect2(100, 100, 80, 80), "墨 将", _skills(), 1, true, Vector2(1600, 1000), 1.0)
	assert_false(menu.skill_affordable_at(0), "3 gold is unaffordable with 1 gold")

	menu.update_context(20, true)
	assert_true(menu.skill_affordable_at(0), "cost turns affordable after gold update")

	menu.hide_menu(false)
	menu.free()
