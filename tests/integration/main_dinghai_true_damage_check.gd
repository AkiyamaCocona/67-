extends SceneTree

## Headless check: 定海神针真伤表现层（主场景）。
## - 持有定海神针的猴哥普攻带「减伤」的目涅：伤害 = 完整 ATK（不减伤），
##   unit_attacked 带出 true_damage / damage_cut / attack_fx；播放砸击 + 白色伤害数字；
##   命中帧才更新目标 HP；表现期间输入锁生效，结束后解锁；
## - 无宝器对照：同一目标被 damage_cut 减伤，不播砸击，数字不是白色；
## - 回归：攻击者被目标反伤在同一批次打死并移出 state 后，unit_attacked 仍带
##   true_damage=true 与 attack_fx=dinghai_strike，白字与砸击表现不丢失。
## 用法：godot --headless --path . -s tests/integration/main_dinghai_true_damage_check.gd

const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const KeywordRulesScript = preload("res://core/rules/keyword_rules.gd")
const UnitAttackFx := preload("res://scripts/board/unit_attack_fx.gd")

const TREASURE_ID := "dinghai_shenzhen"
const MONKEY_ID := "player_monkey_true_check"
const MU_ID := "enemy_munie_true_check"
const CTRL_MONKEY_ID := "player_monkey_ctrl_check"
const CTRL_MU_ID := "enemy_munie_ctrl_check"
const THORNS_MONKEY_ID := "player_monkey_thorns_check"
const THORNS_MU_ID := "enemy_munie_thorns_check"
const MONKEY_CELL := Vector2i(3, 5)
const MU_CELL := Vector2i(3, 3)
const CTRL_MONKEY_CELL := Vector2i(1, 5)
const CTRL_MU_CELL := Vector2i(1, 4)
const THORNS_MONKEY_CELL := Vector2i(5, 5)
const THORNS_MU_CELL := Vector2i(5, 3)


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
	if config.get_piece("mu_nie").is_empty():
		_fail("mu_nie config missing")
		return

	var attack_events: Array = []
	flow.director.unit_attacked.connect(
		func(a: String, t: String, dmg: int, thp: int, rng: bool, bonus: int, true_dmg: bool, cut: int, fx: String) -> void:
			attack_events.append({
				"attacker": a, "target": t, "damage": dmg, "target_hp": thp,
				"ranged": rng, "huoyan_bonus": bonus, "true_damage": true_dmg,
				"damage_cut": cut, "attack_fx": fx,
			})
	)

	var monkey = _add_unit(main, config, "player", MONKEY_ID, "monkey_king", MONKEY_CELL)
	var mu = _add_unit(main, config, "enemy", MU_ID, "mu_nie", MU_CELL)
	var ctrl_monkey = _add_unit(
		main, config, "player", CTRL_MONKEY_ID, "monkey_king", CTRL_MONKEY_CELL
	)
	var ctrl_mu = _add_unit(main, config, "enemy", CTRL_MU_ID, "mu_nie", CTRL_MU_CELL)
	var thorns_monkey = _add_unit(
		main, config, "player", THORNS_MONKEY_ID, "monkey_king", THORNS_MONKEY_CELL
	)
	var thorns_mu = _add_unit(
		main, config, "enemy", THORNS_MU_ID, "mu_nie", THORNS_MU_CELL
	)
	if monkey == null or mu == null or ctrl_monkey == null or ctrl_mu == null \
		or thorns_monkey == null or thorns_mu == null:
		return
	monkey.equip_treasure(TREASURE_ID)
	thorns_monkey.equip_treasure(TREASURE_ID)
	thorns_monkey.hp = 2
	KeywordRulesScript.add_keyword(thorns_mu, "thorns", 5)
	main._sync_all()
	await process_frame
	await process_frame

	# 1) 定海神针普攻 1★ 目涅：完整 ATK 3 真伤 + 白字 + 砸击 + 输入锁。
	var mu_view = board.unit_view(MU_ID)
	if not is_instance_valid(mu_view):
		_fail("mu_nie view should exist after sync")
		return
	if int(mu_view.get("hp")) != 9:
		_fail("mu_nie 1★ should start at 9 hp, got %d" % int(mu_view.get("hp")))
		return
	if not main._combat_visuals.commit_unit_attack(MONKEY_ID, MU_ID):
		_fail("dinghai true-damage attack should commit")
		return
	if not main._combat_visuals.is_busy():
		_fail("attack presentation should lock the queue")
		return
	if not board.is_locked() or main._can_place_now():
		_fail("input should be locked while the strike plays")
		return
	if attack_events.size() != 1:
		_fail("unit_attacked should emit once, got %d" % attack_events.size())
		return
	var first: Dictionary = attack_events[0]
	if str(first.get("attacker", "")) != MONKEY_ID \
		or str(first.get("target", "")) != MU_ID:
		_fail("unit_attacked ids mismatch: %s" % str(first))
		return
	if int(first.get("damage", 0)) != 3:
		_fail("true damage should be full ATK 3, got %d" % int(first.get("damage", 0)))
		return
	if not bool(first.get("true_damage", false)):
		_fail("unit_attacked should carry true_damage=true")
		return
	if int(first.get("damage_cut", -1)) != 0:
		_fail("true damage should not be cut, got %d" % int(first.get("damage_cut", -1)))
		return
	if str(first.get("attack_fx", "")) != "dinghai_strike":
		_fail("unit_attacked should carry dinghai_strike, got '%s'"
			% str(first.get("attack_fx", "")))
		return
	if int(state.find_unit(MU_ID).hp) != 6:
		_fail("authoritative mu_nie hp should be 6 (full ATK), got %d"
			% int(state.find_unit(MU_ID).hp))
		return
	if _find_named(board._fx_layer, "DinghaiStrikeFX") == null \
		or _find_named(board._ground_fx_layer, "DinghaiGroundFX") == null:
		_fail("dinghai strike should spawn air + ground fx nodes")
		return

	var fx1 = _find_named(board._fx_layer, "DinghaiStrikeFX")
	await _wait_until(func() -> bool: return float(fx1._elapsed) >= 0.16, 2.0)
	if int(mu_view.get("hp")) != 9:
		_fail("mu_nie view hp must stay at 9 before the hit frame")
		return
	await _wait_until(func() -> bool: return int(mu_view.get("hp")) == 6, 2.0)
	if int(mu_view.get("hp")) != 6:
		_fail("mu_nie view hp should update to 6 on the hit frame, got %d"
			% int(mu_view.get("hp")))
		return
	var white_number = _find_damage_number(board, "-3")
	if white_number == null:
		_fail("true-damage attack should spawn a -3 damage number")
		return
	if white_number.get_theme_color("font_color") != UnitAttackFx.TRUE_DAMAGE_WHITE:
		_fail("true-damage number should be white, got %s"
			% str(white_number.get_theme_color("font_color")))
		return
	await _wait_until(func() -> bool: return not main._combat_visuals.is_busy(), 2.5)
	await process_frame
	if main._combat_visuals.is_busy() or board.is_locked():
		_fail("attack presentation should unlock after the strike")
		return
	if not main._can_place_now():
		_fail("input should be unlocked after the strike")
		return

	# 2) 无宝器对照：同一目涅的 damage_cut 生效，不播砸击，数字非白色。
	attack_events.clear()
	var ctrl_view = board.unit_view(CTRL_MU_ID)
	if not is_instance_valid(ctrl_view) or int(ctrl_view.get("hp")) != 9:
		_fail("control mu_nie view should start at 9 hp")
		return
	if not main._combat_visuals.commit_unit_attack(CTRL_MONKEY_ID, CTRL_MU_ID):
		_fail("plain attack should commit")
		return
	if attack_events.size() != 1:
		_fail("control attack should emit unit_attacked once")
		return
	var control: Dictionary = attack_events[0]
	if int(control.get("damage", 0)) != 1:
		_fail("control attack should be cut to 1 (3 - 2), got %d"
			% int(control.get("damage", 0)))
		return
	if bool(control.get("true_damage", true)):
		_fail("plain attack must not carry true_damage")
		return
	if int(control.get("damage_cut", 0)) != 2:
		_fail("control attack should record damage_cut=2, got %d"
			% int(control.get("damage_cut", 0)))
		return
	if str(control.get("attack_fx", "x")) != "":
		_fail("plain attack must not carry dinghai_strike")
		return
	if state.find_unit(CTRL_MU_ID).hp != 8:
		_fail("control mu_nie hp should be 8, got %d" % int(state.find_unit(CTRL_MU_ID).hp))
		return
	if _find_named(board._fx_layer, "DinghaiStrikeFX") != null:
		_fail("plain attack must not spawn dinghai strike fx")
		return
	await _wait_until(func() -> bool: return int(ctrl_view.get("hp")) == 8, 2.0)
	if int(ctrl_view.get("hp")) != 8:
		_fail("control mu_nie view hp should update to 8 on hit frame")
		return
	var plain_number = _find_damage_number(board, "-1")
	if plain_number == null:
		_fail("control attack should spawn a -1 damage number")
		return
	if plain_number.get_theme_color("font_color") == UnitAttackFx.TRUE_DAMAGE_WHITE:
		_fail("control damage number must not be white")
		return
	await _wait_until(func() -> bool: return not main._combat_visuals.is_busy(), 2.5)
	await process_frame

	# 3) 回归：攻击者被反伤打死（同批次移除）→ 真伤白字与砸击仍不丢失。
	attack_events.clear()
	var thorns_view = board.unit_view(THORNS_MU_ID)
	if not is_instance_valid(thorns_view) or int(thorns_view.get("hp")) != 9:
		_fail("thorns target view should start at 9 hp")
		return
	if not main._combat_visuals.commit_unit_attack(THORNS_MONKEY_ID, THORNS_MU_ID):
		_fail("thorns regression attack should commit")
		return
	if state.find_unit(THORNS_MONKEY_ID) != null:
		_fail("attacker should be removed by thorns in the same batch")
		return
	if attack_events.size() != 1:
		_fail("thorns regression should emit unit_attacked once")
		return
	var thorns_hit: Dictionary = attack_events[0]
	if not bool(thorns_hit.get("true_damage", false)):
		_fail("unit_attacked must keep true_damage=true after attacker death")
		return
	if str(thorns_hit.get("attack_fx", "")) != "dinghai_strike":
		_fail("unit_attacked must keep attack_fx=dinghai_strike after attacker death, got '%s'"
			% str(thorns_hit.get("attack_fx", "")))
		return
	if int(thorns_hit.get("damage", 0)) != 3:
		_fail("thorns regression hit should deal full ATK 3, got %d"
			% int(thorns_hit.get("damage", 0)))
		return
	if int(state.find_unit(THORNS_MU_ID).hp) != 6:
		_fail("thorns target authoritative hp should be 6, got %d"
			% int(state.find_unit(THORNS_MU_ID).hp))
		return
	if not main._combat_visuals.is_busy():
		_fail("thorns regression attack presentation should still run")
		return
	if not board.is_locked() or main._can_place_now():
		_fail("input should stay locked during thorns regression presentation")
		return
	if _find_named(board._fx_layer, "DinghaiStrikeFX") == null \
		or _find_named(board._ground_fx_layer, "DinghaiGroundFX") == null:
		_fail("dinghai strike fx must not be lost when attacker dies from thorns")
		return

	await _wait_until(func() -> bool: return int(thorns_view.get("hp")) == 6, 2.0)
	if int(thorns_view.get("hp")) != 6:
		_fail("thorns target view hp should update to 6 on hit frame, got %d"
			% int(thorns_view.get("hp")))
		return
	var thorns_number = _find_damage_number(board, "-3")
	if thorns_number == null:
		_fail("thorns regression hit should still spawn a -3 damage number")
		return
	if thorns_number.get_theme_color("font_color") != UnitAttackFx.TRUE_DAMAGE_WHITE:
		_fail("thorns regression damage number should still be white, got %s"
			% str(thorns_number.get_theme_color("font_color")))
		return
	await _wait_until(func() -> bool: return not main._combat_visuals.is_busy(), 2.5)
	await process_frame
	if main._combat_visuals.is_busy() or board.is_locked():
		_fail("thorns regression presentation should unlock after finishing")
		return
	if not main._can_place_now():
		_fail("input should be unlocked after thorns regression presentation")
		return

	print("main dinghai true damage check: OK")
	quit(0)


func _add_unit(main, config, side: String, unit_id: String, piece_id: String, cell: Vector2i):
	var state = main._current_match_state()
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, piece_id, config.get_piece(piece_id), side, cell, 1)
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.has_acted_this_turn = false
	if not state.board.place(unit_id, cell):
		_fail("failed to place %s at %s" % [unit_id, str(cell)])
		return null
	state.get_player(side).add_unit(unit)
	main._sync_all()
	return unit


func _find_damage_number(board, text: String):
	if not is_instance_valid(board) or not is_instance_valid(board._fx_layer):
		return null
	for child in board._fx_layer.get_children():
		if child is Label and str(child.text) == text:
			return child
	return null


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
	printerr("main dinghai true damage check FAIL: " + message)
	quit(1)
