extends RefCounted

## 宝箱奖励飞行动画：奖励棋子从卡片中心飞到宝箱格，结束后再刷新备战席。
## 由 main.gd 持有；动画/备战席节点与对局状态都借用它。

var _m = null


## main 是 main.gd 实例。
func setup(main) -> void:
	_m = main


## info 来自候选卡片（含起点/尺寸/属性）；result 是核心的开箱结果（可空）。
func start(info: Dictionary, result: Dictionary) -> void:
	_m._chest_flight_active = true
	var hud = _m._current_hud()
	if is_instance_valid(hud):
		hud.set_enabled(false)
	var done := func() -> void:
		_m._chest_flight_active = false
		_m._sync_all()
		if _m._online and is_instance_valid(_m._online_turn_flow):
			_m._online_turn_flow.refresh_hud()
		var merge_text = _m._bench_actions.merge_result_text(result)
		if merge_text != "":
			_m._show_toast(merge_text)
		else:
			_m._show_toast("宝 箱 已 开 · %s" % piece_name(str(info.get("piece_id", ""))))
	if not is_instance_valid(_m._chest_animation) or not is_instance_valid(_m._bench):
		done.call()
		return
	var dest: Vector2 = _m._bench.slot_global_center(int(info.get("index", -1)))
	_m._chest_animation.play_fly(
		info.get("piece", {}),
		info.get("color", Color("#3f493f")),
		info.get("from_global", Vector2.ZERO),
		dest,
		float(info.get("from_size", _m._piece_token_size())),
		_m._piece_token_size(),
		1,
		int(info.get("hp", 0)),
		int(info.get("atk", 0)),
		done
	)


func piece_name(piece_id: String) -> String:
	var config = _m.get_node_or_null("/root/ConfigDB")
	var piece: Dictionary = config.get_piece(piece_id) if config != null else {}
	return _m._piece_display_name(piece, piece_id)
