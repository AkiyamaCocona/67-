extends CanvasLayer

## 对局加载层：大厅/联机进入 main.tscn 时的宣纸加载页 + 真实进度 + 异步预载 + 遮罩下预热 + 墨迹揭示。
## 挂在 get_tree().root 的独立 CanvasLayer（layer = 100，高于默认层全部 UiLayers，不改 ui_layers.gd）。
## 顺序：COVER 墨迹盖满 → PAGE_REVEAL 揭开加载页（此刻起页面持续动效、异步预载 worker 线程启动）→
## LOADING（轮询预载进度 → 挂载主场景 → 9 阶段分帧 + 分帧预热 + 遮罩下渲染帧，进度 <100% 停在高位区间且页面在动）
## → HIDE_COVER 墨迹盖满 → 遮罩下 restart_entrance() → REVEAL 反向揭示 → 提交 current_scene 并释放。
## 超时/联机断线/场景被改走时 abort：清预载、销毁半成品场景、保留旧场景、回调大厅复位。
## 纯表现层：无新命令 / 快照字段 / signal / 隐藏信息；房主与客机各自本地播放。

const LOGIC := preload("res://scripts/ui/match_loading_logic.gd")
const STAGE := preload("res://scripts/ui/match_loading_stage.gd")
const SCENE_OPS := preload("res://scripts/ui/match_loading_scene_ops.gd")
const LOADER := preload("res://scripts/ui/match_loading_loader.gd")
const ONLINE_WATCH := preload("res://scripts/ui/match_loading_online_watch.gd")
const REGISTRY := preload("res://scripts/ui/match_loading_registry.gd")

const OVERLAY_NAME := REGISTRY.OVERLAY_NAME

var _logic = LOGIC.new()
var _stage = STAGE.new()
var _loader = LOADER.new()
var _online_watch = ONLINE_WATCH.new()
var _active := false
var _swallow_input := false
var _phase: int = LOGIC.Phase.IDLE
var _phase_elapsed := 0.0
var _target_path := ""
var _load_started := false
var _min_show := LOGIC.MIN_SHOW_SECONDS
var _timeout_seconds := LOGIC.TIMEOUT_SECONDS
var _online_intent := false


## 幂等启动（实现见 match_loading_registry.gd）。
static func start(
	tree: SceneTree, path: String, on_cancel: Callable = Callable()
) -> bool:
	return REGISTRY.start(tree, path, on_cancel)


## 当前活跃加载层实例；没有返回 null（幂等判定与测试用）。
static func active_overlay():
	return REGISTRY.active_overlay()


static func find_active(tree: SceneTree):
	return REGISTRY.find_active(tree)


## 取消当前活跃加载层（返回是否真的取消）；供返回大厅/离开对局前避免场景竞争。
static func cancel_active(tree: SceneTree, reason: String = "") -> bool:
	return REGISTRY.cancel_active(tree, reason)

func _init() -> void:
	layer = LOGIC.OVERLAY_LAYER

func _ready() -> void:
	setup_overlay()

func _input(_event: InputEvent) -> void:
	if _swallow_input:
		get_viewport().set_input_as_handled()


## 构建子节点（可在未入树时调用，便于单测）；重复调用幂等。
func setup_overlay() -> void:
	_stage.build(self, LOGIC.OVERLAY_LAYER)


## 开始一轮加载：记录旧场景/取消回调/联机意图，挂盖场墨迹并进入 COVER 阶段。
func begin(tree: SceneTree, path: String, on_cancel: Callable = Callable()) -> void:
	setup_overlay()
	_target_path = path
	_min_show = LOGIC.MIN_SHOW_SECONDS
	_timeout_seconds = LOGIC.TIMEOUT_SECONDS
	_loader.begin(tree, path, on_cancel)
	_active = true
	_swallow_input = true
	REGISTRY.register(self)
	_logic.setup([])
	_load_started = false
	_stage.reset()
	_online_intent = false
	if tree != null:
		_online_intent = _online_watch.start(tree, _on_online_session_lost)
	_enter_phase(LOGIC.Phase.COVER)
	SCENE_OPS.move_to_top(self)
	set_process(true)

func is_active() -> bool:
	return _active
func swallows_input() -> bool:
	return _swallow_input
func is_loading_scene(node) -> bool:
	return _active and _loader.is_loading_scene(node)
func is_online_intent() -> bool:
	return _online_intent
func current_phase() -> int:
	return _phase
func progress() -> float:
	return _logic.progress()
func page_node():
	return _stage.page()
func wipe_node() -> ColorRect:
	return _stage.wipe()


## main_ready 登记阶段权重（追加到预载权重之后）；可选更新最短展示 / 超时（单测用）。
func setup_stages(
	weights: Array,
	min_show: float = LOGIC.MIN_SHOW_SECONDS,
	timeout: float = LOGIC.TIMEOUT_SECONDS
) -> void:
	_min_show = min_show
	_timeout_seconds = timeout
	if _logic.stage_count() == 0:
		_logic.setup(weights, min_show, timeout)
	else:
		_logic.set_timing(min_show, timeout)
		_logic.append_stages(weights)
	_stage.set_progress(_logic.progress())

func complete_stage() -> void:
	_logic.complete_stage()

## 当前阶段局部进度（异步预载 / 分帧预热）。
func set_stage_fraction(fraction: float) -> void:
	_logic.set_stage_fraction(fraction)

## main 阶段全部完成（含预热）后通知：等进度满 + 最短展示再揭示。
func notify_scene_ready(view) -> void:
	_loader.notify_scene_ready(view)


## 中止并清理（保留旧场景 / 不改 current_scene）；回调大厅复位转场守卫。
func cancel(reason: String = "cancelled") -> void:
	_abort(reason)


## 中止入口（超时 / 联机断线 / 场景被改走 / 外部取消共用）。
func abort(reason: String = "aborted") -> void:
	_abort(reason)

func _process(delta: float) -> void:
	if not _active:
		return
	_phase_elapsed += maxf(delta, 0.0)
	match _phase:
		LOGIC.Phase.COVER:
			_tick_cover()
		LOGIC.Phase.PAGE_REVEAL:
			_tick_page_reveal(delta)
		LOGIC.Phase.LOADING:
			_tick_loading(delta)
		LOGIC.Phase.HIDE_COVER:
			_tick_hide_cover()
		LOGIC.Phase.REVEAL:
			_tick_reveal()

func _tick_cover() -> void:
	var t := clampf(_phase_elapsed / LOGIC.COVER_SECONDS, 0.0, 1.0)
	_stage.set_wipe(LOGIC.cover_wipe_at(t))
	if _phase_elapsed >= LOGIC.COVER_SECONDS:
		_stage.set_wipe(1.0)
		_stage.set_page_visible(true)
		_enter_phase(LOGIC.Phase.PAGE_REVEAL)


## 页揭示期间：启动异步预载（只排队，worker 线程编译），主线程继续推进转场与页面动效。
func _tick_page_reveal(delta: float) -> void:
	if not _load_started:
		_begin_scene_load()
		if not _active:
			return
	_logic.advance(delta)
	_logic.set_stage_fraction(_loader.poll_progress())
	_stage.set_progress(_logic.progress())
	if _logic.timed_out():
		_abort_timeout()
		return
	var t := clampf(_phase_elapsed / LOGIC.PAGE_REVEAL_SECONDS, 0.0, 1.0)
	_stage.set_wipe(LOGIC.reveal_wipe_at(t))
	if _phase_elapsed >= LOGIC.PAGE_REVEAL_SECONDS:
		_stage.set_wipe(0.0)
		_enter_phase(LOGIC.Phase.LOADING)

func _begin_scene_load() -> void:
	_load_started = true
	_logic.setup([LOGIC.PRELOAD_WEIGHT], _min_show, _timeout_seconds)
	if not _loader.start_preload():
		push_warning("[MatchLoading] 加载场景失败，已放弃转场：%s" % _target_path)
		_abort("spawn_failed")

func _tick_loading(delta: float) -> void:
	_logic.advance(delta)
	if not _loader.is_mounted():
		_tick_preload()
		_stage.set_progress(_logic.progress())
		return
	_stage.set_progress(_logic.progress())
	if _logic.timed_out() and not _loader.scene_ready():
		_abort_timeout()
		return
	if _logic.can_reveal() and _loader.scene_ready():
		_enter_phase(LOGIC.Phase.HIDE_COVER)

func _tick_preload() -> void:
	if _logic.timed_out():
		_abort_timeout()
		return
	_logic.set_stage_fraction(_loader.poll_progress())
	if _loader.preload_failed():
		push_warning("[MatchLoading] 加载场景失败，已放弃转场：%s" % _target_path)
		_abort("spawn_failed")
		return
	if not _loader.preload_done():
		return
	if not _loader.mount_loaded():
		push_warning("[MatchLoading] 加载场景失败，已放弃转场：%s" % _target_path)
		_abort("spawn_failed")
		return
	SCENE_OPS.move_to_top(self)
	_logic.complete_stage()
	_logic.set_stage_fraction(0.0)

func _abort_timeout() -> void:
	push_warning("[MatchLoading] 分帧加载超时，已退回原场景。")
	_abort("timeout")

func _tick_hide_cover() -> void:
	var t := clampf(_phase_elapsed / LOGIC.HIDE_COVER_SECONDS, 0.0, 1.0)
	_stage.set_wipe(LOGIC.cover_wipe_at(t))
	if _phase_elapsed >= LOGIC.HIDE_COVER_SECONDS:
		_stage.set_wipe(1.0)
		_stage.set_page_visible(false)
		_start_entrance_under_cover()
		_enter_phase(LOGIC.Phase.REVEAL)


## 墨迹盖满（主场景完全被遮）时复位主场景到入场起始态并启动入场；随后立即反向揭示。
func _start_entrance_under_cover() -> void:
	if not _loader.scene_ready() or not is_instance_valid(_loader.scene_node()):
		return
	if _loader.scene_node().has_method("play_loading_entrance"):
		_loader.scene_node().call("play_loading_entrance")

func _tick_reveal() -> void:
	var t := clampf(_phase_elapsed / LOGIC.REVEAL_SECONDS, 0.0, 1.0)
	_stage.set_wipe(LOGIC.reveal_wipe_at(t))
	if _phase_elapsed >= LOGIC.REVEAL_SECONDS:
		_stage.set_wipe(0.0)
		_finish()


## 揭示完成：只在场景就绪且 current_scene 仍为旧场景时提交；否则 abort，不写回。
func _finish() -> void:
	if not _loader.commit():
		_abort("scene_changed_or_not_ready")
		return
	_phase = LOGIC.Phase.DONE
	_swallow_input = false
	_active = false
	REGISTRY.clear(self)
	set_process(false)
	_online_watch.stop()
	_stage.set_page_visible(false)
	_dispose_self()

func _abort(reason: String) -> void:
	var was_active := _active
	_phase = LOGIC.Phase.DONE
	_swallow_input = false
	_active = false
	REGISTRY.clear(self)
	set_process(false)
	_online_watch.stop()
	_loader.abort(reason, was_active)
	_stage.set_page_visible(false)
	_dispose_self()

func _dispose_self() -> void:
	if is_inside_tree():
		queue_free()

func _on_online_session_lost(reason: String) -> void:
	if not _active:
		return
	push_warning("[MatchLoading] 联机中断，已取消加载：%s" % reason)
	_abort("online_disconnected")

func _enter_phase(phase: int) -> void:
	_phase = phase
	_phase_elapsed = 0.0
