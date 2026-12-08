extends TestCase

## 英雄左上角展示星级：暂定等于己方商店等级；水墨盾形徽记 + 金色五角星。
## 覆盖：默认隐藏、1–5 封顶、每行星数布局、徽记不越出棋子视图。

const HeroPieceView := preload("res://scripts/board/hero_piece_view.gd")
const HeroRankBadge := preload("res://scripts/art/hero_rank_badge.gd")


func test_view_hides_stars_by_default_and_clamps_to_five() -> void:
	var view = HeroPieceView.new()
	assert_eq(view.stars, 0, "星级在状态同步前不显示")
	view.set_stars(3)
	assert_eq(view.stars, 3, "星级跟随传入值")
	view.set_stars(9)
	assert_eq(view.stars, HeroRankBadge.MAX_STARS, "最多 5 星")
	view.set_stars(-1)
	assert_eq(view.stars, 0, "负星数视为隐藏")
	view.free()


func test_rows_for_each_shop_level() -> void:
	assert_eq(HeroRankBadge.rows_for(0), [])
	assert_eq(HeroRankBadge.rows_for(1), [1])
	assert_eq(HeroRankBadge.rows_for(2), [2])
	assert_eq(HeroRankBadge.rows_for(3), [2, 1])
	assert_eq(HeroRankBadge.rows_for(4), [2, 2])
	assert_eq(HeroRankBadge.rows_for(5), [2, 1, 2])


func test_badge_sits_in_top_left_and_stays_inside() -> void:
	for view_size in [Vector2(64, 64), Vector2(96, 96), Vector2(128, 128), Vector2(160, 120)]:
		var rect: Rect2 = HeroRankBadge.rect_for(view_size)
		assert_ge(rect.position.x, 0.0)
		assert_ge(rect.position.y, 0.0)
		assert_le(rect.end.x, view_size.x, "徽记不超出右边缘")
		assert_le(rect.end.y, view_size.y, "徽记不超出下边缘")
		assert_lt(rect.get_center().x, view_size.x * 0.5, "徽记在左半")
		assert_lt(rect.get_center().y, view_size.y * 0.5, "徽记在上半")


func test_star_outline_has_ten_points() -> void:
	var center := Vector2(20, 20)
	var points: PackedVector2Array = HeroRankBadge.star_points(center, 10.0)
	assert_eq(points.size(), 10)
	assert_almost_eq(points[0].y, 10.0, 0.001, "第一只角朝上")
	assert_almost_eq(points[0].x, 20.0, 0.001, "第一只角在正上方")
	var outer := points[0].distance_to(center)
	var inner := points[1].distance_to(center)
	assert_lt(inner, outer, "内外半径交替")
