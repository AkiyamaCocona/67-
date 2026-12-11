extends TestCase

## 棋子受击反馈：普通棋子与英雄共用同一套红闪 + 横向抖动，播完归位并停表。

const PieceView := preload("res://scripts/art/piece_view.gd")
const HeroView := preload("res://scripts/board/hero_piece_view.gd")
const HitFeedback := preload("res://scripts/art/hit_feedback.gd")


func _piece() -> Dictionary:
	return {
		"id": "ink_blade",
		"name": "墨刀客",
		"rarity": 1,
		"cost": 3,
		"stats": {"hp": 70, "atk": 12},
		"visual": {"motif": "blade"},
	}


func _view():
	var view = PieceView.new()
	view.size = Vector2(72, 72)
	view.setup(_piece(), Color("#3f493f"), "u1")
	return view


func test_play_hit_starts_flash_and_shake() -> void:
	var view = _view()
	var base: Vector2 = view.position
	view.play_hit()
	assert_eq(view.hit_flash, 1.0, "hit starts at full flash")
	view._advance_hit(0.08)
	assert_lt(view.hit_flash, 1.0, "flash fades over time")
	assert_gt(view.position.distance_to(base), 0.0, "token shakes")
	view._advance_hit(0.4)
	assert_eq(view.hit_flash, 0.0, "flash ends")
	assert_lt(view.position.distance_to(base), 0.001, "token returns to rest")
	assert_eq(view._hit_time, -1.0, "hit animation finished")
	view.free()


func test_hit_keeps_processing_after_deactivation() -> void:
	var view = _view()
	view.set_active(true)
	view.play_hit()
	view.set_active(false)
	assert_true(view.is_processing(), "hit keeps processing after deactivation")
	view._advance_hit(0.4)
	assert_false(view.is_processing(), "processing stops after the hit ends")
	view.free()


func test_hero_hit_uses_the_same_feedback() -> void:
	var view = HeroView.new()
	view.size = Vector2(72, 72)
	view.setup("player", "ink", Color("#3f493f"))
	var base: Vector2 = view.position
	view.play_hit()
	assert_eq(view.hit_flash, 1.0, "hero hit starts at full flash")
	view._advance_hit(0.08)
	assert_lt(view.hit_flash, 1.0, "hero flash fades over time")
	assert_gt(view.position.distance_to(base), 0.0, "hero shakes")
	view._advance_hit(0.4)
	assert_eq(view.hit_flash, 0.0, "hero flash ends")
	assert_lt(view.position.distance_to(base), 0.001, "hero returns to rest")
	assert_eq(view._hit_time, -1.0, "hero hit animation finished")
	view.free()


func test_intensity_grows_with_damage_ratio() -> void:
	var light := HitFeedback.intensity_for(1, 100)
	var medium := HitFeedback.intensity_for(25, 100)
	var heavy := HitFeedback.intensity_for(75, 100)
	var full := HitFeedback.intensity_for(100, 100)
	assert_almost_eq(light, 0.425, 0.0001, "1% damage maps to sqrt(0.01)")
	assert_lt(light, medium, "more damage is stronger")
	assert_lt(medium, heavy, "more damage is stronger")
	assert_lt(heavy, full, "more damage is stronger")
	assert_almost_eq(full, HitFeedback.INTENSITY_MAX, 0.0001, "full damage reaches max")


func test_intensity_is_clamped_and_safe() -> void:
	assert_almost_eq(
		HitFeedback.intensity_for(0, 0), HitFeedback.INTENSITY_MIN, 0.0001,
		"zero max hp is treated as 1"
	)
	assert_almost_eq(
		HitFeedback.intensity_for(999, 10), HitFeedback.INTENSITY_MAX, 0.0001,
		"overkill clamps to max"
	)
	assert_almost_eq(
		HitFeedback.intensity_for(-5, 10), HitFeedback.INTENSITY_MIN, 0.0001,
		"negative damage clamps to min"
	)


func test_lethal_hit_enters_top_band() -> void:
	var normal := HitFeedback.intensity_for(3, 30)
	var lethal := HitFeedback.intensity_for(3, 30, true)
	assert_lt(normal, 1.0, "small non-lethal hit stays below the top band")
	assert_ge(lethal, 1.0, "lethal hit is forced into the top band")


func _peak_shake(intensity: float) -> float:
	var peak := 0.0
	var t := 0.0
	while t < HitFeedback.shake_time(intensity):
		peak = maxf(peak, HitFeedback.shake_at(t, 100.0, intensity).length())
		t += 0.005
	return peak


func test_stronger_hit_shakes_harder_and_longer() -> void:
	assert_gt(
		_peak_shake(1.0), _peak_shake(0.4),
		"higher intensity shakes harder"
	)
	assert_gt(
		HitFeedback.flash_time(1.0), HitFeedback.flash_time(0.4),
		"higher intensity flashes longer"
	)


func test_light_hit_finishes_sooner() -> void:
	var view = _view()
	view.play_hit(0.4)
	view._advance_hit(0.26)
	assert_eq(view._hit_time, -1.0, "light hit ends before the default duration")
	view.free()
