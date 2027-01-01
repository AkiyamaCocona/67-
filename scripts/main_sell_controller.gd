extends RefCounted

## 出售铲子：拖动 → 棋子所在格/备战格松手；目标判定、爆闪与提示。
## 由 main.gd 持有；铲子/棋盘/备战席节点与对局状态都借用它，规则由核心结算。

const SellRulesScript := preload("res://core/rules/sell_rules.gd")

var _m = null


## main 是 main.gd 实例。
func setup(main) -> void:
	_m = main


func on_drag_started() -> void:
	if not _m._can_sell_now():
		if is_instance_valid(_m._sell_shovel):
			_m._sell_shovel.cancel()
		return
	if is_instance_valid(_m._drag_layer) and _m._drag_layer.dragging:
		if is_instance_valid(_m._sell_shovel):
			_m._sell_shovel.cancel()
		return
	_m._hide_piece_info()
	_m._hide_ground_treasure_info(true)
	_m._cancel_attack_gesture()
	_m._clear_board_selection()
	if is_instance_valid(_m._sell_shovel):
		_m._sell_shovel.set_sellable_targets(collect_sellable_targets())
		_m._sell_shovel.set_target({})


func on_drag_moved(position: Vector2) -> void:
	if is_instance_valid(_m._sell_shovel):
		_m._sell_shovel.set_target(sell_target_at(position))


func on_dropped(position: Vector2) -> void:
	if not is_instance_valid(_m._sell_shovel):
		return
	var target := sell_target_at(position)
	_m._sell_shovel.set_target({})
	# 铲子视图的 _input 吞掉了左键 release，补清零左键旗标。
	if _m._input_router != null:
		_m._input_router.on_drag_released()
	if target.is_empty():
		return
	if not bool(target.get("valid", false)):
		var hint := str(target.get("hint", ""))
		if hint != "":
			_m._show_toast(hint)
		return
	var kind := str(target.get("kind", ""))
	if kind == "board":
		sell_board_unit(str(target.get("unit_id", "")))
	elif kind == "bench":
		sell_bench_piece(int(target.get("index", -1)))


func on_drag_cancelled() -> void:
	if is_instance_valid(_m._sell_shovel):
		_m._sell_shovel.set_target({})


## 拖动时所有可出售棋子周围的淡朱砂环；只做显示。
func collect_sellable_targets() -> Array:
	var targets: Array = []
	var state = _m._current_match_state()
	if state == null or not is_instance_valid(_m._board):
		return targets
	var side = _m._display_side()
	var player = state.get_player(side)
	if player == null:
		return targets

	for unit in player.board_units():
		if unit == null or bool(unit.is_hero) or not unit.is_alive():
			continue
		var center: Vector2 = _m._board.unit_global_center(unit.battle_unit_id)
		var radius: float = _m._board.unit_edge_radius(unit.battle_unit_id)
		if radius <= 0.0:
			radius = _m._piece_token_size() * 0.36
		targets.append({
			"kind": "board",
			"unit_id": str(unit.battle_unit_id),
			"center": center,
			"radius": radius,
		})

	player.ensure_bench()
	for i in player.bench.size():
		if player.bench_piece(i) == "":
			continue
		targets.append({
			"kind": "bench",
			"index": i,
			"center": bench_slot_center(i),
			"radius": bench_piece_radius(i),
		})
	return targets


func bench_slot_center(index: int) -> Vector2:
	if is_instance_valid(_m._bench):
		return _m._bench.slot_global_center(index)
	return Vector2.ZERO


func bench_piece_radius(index: int) -> float:
	if is_instance_valid(_m._bench):
		var view = _m._bench.piece_view_at(index)
		if is_instance_valid(view):
			var scale_x: float = view.get_global_transform().get_scale().x
			return maxf(6.0, minf(view.size.x, view.size.y) * 0.36 * scale_x)
	return maxf(6.0, _m._piece_token_size() * 0.36)


## 鼠标位置 → 出售目标。棋盘优先，其次备战席。
func sell_target_at(position: Vector2) -> Dictionary:
	if not _m._can_sell_now():
		return {}
	var state = _m._current_match_state()
	if state == null or not is_instance_valid(_m._board):
		return {}
	var side = _m._display_side()
	var player = state.get_player(side)
	if player == null:
		return {}
	var board_target := sell_board_target_at(position, state, side)
	if not board_target.is_empty():
		return board_target
	return sell_bench_target_at(position, player)


func sell_board_target_at(position: Vector2, state, side: String) -> Dictionary:
	var cell: Vector2i = _m._board.cell_at_global(position)
	if cell == Vector2i(-1, -1):
		return {}
	var cell_center: Vector2 = _m._board.cell_global_center(cell)
	var cell_radius: float = _m._piece_token_size() * 0.42
	var unit_id := str(state.board.unit_at(cell))
	if unit_id == "":
		return make_sell_target("board", false, "此 处 无 棋 子", cell_center, cell_radius, "", cell)
	var unit = state.find_unit(unit_id)
	if unit == null:
		return make_sell_target("board", false, "此 处 无 棋 子", cell_center, cell_radius, "", cell)
	var unit_center: Vector2 = _m._board.unit_global_center(unit_id)
	var unit_radius: float = _m._board.unit_edge_radius(unit_id)
	if unit_radius <= 0.0:
		unit_radius = cell_radius
	if str(unit.side) != side:
		return make_sell_target(
			"board", false, "不 能 出 售 对 方 棋 子", unit_center, unit_radius, unit_id, cell
		)
	if bool(unit.is_hero):
		return make_sell_target(
			"board", false, "英 雄 不 可 出 售", unit_center, unit_radius, unit_id, cell
		)
	if not unit.is_alive():
		return make_sell_target(
			"board", false, "此 处 无 棋 子", unit_center, unit_radius, unit_id, cell
		)
	return make_sell_target("board", true, "松 开 出 售", unit_center, unit_radius, unit_id, cell)


func sell_bench_target_at(position: Vector2, player) -> Dictionary:
	if not is_instance_valid(_m._bench):
		return {}
	var slot: int = _m._bench.slot_at_global(position)
	if slot < 0:
		return {}
	var center := bench_slot_center(slot)
	var radius := bench_piece_radius(slot)
	if player.bench_is_chest(slot):
		return make_sell_target("bench", false, "宝 箱 不 可 出 售", center, radius, "", Vector2i(-1, -1), slot)
	if player.bench_piece(slot) == "":
		return make_sell_target("bench", false, "此 处 无 棋 子", center, radius, "", Vector2i(-1, -1), slot)
	return make_sell_target("bench", true, "松 开 出 售", center, radius, "", Vector2i(-1, -1), slot)


func make_sell_target(
	kind: String,
	valid: bool,
	hint: String,
	center: Vector2,
	radius: float,
	unit_id := "",
	cell := Vector2i(-1, -1),
	index := -1
) -> Dictionary:
	var target := {
		"kind": kind,
		"valid": valid,
		"hint": hint,
		"center": center,
		"radius": radius,
	}
	if unit_id != "":
		target["unit_id"] = unit_id
	if cell != Vector2i(-1, -1):
		target["cell"] = cell
	if index >= 0:
		target["index"] = index
	return target


func sell_board_unit(unit_id: String) -> void:
	if unit_id == "":
		return
	var center := Vector2.ZERO
	var radius := 12.0
	var state = _m._current_match_state()
	if state != null and state.find_unit(unit_id) != null:
		if is_instance_valid(_m._board):
			center = _m._board.unit_global_center(unit_id)
			radius = _m._board.unit_edge_radius(unit_id)

	if _m._online:
		if not is_instance_valid(_m._online_turn_flow):
			return
		if not _m._online_turn_flow.request_sell_unit(unit_id):
			_m._show_toast("现 在 不 能 出 售")
			_m._sync_all()
			return
		var gold := online_sell_gold(unit_id)
		play_sell_fx(center, radius, gold)
		_m._show_toast(sell_success_text(gold))
		_m._sync_all()
		return

	if not is_instance_valid(_m._local_turn_flow):
		return
	var result: Dictionary = _m._local_turn_flow.sell_unit(unit_id)
	if not bool(result.get("ok", false)):
		_m._show_toast(error_text(str(result.get("error_code", ""))))
		_m._sync_all()
		return
	var gold := int(result.get("gold", 1))
	play_sell_fx(center, radius, gold)
	show_sell_result(gold, int(result.get("returned", 0)))
	_m._sync_all()


func sell_bench_piece(bench_index: int) -> void:
	if bench_index < 0:
		return
	var center := bench_slot_center(bench_index)
	var radius := bench_piece_radius(bench_index)

	if _m._online:
		if not is_instance_valid(_m._online_turn_flow):
			return
		if not _m._online_turn_flow.request_sell_bench(bench_index):
			_m._show_toast("现 在 不 能 出 售")
			_m._sync_all()
			return
		play_sell_fx(center, radius, 1)
		_m._show_toast("出 售 成 功 · +1 金")
		_m._sync_all()
		return

	if not is_instance_valid(_m._local_turn_flow):
		return
	var result: Dictionary = _m._local_turn_flow.sell_bench(bench_index)
	if not bool(result.get("ok", false)):
		_m._show_toast(error_text(str(result.get("error_code", ""))))
		_m._sync_all()
		return
	var gold := int(result.get("gold", 1))
	play_sell_fx(center, radius, gold)
	show_sell_result(gold, int(result.get("returned", 0)))
	_m._sync_all()


## 出售金币数：本地出售以核心结果为准；联机房主权威，客机只读公开字段识别 0 金分身。
func online_sell_gold(unit_id: String) -> int:
	var state = _m._current_match_state()
	if state != null:
		var unit = state.find_unit(unit_id)
		if unit != null and str(unit.get("shenwai_caster_id", "")) != "":
			return 0
	return 1


## 售出提示文案：0 金不写「+0 金」（分身出售）。
func sell_success_text(gold: int) -> String:
	return "出 售 成 功" if gold <= 0 else "出 售 成 功 · +%d 金" % gold


func play_sell_fx(center: Vector2, radius: float, gold: int) -> void:
	if is_instance_valid(_m._sell_shovel):
		# 0 金分身只播朱砂爆闪，不飘「+0 金」数字。
		var text := "" if gold <= 0 else "+%d 金" % gold
		_m._sell_shovel.play_sell_burst(center, radius, text)


func show_sell_result(gold: int, returned: int) -> void:
	var text := sell_success_text(gold)
	if returned > 0:
		text += " · 返 还 %d 份" % returned
	_m._show_toast(text)


func error_text(code: String) -> String:
	match code:
		SellRulesScript.ERR_HERO_RESTRICTED:
			return "英 雄 不 可 出 售"
		SellRulesScript.ERR_PENDING_MERGE:
			return "请 先 放 置 合 成 棋 子"
		SellRulesScript.ERR_PENDING_CHEST:
			return "请 先 选 择 宝 箱 奖 励"
		SellRulesScript.ERR_PHASE, SellRulesScript.ERR_NOT_YOUR_TURN:
			return "现 在 不 是 你 的 回 合"
		SellRulesScript.ERR_NO_UNIT, SellRulesScript.ERR_BENCH_EMPTY:
			return "此 处 无 棋 子"
		SellRulesScript.ERR_NOT_SELLABLE:
			return "该 棋 子 不 可 出 售"
		_:
			return "此 处 不 能 出 售"
