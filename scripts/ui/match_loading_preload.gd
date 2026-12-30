extends RefCounted

## 目标场景异步预载：把 main.tscn 与首次 GDScript 编译交给 ResourceLoader 工作线程，
## 主线程只做廉价轮询（实测首次 2.2s 编译期间单次轮询 <0.05ms），加载页动画不掉帧。
## 纯表现层；request/status/get 用 Callable 注入，便于 headless 用 stub 测状态机（不依赖真实线程时序）。

enum State { IDLE, LOADING, DONE, FAILED, CANCELLED }

var request_fn: Callable
var status_fn: Callable
var get_fn: Callable

var _path := ""
var _state: int = State.IDLE
var _progress := 0.0


func _init() -> void:
	request_fn = func(path: String) -> int:
		return ResourceLoader.load_threaded_request(path)
	status_fn = func(path: String, progress: Array) -> int:
		return ResourceLoader.load_threaded_get_status(path, progress)
	get_fn = func(path: String) -> Resource:
		return ResourceLoader.load_threaded_get(path)


func state() -> int:
	return _state

func progress() -> float:
	return _progress

func path() -> String:
	return _path

func is_loading() -> bool:
	return _state == State.LOADING

func is_done() -> bool:
	return _state == State.DONE

func is_failed() -> bool:
	return _state == State.FAILED

func is_cancelled() -> bool:
	return _state == State.CANCELLED


## 发起异步加载请求（只排队，不阻塞主线程）；返回是否成功发起。
func start(target_path: String) -> bool:
	if target_path == "":
		_state = State.FAILED
		return false
	_path = target_path
	_progress = 0.0
	var result: Variant = request_fn.call(target_path)
	if typeof(result) != TYPE_INT and typeof(result) != TYPE_FLOAT:
		_state = State.FAILED
		_path = ""
		return false
	if int(result) != OK:
		_state = State.FAILED
		_path = ""
		return false
	_state = State.LOADING
	return true


## 主线程轮询一次（廉价）；返回当前进度 0..1（单调不回退）。
func poll() -> float:
	if _state != State.LOADING:
		return _progress
	var values: Array = []
	var status := int(status_fn.call(_path, values))
	if values.size() > 0 and (typeof(values[0]) == TYPE_INT or typeof(values[0]) == TYPE_FLOAT):
		_progress = maxf(_progress, clampf(float(values[0]), 0.0, 1.0))
	if status == ResourceLoader.THREAD_LOAD_LOADED:
		_state = State.DONE
		_progress = 1.0
	elif status == ResourceLoader.THREAD_LOAD_FAILED \
		or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		_state = State.FAILED
	return _progress


## 完成后取回 PackedScene（廉价）；失败/未完成返回 null。
func take_scene() -> PackedScene:
	if _state != State.DONE:
		return null
	var res: Variant = get_fn.call(_path)
	_path = ""
	_state = State.IDLE
	if res is PackedScene:
		return res as PackedScene
	_state = State.FAILED
	return null


## 取消 / 中止清理：已完成的请求取回并丢弃；进行中的请求不再取回（避免阻塞主线程）。
func cancel() -> void:
	if _state == State.DONE and _path != "":
		get_fn.call(_path)
	_path = ""
	_progress = 0.0
	_state = State.CANCELLED
