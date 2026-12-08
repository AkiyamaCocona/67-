extends TestCase

## 普通棋子与英雄共用右下角生命徽记；这里验证普通棋子视图能接收并钳制 HP。

const PieceView := preload("res://scripts/art/piece_view.gd")
const HpBadge := preload("res://scripts/art/hp_badge.gd")


func test_piece_view_hp_clamps_and_tracks_state() -> void:
	var view = PieceView.new()
	view.set_hp(58, 70)
	assert_eq(view.hp, 58, "normal piece hp follows authored value")
	assert_eq(view.max_hp, 70, "normal piece max hp follows authored value")
	view.set_hp(99, 70)
	assert_eq(view.hp, 70, "hp never exceeds max")
	view.set_hp(-5, 70)
	assert_eq(view.hp, 0, "hp never goes below zero")
	view.free()


func test_piece_hp_uses_same_colors_and_format_as_hero() -> void:
	assert_eq(HpBadge.hp_text_color(70, 70), HpBadge.HP_FULL_COLOR)
	assert_eq(HpBadge.hp_text_color(58, 70), HpBadge.HP_HURT_COLOR)
	assert_eq(HpBadge.format_hp(70), "70")
	assert_eq(HpBadge.format_hp(1500), "1.5K")
