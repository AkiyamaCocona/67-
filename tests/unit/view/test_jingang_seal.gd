extends TestCase

## 金刚不坏「金」印 + 状态印章容器几何单测（纯表现层，不加载主场景）：
## - 单印居中原位、双印左右分布、同获按「定」左「金」右、重获排最右；
## - 金印与定身黄框/巨字、召唤失调沙漏、关键词菱形、HP/ATK 徽记不重叠；
## - 亮字包络 0.06s 达峰 / 0.18s 结束、字放大 1.15×；
## - PieceView.set_jingang 驱动容器绘制分层，商店宽卡不画。

const STATUS := preload("res://scripts/art/status_seal_view.gd")
const KEYWORDS := preload("res://scripts/art/keyword_stamps.gd")
const PIECE_VIEW := preload("res://scripts/art/piece_view.gd")

const S := 120.0


func _rect(center: Vector2, radius: float) -> Rect2:
	return Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)


func test_single_seal_keeps_original_ding_center_and_radius() -> void:
	var centers: Array = STATUS.centers(1, S)
	assert_eq(centers.size(), 1, "one seal")
	assert_almost_eq(float(centers[0].x), 0.5 * S, 0.001, "single seal centered horizontally")
	assert_almost_eq(float(centers[0].y), 0.68 * S, 0.001, "single seal keeps old ding y")
	assert_almost_eq(STATUS.radius_for(1, S), 0.10 * S, 0.001, "single seal keeps old radius")


func test_two_seals_split_left_and_right() -> void:
	var centers: Array = STATUS.centers(2, S)
	assert_eq(centers.size(), 2, "two seals")
	assert_almost_eq(float(centers[0].x), 0.39 * S, 0.001, "ding/left seal x")
	assert_almost_eq(float(centers[1].x), 0.61 * S, 0.001, "jin/right seal x")
	assert_almost_eq(STATUS.radius_for(2, S), 0.09 * S, 0.001, "two-seal radius")
	var left := _rect(centers[0], STATUS.radius_for(2, S))
	var right := _rect(centers[1], STATUS.radius_for(2, S))
	assert_false(left.intersects(right), "two seals do not overlap each other")
	assert_ge(left.position.x, 0.30 * S - 0.001, "left seal stays inside the middle strip")
	assert_le(right.end.x, 0.70 * S + 0.001, "right seal stays inside the middle strip")


func test_order_by_acquisition_then_ding_before_jin() -> void:
	assert_eq(
		STATUS.ordered_keys({"jin": 2, "ding": 1}), ["ding", "jin"],
		"earlier acquisition goes left"
	)
	assert_eq(
		STATUS.ordered_keys({"jin": 1, "ding": 2}), ["jin", "ding"],
		"jin acquired first goes left"
	)
	assert_eq(
		STATUS.ordered_keys({"jin": 3, "ding": 3}), ["ding", "jin"],
		"same sequence: ding left, jin right"
	)
	# 结束移除后重新获得：更高的序号把它排到最右。
	var order := {"ding": 1, "jin": 2}
	order.erase("jin")
	order["jin"] = 5
	assert_eq(STATUS.ordered_keys(order), ["ding", "jin"], "reacquired seal goes rightmost")


func test_resolved_keys_filter_ended_states_and_fallback_order() -> void:
	assert_eq(
		STATUS.resolved_keys(true, true, {"ding": 1, "jin": 2}), ["ding", "jin"],
		"both active follow the public order"
	)
	assert_eq(
		STATUS.resolved_keys(true, false, {"ding": 1, "jin": 2}), ["ding"],
		"ended jin is removed"
	)
	assert_eq(
		STATUS.resolved_keys(false, true, {}), ["jin"], "no order falls back to jin only"
	)
	assert_eq(
		STATUS.resolved_keys(true, true, {}), ["ding", "jin"],
		"no order falls back to ding-left jin-right"
	)


func test_overflow_shows_three_seals_and_ellipsis() -> void:
	assert_true(STATUS.has_overflow(["ding", "jin", "x", "y"]), "more than three is overflow")
	assert_eq(
		STATUS.visible_keys(["ding", "jin", "x", "y"]), ["ding", "jin", "x", "..."],
		"three seals plus ellipsis"
	)
	assert_almost_eq(STATUS.radius_for(3, S, true), STATUS.R_OVERFLOW * S, 0.001, "ellipsis radius")
	var centers: Array = STATUS.centers(4, S, true)
	assert_eq(centers.size(), 4, "four slots including ellipsis")
	assert_le(float(centers.back().x) + STATUS.radius_for(3, S, true), 0.71 * S + 0.001, "ellipsis stays inside strip")


func test_seals_do_not_overlap_keyword_diamond_columns_or_hourglass() -> void:
	var rect := Rect2(Vector2.ZERO, Vector2.ONE * S)
	var sick := true
	# 左列 3 枚 + 有沙漏右列 1 枚，是关键词印章最密的排布。
	for i in 4:
		var diamond := KEYWORDS.stamp_rect(rect, S, i, sick)
		for count in [1, 2, 3]:
			var centers: Array = STATUS.centers(count, S)
			var radius := STATUS.radius_for(count, S)
			for center in centers:
				assert_false(
					_rect(center, radius).intersects(diamond),
					"state seal (n=%d) clears keyword diamond %d" % [count, i]
				)
	var hourglass_center := Vector2(0.842, 0.158) * S
	var hourglass := _rect(hourglass_center, 0.1215 * S)
	for count in [1, 2, 3]:
		var centers: Array = STATUS.centers(count, S)
		var radius := STATUS.radius_for(count, S)
		for center in centers:
			assert_false(
				_rect(center, radius).intersects(hourglass),
				"state seal (n=%d) clears the summoning-sickness hourglass" % count
			)


func test_seals_clear_hp_atk_badge_zone() -> void:
	# HP/ATK 徽记占令牌左右下角，数字锚点在 y≈0.80s 以下；印章下缘不超过 0.77s。
	for count in [1, 2, 3]:
		var radius := STATUS.radius_for(count, S)
		var bottom := STATUS.CENTER_Y * S + radius
		assert_le(bottom, 0.78 * S, "state seal (n=%d) stays above badges" % count)


func test_flash_envelope_peaks_at_0_06_and_fades_by_0_18() -> void:
	assert_almost_eq(
		STATUS.flash_envelope(STATUS.FLASH_PEAK / STATUS.FLASH_TOTAL), 1.0, 0.001,
		"peak at 0.06s"
	)
	assert_almost_eq(STATUS.flash_envelope(0.0), 0.0, 0.001, "no flash at start")
	assert_almost_eq(STATUS.flash_envelope(1.0), 0.0, 0.001, "no flash at end")
	assert_almost_eq(STATUS.FLASH_TOTAL, 0.18, 0.0001, "flash lasts 0.18s")
	assert_almost_eq(STATUS.FLASH_PEAK, 0.06, 0.0001, "peak at 0.06s")
	assert_almost_eq(STATUS.FLASH_SCALE, 0.15, 0.0001, "glyph grows 1.15x at peak")


func test_piece_view_uses_container_when_jingang_or_immobilized() -> void:
	var view := PIECE_VIEW.new()
	view.setup({}, Color.WHITE, "", PIECE_VIEW.Mode.TOKEN)
	assert_eq(view.immobilize_draw_plan(), ["full"], "no state seal uses the full path")
	view.set_jingang(true)
	assert_eq(view.immobilize_draw_plan()[0], "base", "jingang enters layered draw path")
	assert_eq(view.immobilize_draw_plan()[1], "frame", "status seals drawn in frame step")
	view.play_jingang_flash()
	assert_gt(view.jingang_flash_progress(), -1.0, "flash is active")
	var peak_progress := STATUS.FLASH_PEAK / STATUS.FLASH_TOTAL
	view._jingang_flash_left = STATUS.FLASH_TOTAL * (1.0 - peak_progress)
	assert_almost_eq(
		STATUS.flash_envelope(view.jingang_flash_progress()), 1.0, 0.02,
		"view progress drives the peak envelope"
	)
	view.reset_jingang_flash()
	assert_lt(view.jingang_flash_progress(), 0.0, "reset stops the flash")
	view.set_jingang(false)
	assert_eq(view.immobilize_draw_plan(), ["full"], "no seal returns to full path")
	view.free()
