extends Node

## 哲宇 LAN 双进程确定性监视叶（format 37）：只读同进程 lan_zheyu_pair.gd 的
## 最终公开快照游标与客机表现回放计数，打印一行可供 run_lan_zheyu_pair.ps1
## 核对「两次逐行一致、无重播 / 无双播」的确定输出；不参与规则、不发命令。

const ZheyuFormatScript := preload("res://core/net/match_snapshot_format_zheyu.gd")

var _role := "host"
var _reported := false


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="):
			_role = arg.substr(7)
	print("LAN_ZHEYU_MONITOR_READY role=%s" % _role)


func _process(_delta: float) -> void:
	if _reported or get_parent() == null or not bool(get_parent().get("_done")):
		return
	var flow = get_parent().get("_flow")
	if flow == null or flow.director == null or flow.director.state == null:
		return
	_reported = true
	var state = flow.director.state
	var replay_tp := -1
	var replay_freeze := -1
	if _role != "host" and flow._snapshot_apply != null:
		var presentation = flow._snapshot_apply._zheyu_presentation
		if presentation != null:
			replay_tp = (presentation._three_point_seen as Dictionary).size()
			replay_freeze = (presentation._freeze_seen as Dictionary).size()
	print("LAN_ZHEYU_MONITOR_OK role=%s tp_seq=%d freeze_seq=%d replay_tp=%d replay_freeze=%d" % [
		_role,
		int(ZheyuFormatScript.three_point_seq_of(state)),
		int(ZheyuFormatScript.freeze_seq_of(state)),
		replay_tp, replay_freeze
	])
