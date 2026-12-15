extends TestCase

## UI 层级表：完整顺序不递减，关键层级关系固定。
## 新增 UI 层时先登记 scripts/ui/ui_layers.gd，再在这里补断言。

const UiLayers := preload("res://scripts/ui/ui_layers.gd")


func test_order_is_non_decreasing() -> void:
	var order: Array = UiLayers.ORDER
	assert_gt(order.size(), 0, "layer order should not be empty")
	for i in range(1, order.size()):
		assert_ge(int(order[i]), int(order[i - 1]),
			"layer %d (%d) must not render below layer %d (%d)" % [
				i, int(order[i]), i - 1, int(order[i - 1])
			])


func test_skill_menu_covers_the_sell_shovel() -> void:
	assert_gt(UiLayers.SKILL_MENU, UiLayers.SELL_SHOVEL,
		"skill menu must render above the sell shovel")


func test_hover_hint_covers_the_sell_shovel() -> void:
	assert_gt(UiLayers.HOVER_HINT, UiLayers.SELL_SHOVEL,
		"hover hint must render above the sell shovel")


func test_active_overlays_stack_in_order() -> void:
	assert_gt(UiLayers.CHEST_ANIMATION, UiLayers.SKILL_MENU)
	assert_gt(UiLayers.CHEST_OVERLAY, UiLayers.CHEST_ANIMATION)
	assert_gt(UiLayers.TOAST, UiLayers.CHEST_OVERLAY)
	assert_gt(UiLayers.SETTINGS, UiLayers.TOAST)


func test_known_equal_value_pair_is_documented() -> void:
	assert_eq(UiLayers.MATCH_RESULT, UiLayers.DRAG_SHADOW,
		"drag shadow and match result share z=3500; split them if they can ever coexist")


func test_targeting_focus_stacks_above_context_ui() -> void:
	assert_gt(UiLayers.TARGETING_FOCUS, UiLayers.CHEST_OVERLAY,
		"targeting focus covers the match scene while selecting")
	assert_gt(UiLayers.TARGETING_ARROW, UiLayers.TARGETING_FOCUS,
		"the aim arrow stays above the dim layer")
	assert_gt(UiLayers.TARGETING_HOVER_PIECE, UiLayers.TARGETING_FOCUS,
		"the hovered target piece stays above the dim layer")
	assert_gt(UiLayers.TARGETING_ARROW, UiLayers.TARGETING_HOVER_PIECE,
		"the aim arrow stays above the hovered piece")
	assert_gt(UiLayers.TOAST, UiLayers.TARGETING_ARROW,
		"toast stays readable above the focus layer")
