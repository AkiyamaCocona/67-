extends "res://tests/test_case.gd"

## 增益反馈（第 3、4 层）：强度分档、时长、光晕曲线、墨环进度。

const BUFF_FEEDBACK := preload("res://scripts/art/buff_feedback.gd")


func _near(a: float, b: float) -> bool:
	return absf(a - b) < 0.001


func test_intensity_tiers() -> void:
	assert_true(_near(BUFF_FEEDBACK.intensity_for(0), BUFF_FEEDBACK.INTENSITY_MIN),
		"no gain is the minimum tier")
	var small := BUFF_FEEDBACK.intensity_for(2)
	var medium := BUFF_FEEDBACK.intensity_for(6)
	var big := BUFF_FEEDBACK.intensity_for(20)
	assert_true(small > BUFF_FEEDBACK.INTENSITY_MIN and small < medium, "small < medium")
	assert_true(medium < big, "medium < big")
	assert_true(_near(big, BUFF_FEEDBACK.INTENSITY_MAX), "huge gain caps at max")


func test_durations_grow_with_intensity() -> void:
	assert_true(
		BUFF_FEEDBACK.glow_time(1.1) > BUFF_FEEDBACK.glow_time(0.35),
		"glow lasts longer when stronger"
	)
	assert_true(
		BUFF_FEEDBACK.ring_time(1.1) > BUFF_FEEDBACK.ring_time(0.35),
		"ring lasts longer when stronger"
	)
	assert_true(_near(
		BUFF_FEEDBACK.duration(1.0),
		maxf(BUFF_FEEDBACK.glow_time(1.0), BUFF_FEEDBACK.ring_time(1.0))
	), "duration is the longer layer")


func test_glow_curve_rises_then_falls() -> void:
	var intensity := 0.8
	var total := BUFF_FEEDBACK.glow_time(intensity)
	assert_true(_near(BUFF_FEEDBACK.glow_at(0.0, intensity), 0.0), "starts at 0")
	assert_true(_near(BUFF_FEEDBACK.glow_at(total * 0.3, intensity), 1.0), "peaks at 30%")
	assert_true(_near(BUFF_FEEDBACK.glow_at(total, intensity), 0.0), "ends at 0")
	assert_true(_near(BUFF_FEEDBACK.glow_at(total + 0.1, intensity), 0.0), "stays 0")
	assert_true(
		BUFF_FEEDBACK.glow_at(total * 0.6, intensity)
			< BUFF_FEEDBACK.glow_at(total * 0.4, intensity),
		"fades after the peak"
	)


func test_ring_progress_is_monotonic_and_clamped() -> void:
	var intensity := 1.0
	var total := BUFF_FEEDBACK.ring_time(intensity)
	assert_true(_near(BUFF_FEEDBACK.ring_progress(0.0, intensity), 0.0), "starts at 0")
	assert_true(
		BUFF_FEEDBACK.ring_progress(total * 0.5, intensity)
			> BUFF_FEEDBACK.ring_progress(total * 0.25, intensity),
		"expands over time"
	)
	assert_true(_near(BUFF_FEEDBACK.ring_progress(total, intensity), 1.0), "ends at 1")
	assert_true(_near(BUFF_FEEDBACK.ring_progress(total + 1.0, intensity), 1.0), "clamped")


func test_tier_normalizes() -> void:
	assert_true(_near(BUFF_FEEDBACK.tier(BUFF_FEEDBACK.INTENSITY_MIN), 0.0), "min tier")
	assert_true(_near(BUFF_FEEDBACK.tier(BUFF_FEEDBACK.INTENSITY_MAX), 1.0), "max tier")
	assert_true(BUFF_FEEDBACK.tier(-5.0) >= 0.0, "never negative")
	assert_true(BUFF_FEEDBACK.tier(99.0) <= 1.0, "never above 1")
