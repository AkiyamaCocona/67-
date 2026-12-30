extends TestCase

## 加载页异步预载状态机（注入 stub）+ 逻辑阶段局部进度 + 预热区间 <100% + 新顺序断言：
## 盖场结束只显加载页（不实例化目标场景），页完全可见后才发起异步预载，LOADING 先轮询再挂载。

const Logic := preload("res://scripts/ui/match_loading_logic.gd")
const Overlay := preload("res://scripts/ui/match_loading_overlay.gd")
const Preload := preload("res://scripts/ui/match_loading_preload.gd")
const MainReady := preload("res://scripts/main_ready.gd")


func test_preload_state_machine_with_injected_driver() -> void:
	var p = Preload.new()
	var req_calls := [0]
	var polls := [0]
	var get_calls := [0]
	var scene := PackedScene.new()
	var status_seq := [
		ResourceLoader.THREAD_LOAD_IN_PROGRESS,
		ResourceLoader.THREAD_LOAD_IN_PROGRESS,
		ResourceLoader.THREAD_LOAD_LOADED,
	]
	var progress_seq := [0.25, 0.5, 1.0]
	p.request_fn = func(_path: String) -> int:
		req_calls[0] += 1
		return OK
	p.status_fn = func(_path: String, arr: Array) -> int:
		var i: int = polls[0]
		arr.append(progress_seq[mini(i, progress_seq.size() - 1)])
		polls[0] += 1
		return int(status_seq[mini(i, status_seq.size() - 1)])
	p.get_fn = func(_path: String) -> Resource:
		get_calls[0] += 1
		return scene
	assert_true(p.start("res://fake_scene.tscn"), "request accepted")
	assert_eq(req_calls[0], 1, "request issued once")
	assert_true(p.is_loading(), "loading after start")
	assert_almost_eq(p.poll(), 0.25, 0.0001, "first poll progress")
	assert_true(p.is_loading(), "still loading")
	assert_almost_eq(p.poll(), 0.5, 0.0001, "progress advances")
	assert_true(p.is_loading(), "still loading after two polls")
	assert_almost_eq(p.poll(), 1.0, 0.0001, "third poll completes")
	assert_true(p.is_done(), "done after third poll")
	assert_almost_eq(p.progress(), 1.0, 0.0001, "done progress 1")
	var taken = p.take_scene()
	assert_true(taken == scene, "scene retrieved after done")
	assert_eq(get_calls[0], 1, "get called once")
	assert_true(p.take_scene() == null, "scene cannot be taken twice")


func test_preload_failure_paths() -> void:
	var p = Preload.new()
	p.request_fn = func(_path: String) -> int:
		return ERR_CANT_OPEN
	assert_false(p.start("res://missing.tscn"), "bad request fails")
	assert_true(p.is_failed(), "request error marks failed")
	assert_eq(p.path(), "", "failed path cleared")
	var q = Preload.new()
	q.request_fn = func(_path: String) -> int:
		return OK
	q.status_fn = func(_path: String, _arr: Array) -> int:
		return ResourceLoader.THREAD_LOAD_FAILED
	assert_true(q.start("res://broken.tscn"), "start ok")
	q.poll()
	assert_true(q.is_failed(), "thread failure marks failed")
	assert_true(q.take_scene() == null, "failed preload yields no scene")
	var r = Preload.new()
	r.request_fn = func(_path: String) -> int:
		return OK
	r.status_fn = func(_path: String, _arr: Array) -> int:
		return ResourceLoader.THREAD_LOAD_INVALID_RESOURCE
	assert_true(r.start("res://invalid.tscn"), "start ok")
	r.poll()
	assert_true(r.is_failed(), "invalid resource marks failed")


func test_preload_cancel_cleans_up_completed_and_loading() -> void:
	var get_calls := [0]
	var scene := PackedScene.new()
	var p = Preload.new()
	p.request_fn = func(_path: String) -> int:
		return OK
	p.status_fn = func(_path: String, _arr: Array) -> int:
		return ResourceLoader.THREAD_LOAD_LOADED
	p.get_fn = func(_path: String) -> Resource:
		get_calls[0] += 1
		return scene
	assert_true(p.start("res://done.tscn"), "start ok")
	p.poll()
	assert_true(p.is_done(), "done")
	p.cancel()
	assert_eq(get_calls[0], 1, "completed request drained on cancel")
	assert_true(p.is_cancelled(), "cancel state")
	assert_eq(p.path(), "", "path cleared on cancel")
	assert_true(p.take_scene() == null, "cancelled cannot take scene")
	var q = Preload.new()
	var status_calls := [0]
	q.request_fn = func(_path: String) -> int:
		return OK
	q.status_fn = func(_path: String, _arr: Array) -> int:
		status_calls[0] += 1
		return ResourceLoader.THREAD_LOAD_IN_PROGRESS
	assert_true(q.start("res://slow.tscn"), "start ok")
	assert_almost_eq(q.poll(), 0.0, 0.0001, "poll while loading")
	q.cancel()
	assert_true(q.is_cancelled(), "cancelled while loading")
	assert_almost_eq(q.poll(), 0.0, 0.0001, "cancelled poll stops")
	assert_eq(status_calls[0], 1, "no further status polls after cancel")


func test_logic_stage_fraction_and_prewarm_interval_below_full() -> void:
	var logic := Logic.new()
	logic.setup([Logic.PRELOAD_WEIGHT])
	logic.append_stages(MainReady.STAGE_WEIGHTS)
	logic.set_timing(0.0, 15.0)
	assert_eq(logic.stage_count(), MainReady.STAGE_COUNT + 1, "preload + main stages")
	logic.complete_stage()
	for _i in MainReady.PREWARM_STAGE_INDEX:
		logic.complete_stage()
	logic.advance(10.0)
	assert_lt(logic.progress(), 1.0, "progress stays below 100% before prewarm")
	assert_ge(logic.progress(), 0.85, "prewarm sits in high interval")
	var before := logic.progress()
	logic.set_stage_fraction(0.5)
	logic.advance(0.1)
	assert_gt(logic.progress(), before, "partial stage fraction advances real progress")
	logic.set_stage_fraction(1.0)
	logic.complete_stage()
	logic.advance(1.0)
	assert_lt(logic.progress(), 1.0, "still below 100% before render prewarm stage done")
	assert_ge(logic.progress(), 0.95, "render prewarm in very high interval")
	assert_eq(Logic.percent_for(logic.progress()), 96, "percent stays below 100 during prewarm")
	assert_false(logic.can_reveal(), "cannot reveal until final stage done")
	logic.complete_stage()
	logic.advance(1.0)
	assert_almost_eq(logic.progress(), 1.0, 0.0001, "full only after all stages")
	assert_true(logic.can_reveal(), "reveal allowed after final prewarm stage")


func test_overlay_page_reveal_starts_preload_only_after_page_visible() -> void:
	var overlay = Overlay.new()
	overlay.call("setup_overlay")
	overlay.call("begin", null, "res://main.tscn")
	var loader = overlay.get("_loader")
	var preload_obj = loader.get("_preload")
	var req_calls := [0]
	preload_obj.request_fn = func(_path: String) -> int:
		req_calls[0] += 1
		return OK
	preload_obj.status_fn = func(_path: String, arr: Array) -> int:
		arr.append(0.25)
		return ResourceLoader.THREAD_LOAD_IN_PROGRESS
	preload_obj.get_fn = func(_path: String) -> Resource:
		return null
	overlay.call("_process", Logic.COVER_SECONDS)
	assert_eq(overlay.current_phase(), Logic.Phase.PAGE_REVEAL, "cover ends into page reveal")
	assert_true(overlay.page_node().visible, "page visible when ink recedes")
	assert_true(loader.scene_node() == null, "scene not instantiated at cover end")
	assert_eq(req_calls[0], 0, "preload not requested before page visible")
	overlay.call("_process", 0.01)
	assert_eq(req_calls[0], 1, "preload requested while page visible")
	assert_true(loader.scene_node() == null, "no scene during page reveal")
	assert_true(overlay.page_node().visible, "page stays visible")
	overlay.call("_process", Logic.PAGE_REVEAL_SECONDS)
	assert_eq(overlay.current_phase(), Logic.Phase.LOADING, "page reveal ends into loading")
	assert_true(loader.scene_node() == null, "loading polls before mount")
	assert_true(overlay.get("_logic").progress() < 1.0, "progress incomplete during preload")
	overlay.call("_process", 0.01)
	assert_true(loader.scene_node() == null, "still polling preload")
	overlay.cancel()
	if is_instance_valid(overlay):
		overlay.free()


func test_overlay_preload_failure_aborts_without_entrance() -> void:
	var overlay = Overlay.new()
	overlay.call("setup_overlay")
	overlay.call("begin", null, "res://main.tscn")
	var loader = overlay.get("_loader")
	var preload_obj = loader.get("_preload")
	preload_obj.request_fn = func(_path: String) -> int:
		return OK
	preload_obj.status_fn = func(_path: String, _arr: Array) -> int:
		return ResourceLoader.THREAD_LOAD_FAILED
	preload_obj.get_fn = func(_path: String) -> Resource:
		return null
	overlay.call("_process", Logic.COVER_SECONDS)
	overlay.call("_process", 0.01)
	overlay.call("_process", Logic.PAGE_REVEAL_SECONDS)
	overlay.call("_process", 0.1)
	assert_false(overlay.is_active(), "preload failure aborts loading")
	assert_eq(overlay.current_phase(), Logic.Phase.DONE, "abort reaches DONE")
	assert_true(loader.scene_node() == null, "no half-built scene")
	assert_true(Overlay.active_overlay() == null, "registry cleared")
	if is_instance_valid(overlay):
		overlay.free()


func test_overlay_timeout_during_page_reveal_preload_aborts() -> void:
	var overlay = Overlay.new()
	overlay.call("setup_overlay")
	overlay.call("begin", null, "res://main.tscn")
	overlay.call("setup_stages", [1.0], 0.0, 0.1)
	var loader = overlay.get("_loader")
	var preload_obj = loader.get("_preload")
	preload_obj.request_fn = func(_path: String) -> int:
		return OK
	preload_obj.status_fn = func(_path: String, _arr: Array) -> int:
		return ResourceLoader.THREAD_LOAD_IN_PROGRESS
	overlay.call("_process", Logic.COVER_SECONDS)
	overlay.call("_process", 0.2)
	assert_false(overlay.is_active(), "timeout during preload aborts")
	assert_eq(overlay.current_phase(), Logic.Phase.DONE, "timeout cleanup DONE")
	assert_true(loader.scene_node() == null, "timeout leaves no scene")
	if is_instance_valid(overlay):
		overlay.free()
