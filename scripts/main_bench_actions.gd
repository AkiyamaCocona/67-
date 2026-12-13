extends RefCounted

## 备战席操作提交：内部移动、交换、交换动画、部署与结果提示。
## 由 main.gd 持有；备战席/棋盘节点与对局状态都借用它，规则由核心结算。

const BenchMoveRulesScript := preload("res://core/rules/bench_move_rules.gd")
const StarRulesScript := preload("res://core/rules/star_rules.gd")

var _m = null


## main 是 main.gd 实例。
func setup(main) -> void:
	_m = main


## 备战席内部移动（棋子/宝箱 → 空格）；成功不刷新金币。
func move_bench_occupant(from_index: int, to_index: int) -> void:
	if from_index < 0 or to_index < 0 or from_index == to_index:
		return
	if _m._online:
		if is_instance_valid(_m._online_turn_flow):
			_m._online_turn_flow.request_move_bench(from_index, to_index)
		_m._sync_all()
		return
	if not is_instance_valid(_m._local_turn_flow):
		return
	var result: Dictionary = _m._local_turn_flow.move_bench(from_index, to_index)
	if not bool(result.get("ok", false)):
		_m._show_toast(bench_move_error_text(str(result.get("error_code", ""))))
	_m._sync_all()


func bench_move_error_text(code: String) -> String:
	match code:
		BenchMoveRulesScript.ERR_BENCH_EMPTY:
			return "该 备 战 格 没 有 棋 子"
		BenchMoveRulesScript.ERR_BENCH_FULL:
			return "此 处 不 可 放 置"
		BenchMoveRulesScript.ERR_BENCH_LOCKED:
			return "该 备 战 格 尚 未 解 锁"
		BenchMoveRulesScript.ERR_SAME_SLOT:
			return ""
		_:
			return _m._error_text(code)


## 交换两个备战格的占用物；成功后播放双影交错动画，再同步视图。
func swap_bench_occupants(first: int, second: int) -> void:
	if first < 0 or second < 0 or first == second:
		return
	var info := bench_swap_info(first, second)
	if info.is_empty():
		return
	if _m._online:
		if is_instance_valid(_m._online_turn_flow):
			if _m._online_turn_flow.request_swap_bench(first, second):
				if _m._net != null and _m._net.is_host():
					start_bench_swap_animation(info)
				else:
					_m._pending_bench_swap = info
		_m._sync_all()
		return
	if not is_instance_valid(_m._local_turn_flow):
		return
	var result: Dictionary = _m._local_turn_flow.swap_bench(first, second)
	if not bool(result.get("ok", false)):
		_m._show_toast(bench_move_error_text(str(result.get("error_code", ""))))
		_m._sync_all()
		return
	start_bench_swap_animation(info)
	_m._sync_all()


## 交换动画所需的双方外观、原始条目与格子中心；必须在状态交换前调用。
func bench_swap_info(first: int, second: int) -> Dictionary:
	var state = _m._current_match_state()
	if state == null:
		return {}
	var player = state.get_player(_m._display_side())
	if player == null:
		return {}
	var visual_a := bench_occupant_visual(player, first)
	var visual_b := bench_occupant_visual(player, second)
	if visual_a.is_empty() or visual_b.is_empty():
		return {}
	return {
		"a": first,
		"b": second,
		"entry_a": player.bench_entry(first).duplicate(true),
		"entry_b": player.bench_entry(second).duplicate(true),
		"visual_a": visual_a,
		"visual_b": visual_b,
		"from": _m._sell_wiring.bench_slot_center(first),
		"to": _m._sell_wiring.bench_slot_center(second),
		"token_size": _m._piece_token_size(),
	}


func bench_occupant_visual(player, index: int) -> Dictionary:
	if player.bench_is_chest(index):
		return {"kind": "chest", "rarity": player.bench_chest_rarity(index)}
	var piece_id: String = player.bench_piece(index)
	if piece_id == "":
		return {}
	var piece: Dictionary = {}
	var config = _m.get_node_or_null("/root/ConfigDB")
	if config != null:
		piece = config.get_piece(piece_id)
	if piece.is_empty():
		return {}
	var state = _m._current_match_state()
	var star: int = player.bench_star(index)
	var bonuses: Dictionary = player.bench_bonuses(index)
	var stats := StarRulesScript.stats_for(piece, star, state.star_scaling, bonuses)
	var base_stats := StarRulesScript.base_stats_for(piece, star, state.star_scaling)
	return {
		"kind": "piece",
		"piece": piece,
		"color": _m._faction_color(piece),
		"star": star,
		"hp": int(stats.get("hp", 0)),
		"atk": int(stats.get("atk", 0)),
		"base_hp": int(base_stats.get("hp", 0)),
		"base_atk": int(base_stats.get("atk", 0)),
	}


func start_bench_swap_animation(info: Dictionary) -> void:
	if not is_instance_valid(_m._bench_swap_animation) or not is_instance_valid(_m._bench):
		return
	var first := int(info.get("a", -1))
	var second := int(info.get("b", -1))
	if first < 0 or second < 0:
		return
	_m._bench.set_occupant_hidden(first, true)
	_m._bench.set_occupant_hidden(second, true)
	_m._bench.set_spawn_suppressed(true)
	var started: bool = _m._bench_swap_animation.play(
		info, Callable(self, "on_bench_swap_finished").bind(first, second)
	)
	if not started:
		_m._bench.set_spawn_suppressed(false)
		_m._bench.set_occupant_hidden(first, false)
		_m._bench.set_occupant_hidden(second, false)


func on_bench_swap_finished(first: int, second: int) -> void:
	if is_instance_valid(_m._bench):
		_m._bench.set_spawn_suppressed(false)
		_m._bench.set_occupant_hidden(first, false)
		_m._bench.set_occupant_hidden(second, false)
	_m._sync_bench_from_state()


## 客机收到快照后确认交换确实生效；房主拒绝时不播放动画。
func take_pending_bench_swap() -> Dictionary:
	if _m._pending_bench_swap.is_empty():
		return {}
	var info: Dictionary = _m._pending_bench_swap
	_m._pending_bench_swap = {}
	var state = _m._current_match_state()
	if state == null:
		return {}
	var player = state.get_player(_m._display_side())
	if player == null:
		return {}
	var first := int(info.get("a", -1))
	var second := int(info.get("b", -1))
	if first < 0 or second < 0:
		return {}
	if player.bench_entry(first) != info.get("entry_b", {}):
		return {}
	if player.bench_entry(second) != info.get("entry_a", {}):
		return {}
	return info


func deploy_bench_piece(bench_index: int, cell: Vector2i) -> void:
	if _m._online:
		if is_instance_valid(_m._online_turn_flow):
			if _m._online_turn_flow.request_deploy_piece(bench_index, cell):
				_m._show_toast("部 署 成 功")
		_m._sync_all()
		if _m._current_match_state() != null and _m._current_match_state().is_pending_merge():
			_m._show_toast("合 成 · 请 选 择 落 点")
		return
	if not is_instance_valid(_m._local_turn_flow):
		return
	var result: Dictionary = _m._local_turn_flow.deploy_from_bench(bench_index, cell)
	if not result.ok:
		_m._show_toast(_m._error_text(str(result.get("error_code", ""))))
	else:
		var merge_text := merge_result_text(result)
		var base := merge_text if merge_text != "" else "上 阵 · 本 回 合 待 机"
		_m._show_toast(base + chest_grant_text(result))
	_m._sync_all()


func chest_grant_text(result: Dictionary) -> String:
	var chest = result.get("chest", {})
	if typeof(chest) != TYPE_DICTIONARY:
		return ""
	if str(chest.get("error_code", "")) == "ERR_BENCH_FULL":
		return " · 备 战 席 已 满 · 宝 箱 丢 失"
	if bool(chest.get("ok", false)):
		return " · 获 得 宝 箱"
	return ""


func merge_result_text(result: Dictionary) -> String:
	var merge = result.get("merge", {})
	if typeof(merge) != TYPE_DICTIONARY:
		return ""
	var merges: Array = merge.get("merges", [])
	if merges.is_empty():
		return ""
	var last = merges.back()
	if typeof(last) != TYPE_DICTIONARY:
		return ""
	var kind := str(last.get("kind", ""))
	if kind == "pending":
		return "合 成 · 请 选 择 落 点"
	if kind == "recycled":
		return "无 处 安 置 · 已 回 收 份 数"
	return "合 成 · %d 星" % int(last.get("to_star", 2))
