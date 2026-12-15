extends TestCase

## 技能选目标聚焦层：压暗、提示显隐、结束恢复与箭头层级。
## 只测视图自身的状态机，不加载主场景。

const TargetingFocusOverlay := preload("res://scripts/ui/targeting_focus_overlay.gd")
const UiLayers := preload("res://scripts/ui/ui_layers.gd")


## 只提供聚焦层需要的 unit_view 查询；棋子用普通 Control 代替。
class FakeBoard extends Control:
	var views := {}

	func unit_view(unit_id: String):
		return views.get(unit_id)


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


func test_dim_is_light_and_the_frame_sits_outside_the_tile() -> void:
	assert_le(TargetingFocusOverlay.DIM.a, 0.40,
		"dim must stay light enough to read the board")
	assert_gt(TargetingFocusOverlay.FRAME_GROW, 0.0,
		"target frame grows outside the tile so piece badges stay visible")


func test_hovering_a_target_raises_its_piece_above_the_dim() -> void:
	var overlay = _make()
	var board := FakeBoard.new()
	var view := Control.new()
	view.z_index = 880
	board.add_child(view)
	board.views["u1"] = view

	overlay.begin(
		"请选择一个目标", board, [Vector2i(1, 1)], "skill", null,
		{Vector2i(1, 1): "u1"}
	)
	overlay.set_hover_cell(Vector2i(1, 1))
	assert_false(view.z_as_relative, "raised piece leaves the board's relative z")
	assert_eq(view.z_index, UiLayers.TARGETING_HOVER_PIECE,
		"hovered target piece renders above the dim")
	assert_false(overlay.is_prompt_visible(),
		"hovering a legal target counts as starting the selection")

	overlay.set_hover_cell(Vector2i(2, 2))
	assert_true(view.z_as_relative, "leaving the target restores relative z")
	assert_eq(view.z_index, 880, "leaving the target restores the original z")

	overlay.end()
	overlay.free()
	board.free()
