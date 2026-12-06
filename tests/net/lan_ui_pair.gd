extends Node

## 大厅 UI 双进程测试入口：
## 先把监控节点挂到 /root（切换场景不会释放），再进入真实 Lobby 场景。

const MONITOR := preload("res://tests/net/lan_ui_monitor.gd")


func _ready() -> void:
	call_deferred("_start")


func _start() -> void:
	var role := "host"
	var port := 27015
	var delay := 1.5
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="):
			role = arg.substr("--role=".length())
		elif arg.begins_with("--port="):
			port = int(arg.substr("--port=".length()))
		elif arg.begins_with("--delay="):
			delay = float(arg.substr("--delay=".length()))

	var monitor = MONITOR.new()
	monitor.role = role
	monitor.port = port
	monitor.delay = delay
	get_tree().root.add_child(monitor)
	get_tree().change_scene_to_file("res://scenes/lobby/Lobby.tscn")
