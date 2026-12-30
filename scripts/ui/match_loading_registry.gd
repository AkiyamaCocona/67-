extends RefCounted

## 加载层静态注册与启动：挂载到 /root、幂等防重入、stale 残留清理、活跃实例查询、外部取消。
## 独立成叶子文件（match_loading_overlay.gd 保持 ≤300 行）；纯表现层，不碰规则状态。

const OVERLAY_NAME := "MatchLoadingOverlay"
const OVERLAY_SCRIPT_PATH := "res://scripts/ui/match_loading_overlay.gd"

## 当前活跃实例（弱引用）：防止重复触发开第二个加载层（幂等）。
static var _active_ref: WeakRef = null
static var _script_cache: Script = null


static func register(node) -> void:
	_active_ref = weakref(node)


static func clear(node) -> void:
	if _active_ref != null and _active_ref.get_ref() == node:
		_active_ref = null


## 当前活跃加载层实例；没有返回 null（幂等判定与测试用）。
static func active_overlay():
	if _active_ref == null:
		return null
	var node = _active_ref.get_ref()
	if node == null or not is_instance_valid(node):
		return null
	if not bool(node.call("is_active")):
		return null
	return node


static func find_active(tree: SceneTree):
	if tree == null or tree.root == null:
		return null
	var node := tree.root.get_node_or_null(OVERLAY_NAME)
	if node == null or not node.has_method("is_active"):
		return null
	if not bool(node.call("is_active")):
		return null
	return node


## 幂等启动：已有活跃加载层时不重开（返回 false）；否则在 /root 挂载并开始盖场。
## on_cancel: 取消/中止时回调（接收 reason String），大厅用它复位 _transitioning。
static func start(
	tree: SceneTree, path: String, on_cancel: Callable = Callable()
) -> bool:
	if active_overlay() != null:
		return false
	if tree == null or tree.root == null:
		return false
	if find_active(tree) != null:
		return false
	var stale := tree.root.get_node_or_null(OVERLAY_NAME)
	if stale != null:
		# 上一轮已结束但尚未被帧末释放的残留层：挪开名字后照常释放，不阻塞新的一轮。
		stale.name = "MatchLoadingOverlayStale"
		stale.queue_free()
	if _script_cache == null:
		_script_cache = load(OVERLAY_SCRIPT_PATH) as Script
	if _script_cache == null:
		return false
	var overlay = _script_cache.new()
	overlay.name = OVERLAY_NAME
	tree.root.add_child(overlay)
	overlay.begin(tree, path, on_cancel)
	return true


## 取消当前活跃加载层（返回是否真的取消）；供返回大厅/离开对局前避免场景竞争。
static func cancel_active(tree: SceneTree, reason: String = "") -> bool:
	var overlay = find_active(tree)
	if overlay == null:
		overlay = active_overlay()
	if overlay == null:
		return false
	overlay.abort(reason if reason != "" else "cancelled")
	return true
