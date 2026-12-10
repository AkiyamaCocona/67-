extends TestCase

## 可行动棋子的绿框持续动画：只在可行动时逐帧推进；辉光层由内向外扩张并递减。

const PieceView := preload("res://scripts/art/piece_view.gd")
const HeroPieceView := preload("res://scripts/board/hero_piece_view.gd")
const ActiveGlow := preload("res://scripts/art/active_glow.gd")


func test_piece_view_animation_runs_only_when_actionable() -> void:
	var view = PieceView.new()
	assert_false(view.is_processing(), "默认不动画")
	view.set_active(true)
	assert_true(view.is_processing(), "可行动时逐帧推进边框动效")
	view.set_active(false)
	assert_false(view.is_processing(), "取消可行动后停表")
	view.free()


func test_hero_view_animation_runs_only_when_actionable() -> void:
	var view = HeroPieceView.new()
	assert_false(view.is_processing(), "默认不动画")
	view.set_active(true)
	assert_true(view.is_processing(), "可行动时逐帧推进边框动效")
	view.set_active(false)
	assert_false(view.is_processing(), "取消可行动后停表")
	view.free()


func test_glow_layers_grow_outward_and_fade() -> void:
	var layers: Array = ActiveGlow.GLOW_LAYERS
	assert_gt(float(layers.size()), 2.0, "外发光至少三层同心光晕")
	var prev_grow := -1.0
	var prev_alpha := 2.0
	for layer in layers:
		var grow := float(layer["grow"])
		var alpha := float(layer["alpha"])
		assert_gt(grow, prev_grow, "每层都比内层更向外扩")
		assert_lt(alpha, prev_alpha, "越靠外越淡")
		assert_gt(float(layer["width"]), 0.0, "线宽为正")
		prev_grow = grow
		prev_alpha = alpha


func test_glow_tint_is_brighter_and_more_saturated() -> void:
	for base in [Color("#57b568"), Color("#b2382b")]:
		var tint: Color = ActiveGlow._glow_tint(base)
		assert_gt(tint.v, base.v, "辉光色比边框色更亮")
		assert_gt(tint.s, base.s, "辉光色比边框色更饱和")
		assert_almost_eq(tint.h, base.h, 0.02, "辉光保持原色相")
