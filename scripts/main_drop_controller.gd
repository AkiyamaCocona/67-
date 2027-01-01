extends RefCounted

## 拖拽落点：移动中的提示、松手后的提交、取消与落点判定。
## 由 main.gd 持有；拖拽状态由 main_drag_controller.gd 维护，这里只读/改同一组字段。

var _m = null


## main 是 main.gd 实例。
func setup(main) -> void:
	_m = main


func on_drag_moved(position: Vector2) -> void:
	if not is_instance_valid(_m._drag_layer):
		return
	var target := drop_target_at(position)
	var valid := bool(target.get("valid", false))
	var hint := ""
	if valid:
		hint = "松 开 交 换" if bool(target.get("swap", false)) else "松 开 放 置"
	elif not target.is_empty():
		hint = str(target.get("hint", "此 处 不 可 放 置"))
	_m._drag_layer.set_valid(valid, hint)


func on_drag_dropped(position: Vector2) -> void:
	var source = _m._drag_source
	var slot = _m._drag_slot
	var dragged_piece_id = _m._drag_piece_id
	var dragged_star = _m._drag_star
	var target := drop_target_at(position)
	clear_drag_guides()
	_m._drag_wiring.restore_bench_dim(source, slot)
	reset_drag_state()
	# 拖拽层的 _input 吞掉了左键 release，补清零左键旗标，避免纯悬停门禁长期锁死。
	if _m._input_router != null:
		_m._input_router.on_drag_released()
	if target.is_empty() or not bool(target.get("valid", false)):
		var hint := str(target.get("hint", "")) if not target.is_empty() else ""
		if hint != "":
			_m._show_toast(hint)
		return
	if source == "sandbox":
		_m._sandbox_wiring.spawn(dragged_piece_id, dragged_star, target["cell"])
	elif source == "shop":
		_m._shop_actions.buy_from_shop(slot, target)
	elif source == "bench" or source == "bench_chest":
		if str(target.get("kind", "")) == "bench":
			if bool(target.get("swap", false)):
				_m._bench_actions.swap_bench_occupants(slot, int(target.get("index", -1)))
			else:
				_m._bench_actions.move_bench_occupant(slot, int(target.get("index", -1)))
		else:
			_m._bench_actions.deploy_bench_piece(slot, target["cell"])


func on_drag_cancelled() -> void:
	var source = _m._drag_source
	var slot = _m._drag_slot
	clear_drag_guides()
	_m._drag_wiring.restore_bench_dim(source, slot)
	reset_drag_state()


func reset_drag_state() -> void:
	_m._drag_source = ""
	_m._drag_slot = -1
	_m._drag_piece_id = ""
	_m._drag_star = 1
	_m._drag_piece = {}


func clear_drag_guides() -> void:
	if is_instance_valid(_m._board):
		_m._board.clear_place_targets()
	if is_instance_valid(_m._bench):
		_m._bench.clear_drop_highlights()


## 鼠标位置 → 落点。棋盘优先；其次备战席。
func drop_target_at(position: Vector2) -> Dictionary:
	if not _m._can_place_now() or not is_instance_valid(_m._board):
		return {}
	var state = _m._current_match_state()
	var side = _m._display_side()
	var player = state.get_player(side)
	if player == null:
		return {}

	var cell: Vector2i = _m._board.cell_at_global(position)
	if _m._drag_source == "sandbox":
		if cell == Vector2i(-1, -1):
			return {}
		if state.board.is_occupied(cell):
			return {"kind": "board", "cell": cell, "valid": false, "hint": "此 处 已 有 棋 子"}
		return {"kind": "board", "cell": cell, "valid": true, "hint": "松 开 生 成"}
	if cell != Vector2i(-1, -1):
		var friendly: bool = state.is_friendly_cell(side, cell) \
			and not state.board.is_occupied(cell)
		var cap_full: bool = player.board_piece_count() >= player.board_piece_cap()
		var chest_drag = _m._drag_source == "bench_chest"
		var valid: bool = friendly and not cap_full and not chest_drag
		var hint := ""
		if chest_drag and friendly:
			hint = "宝 箱 不 可 部 署"
		elif friendly and cap_full:
			hint = "棋 盘 上 限 已 满"
		elif not friendly:
			hint = "此 处 不 可 放 置"
		return {"kind": "board", "cell": cell, "valid": valid, "hint": hint}

	if is_instance_valid(_m._bench):
		var slot: int = _m._bench.slot_at_global(position)
		if slot >= 0:
			var from_bench = _m._drag_source == "bench" or _m._drag_source == "bench_chest"
			var occupied: bool = not player.is_bench_empty(slot)
			var valid := false
			var swap := false
			if from_bench and slot != _m._drag_slot and not player.is_bench_locked(slot):
				valid = true
				swap = occupied
			elif _m._drag_source == "shop":
				valid = player.is_bench_free(slot)
			var hint := ""
			if player.is_bench_locked(slot):
				hint = "此 格 尚 未 解 锁"
			elif from_bench and slot == _m._drag_slot:
				hint = ""
			elif not valid:
				hint = "此 处 不 可 放 置"
			return {
				"kind": "bench",
				"index": slot,
				"valid": valid,
				"swap": swap,
				"hint": hint,
			}
	return {}
