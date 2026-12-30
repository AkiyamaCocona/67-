extends RefCounted

## 加载层场景装载器：异步预载（threaded）+ 挂载 + 就绪/提交/中止清理 + 取消回调。
## 纯表现层（只操作节点与 ResourceLoader）；从 match_loading_overlay.gd 拆出以保持其 ≤300 行。

const PRELOAD := preload("res://scripts/ui/match_loading_preload.gd")
const SCENE_OPS := preload("res://scripts/ui/match_loading_scene_ops.gd")

var _preload = PRELOAD.new()
var _tree: SceneTree = null
var _previous_scene: Node = null
var _scene_node: Node = null
var _scene_ready := false
var _mounted := false
var _target_path := ""
var _on_cancel: Callable = Callable()


func begin(tree: SceneTree, path: String, on_cancel: Callable = Callable()) -> void:
	_preload.cancel()
	_preload = PRELOAD.new()
	_tree = tree
	_target_path = path
	_on_cancel = on_cancel
	_previous_scene = tree.current_scene if tree != null else null
	_scene_node = null
	_scene_ready = false
	_mounted = false


func target_path() -> String:
	return _target_path

func scene_node():
	return _scene_node

func scene_ready() -> bool:
	return _scene_ready

func is_mounted() -> bool:
	return _mounted

## main_ready.find_active_overlay 用：当前视图是否正是本装载器挂载中的目标场景。
## mount 中 add_child 触发 main._ready 时 _mounted 尚未置真，因此只看 _scene_node。
func is_loading_scene(node) -> bool:
	return _scene_node == node


func start_preload() -> bool:
	return _preload.start(_target_path)

func poll_progress() -> float:
	return _preload.poll()

func preload_done() -> bool:
	return _preload.is_done()

func preload_failed() -> bool:
	return _preload.is_failed()


## 取回已加载场景 → 实例化 → 挂到 /root（先记 _scene_node 再 mount，使 main._ready 可识别分帧路径）。
func mount_loaded() -> bool:
	if _mounted:
		return true
	var packed := _preload.take_scene()
	if packed == null:
		return false
	_scene_node = packed.instantiate()
	if _scene_node == null or not SCENE_OPS.mount(_tree, _scene_node):
		SCENE_OPS.discard(_scene_node)
		_scene_node = null
		return false
	_mounted = true
	return true


func notify_scene_ready(view) -> void:
	if _scene_node == view:
		_scene_ready = true


## 揭示完成提交：仅当场景就绪且 current_scene 仍为旧场景时写回；失败返回 false（调用方 abort）。
func commit() -> bool:
	if not SCENE_OPS.can_commit(_tree, _scene_node, _previous_scene, _scene_ready):
		return false
	SCENE_OPS.commit(_tree, _scene_node, _previous_scene)
	_scene_node = null
	_previous_scene = null
	_on_cancel = Callable()
	return true


## 中止清理：清预载请求、丢弃半成品场景、清引用；notify 为真时回调大厅复位。
func abort(reason: String, notify: bool = true) -> void:
	_preload.cancel()
	SCENE_OPS.discard(_scene_node)
	_scene_node = null
	_scene_ready = false
	_mounted = false
	var callback := _on_cancel
	var previous := _previous_scene
	_on_cancel = Callable()
	_previous_scene = null
	if notify and callback.is_valid() and is_instance_valid(previous):
		callback.call(reason)
