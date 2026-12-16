extends SceneTree

## Headless check: 定海神针普攻砸击表现。
## - 持有定海神针的棋子普攻（含射程 +1 后被判定为 ranged 的距离 2 目标）播砸击特效；
## - 特效分地面层（低于棋子视图）与空中层；棋子腾空、命中帧才更新目标 HP；
## - 表现期间全锁；结束后棋子回到原格、特效清理、输入解锁；
## - 重赛/返回大厅 reset 会取消表现并恢复棋子位置。
## 用法：godot --headless --path . -s tests/integration/main_dinghai_attack_check.gd

const BattleUnitScript = preload("res://core/model/battle_unit.gd")

const MONKEY1_ID := "player_monkey_strike_check"
const TARGET1_ID := "enemy_target_strike_check"
const MONKEY2_ID := "player_monkey_strike_cancel"
const TARGET2_ID := "enemy_target_strike_cancel"
const MONKEY1_CELL := Vector2i(3, 5)
const TARGET1_CELL := Vector2i(3, 3)
const MONKEY2_CELL := Vector2i(1, 5)
const TARGET2_CELL := Vector2i(1, 3)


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

	if not is_instance_valid(main._local_turn_flow) or not is_instance_valid(main._board):
		_fail("main did not build local turn flow / board")
		return
	var flow = main._local_turn_flow
	var board = main._board
	var state = flow.director.state
	var config = main.get_node_or_null("/root/ConfigDB")
	if state == null or config == null:
		_fail("missing match state / config")
		return
	if str(state.active_side) != "player":
		_fail("player should start the turn")
		return
	if not is_instance_valid(board._ground_fx_layer):
		_fail("board should build ground fx layer")
		return
	if board._ground_fx_layer.z_index >= 880:
		_fail("ground fx layer should render below unit views (z < 880)")
		return
	if main._combat_visuals._attacker_attack_fx_id(MONKEY1_ID) != "":
		_fail("unknown unit should not resolve an attack fx")
		return

	var monkey1 = _add_unit(main, config, "player", MONKEY1_ID, "monkey_king", MONKEY1_CELL)
	var target1 = _add_unit(main, config, "enemy", TARGET1_ID, "ink_blade", TARGET1_CELL)
	var monkey2 = _add_unit(main, config, "player", MONKEY2_ID, "monkey_king", MONKEY2_CELL)
	var target2 = _add_unit(main, config, "enemy", TARGET2_ID, "ink_blade", TARGET2_CELL)
	if monkey1 == null or target1 == null or monkey2 == null or target2 == null:
		return
	monkey1.treasure_id = "dinghai_shenzhen"
	monkey2.treasure_id = "dinghai_shenzhen"
	main._sync_all()
	await process_frame
	await process_frame
	if main._combat_visuals._attacker_attack_fx_id(MONKEY1_ID) != "dinghai_strike":
		_fail("equipped attacker should resolve dinghai_strike fx")
		return

	var attacker_view = board.unit_view(MONKEY1_ID)
	var target_view = board.unit_view(TARGET1_ID)
	if not is_instance_valid(attacker_view) or not is_instance_valid(target_view):
		_fail("unit views should exist after sync")
		return
	var start_pos: Vector2 = attacker_view.position
	var initial_hp := int(target_view.get("hp"))
	if not main._combat_visuals.commit_unit_attack(MONKEY1_ID, TARGET1_ID):
		_fail("distance-2 treasure attack should commit")
		return
	if not main._combat_visuals.is_busy():
		_fail("attack presentation should lock the queue")
		return
	var fx = _find_named(board._fx_layer, "DinghaiStrikeFX")
	var ground = _find_named(board._ground_fx_layer, "DinghaiGroundFX")
	if fx == null or ground == null:
		_fail("dinghai strike should spawn air + ground fx nodes")
		return
	if not board.is_locked():
		_fail("board should be locked while the strike plays")
		return

	# 腾空阶段：棋子被抬起，目标 HP 尚未更新（命中在 0.32s 帧）。
	await _wait_until(func() -> bool: return float(fx._elapsed) >= 0.17, 2.0)
	if not is_instance_valid(fx) or not is_instance_valid(attacker_view):
		_fail("strike fx or attacker view vanished mid-air")
		return
	if attacker_view.position.y >= start_pos.y - 2.0:
		_fail("attacker should lift slightly while swinging, pos=%s start=%s"
			% [str(attacker_view.position), str(start_pos)])
		return
	if int(target_view.get("hp")) != initial_hp:
		_fail("target HP must stay unchanged before the hit frame")
		return
	if bool(fx._impact_fired):
		_fail("impact should not fire before HIT_TIME")
		return

	# 命中帧：目标 HP 徽记更新为权威值，特效仍在收势。
	var state_hp := int(state.find_unit(TARGET1_ID).hp)
	if state_hp >= initial_hp:
		_fail("authoritative target hp should already be reduced")
		return
	await _wait_until(func() -> bool: return int(target_view.get("hp")) == state_hp, 2.0)
	if int(target_view.get("hp")) != state_hp:
		_fail("target HP should update on the hit frame")
		return

	# 收势结束：输入解锁、棋子回到原格、特效清理。
	await _wait_until(func() -> bool: return not main._combat_visuals.is_busy(), 2.5)
	if main._combat_visuals.is_busy():
		_fail("combat queue should finish after the strike")
		return
	await process_frame
	if board.is_locked():
		_fail("board should unlock after the strike")
		return
	if _find_named(board._fx_layer, "DinghaiStrikeFX") != null \
		or _find_named(board._ground_fx_layer, "DinghaiGroundFX") != null:
		_fail("strike fx nodes should be freed after finishing")
		return
	if is_instance_valid(attacker_view) and attacker_view.position.distance_to(start_pos) > 0.5:
		_fail("attacker should return to its cell, pos=%s start=%s"
			% [str(attacker_view.position), str(start_pos)])
		return

	# 重赛/返回大厅：中途取消，恢复棋子位置并清理节点。
	var attacker2_view = board.unit_view(MONKEY2_ID)
	if not is_instance_valid(attacker2_view):
		_fail("second attacker view should exist")
		return
	var start2: Vector2 = attacker2_view.position
	if not main._combat_visuals.commit_unit_attack(MONKEY2_ID, TARGET2_ID):
		_fail("second treasure attack should commit")
		return
	var fx2 = _find_named(board._fx_layer, "DinghaiStrikeFX")
	if fx2 == null:
		_fail("second strike should spawn fx")
		return
	await _wait_until(func() -> bool: return float(fx2._elapsed) >= 0.15, 2.0)
	if attacker2_view.position.y >= start2.y - 1.0:
		_fail("second attacker should be lifted before cancel")
		return
	main._combat_visuals.reset()
	await process_frame
	await process_frame
	if _find_named(board._fx_layer, "DinghaiStrikeFX") != null \
		or _find_named(board._ground_fx_layer, "DinghaiGroundFX") != null:
		_fail("reset should clear in-flight strike fx")
		return
	if attacker2_view.position.distance_to(start2) > 0.5:
		_fail("reset should restore attacker position, pos=%s start=%s"
			% [str(attacker2_view.position), str(start2)])
		return
	if main._combat_visuals.is_busy() or board.is_locked():
		_fail("reset should clear queue busy state and board lock")
		return
	if int(target2.hp) != int(board.unit_view(TARGET2_ID).get("hp")):
		_fail("canceled strike should leave target view in sync with state")
		return

	print("main dinghai attack check: OK")
	quit(0)


func _add_unit(main, config, side: String, unit_id: String, piece_id: String, cell: Vector2i):
	var state = main._current_match_state()
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, piece_id, config.get_piece(piece_id), side, cell, 1)
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.has_acted_this_turn = false
	state.board.place(unit_id, cell)
	state.get_player(side).add_unit(unit)
	main._sync_all()
	return unit


func _find_named(layer, prefix: String):
	if not is_instance_valid(layer):
		return null
	for child in layer.get_children():
		if str(child.name).begins_with(prefix):
			return child
	return null


func _wait_until(predicate: Callable, timeout := 2.0) -> void:
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < int(timeout * 1000.0):
		if predicate.call():
			return
		await process_frame


func _fail(message: String) -> void:
	printerr("main dinghai attack check FAIL: " + message)
	quit(1)
