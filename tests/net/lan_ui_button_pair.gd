extends Node

## S22 真实大厅按钮点击双实例验收入口（参数化经典 LAN / 酒馆 LAN）：
##   godot --headless --path . res://tests/net/lan_ui_button_pair.tscn -- --role=host --mode=classic
##   godot --headless --path . res://tests/net/lan_ui_button_pair.tscn -- --role=client --mode=classic
##   --mode=bg 则走第 5 卡酒馆入口（27017 / 27018）。
## 全程用 Input.parse_input_event 合成鼠标事件点击真实按钮，不走 F1/F2 或直调回调。

const MonitorScript := preload("res://tests/net/lan_ui_button_monitor.gd")

func _ready() -> void:
	call_deferred("_start")

func _start() -> void:
	var root_window := get_window()
	if root_window != null:
		root_window.size = Vector2i(1600, 1000)
	var role := "host"
	var mode := "classic"
	var harness_reorder := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="):
			role = arg.substr("--role=".length())
		elif arg.begins_with("--mode="):
			mode = arg.substr("--mode=".length())
		elif arg == "--harness_reorder":
			harness_reorder = true
	var monitor = MonitorScript.new()
	monitor.role = role
	monitor.mode = mode
	monitor.harness_reorder = harness_reorder
	get_tree().root.add_child(monitor)
	get_tree().change_scene_to_file("res://scenes/lobby/Lobby.tscn")
