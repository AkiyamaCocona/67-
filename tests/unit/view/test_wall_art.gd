extends TestCase

## 安检墙纯表现单测（不加载主场景）：
## - 1/2/3/5 格墙块几何（覆盖 cells 包围盒、内收 0.06–0.10 格、不越界）；
## - HP 文本/颜色（当前 hp、不显示 /max；满血白 / 未满红）与字号/居中；3 位数 300 布局；
## - 视图动画时间轴（spawn 0.30s / hit 0.18s / destroy 0.32s）与终态；
## - 不旋转文字/视图（只平移与淡出）；敌我边框分色保留。

const WallArt := preload("res://scripts/art/wall_art.gd")
const WallView := preload("res://scripts/board/wall_view.gd")


func _cells(count: int) -> Array:
	var rects: Array = []
	for i in count:
		rects.append(Rect2(float(i) * 100.0, 0.0, 100.0, 100.0))
	return rects


func test_block_rect_geometry_for_1_2_3_cells() -> void:
	var single: Rect2 = WallArt.block_rect(_cells(1))
	assert_almost_eq(single.size.x, 84.0, 0.01, "1 cell block inset 0.08 on both sides")
	assert_almost_eq(single.size.y, 84.0, 0.01, "1 cell block height inset")
	assert_almost_eq(single.position.x, 8.0, 0.01, "inset from cell left edge")
	assert_almost_eq(single.position.y, 8.0, 0.01, "inset from cell top edge")

	var double: Rect2 = WallArt.block_rect(_cells(2))
	assert_almost_eq(double.size.x, 184.0, 0.01, "1x2 wall spans two cells minus insets")
	assert_almost_eq(double.size.y, 84.0, 0.01, "1x2 wall keeps single-cell height inset")

	var triple: Rect2 = WallArt.block_rect(_cells(3))
	assert_almost_eq(triple.size.x, 284.0, 0.01, "1x3 wall spans three cells minus insets")
	assert_almost_eq(triple.size.y, 84.0, 0.01, "1x3 wall keeps single-cell height inset")
	assert_almost_eq(triple.position.x, 8.0, 0.01, "block starts inside outer cell")
	assert_almost_eq(triple.end.x, 292.0, 0.01, "block ends inside outer cell")
	assert_le(WallArt.INSET_RATIO, 0.10, "inset stays within 0.06-0.10 spec band")
	assert_ge(WallArt.INSET_RATIO, 0.06, "inset stays within 0.06-0.10 spec band")
	assert_true(WallArt.block_rect([]) == Rect2(), "empty cells -> empty rect")


func test_block_rect_and_hp_for_five_cell_wall_hp_300() -> void:
	var five: Rect2 = WallArt.block_rect(_cells(5))
	assert_almost_eq(five.size.x, 484.0, 0.01, "1x5 wall spans five cells minus insets")
	assert_almost_eq(five.size.y, 84.0, 0.01, "1x5 wall keeps single-cell height inset")
	assert_almost_eq(five.position.x, 8.0, 0.01, "1x5 block starts inside first cell")
	assert_almost_eq(five.end.x, 492.0, 0.01, "1x5 block ends inside fifth cell")
	assert_eq(WallArt.hp_text(300), "300", "three-digit total hp text")
	assert_eq(WallArt.hp_color(300, 300), WallArt.HP_FULL, "full 300 hp uses white")
	assert_eq(WallArt.hp_color(240, 300), WallArt.HP_HURT, "damaged 3★ wall uses hurt red")
	var font := SystemFont.new()
	var five_rect := Rect2(8.0, 8.0, 484.0, 84.0)
	var layout: Dictionary = WallArt.hp_text_layout(font, 300, 300, five_rect)
	assert_eq(str(layout["text"]), "300", "1x5 layout shows 300")
	assert_eq(layout["center"], five_rect.get_center(), "300 centered on the 1x5 block")
	var size := int(layout["font_size"])
	assert_ge(float(size) / five_rect.size.y, 0.34, "font size within 0.34-0.40 of wall height")
	assert_le(float(size) / five_rect.size.y, 0.40, "font size within 0.34-0.40 of wall height")
	var single_rect := Rect2(8.0, 8.0, 84.0, 84.0)
	var one_layout: Dictionary = WallArt.hp_text_layout(font, 60, 60, single_rect)
	assert_eq(str(one_layout["text"]), "60", "1x1 3★ wall shows 60")
	assert_eq(one_layout["center"], single_rect.get_center(), "1x1 hp centered")
	var single300: Dictionary = WallArt.hp_text_layout(font, 300, 300, single_rect)
	assert_eq(str(single300["text"]), "300", "3-digit hp text layout works on a 1x1 block")
	assert_eq(single300["center"], single_rect.get_center(), "3-digit hp centered on 1x1")

	var view = WallView.new()
	view.configure(
		"wall_5",
		[Vector2i(1, 3), Vector2i(2, 3), Vector2i(3, 3), Vector2i(4, 3), Vector2i(5, 3)],
		300, 300, "player", five_rect, font, false
	)
	assert_eq(view.cells.size(), 5, "view stores 5 cells")
	assert_eq(view.hp, 300, "view stores 300 hp")
	assert_eq(view.max_hp, 300, "view stores 300 max hp")
	assert_eq(int(view.current_params()["cell_count"]), 5, "params carry 5 cells for dust")
	assert_eq(int(view.current_params()["hp"]), 300, "params carry 300 hp")
	assert_false(bool(view.current_params()["enemy"]), "friendly flag preserved")
	view.free()


func test_hp_text_color_and_layout() -> void:
	assert_eq(WallArt.hp_text(90), "90", "hp text shows current total hp only")
	assert_eq(WallArt.hp_text(-3), "0", "negative clamps to 0")
	var full: Color = WallArt.hp_color(90, 90)
	var hurt: Color = WallArt.hp_color(86, 90)
	assert_eq(full, WallArt.HP_FULL, "full hp uses white color")
	assert_eq(hurt, WallArt.HP_HURT, "hurt hp uses red color")
	assert_gt(hurt.r, hurt.g, "hurt color is red-dominant")
	assert_gt(full.r, 0.9, "full hp is bright white")
	assert_gt(full.g, 0.9, "full hp is bright white")
	assert_gt(full.b, 0.85, "full hp is bright white")
	assert_ne(WallArt.hp_color(0, 30), WallArt.HP_FULL, "zero hp is hurt red")

	var rect := Rect2(8.0, 8.0, 284.0, 84.0)
	var font := SystemFont.new()
	var layout: Dictionary = WallArt.hp_text_layout(font, 90, 90, rect)
	assert_eq(str(layout["text"]), "90", "layout text is current hp")
	assert_eq(layout["color"], WallArt.HP_FULL, "layout carries full color")
	assert_eq(layout["center"], rect.get_center(), "hp text centered on the wall block")
	var size := int(layout["font_size"])
	assert_ge(float(size) / rect.size.y, 0.34, "font size within 0.34-0.40 of wall height")
	assert_le(float(size) / rect.size.y, 0.40, "font size within 0.34-0.40 of wall height")
	var hurt_layout: Dictionary = WallArt.hp_text_layout(font, 60, 90, rect)
	assert_eq(hurt_layout["color"], WallArt.HP_HURT, "hurt layout switches to red")


func test_view_animation_timeline_and_final_states() -> void:
	assert_ge(WallView.APPEAR_TIME, 0.25, "spawn animation ~0.25-0.35s")
	assert_le(WallView.APPEAR_TIME, 0.35, "spawn animation ~0.25-0.35s")
	assert_ge(WallView.DESTROY_TIME, 0.25, "destroy animation ~0.25-0.35s")
	assert_le(WallView.DESTROY_TIME, 0.35, "destroy animation ~0.25-0.35s")
	assert_almost_eq(WallView.HIT_TIME, 0.18, 0.02, "hit flash ~0.18s")

	var view = WallView.new()
	view.configure("wall_1", [Vector2i(1, 2), Vector2i(2, 2)], 90, 90, "player",
		Rect2(8.0, 8.0, 184.0, 84.0), SystemFont.new())
	assert_eq(view.wall_id, "wall_1", "wall id stored")
	assert_eq(view.cells.size(), 2, "cells stored")
	assert_eq(view.hp, 90, "hp stored")
	assert_eq(view.max_hp, 90, "max hp stored")
	assert_eq(view.position, Vector2(8.0, 8.0), "block rect applied")
	assert_eq(view.size, Vector2(184.0, 84.0), "block rect applied")

	view.play_appear()
	assert_eq(str(view.phase), "appear", "appear starts")
	assert_true(view.is_animating(), "appear animates")
	assert_lt(float(view.current_params()["appear"]), 1.0, "appear starts from 0..1 progress")
	view.advance(WallView.APPEAR_TIME + 0.01)
	assert_eq(str(view.phase), "active", "appear settles into active")
	assert_false(view.is_animating(), "steady state is static")

	view.set_hp(86)
	assert_eq(view.hp, 86, "hp updates")
	assert_false(view.is_animating(), "hp update alone does not animate")
	view.play_hit()
	assert_gt(float(view.current_params()["flash"]), 0.0, "hit starts flash")
	view.advance(0.03)
	assert_gt(float(view.current_params()["shake"].length()), 0.0, "hit shakes slightly")
	view.advance(WallView.HIT_TIME + 0.01)
	assert_almost_eq(float(view.current_params()["flash"]), 0.0, 0.0001, "flash ends ~0.18s")
	assert_almost_eq(float(view.current_params()["shake"].length()), 0.0, 0.0001, "shake ends")

	var finished: Array = []
	view.destroy_finished.connect(func(id: String) -> void: finished.append(id))
	view.play_destroy()
	assert_eq(str(view.phase), "destroy", "destroy starts")
	view.advance(WallView.DESTROY_TIME * 0.5)
	assert_eq(str(view.phase), "destroy", "destroy still playing midway")
	assert_gt(float(view.current_params()["destroy"]), 0.0, "destroy progress advances")
	view.advance(WallView.DESTROY_TIME * 0.5 + 0.01)
	assert_eq(str(view.phase), "done", "destroy finishes")
	assert_false(view.is_animating(), "destroy final state is idle")
	assert_eq(finished, ["wall_1"], "destroy_finished emitted once with wall id")
	view.free()


func test_view_never_rotates_or_scales_text() -> void:
	var view = WallView.new()
	view.configure("wall_2", [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)],
		90, 90, "enemy", Rect2(10.0, 20.0, 284.0, 84.0), SystemFont.new())
	assert_eq(view.rotation, 0.0, "wall view never rotates")
	assert_eq(view.scale, Vector2.ONE, "wall view never mirrors/flips text")
	view.play_hit()
	view.advance(WallView.HIT_TIME * 0.5)
	assert_eq(view.rotation, 0.0, "hit shake only translates")
	assert_eq(view.scale, Vector2.ONE, "hit shake never scales")
	view.free()


func test_side_frame_colors_friend_gold_enemy_red() -> void:
	var friend: Color = WallArt.frame_color(false)
	var enemy: Color = WallArt.frame_color(true)
	assert_eq(friend, WallArt.GOLD, "friendly wall keeps existing gold frame")
	assert_eq(enemy, WallArt.FRAME_ENEMY, "enemy wall uses red frame")
	assert_ne(friend, enemy, "friendly and enemy frame colors differ")
	assert_gt(friend.r, friend.g, "friendly gold is warm")
	assert_gt(friend.g, friend.b, "friendly gold is yellow-dominant")
	assert_gt(enemy.r, enemy.g * 1.8, "enemy frame is red-dominant over green")
	assert_gt(enemy.r, enemy.b * 1.8, "enemy frame is red-dominant over blue")
	assert_ne(WallArt.frame_light(false), WallArt.frame_light(true), "highlight colors differ")
	var friend_light: Color = WallArt.frame_light(false)
	var enemy_light: Color = WallArt.frame_light(true)
	assert_eq(friend_light, WallArt.GOLD_LIGHT, "friendly highlight stays pale gold")
	assert_gt(enemy_light.r, enemy_light.b, "enemy highlight is red")
	# 敌方红框与未满血 HP 红字必须可区分：红框更深、HP 红字更亮，且 HP 自带深墨描边。
	assert_ne(enemy, WallArt.HP_HURT, "enemy red frame differs from hurt hp red text")
	assert_gt(WallArt.HP_HURT.r, enemy.r, "hurt hp stays brighter than the enemy frame")
	assert_gt(WallArt.HP_OUTLINE.a, 0.9, "hp text keeps a strong dark outline")


func test_wall_layer_z_sits_between_ground_and_units() -> void:
	assert_eq(WallArt.Z_LAYER, 878, "wall layer z is 878")
	assert_gt(WallArt.Z_LAYER, 875, "above ground treasures (875)")
	assert_gt(WallArt.Z_LAYER, 870, "above ground effects (870)")
	assert_lt(WallArt.Z_LAYER, 879, "below fatian form layer (879)")
	assert_lt(WallArt.Z_LAYER, 880, "below piece views (880)")
	assert_lt(WallArt.Z_LAYER, 900, "below hero views (900)")
