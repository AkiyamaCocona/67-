extends RefCounted

## 加载窗口期的联机断线监听：
## 仅当开始加载时属于联机会话（NetSession.is_online() && match_running）才订阅
## NetSession.peer_left / session_ended；收到即回调 on_lost，由加载层 abort 回大厅。
## 本地单机/沙盒转场不会订阅；纯表现层，不改 core/net、无命令 / 快照字段 / signal / 隐藏信息。

var _net: Node = null
var _on_lost: Callable = Callable()


func is_online_intent(tree: SceneTree) -> bool:
	if tree == null or tree.root == null:
		return false
	var net := tree.root.get_node_or_null("NetSession")
	if net == null:
		return false
	return bool(net.call("is_online")) and bool(net.get("match_running"))


## 若为联机意图则开始监听并返回 true；否则返回 false（不订阅）。
func start(tree: SceneTree, on_lost: Callable) -> bool:
	if not is_online_intent(tree):
		return false
	_net = tree.root.get_node_or_null("NetSession")
	if _net == null:
		return false
	_on_lost = on_lost
	if not _net.peer_left.is_connected(_on_peer_left):
		_net.peer_left.connect(_on_peer_left)
	if not _net.session_ended.is_connected(_on_session_ended):
		_net.session_ended.connect(_on_session_ended)
	return true


func is_watching() -> bool:
	return _net != null and is_instance_valid(_net)


## 停止监听（正常完成 / 中止 / 清理时都必须调用）。
func stop() -> void:
	if _net != null and is_instance_valid(_net):
		if _net.peer_left.is_connected(_on_peer_left):
			_net.peer_left.disconnect(_on_peer_left)
		if _net.session_ended.is_connected(_on_session_ended):
			_net.session_ended.disconnect(_on_session_ended)
	_net = null
	_on_lost = Callable()


func _on_peer_left(reason: String) -> void:
	_emit_lost("peer_left: %s" % reason)


func _on_session_ended() -> void:
	_emit_lost("session_ended")


func _emit_lost(reason: String) -> void:
	var callback := _on_lost
	stop()
	if callback.is_valid():
		callback.call(reason)
