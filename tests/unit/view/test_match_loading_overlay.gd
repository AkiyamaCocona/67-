extends TestCase

## 对局加载页纯逻辑与可实例化层：
## 阶段权重累计 / 真实进度单调不回退 / 平滑缓动 / 只有全部完成才 100% / 最短展示 /
## 超时兜底 / 墨迹转场曲线 / 几何与墨滴 / 层配置与吞输入状态 / 幂等启动与清理。
## 不加载完整主场景，不依赖真实 sleep（所有时钟用注入 delta）。

const Logic := preload("res://scripts/ui/match_loading_logic.gd")
const Layout := preload("res://scripts/ui/match_loading_layout.gd")
const Overlay := preload("res://scripts/ui/match_loading_overlay.gd")
const Stage := preload("res://scripts/ui/match_loading_stage.gd")
const MainReady := preload("res://scripts/main_ready.gd")
const UiLayers := preload("res://scripts/ui/ui_layers.gd")


class EntranceSpy extends Node:
	var calls: Array = []

	func play_loading_entrance() -> void:
		calls.append(1)


func test_stage_weights_and_full_only_when_all_done() -> void:
	var logic := Logic.new()
	logic.setup([1.0, 2.0, 1.0])
	assert_eq(logic.stage_count(), 3, "stage count from weights")
	assert_almost_eq(logic.target_progress(), 0.0, 0.0001, "starts at 0")
	logic.complete_stage()
	assert_almost_eq(logic.target_progress(), 0.25, 0.0001, "first weight 1/4")
	logic.advance(1.0)
	assert_almost_eq(logic.progress(), 0.25, 0.0001, "display follows target")
	assert_false(logic.is_complete(), "not complete after one stage")
	assert_false(logic.can_reveal(), "cannot reveal midway")
	logic.complete_stage()
	assert_almost_eq(logic.target_progress(), 0.75, 0.0001, "second weight 3/4")
	logic.advance(1.0)
	assert_almost_eq(logic.progress(), 0.75, 0.0001, "display 75%")
	assert_lt(logic.progress(), 1.0, "75% is below full")
	logic.complete_stage()
	assert_true(logic.all_stages_completed(), "all stages done")
	assert_almost_eq(logic.target_progress(), 1.0, 0.0001, "target hits 100 only now")
	logic.advance(1.0)
	assert_almost_eq(logic.progress(), 1.0, 0.0001, "display reaches 100")
	assert_true(logic.can_reveal(), "reveal allowed once complete + min show")


func test_extra_complete_stage_is_ignored_and_zero_weights_stay_below_full() -> void:
	var logic := Logic.new()
	logic.setup([1.0, 0.0])
	logic.complete_stage()
	logic.complete_stage()
	logic.complete_stage()
	assert_true(logic.all_stages_completed(), "extra completes ignored")
	assert_almost_eq(logic.progress(), 0.0, 0.0001, "not advanced before delta")
	logic.advance(1.0)
	assert_almost_eq(logic.progress(), 1.0, 0.0001, "full after last stage")
	# 未全部完成时即使剩余权重为 0 也不能到 100%。
	logic.setup([1.0, 0.0])
	logic.complete_stage()
	assert_lt(logic.target_progress(), 1.0, "incomplete target strictly below 100%")
	assert_le(logic.target_progress(), 0.999999 + 0.0001, "incomplete ceil bounded")
	assert_lt(logic.progress(), 1.0, "display below full while stage missing")


func test_progress_is_smoothed_and_monotonic() -> void:
	var logic := Logic.new()
	logic.setup([1.0, 1.0])
	logic.complete_stage()
	logic.advance(0.05)
	assert_almost_eq(
		logic.progress(), 0.05 * Logic.PROGRESS_SMOOTH_RATE, 0.0001, "linear smoothing step"
	)
	assert_lt(logic.progress(), 0.5, "display lags target while smoothing")
	var previous := logic.progress()
	logic.advance(0.05)
	assert_gt(logic.progress(), previous, "monotonic increase")
	logic.advance(1.0)
	assert_almost_eq(logic.progress(), 0.5, 0.0001, "snaps to target")
	previous = logic.progress()
	logic.advance(1.0)
	assert_ge(logic.progress(), previous, "never goes backwards")
	assert_almost_eq(logic.progress(), 0.5, 0.0001, "stays at target")
	logic.advance(-0.5)
	assert_ge(logic.progress(), previous, "negative delta ignored")


func test_min_show_blocks_reveal_until_elapsed() -> void:
	var logic := Logic.new()
	logic.setup([1.0], 0.7, 15.0)
	logic.complete_stage()
	logic.advance(0.2)
	assert_lt(logic.progress(), 1.0, "still easing toward 100%")
	assert_false(logic.can_reveal(), "display not full yet")
	logic.advance(0.3)
	assert_almost_eq(logic.progress(), 1.0, 0.0001, "display full at 0.5s")
	assert_lt(logic.elapsed(), 0.7, "elapsed below min show")
	assert_false(logic.can_reveal(), "min show blocks reveal")
	logic.advance(0.25)
	assert_true(logic.can_reveal(), "reveal allowed after min show")


func test_timeout_forces_completion_and_reveal() -> void:
	var logic := Logic.new()
	logic.setup([1.0, 1.0], 0.7, 5.0)
	logic.complete_stage()
	logic.advance(4.9)
	assert_false(logic.timed_out(), "not timed out before limit")
	assert_false(logic.is_complete(), "incomplete before timeout")
	assert_almost_eq(logic.progress(), 0.5, 0.0001, "display stays at done weight")
	logic.advance(0.2)
	assert_true(logic.timed_out(), "timeout flag set")
	assert_true(logic.is_complete(), "timeout counts as complete")
	assert_almost_eq(logic.progress(), 1.0, 0.0001, "timeout forces full bar")
	assert_true(logic.can_reveal(), "timeout guarantees reveal")
	assert_almost_eq(
		Logic.MIN_SHOW_SECONDS, 0.7, 0.0001, "documented min show constant"
	)
	assert_gt(Logic.TIMEOUT_SECONDS, 10.0, "timeout fallback is generous")


func test_wipe_curves_and_percent_text() -> void:
	# 2026-12-31：黑幕调慢 50%（速度 ×0.5 → 时长 ×2），四段 ink_wipe 时长锁定。
	assert_almost_eq(Logic.COVER_SECONDS, 0.68, 0.0001, "cover duration doubled from 0.34")
	assert_almost_eq(Logic.PAGE_REVEAL_SECONDS, 0.40, 0.0001, "page reveal duration doubled from 0.20")
	assert_almost_eq(Logic.HIDE_COVER_SECONDS, 0.40, 0.0001, "hide cover duration doubled from 0.20")
	assert_almost_eq(Logic.REVEAL_SECONDS, 0.60, 0.0001, "reveal duration doubled from 0.30")
	assert_almost_eq(Logic.cover_wipe_at(0.0), 0.0, 0.0001, "cover starts transparent")
	assert_almost_eq(Logic.cover_wipe_at(1.0), 1.0, 0.0001, "cover ends full ink")
	assert_lt(Logic.cover_wipe_at(0.5), 0.5, "cover eases in")
	assert_gt(Logic.cover_wipe_at(0.6), Logic.cover_wipe_at(0.5), "cover monotonic")
	assert_almost_eq(Logic.reveal_wipe_at(0.0), 1.0, 0.0001, "reveal starts full ink")
	assert_almost_eq(Logic.reveal_wipe_at(1.0), 0.0, 0.0001, "reveal ends transparent")
	assert_gt(Logic.reveal_wipe_at(0.5), 0.0, "reveal eases out")
	assert_gt(Logic.reveal_wipe_at(0.3), Logic.reveal_wipe_at(0.6), "reveal descending")
	assert_eq(Logic.percent_for(0.0), 0, "0%")
	assert_eq(Logic.percent_for(0.42), 42, "42%")
	assert_eq(Logic.percent_for(0.999), 99, "never shows 100% early")
	assert_eq(Logic.percent_for(0.999999), 99, "just below full stays 99")
	assert_eq(Logic.percent_for(1.0), 100, "full shows 100%")


func test_layout_geometry_scales_and_drop_travel() -> void:
	for screen in [Vector2(1600, 1000), Vector2(1366, 768), Vector2(2560, 1440)]:
		var m: Dictionary = Layout.metrics(screen)
		var frame: Rect2 = m["frame"]
		var bar: Rect2 = m["bar_rect"]
		assert_true(frame.encloses(bar), "bar inside frame at %s" % str(screen))
		assert_true(frame.encloses(m["seal_rect"]), "seal inside frame")
		assert_almost_eq(bar.get_center().x, screen.x * 0.5, 0.01, "bar centered")
		assert_true(bar.position.x >= 0.0 and bar.end.x <= screen.x, "bar on screen")
		var start := Layout.drop_center(bar, 0.0)
		var mid := Layout.drop_center(bar, 0.5)
		var finish := Layout.drop_center(bar, 1.0)
		assert_almost_eq(start.x, bar.position.x, 0.01, "drop starts at bar left")
		assert_almost_eq(finish.x, bar.end.x, 0.01, "drop ends at bar right")
		assert_almost_eq(mid.x, bar.get_center().x, 0.01, "drop travels linearly")
		assert_almost_eq(start.y, bar.get_center().y, 0.01, "drop on bar axis")
		assert_gt(float(m["bar_fill_radius"]), bar.size.y, "ink drop larger than line")
		var clamped_low := Layout.drop_center(bar, -2.0)
		var clamped_high := Layout.drop_center(bar, 4.0)
		assert_almost_eq(clamped_low.x, start.x, 0.01, "progress clamped low")
		assert_almost_eq(clamped_high.x, finish.x, 0.01, "progress clamped high")


func test_page_progress_state_and_percent() -> void:
	var page = Stage.PAGE_SCRIPT.new()
	page.call("setup")
	assert_eq(page.mouse_filter, Control.MOUSE_FILTER_STOP, "page stops mouse")
	page.set_progress(0.42)
	assert_almost_eq(page.progress(), 0.42, 0.0001, "progress stored")
	assert_eq(page.percent(), 42, "percent text from progress")
	page.set_progress(0.999)
	assert_eq(page.percent(), 99, "page never shows 100% early")
	page.set_progress(1.5)
	assert_almost_eq(page.progress(), 1.0, 0.0001, "progress clamped high")
	assert_eq(page.percent(), 100, "page shows 100% only at full")
	page.set_progress(-1.0)
	assert_almost_eq(page.progress(), 0.0, 0.0001, "progress clamped low")
	page.free()


func test_overlay_layer_page_and_input_swallow_configuration() -> void:
	var overlay = Overlay.new()
	overlay.call("setup_overlay")
	assert_eq(overlay.layer, Logic.OVERLAY_LAYER, "dedicated high CanvasLayer")
	assert_gt(Logic.OVERLAY_LAYER, 0, "overlay layer positive")
	assert_ge(
		Logic.OVERLAY_LAYER, 100,
		"separate CanvasLayer above the default layer (UiLayers z_index lives on default layer)"
	)
	assert_eq(UiLayers.SETTINGS, 4000, "UiLayers table untouched")
	assert_false(overlay.is_active(), "new overlay inactive before begin")
	assert_false(overlay.swallows_input(), "idle overlay does not swallow input")
	var page = overlay.page_node()
	var wipe: ColorRect = overlay.wipe_node()
	assert_true(page != null and wipe != null, "page + wipe children built")
	assert_eq(page.mouse_filter, Control.MOUSE_FILTER_STOP, "page blocks mouse")
	assert_eq(wipe.mouse_filter, Control.MOUSE_FILTER_STOP, "wipe blocks mouse")
	assert_false(page.visible, "page hidden until cover completes")
	var material := wipe.material as ShaderMaterial
	assert_true(material != null, "wipe uses shader material")
	if material != null:
		assert_almost_eq(
			float(material.get_shader_parameter("progress")), 0.0, 0.0001,
			"wipe starts transparent"
		)
	overlay.call("setup_overlay")
	assert_eq(overlay.get_child_count(), 2, "setup_overlay is idempotent")
	overlay.free()


func test_overlay_begin_idempotency_registry_and_cancel_cleanup() -> void:
	assert_true(Overlay.active_overlay() == null, "no active overlay before begin")
	var overlay = Overlay.new()
	overlay.call("setup_overlay")
	overlay.call("begin", null, "res://main.tscn")
	assert_eq(overlay.layer, Logic.OVERLAY_LAYER, "root overlay uses high layer")
	assert_eq(overlay.current_phase(), Logic.Phase.COVER, "begins with ink cover")
	assert_true(overlay.is_active(), "active during cover")
	assert_true(overlay.swallows_input(), "swallows input during cover")
	assert_almost_eq(overlay.progress(), 0.0, 0.0001, "progress starts at 0")
	assert_true(overlay.page_node() != null and overlay.wipe_node() != null, "children ready")
	assert_true(Overlay.active_overlay() == overlay, "registered as active overlay")
	assert_false(
		Overlay.start(null, "res://main.tscn"),
		"start is ignored while an overlay is already running"
	)
	overlay.cancel()
	assert_false(overlay.is_active(), "cancel deactivates overlay")
	assert_false(overlay.swallows_input(), "cancel stops swallowing input")
	assert_eq(overlay.current_phase(), Logic.Phase.DONE, "cancel reaches DONE")
	assert_true(Overlay.active_overlay() == null, "active registry cleared on cancel")
	if is_instance_valid(overlay):
		overlay.free()


func _make_loading_overlay(weights: Array, min_show: float, timeout: float):
	var overlay = Overlay.new()
	overlay.call("setup_overlay")
	overlay.call("begin", null, "res://main.tscn")
	overlay.call("setup_stages", weights, min_show, timeout)
	overlay.set("_phase", Logic.Phase.LOADING)
	overlay.set("_phase_elapsed", 0.0)
	return overlay


func test_timeout_without_scene_ready_aborts_without_finish_or_entrance() -> void:
	var overlay = _make_loading_overlay([1.0, 1.0], 0.0, 0.2)
	overlay.call("_process", 0.25)
	assert_true(bool(overlay.get("_logic").timed_out()), "logic timeout fired")
	assert_false(overlay.is_active(), "timeout aborts half-built scene")
	assert_false(overlay.swallows_input(), "abort stops swallowing input")
	assert_eq(overlay.current_phase(), Logic.Phase.DONE, "aborted to DONE")
	assert_true(overlay.get("_loader").scene_node() == null, "half-built scene cleared")
	assert_false(bool(overlay.get("_loader").scene_ready()), "scene_ready cleared")
	assert_true(Overlay.active_overlay() == null, "active registry cleared on abort")
	if is_instance_valid(overlay):
		overlay.free()


func test_entrance_starts_at_hide_cover_end_before_reveal() -> void:
	var overlay = _make_loading_overlay([1.0], 0.0, 15.0)
	var spy := EntranceSpy.new()
	var calls := spy.calls
	var loader = overlay.get("_loader")
	loader.set("_scene_node", spy)
	loader.set("_scene_ready", true)
	loader.set("_mounted", true)
	overlay.call("complete_stage")
	overlay.call("_process", 1.0)
	assert_eq(overlay.current_phase(), Logic.Phase.HIDE_COVER, "ready + full -> hide cover")
	assert_eq(calls.size(), 0, "entrance not started before cover end")
	overlay.call("_process", Logic.HIDE_COVER_SECONDS)
	assert_eq(overlay.current_phase(), Logic.Phase.REVEAL, "hide cover -> reveal")
	assert_eq(calls.size(), 1, "entrance starts under full ink before reveal")
	overlay.call("_process", Logic.REVEAL_SECONDS)
	assert_eq(overlay.current_phase(), Logic.Phase.DONE, "reveal completes to DONE")
	assert_eq(calls.size(), 1, "entrance not restarted at finish")
	assert_false(overlay.is_active(), "overlay inactive after completion/abort")
	if is_instance_valid(spy):
		spy.free()
	if is_instance_valid(overlay):
		overlay.free()


func test_stage_weights_match_stage_count() -> void:
	assert_eq(MainReady.STAGE_WEIGHTS.size(), MainReady.STAGE_COUNT, "weights align with stages")
	for raw in MainReady.STAGE_WEIGHTS:
		assert_gt(float(raw), 0.0, "every stage weight is positive")
	assert_ge(MainReady.FLOW_STAGE_INDEX, 0, "flow stage index valid")
	assert_lt(MainReady.FLOW_STAGE_INDEX, MainReady.STAGE_COUNT, "flow stage inside range")
	assert_eq(MainReady.PREWARM_STAGE_INDEX, MainReady.STAGE_COUNT - 2, "prewarm stage index")
	assert_ge(MainReady.PREWARM_RENDER_FRAMES, 2, "masked render prewarm frames kept")
