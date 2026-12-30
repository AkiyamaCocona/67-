extends SceneTree

## Headless check: 定海神针亡语 + 地面中立宝器 + 猴哥拾取。
## - 猴哥筋斗云落到地面定海神针格会拾取并继承保留的强化；
## - 持有者阵亡后在阵亡格留下高耸的中立定海神针立绘；
## - 下一次猴哥走上该格拾取并装备、继承保留强化（最多 3 个，去重）；
## - 地面宝器格占据棋盘（非单位、不可被普通棋子选中/攻击）。
## 用法：godot --headless --path . -s tests/integration/main_dinghai_deathrattle_check.gd

const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const MovementRulesScript = preload("res://core/rules/movement_rules.gd")
const UiLayers := preload("res://scripts/ui/ui_layers.gd")
const TREASURE_ID := "dinghai_shenzhen"
const KEPT_A := "monkey_enhance_yinshen"
const KEPT_B := "monkey_enhance_huoyan"


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var host := Control.new()
	host.size = Vector2(1600, 1000)
	root.add_child(host)

	var main = load("res://scripts/main.gd").new()
	main.size = Vector2(1600, 1000)
	host.add_child(main)
	await process_frame
	await process_frame
	if not is_instance_valid(main._local_turn_flow):
		_fail("main did not build local turn flow")
		return

	var flow = main._local_turn_flow
	var board = main._board
	var state = flow.director.state
	var config = main.get_node_or_null("/root/ConfigDB")
	if state == null or config == null:
		_fail("missing match state / config")
		return

	# 1) 手动放一把地面定海神针（保留 2 个强化），猴哥筋斗云落到该格拾取。
	var cell := Vector2i(5, 6)
	if not state.board.place_ground_treasure(TREASURE_ID, cell, [KEPT_A, KEPT_B]):
		_fail("failed to place ground treasure")
		return
	var monkey = _add_monkey(state, config, "player_cloud_pick", Vector2i(5, 0), "player")
	main._sync_all()
	if board.ground_treasure_view(cell) == null:
		_fail("ground treasure should have a board view")
		return

	# 1b) 地面宝器悬停介绍栏：悬停宝器格显示名称/类别/描述/保留强化/拾取说明，
	#     纯被动层；180° 翻转按显示格位置贴合且不旋转；离开收起；reset 清场隐藏；
	#     被拾取后随同步收起。
	if not is_instance_valid(main._ground_treasure_info_tip):
		_fail("main did not build ground treasure info tip")
		return
	var tip = main._ground_treasure_info_tip
	var tile = board._tiles[cell.y * 8 + cell.x]
	tile.mouse_entered.emit()
	await process_frame
	if not tip.is_showing():
		_fail("hovering a ground treasure cell should show the info tip")
		return
	var tip_info: Dictionary = tip.current_info()
	if str(tip_info.get("title", "")) != "定海神针":
		_fail("ground treasure tip title should be 定海神针, got '%s'" % str(tip_info.get("title", "")))
		return
	if str(tip_info.get("kind", "")) != "中立地面宝器":
		_fail("ground treasure tip kind should be 中立地面宝器, got '%s'" % str(tip_info.get("kind", "")))
		return
	if not str(tip_info.get("desc", "")).contains("攻击范围+1"):
		_fail("ground treasure tip desc should carry treasure description")
		return
	var enh_text := str(tip_info.get("enhancements_text", ""))
	if not enh_text.contains("隐身法") or not enh_text.contains("火眼金睛"):
		_fail("ground treasure tip should list retained enhancements: '%s'" % enh_text)
		return
	if not str(tip_info.get("note", "")).contains("拾取"):
		_fail("ground treasure tip should explain pickup")
		return
	if tip.z_index != UiLayers.HOVER_HINT or tip.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		_fail("ground treasure tip must be passive HOVER_HINT layer that never blocks input")
		return
	tile.mouse_exited.emit()
	await create_timer(0.14).timeout
	if tip.is_showing():
		_fail("ground treasure tip should hide after leaving (~80ms delay)")
		return
	# 180° 视角翻转：按显示格矩形取锚点，文字不旋转。
	board.set_board_flip(true)
	await process_frame
	tile.mouse_entered.emit()
	await process_frame
	if not tip.is_showing():
		_fail("ground treasure tip should still show when board is flipped")
		return
	var flip_anchor: Rect2 = board.cell_global_rect(cell)
	var flip_layout: Dictionary = tip.current_layout()
	var flip_rect: Rect2 = flip_layout["rect"]
	if flip_rect.intersects(flip_anchor) or flip_rect.position.x < 0.0 \
		or flip_rect.position.y < 0.0 or flip_rect.end.x > main.size.x \
		or flip_rect.end.y > main.size.y:
		_fail("flipped ground treasure tip should sit beside the flipped cell inside screen: %s vs %s"
			% [str(flip_rect), str(flip_anchor)])
		return
	if tip.rotation != 0.0 or tip.scale != Vector2.ONE:
		_fail("ground treasure tip text must never rotate or flip")
		return
	# 重赛/返回/清场（combat_visuals.reset）立即收起。
	main._combat_visuals.reset()
	if tip.is_showing():
		_fail("ground treasure tip should hide on combat reset")
		return
	board.set_board_flip(false)
	tile.mouse_exited.emit()
	await process_frame
	# 悬停中宝器被拾取：同步时条目消失 → 自动收起。
	tile.mouse_entered.emit()
	await process_frame
	if not tip.is_showing():
		_fail("ground treasure tip should re-show before pickup")
		return
	var cloud_result: Dictionary = flow.use_cloud(monkey.battle_unit_id, cell)
	if not bool(cloud_result.get("ok", false)):
		_fail("cloud onto ground treasure failed: %s" % str(cloud_result.get("error_code", "")))
		return
	if monkey.pos != cell or monkey.treasure_id != TREASURE_ID:
		_fail("cloud monkey should pick up and equip dinghai")
		return
	if not monkey.has_enhancement(KEPT_A) or not monkey.has_enhancement(KEPT_B):
		_fail("cloud pickup should inherit retained enhancements")
		return
	if not bool(cloud_result.get("treasure_picked_up", false)):
		_fail("cloud result should flag treasure_picked_up")
		return
	var event: Dictionary = state.cloud_events[0]
	if not bool(event.get("treasure_picked_up", false)):
		_fail("cloud event should flag treasure_picked_up")
		return
	main._sync_all()
	if board.ground_treasure_view(cell) != null:
		_fail("ground treasure view should disappear after cloud pickup")
		return
	if tip.is_showing():
		_fail("ground treasure tip should hide once the treasure is picked up")
		return
	tile.mouse_exited.emit()
	await process_frame

	# 2) 持有者阵亡：在阵亡格留下地面宝器 + 最多 3 个保留强化 + 高耸立绘。
	monkey.add_enhancement("monkey_enhance_qishier")
	monkey.add_enhancement("monkey_enhance_santou")
	var attacker = _add_piece(state, config, "enemy_attacker_drop", "ink_blade", Vector2i(4, 6), "enemy")
	attacker.atk = 99
	attacker.entered_board_this_turn = false
	attacker.summoned_this_turn = false
	attacker.has_acted_this_turn = false
	state.active_side = "enemy"
	main._sync_all()
	var attack: Dictionary = flow.director.attack_unit(attacker.battle_unit_id, monkey.battle_unit_id)
	if not bool(attack.get("ok", false)):
		_fail("attack should kill monkey: %s" % str(attack.get("error_code", "")))
		return
	if state.find_unit(monkey.battle_unit_id) != null:
		_fail("dead monkey should be removed")
		return
	var ground: Dictionary = state.board.ground_treasure_at(cell)
	if str(ground.get("treasure_id", "")) != TREASURE_ID:
		_fail("dinghai should drop on death cell")
		return
	var kept: Array = ground.get("enhancements", [])
	if kept.size() != 3:
		_fail("deathrattle should retain 3 enhancements, got %d" % kept.size())
		return
	for value in kept:
		if not monkey.enhancements.has(str(value)):
			_fail("retained %s was not owned by dead monkey" % str(value))
			return
	if not state.board.is_occupied(cell) or state.board.unit_at(cell) != "":
		_fail("ground treasure should occupy cell without being a unit")
		return
	var view = board.ground_treasure_view(cell)
	if view == null:
		_fail("deathrattle should show ground treasure frame view")
		return
	# 令牌立绘只占一格，不超出格子矩形。
	var cell_rect: Rect2 = board.cell_global_rect(cell)
	var view_rect: Rect2 = view.get_global_rect()
	if view_rect.position.x < cell_rect.position.x - 0.5 \
		or view_rect.position.y < cell_rect.position.y - 0.5 \
		or view_rect.end.x > cell_rect.end.x + 0.5 \
		or view_rect.end.y > cell_rect.end.y + 0.5:
		_fail("ground treasure view must stay inside one cell: %s vs %s"
			% [str(view_rect), str(cell_rect)])
		return
	var plaque: Rect2 = view.plaque_rect_local()
	if plaque.position.x < 0.0 or plaque.position.y < 0.0 \
		or plaque.end.x > view.size.x + 0.01 or plaque.end.y > view.size.y + 0.01:
		_fail("ground treasure plaque should fit inside its view")
		return
	if view.uses_texture():
		# 外部图片：cover 铺满牌面、居中，圆角裁切后仍收在牌面/一格内。
		var image: Rect2 = view.cover_image_rect(view.ground_texture().get_size(), plaque)
		if not image.grow(0.001).encloses(plaque):
			_fail("ground treasure image should cover the plaque")
			return
		var clip_mod = load("res://scripts/art/piece_art_clip.gd")
		var clipped: Dictionary = clip_mod.clip_texture_rect(image, plaque, 6.0)
		var points: PackedVector2Array = clipped["points"]
		if points.is_empty():
			_fail("ground treasure image should draw inside the plaque")
			return
		for p in points:
			if not plaque.grow(0.5).has_point(p):
				_fail("ground treasure image must stay inside the plaque")
				return
	else:
		# 高耸感来自透视：顶端比底部更宽，但整体仍在令牌框内。
		if view.staff_tip_half_width() <= view.staff_base_half_width():
			_fail("ground treasure tip should be wider than base for height perspective")
			return
		# 广角俯拍：宝盖略越出白框（左缘压过牌面），但仍收在视图/一格内。
		var tip_center: Vector2 = view.staff_tip_local()
		var tip_x0: float = tip_center.x - float(view.staff_tip_half_width())
		var tip_x1: float = tip_center.x + float(view.staff_tip_half_width())
		if tip_x0 >= plaque.position.x:
			_fail("ground treasure cap should overhang the white plaque border")
			return
		if tip_x0 < 0.0 or tip_x1 > view.size.x:
			_fail("ground treasure cap overhang must stay inside its view")
			return
	await create_timer(0.9).timeout
	if board.ground_treasure_view(cell) == null:
		_fail("ground treasure view should persist after attack visual")
		return
	# 死亡表现结束后再次悬停：保留强化与本局实际保留列表一致（3 个）。
	var wait_frames := 0
	while board.is_locked() and wait_frames < 180:
		await process_frame
		wait_frames += 1
	tile.mouse_entered.emit()
	await process_frame
	if not tip.is_showing():
		_fail("ground treasure tip should show after deathrattle drop")
		return
	var dead_info: Dictionary = tip.current_info()
	var dead_names: Array = dead_info.get("enhancements", [])
	if dead_names.size() != 3:
		_fail("dropped treasure tip should list 3 retained enhancements, got %d" % dead_names.size())
		return
	var dead_text := str(dead_info.get("enhancements_text", ""))
	for value in kept:
		var config_ability: Dictionary = config.get_ability(str(value))
		var expected_name: String = str(config_ability.get("name_key", ""))
		var localized_name := str(TranslationServer.translate(expected_name)) \
			if expected_name != "" else str(value)
		if not dead_text.contains(localized_name):
			_fail("dropped treasure tip missing retained '%s' in '%s'"
				% [localized_name, dead_text])
			return
	tile.mouse_exited.emit()
	await create_timer(0.14).timeout
	if tip.is_showing():
		_fail("dropped treasure tip should hide after leaving")
		return

	# 3) 非猴哥不能进入宝器格。
	var plain = _add_piece(state, config, "player_plain_blocked", "ink_blade", Vector2i(5, 5), "player")
	if MovementRulesScript.reachable_cells(state.board, plain).has(cell):
		_fail("non-monkey should not reach ground treasure cell")
		return

	# 4) 下一个猴哥走上该格：拾取并装备、继承保留强化、地面宝器消失。
	#    走真实左键移动路径（board.unit_pressed → board.move_target_pressed → local_move_wiring），
	#    不额外调 main._sync_all()；悬停介绍栏在拾取后应自动收起（回归：曾永久停留）。
	var picker = _add_monkey(state, config, "player_picker", Vector2i(5, 7), "player")
	picker.add_enhancement(str(kept[0]))
	var before_count: int = picker.enhancements.size()
	state.active_side = "player"
	main._sync_all()
	board.unit_pressed.emit(picker.battle_unit_id)
	tile.mouse_entered.emit()
	await process_frame
	if not tip.is_showing():
		_fail("hovering ground treasure during move selection should show the info tip")
		return
	board.move_target_pressed.emit(cell)
	if picker.pos != cell or picker.treasure_id != TREASURE_ID:
		_fail("picker should equip dinghai")
		return
	if board.ground_treasure_view(cell) != null:
		_fail("ground treasure view should disappear after move pickup (no extra sync)")
		return
	if tip.is_showing():
		_fail("ground treasure tip should hide once picked up during hover (local move)")
		return
	if picker.enhancements.size() != before_count + 2:
		_fail("picker should gain 2 missing retained skills (duplicate skipped), got %d"
			% (picker.enhancements.size() - before_count))
		return
	for value in kept:
		if not picker.has_enhancement(str(value)):
			_fail("picker should own retained %s" % str(value))
			return
	main._sync_all()
	if board.ground_treasure_view(cell) != null:
		_fail("ground treasure view should disappear after move pickup")
		return
	if state.board.unit_at(cell) != picker.battle_unit_id:
		_fail("picker should occupy the cell after pickup")
		return

	print("main dinghai deathrattle check: OK")
	quit(0)


func _add_monkey(state, config, unit_id: String, cell: Vector2i, side: String):
	var player = state.get_player(side)
	var unit = BattleUnitScript.new()
	unit.setup_from_data(
		unit_id, "monkey_king", config.get_piece("monkey_king"), side, cell, 1
	)
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.has_acted_this_turn = false
	if not state.board.place(unit_id, cell):
		_fail("failed to place monkey at %s" % str(cell))
		return unit
	player.add_unit(unit)
	return unit


func _add_piece(state, config, unit_id: String, piece_id: String, cell: Vector2i, side: String):
	var player = state.get_player(side)
	var unit = BattleUnitScript.new()
	unit.setup_from_data(
		unit_id, piece_id, config.get_piece(piece_id), side, cell, 1
	)
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.has_acted_this_turn = false
	if not state.board.place(unit_id, cell):
		_fail("failed to place piece at %s" % str(cell))
		return unit
	player.add_unit(unit)
	return unit


func _fail(message: String) -> void:
	printerr("main dinghai deathrattle check FAIL: " + message)
	quit(1)
