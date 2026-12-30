extends RefCounted

## 加载层场景操作静态工具：实例化 / 置顶 / 丢弃 / 提交判定（纯节点操作，不碰规则状态）。
## 纯表现层；拆出后 match_loading_overlay.gd 保持 ≤300 行、函数 ≤50 行。

## 实例化目标场景（返回 null 表示加载失败；调用方先记下引用再 mount，保证 _ready 内可识别加载层）。
static func instantiate(path: String) -> Node:
	if path == "" or not ResourceLoader.exists(path):
		return null
	var packed := load(path) as PackedScene
	if packed == null:
		return null
	return packed.instantiate()


## 把已实例化的场景挂到 /root（返回是否成功）。
static func mount(tree: SceneTree, node) -> bool:
	if not is_instance_valid(node) or tree == null or tree.root == null:
		return false
	tree.root.add_child(node)
	return true


## 把节点挪成父节点最后一个子节点。
static func move_to_top(node: Node) -> void:
	if node == null:
		return
	var parent := node.get_parent()
	if parent == null:
		return
	var last := parent.get_child_count() - 1
	if last > 0 and parent.get_child(last) != node:
		parent.move_child(node, last)


## 丢弃半成品场景：立刻停输入/停处理并隐藏（本帧其余信号回调仍可安全执行），帧末释放。
## 不直接 remove_child：避免同一帧信号链里其他监听者访问场景树时拿到 null。
static func discard(node) -> void:
	if not is_instance_valid(node):
		return
	node.process_mode = Node.PROCESS_MODE_DISABLED
	node.set_process_input(false)
	node.set_process_unhandled_input(false)
	node.set_process_unhandled_key_input(false)
	if node is CanvasItem:
		node.visible = false
	if node.is_inside_tree():
		node.queue_free()
	else:
		node.free()


## 揭示完成时是否允许写回 current_scene：
## 必须场景已就绪且在树内，且 current_scene 仍是旧场景（或旧场景已失效且没有别的场景占位）。
static func can_commit(
	tree: SceneTree, scene_node, previous_scene, scene_ready: bool
) -> bool:
	if not scene_ready or tree == null or not is_instance_valid(scene_node):
		return false
	if not scene_node.is_inside_tree():
		return false
	if not is_instance_valid(previous_scene):
		var current = tree.current_scene
		return current == null or current == scene_node
	if tree.current_scene != previous_scene:
		return false
	return true


## 提交新场景：写回 current_scene 并释放旧场景。
static func commit(tree: SceneTree, scene_node, previous_scene) -> void:
	if tree == null or not is_instance_valid(scene_node):
		return
	if tree.current_scene != scene_node:
		tree.current_scene = scene_node
	if is_instance_valid(previous_scene) and previous_scene != scene_node:
		previous_scene.queue_free()
