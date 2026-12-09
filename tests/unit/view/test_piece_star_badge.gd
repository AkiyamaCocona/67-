extends "res://tests/test_case.gd"

## 棋子星级徽记：1–3 星钳制；五角星顶点数量固定。

const PieceViewScript = preload("res://scripts/art/piece_view.gd")
const PieceStarBadgeScript = preload("res://scripts/art/piece_star_badge.gd")


func test_star_clamps_to_one_and_three() -> void:
	var view = PieceViewScript.new()
	assert_eq(view.star, 1, "default 1 star")
	view.set_star(2)
	assert_eq(view.star, 2, "2 star")
	view.set_star(3)
	assert_eq(view.star, 3, "3 star")
	view.set_star(9)
	assert_eq(view.star, 3, "clamp to 3")
	view.set_star(0)
	assert_eq(view.star, 1, "clamp to 1")
	view.set_badges_visible(false)
	assert_false(view.badges_visible, "ghost mode can hide HP/ATK badges")
	view.free()


func test_star_polygon_has_ten_points() -> void:
	var points: PackedVector2Array = PieceStarBadgeScript.star_polygon(Vector2(10, 10), 8.0)
	assert_eq(points.size(), 10, "five-point star has ten vertices")
