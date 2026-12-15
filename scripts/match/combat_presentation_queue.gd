extends RefCounted

## 战斗表现队列：攻击/技能/火眼金睛等表现事件一次只播一个，避免动画重叠、
## 伤害数字与受击表现乱序。纯表现层：不读规则、不改状态。
##
## 每个事件由 play 回调启动并返回时长；队列按时长（外加超时兜底）推进到下一个。
## 由 main_combat_visuals 持有；调度默认用主场景上的 Tween，单测可注入假调度器。

signal busy_changed(busy: bool)

## 单个事件的超时兜底：正常时长之外最多再等这么久就强制出队。
const TIMEOUT_PAD := 1.0

var _schedule: Callable
var _entries: Array = []
var _busy := false
var _token := 0
var _current_estimate := 0.0
var _queued_estimate := 0.0
var _handles: Array = []


## scheduler(duration, callback) -> 可选的取消句柄；默认在 host 上建 Tween。
func setup(host, scheduler := Callable()) -> void:
	if scheduler.is_valid():
		_schedule = scheduler
		return
	if host == null:
		return
	_schedule = func(duration: float, callback: Callable):
		var tween: Tween = host.create_tween()
		tween.tween_interval(duration)
		tween.tween_callback(callback)
		return tween


## play 返回真实时长（秒）；estimate 用于还没开始时估算剩余总时长。
func enqueue(kind: String, play: Callable, estimate := 1.0) -> void:
	var entry_estimate := maxf(0.0, estimate)
	_entries.append({"kind": kind, "play": play, "estimate": entry_estimate})
	_queued_estimate += entry_estimate
	if not _busy:
		_start_next()


func is_busy() -> bool:
	return _busy


## 粗略估计还剩多久：当前事件按完整时长算（宁多勿少）+ 排队事件的估计。
func remaining_estimate() -> float:
	return _current_estimate + _queued_estimate


## 丢弃全部排队与进行中的表现（重赛/返回大厅）。
func clear() -> void:
	_token += 1
	_entries.clear()
	_queued_estimate = 0.0
	_current_estimate = 0.0
	_kill_handles()
	_set_busy(false)


func _start_next() -> void:
	if _entries.is_empty():
		_current_estimate = 0.0
		_set_busy(false)
		return
	_set_busy(true)
	var entry: Dictionary = _entries.pop_front()
	_queued_estimate = maxf(0.0, _queued_estimate - float(entry.get("estimate", 0.0)))
	var play: Callable = entry.get("play", Callable())
	var duration := 0.01
	if play.is_valid():
		duration = maxf(0.01, float(play.call()))
	_current_estimate = duration
	_token += 1
	var token := _token
	_kill_handles()
	if not _schedule.is_valid():
		_finish(token)
		return
	_handles = [
		_schedule.call(duration, func() -> void: _finish(token)),
		_schedule.call(duration + TIMEOUT_PAD, func() -> void: _finish(token)),
	]


func _finish(token: int) -> void:
	if token != _token:
		return
	_token += 1
	_current_estimate = 0.0
	_kill_handles()
	_start_next()


func _kill_handles() -> void:
	for handle in _handles:
		if handle is Tween and handle.is_valid():
			handle.kill()
	_handles.clear()


func _set_busy(value: bool) -> void:
	if _busy == value:
		return
	_busy = value
	busy_changed.emit(_busy)
