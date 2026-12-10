extends TestCase

## 宝箱浮层：打开按钮 / 1–3 张候选 / 关闭状态；只验证构建与切换不报错。

const ChestReward := preload("res://scripts/ui/chest_reward_view.gd")


func _font() -> SystemFont:
	return SystemFont.new()


func _pieces() -> Dictionary:
	return {
		"a2": {
			"id": "a2",
			"rarity": 2,
			"name_key": "piece.a2.name",
			"faction": "ink_court",
			"stats": {"hp": 70, "atk": 12, "spd": 6, "mov": 3, "rng": 1},
		},
		"b2": {
			"id": "b2",
			"rarity": 2,
			"name_key": "piece.b2.name",
			"faction": "jade_court",
			"stats": {"hp": 70, "atk": 12, "spd": 6, "mov": 3, "rng": 1},
		},
	}


func test_prompt_and_one_two_three_choices_layout() -> void:
	var view = ChestReward.new()
	view.setup(_font())
	view.layout_for(Vector2(1600, 1000), 1.0)
	assert_false(view.visible, "starts hidden")

	view.show_prompt(3)
	assert_true(view.visible, "prompt visible")
	assert_eq(view.mode(), "prompt", "prompt mode")

	view.show_choices(3, ["a2"], _pieces())
	assert_true(view.visible, "one-card choices visible")
	assert_eq(view.mode(), "choices", "choices mode")
	var close_center_y: float = view._panel.position.y \
		+ view._close_button.position.y + view._close_button.size.y * 0.5
	var reopen_center_y: float = view._reopen_button.position.y \
		+ view._reopen_button.size.y * 0.5
	assert_almost_eq(
		close_center_y, view._panel.position.y + view._panel.size.y * 0.5,
		0.6, "close button vertically centered in panel"
	)
	assert_almost_eq(
		reopen_center_y, close_center_y, 0.6,
		"reopen button overlays the close button center"
	)

	view.show_choices(3, ["a2", "b2"], _pieces())
	assert_true(view.visible, "two-card choices visible")

	view.show_choices(3, ["a2", "b2", "a2"], _pieces())
	assert_true(view.visible, "three-card choices visible")

	# 关闭候选 → 常驻「打开」按钮 + 挡板 + 光环。
	view.show_reopen()
	assert_true(view.visible, "reopen mode stays visible")
	assert_eq(view.mode(), "reopen", "reopen mode")
	assert_true(view._reopen_button.visible, "reopen button visible")
	assert_true(view._blocker.visible, "reopen blocker visible")
	assert_true(view._reopen_halo.visible, "reopen halo visible")
	assert_eq(view.mouse_filter, Control.MOUSE_FILTER_IGNORE, "reopen view lets hover through")
	assert_eq(view._blocker.mouse_filter, Control.MOUSE_FILTER_IGNORE, "blocker lets hover through")
	assert_eq(view._reopen_button.mouse_filter, Control.MOUSE_FILTER_STOP, "reopen button still clickable")

	# 点「打开」回到候选。
	view.show_choices(3, ["a2", "b2", "a2"], _pieces())
	assert_eq(view.mode(), "choices", "choices after reopen")
	assert_false(view._blocker.visible, "blocker hidden in choices")
	assert_eq(view.mouse_filter, Control.MOUSE_FILTER_STOP, "choices view blocks clicks")

	view.hide_overlay()
	assert_false(view.visible, "hidden after close")
	assert_false(view.is_showing(), "not showing after close")
	view.free()
