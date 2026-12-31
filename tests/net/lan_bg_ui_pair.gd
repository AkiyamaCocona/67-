extends Node

## S19 酒馆联机「真实大厅 UI 双实例同时进面板」验收入口：
##   godot --headless --path . res://tests/net/lan_bg_ui_pair.tscn -- --role=host
##   godot --headless --path . res://tests/net/lan_bg_ui_pair.tscn -- --role=client
## 与 lan_bg_economy_pair.gd 的差异：双方先同时打开第 5 张卡的酒馆面板，
## 再由房主建房，客机通过发现列表（而非写死手动 IP）加入并开局。
## 覆盖同机双实例发现端口 27018 绑定冲突的自动重试，禁止出现「无法监听」红字。

const MonitorScript := preload("res://tests/net/lan_bg_ui_monitor.gd")

func _ready() -> void:
	call_deferred("_start")

func _start() -> void:
	var role := "host"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="):
			role = arg.substr("--role=".length())
	var monitor = MonitorScript.new()
	monitor.role = role
	get_tree().root.add_child(monitor)
	get_tree().change_scene_to_file("res://scenes/lobby/Lobby.tscn")
