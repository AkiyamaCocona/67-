extends RefCounted

## 对局加载页纯逻辑（无节点 / 无场景树 / 可 headless 单测）：
## 阶段权重累计、真实进度缓动（单调不回退）、最短展示、超时兜底、墨迹转场曲线与百分比。
## 纯表现层：无命令 / 快照字段 / signal / 隐藏信息。

## 加载页最短展示时长（秒）：进度再快也要展示满这么久才揭示。
const MIN_SHOW_SECONDS := 0.70
## 超时兜底（秒）：超过后强制完成（进度 100%）并揭示，保证不卡死。
const TIMEOUT_SECONDS := 15.0
## 进度平滑速率（每秒进度比例）；线性追向目标值，单调不回退。
const PROGRESS_SMOOTH_RATE := 2.4
## 未完成时进度上限（严格小于 1，保证只有全部阶段完成才到 100%）。
const INCOMPLETE_CEIL := 0.999999
const PROGRESS_EPSILON := 0.000001

## 转场时长（秒）；四个阶段均驱动 ink_wipe.gdshader 的 progress（墨幕扫过 / 揭开）。
## 2026-12-31 用户反馈「黑幕速度太快，调慢 50%」→ 各阶段时长统一 ×2（速度 ×0.5）。
const COVER_SECONDS := 0.68
const PAGE_REVEAL_SECONDS := 0.40
const HIDE_COVER_SECONDS := 0.40
const REVEAL_SECONDS := 0.60

## 异步预载（worker 线程加载 main.tscn / 首次脚本编译）在总进度里的权重。
const PRELOAD_WEIGHT := 2.0

## 加载层挂在 /root 的独立 CanvasLayer；高于默认层全部 UiLayers（默认层 z_index 最高为设置 4000）。
## 不登记进 scripts/ui/ui_layers.gd，也不改动该表。
const OVERLAY_LAYER := 100

enum Phase { IDLE, COVER, PAGE_REVEAL, LOADING, HIDE_COVER, REVEAL, DONE }

var _weights: Array[float] = []
var _total_weight := 0.0
var _done_weight := 0.0
var _completed := 0
var _stage_fraction := 0.0
var _display := 0.0
var _elapsed := 0.0
var _show_seconds := MIN_SHOW_SECONDS
var _timeout_seconds := TIMEOUT_SECONDS
var _forced := false


## 初始化阶段权重表（每个阶段完成后调用 complete_stage 推进一档）。
func setup(
	stage_weights: Array = [],
	show_seconds: float = MIN_SHOW_SECONDS,
	timeout_seconds: float = TIMEOUT_SECONDS
) -> void:
	_weights.clear()
	_total_weight = 0.0
	for raw in stage_weights:
		var weight := maxf(0.0, float(raw))
		_weights.append(weight)
		_total_weight += weight
	_done_weight = 0.0
	_completed = 0
	_stage_fraction = 0.0
	_display = 0.0
	_elapsed = 0.0
	_show_seconds = maxf(0.0, show_seconds)
	_timeout_seconds = maxf(0.0, timeout_seconds)
	_forced = false


## 追加阶段权重（分帧路径先按预载权重起步，主场景挂载后再登记构建/预热阶段权重）。
func append_stages(stage_weights: Array) -> void:
	for raw in stage_weights:
		var weight := maxf(0.0, float(raw))
		_weights.append(weight)
		_total_weight += weight


## 更新最短展示 / 超时阈值（不重置阶段与计时状态）。
func set_timing(show_seconds: float, timeout_seconds: float) -> void:
	_show_seconds = maxf(0.0, show_seconds)
	_timeout_seconds = maxf(0.0, timeout_seconds)


## 当前未完成阶段的局部进度（0..1），用于异步预载 / 分帧预热期间的连续真实进度。
func set_stage_fraction(fraction: float) -> void:
	_stage_fraction = clampf(fraction, 0.0, 1.0)


func stage_count() -> int:
	return _weights.size()


## 标记下一个阶段完成；超出阶段数后忽略（不会重复累计）。
func complete_stage() -> void:
	if _completed >= _weights.size():
		return
	_done_weight += _weights[_completed]
	_completed += 1
	_stage_fraction = 0.0


func all_stages_completed() -> bool:
	return _completed >= _weights.size()


## 目标进度：只有全部阶段完成或超时兜底才到 1.0，未完成时严格小于 1.0；
## 当前阶段可带局部进度（预载 / 预热），仍严格低于 100%。
func target_progress() -> float:
	if _forced or all_stages_completed():
		return 1.0
	if _total_weight <= 0.0:
		return 0.0
	var weighted := _done_weight
	if _completed < _weights.size():
		weighted += _weights[_completed] * _stage_fraction
	return clampf(weighted / _total_weight, 0.0, INCOMPLETE_CEIL)


## 推进时钟并平滑显示进度（单调不回退；delta 由调用方注入，可测）。
func advance(delta: float) -> void:
	var step := maxf(delta, 0.0)
	_elapsed += step
	if not _forced and _elapsed >= _timeout_seconds:
		_forced = true
	if _forced:
		_display = 1.0
		return
	var target := target_progress()
	if _display < target:
		_display = minf(target, _display + step * PROGRESS_SMOOTH_RATE)
	_display = clampf(_display, 0.0, 1.0)


func progress() -> float:
	return _display


func elapsed() -> float:
	return _elapsed


func timed_out() -> bool:
	return _forced


func is_complete() -> bool:
	return _forced or all_stages_completed()


## 可以揭示：阶段全部完成（或超时）、显示进度到 100%、且满足最短展示时长。
func can_reveal() -> bool:
	return (
		is_complete()
		and _display >= 1.0 - PROGRESS_EPSILON
		and _elapsed >= _show_seconds
	)


## 盖场/遮盖墨迹进度 0 → 1（Cubic In，与大厅既有墨扫一致）。
static func cover_wipe_at(t: float) -> float:
	var c := clampf(t, 0.0, 1.0)
	return c * c * c


## 揭示墨迹进度 1 → 0（Cubic Out 反向：起于全墨、收于透明）。
static func reveal_wipe_at(t: float) -> float:
	var c := clampf(t, 0.0, 1.0)
	var inv := 1.0 - c
	return inv * inv * inv


## 进度文本百分比：未到 100% 一律向下取整并封顶 99，绝不提前显示 100%。
static func percent_for(progress: float) -> int:
	if progress >= 1.0:
		return 100
	return clampi(int(floor(maxf(progress, 0.0) * 100.0)), 0, 99)
