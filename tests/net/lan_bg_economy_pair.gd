extends Node

## S19 酒馆经济局域网入口（decisions/0054）双进程协议验收，真实大厅 UI + main.tscn：
##   godot --headless --path . res://tests/net/lan_bg_economy_pair.tscn -- --role=host
##   godot --headless --path . res://tests/net/lan_bg_economy_pair.tscn -- --role=client --delay=0.8
## 验证（协议 VERSION=4 / 快照 format 36 不变 / 无新命令 / 无新快照字段 / 隐藏信息不变）：
##   1) 大厅第 5 张卡进入酒馆房间（27017/27018），双方进入 main.tscn，房主/客机经济一致：
##      T1 双方 3/3，逐回合 +1 至基础 15（T12=14、T13=15、T14=15）；
##   2) 房主在 T12 放达标 1★ 肾王并真实 end_turn 触发 gold_cap_bonus=1，
##      T13 开始房主 15+1=16、客机镜像 player=16/bonus=2，T14 基础封顶 15 + 2 = 17、不结转；
##   3) 客机伪造 set_gold / set_gold_cap_bonus 被拒并回权威快照 resync，本地不预测；
##   4) mode_tag 双保险隔离：经典 27016 与酒馆 27018 发现列表互不可见；
##      经典 HELLO 带错 tag 连 27017 被拒「联机模式不一致」，连错经典端口 27015 失败；
##   5) 断线 v1 不重连；打印 LAN_BG_ECONOMY_OK，两次连跑逐行一致（确定性）。

const DEFAULT_PORT := 27017
const TIMEOUT := 90.0
const Protocol := preload("res://core/net/net_protocol.gd")
const LanBackend := preload("res://autoload/net/lan_backend.gd")
const LanDiscovery := preload("res://autoload/net/lan_discovery.gd")
const SnapshotScript := preload("res://core/net/match_snapshot.gd")
const SnapshotFormatScript := preload("res://core/net/match_snapshot_format.gd")
const EconomyRulesScript := preload("res://core/rules/economy_rules.gd")
const StarRulesScript := preload("res://core/rules/star_rules.gd")
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const MonitorScript := preload("res://tests/net/lan_bg_economy_monitor.gd")


func _ready() -> void:
	call_deferred("_start")


func _start() -> void:
	var role := "host"
	var port := DEFAULT_PORT
	var delay := 0.8
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="):
			role = arg.substr("--role=".length())
		elif arg.begins_with("--port="):
			port = int(arg.substr("--port=".length()))
		elif arg.begins_with("--delay="):
			delay = float(arg.substr("--delay=".length()))
	var monitor = MonitorScript.new()
	monitor.role = role
	monitor.port = port
	monitor.delay = delay
	get_tree().root.add_child(monitor)
	get_tree().change_scene_to_file("res://scenes/lobby/Lobby.tscn")
