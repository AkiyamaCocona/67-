extends TestCase

## 技能选目标聚焦层：压暗、提示显隐、结束恢复与箭头层级。
## 只测视图自身的状态机，不加载主场景。

const TargetingFocusOverlay := preload("res://scripts/ui/targeting_focus_overlay.gd")
const UiLayers := preload("res://scripts/ui/ui_layers.gd")


func _make() -> Control:
	var overlay = TargetingFocusOverlay.new()
	overlay.setup(SystemFont.new())
	return overlay


func test_begin_shows_prompt_then_selection_hides_it() -> void:
	var overlay = _make()
	var board := Control.new()
	overlay.begin("请选择一个目标", board, [Vector2i(1, 2)], "skill")

	assert_true(overlay.is_active(), "focus is active after begin")
	assert_true(overlay.visible, "focus layer is visible")
	assert_true(overlay.is_prompt_visible(), "prompt shows before selecting")

	overlay.begin_selection()
	assert_false(overlay.is_prompt_visible(), "prompt hides once selection starts")
	assert_true(overlay.is_active(), "dim stays while selecting")

	overlay.end()
	assert_false(overlay.is_active(), "focus ends")
	assert_false(overlay.visible, "focus layer hides")
	overlay.free()
	board.free()


func test_end_restores_the_aim_arrow_layer() -> void:
	var overlay = _make()
	var board := Control.new()
	var arrow := Control.new()
	arrow.z_index = UiLayers.ATTACK_ARROW

	overlay.begin("请选择一个目标", board, [Vector2i(0, 0)], "skill", arrow)
	assert_eq(arrow.z_index, UiLayers.TARGETING_ARROW,
		"aim arrow is raised above the dim layer")

	overlay.end()
	assert_eq(arrow.z_index, UiLayers.ATTACK_ARROW,
		"aim arrow returns to its normal layer")
	overlay.free()
	board.free()
	arrow.free()


func test_move_kind_uses_the_move_palette() -> void:
	var overlay = _make()
	var board := Control.new()
	overlay.begin("请选择一个目标", board, [Vector2i(2, 2)], "move")
	assert_eq(overlay._border, TargetingFocusOverlay.MOVE_BORDER,
		"cloud landing cells keep the green move language")
	overlay.end()
	overlay.free()
	board.free()
