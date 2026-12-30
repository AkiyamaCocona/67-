extends TestCase

## 加载页持续动效：可见期间注入 delta 推进 _anim_time（进度不变也在动），隐藏时停止推进。
## 纯表现层，不依赖真实 sleep / 渲染。

const Logic := preload("res://scripts/ui/match_loading_logic.gd")
const Stage := preload("res://scripts/ui/match_loading_stage.gd")


func test_page_anim_advances_while_progress_frozen() -> void:
	var page = Stage.PAGE_SCRIPT.new()
	page.call("setup")
	page.set_progress(0.42)
	assert_almost_eq(page.anim_time(), 0.0, 0.0001, "anim starts at 0")
	page.call("_process", 0.25)
	assert_almost_eq(page.anim_time(), 0.25, 0.0001, "anim advances with injected delta")
	assert_almost_eq(page.progress(), 0.42, 0.0001, "progress unchanged while animating")
	page.call("_process", 0.15)
	assert_almost_eq(page.anim_time(), 0.40, 0.0001, "anim keeps advancing on frozen progress")
	page.call("_process", -1.0)
	assert_almost_eq(page.anim_time(), 0.40, 0.0001, "negative delta ignored")
	page.free()


func test_hidden_page_does_not_animate() -> void:
	var page = Stage.PAGE_SCRIPT.new()
	page.call("setup")
	page.visible = false
	page.call("_process", 0.30)
	assert_almost_eq(page.anim_time(), 0.0, 0.0001, "hidden page stops animating")
	page.visible = true
	page.call("_process", 0.10)
	assert_almost_eq(page.anim_time(), 0.10, 0.0001, "visible page resumes animating")
	page.free()


func test_page_anim_phase_is_independent_of_progress() -> void:
	var page = Stage.PAGE_SCRIPT.new()
	page.call("setup")
	page.set_progress(0.90)
	page.call("_process", 0.5)
	var t1: float = page.anim_time()
	page.set_progress(0.90)
	page.call("_process", 0.5)
	assert_gt(page.anim_time(), t1, "anim time still moves when set_progress is a no-op")
	assert_lt(Logic.percent_for(page.progress()), 100, "90% stays below 100%")
	page.free()
