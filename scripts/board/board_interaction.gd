extends RefCounted

## 棋盘交互：目标高亮、逻辑格 ↔ 屏幕坐标、瓷砖点击/悬停、移动选择与涟漪。
## 由 board.gd 持有；只操作显示状态并发信号，不改规则状态。

const RIPPLE_SCRIPT := preload("res://scripts/ink_ripple.gd")

var _b = null


## board 是 board.gd 实例；瓷砖、选择状态与信号都借用它。
func setup(board) -> void:
	_b = board


## 显示一组可移动目标格（逻辑坐标）；绿色覆盖只做显示。
func set_move_targets(cells: Array) -> void:
	clear_move_targets()
	if _b._locked:
		return
	if _b._selected_index >= 0 and _b._selected_index < _b._tiles.size():
		_b._tiles[_b._selected_index].set_selected(false)
		_b._selected_index = -1
	for cell in cells:
		var pos := Vector2i(cell)
		var index: int = _b._cell_index(pos)
		if index < 0 or index >= _b._tiles.size():
			continue
		_b._move_targets[pos] = true
		_b._tiles[index].set_move_highlight(true)


func clear_move_targets() -> void:
	for cell in _b._move_targets:
		var index: int = _b._cell_index(cell)
		if index >= 0 and index < _b._tiles.size():
			_b._tiles[index].set_move_highlight(false)
	_b._move_targets.clear()


func has_move_targets() -> bool:
	return not _b._move_targets.is_empty()


## 拖拽放置高亮：金色描边标出可落子的友方空格。
func set_place_targets(cells: Array) -> void:
	clear_place_targets()
	if _b._locked:
		return
	for cell in cells:
		var index: int = _b._cell_index(Vector2i(cell))
		if index < 0 or index >= _b._tiles.size():
			continue
		var key := Vector2i(cell)
		_b._place_targets[key] = true
		_b._tiles[index].set_place_highlight(true)


func clear_place_targets() -> void:
	for cell in _b._place_targets:
		var index: int = _b._cell_index(cell)
		if index >= 0 and index < _b._tiles.size():
			_b._tiles[index].set_place_highlight(false)
	_b._place_targets.clear()


## 攻击瞄准范围：淡红底色标出攻击者射程内的棋盘格；其它高亮互不清除，
## 由调用方在进入/退出瞄准时统一管理。
func set_attack_range_cells(cells: Array) -> void:
	clear_attack_range_cells()
	if _b._locked:
		return
	for cell in cells:
		var pos := Vector2i(cell)
		var index: int = _b._cell_index(pos)
		if index < 0 or index >= _b._tiles.size():
			continue
		_b._attack_range_cells[pos] = true
		_b._tiles[index].set_attack_range_highlight(true)


func clear_attack_range_cells() -> void:
	for cell in _b._attack_range_cells:
		var index: int = _b._cell_index(cell)
		if index >= 0 and index < _b._tiles.size():
			_b._tiles[index].set_attack_range_highlight(false)
	_b._attack_range_cells.clear()


func has_attack_range_cells() -> bool:
	return not _b._attack_range_cells.is_empty()


## 技能瞄准高亮：红色准星框标出合法目标格。
## show_tile=false 时只记录目标（供规则/手势查询），不点亮瓷砖上的红色面板；
## 选目标聚焦层会改用格子外侧的框显示，避免棋子边缘被底色染色。
func set_skill_targets(cells: Array, show_tile := true) -> void:
	clear_skill_targets()
	if _b._locked:
		return
	for cell in cells:
		var pos := Vector2i(cell)
		var index: int = _b._cell_index(pos)
		if index < 0 or index >= _b._tiles.size():
			continue
		_b._skill_targets[pos] = true
		if show_tile:
			_b._tiles[index].set_skill_highlight(true)


func clear_skill_targets() -> void:
	for cell in _b._skill_targets:
		var index: int = _b._cell_index(cell)
		if index >= 0 and index < _b._tiles.size():
			_b._tiles[index].set_skill_highlight(false)
	_b._skill_targets.clear()


func has_skill_targets() -> bool:
	return not _b._skill_targets.is_empty()


## 嘲讽拦截提示：短暂闪烁射程内生效中的嘲讽棋子格。
func flash_taunt_cells(cells: Array) -> void:
	if _b._locked:
		return
	for cell in cells:
		var index: int = _b._cell_index(Vector2i(cell))
		if index < 0 or index >= _b._tiles.size():
			continue
		_b._tiles[index].flash_taunt()


## 全局坐标 → 棋盘逻辑格；不在任何格子上返回 (-1, -1)。
## 走 tile.position 而不是自己反算，翻转视角时也正确。
func cell_at_global(global_pos: Vector2) -> Vector2i:
	var local: Vector2 = _b.get_global_transform().affine_inverse() * global_pos
	for tile in _b._tiles:
		if Rect2(tile.position, tile.size).has_point(local):
			return tile.grid_position
	return Vector2i(-1, -1)


## 逻辑格 → 该格瓷砖的全局矩形（拖拽目标框/调试用）。
func cell_global_rect(cell: Vector2i) -> Rect2:
	var index: int = _b._cell_index(cell)
	if index < 0 or index >= _b._tiles.size():
		return Rect2()
	var tile = _b._tiles[index]
	var origin: Vector2 = _b.get_global_transform() * tile.position
	return Rect2(origin, tile.size * _b.get_global_transform().get_scale())


## 格子中心的全局坐标（箭头准星、攻击方向共用）。
func cell_global_center(cell: Vector2i) -> Vector2:
	var index: int = _b._cell_index(cell)
	if index < 0 or index >= _b._tiles.size():
		return Vector2.ZERO
	var tile = _b._tiles[index]
	return _b.get_global_transform() * (tile.position + tile.size * 0.5)


## 左键按下：只转发给攻击手势计时，不改变移动选择。
func on_piece_press_started(unit_id: String) -> void:
	if _b._locked:
		return
	_b.unit_press_started.emit(unit_id)


## 瓷砖按下（法天象地非中心格）：按 footprint 命中整体单位，转发长按攻击计时；
## 中心格由 mouse_filter=STOP 的棋子视图先消费，不会重复到这里。
func on_tile_press_started(index: int) -> void:
	if _b._locked or not _b._move_targets.is_empty():
		return
	var unit_id := unit_id_at_cell(_b._tiles[index].grid_position)
	if unit_id != "":
		_b.unit_press_started.emit(unit_id)


## 左键松开：短按才选中棋子并显示绿色移动格。
func on_unit_view_pressed(unit_id: String) -> void:
	if _b._locked:
		return
	if not _b._move_targets.is_empty():
		_b.selection_cancelled.emit()
		return
	_b.maybe_notify_fatian_blocked(unit_id, _b._units.unit_cell(unit_id))
	_b.unit_pressed.emit(unit_id)


## 指针停在有棋子的格子上（棋子本体不接收事件时由瓷砖转发）；
## 无单位的墙格转为墙悬停事件、无墙时地面宝器格转为宝器悬停事件
## （驱动墙/地面宝器介绍栏；纯被动，不拦点击）。
func on_tile_hovered(cell: Vector2i) -> void:
	var unit_id := unit_id_at_cell(cell)
	if unit_id != "":
		_b.unit_hovered.emit(unit_id)
		return
	var wall_id: String = _b.wall_id_for_cell(cell)
	if wall_id != "":
		_b.wall_hovered.emit(wall_id, cell)
		return
	if not _b.ground_treasure_at(cell).is_empty():
		_b.ground_treasure_hovered.emit(cell)


func on_tile_unhovered(cell: Vector2i) -> void:
	# 单位/墙优先；宝器可能已在悬停期间被拾取（条目已消失、格子转而被单位或墙占据），
	# 仍无条件转发结束事件（接线按来源格校验，未悬停过该格时安全忽略）。
	var unit_id := unit_id_at_cell(cell)
	if unit_id != "":
		_b.unit_hover_ended.emit(unit_id)
	else:
		var wall_id: String = _b.wall_id_for_cell(cell)
		if wall_id != "":
			_b.wall_hover_ended.emit(wall_id, cell)
	_b.ground_treasure_hover_ended.emit(cell)


## 该格单位 id：优先 state.board.unit_at（footprint，0040），回退视图单格表。
func unit_id_at_cell(cell: Vector2i) -> String:
	var unit = _b.unit_for_cell(cell)
	if unit != null:
		return str(unit.battle_unit_id)
	for unit_id in _b._units.unit_cells:
		if _b._units.unit_cells[unit_id] == cell:
			return str(unit_id)
	return ""


## 移动选择中，点击棋盘以外的空白区域也取消选择。
## 棋盘格/棋子/按钮会先消费点击，因此这里只处理未被消费的左键按下。
func on_unhandled_input(event: InputEvent) -> void:
	if _b._locked or _b._move_targets.is_empty():
		return
	if not (event is InputEventMouseButton) or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if not event.pressed:
		return
	_b.selection_cancelled.emit()
	_b.get_viewport().set_input_as_handled()


## 左键按下：只转发给攻击手势计时，不立即显示移动格。
func on_hero_press_started(side: String) -> void:
	if _b._locked:
		return
	_b.unit_press_started.emit("%s_hero" % side)


## 左键松开：短按才选中英雄并显示绿色移动格。
func on_hero_pressed(side: String) -> void:
	if _b._locked:
		return
	# 移动选择中再松开棋子本身（或另一枚棋子）视为取消。
	if not _b._move_targets.is_empty():
		_b.selection_cancelled.emit()
		return
	_b.unit_pressed.emit("%s_hero" % side)


func on_tile_clicked(index: int) -> void:
	if _b._locked:
		return

	# 移动选择中：绿色格执行移动，其他格取消选择；不进入普通格子选中。
	if not _b._move_targets.is_empty():
		var cell = Vector2i(index % _b._orientation.cols, index / _b._orientation.cols)
		if _b._move_targets.has(cell):
			_b.move_target_pressed.emit(cell)
		else:
			_b.selection_cancelled.emit()
		return

	# 九宫任一格命中整体单位（0040）：走长按/短按既有流程，当回合已行动则弹 toast。
	var cell: Vector2i = _b._tiles[index].grid_position
	var unit_id := unit_id_at_cell(cell)
	if unit_id != "":
		_b.maybe_notify_fatian_blocked(unit_id, cell)
		_b.unit_pressed.emit(unit_id)
		return

	# Clicking the already-selected tile toggles it off; clicking another tile
	# moves the selection across.  Pieces are display-only for now.
	if _b._selected_index == index:
		_b._tiles[index].set_selected(false)
		_b._selected_index = -1
		_b.tile_selected.emit(-1)
		return

	if _b._selected_index >= 0 and _b._selected_index < _b._tiles.size():
		_b._tiles[_b._selected_index].set_selected(false)

	_b._selected_index = index
	_b._tiles[index].set_selected(true)
	spawn_ripple(index)
	_b.tile_selected.emit(index)


func spawn_ripple(index: int) -> void:
	var tile = _b._tiles[index]
	var tile_size: float = tile.size.x
	var diameter := tile_size * 2.7
	var ripple = RIPPLE_SCRIPT.new()
	ripple.size = Vector2(diameter, diameter)
	ripple.position = tile.position + tile.size * 0.5 - ripple.size * 0.5
	_b._fx_layer.add_child(ripple)
	ripple.play(tile_size * 1.15, 0.70)


func selected_index() -> int:
	return _b._selected_index
