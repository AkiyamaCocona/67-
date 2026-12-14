extends SceneTree

## Headless check: 普通棋子近战/远程攻击与英雄攻击普通棋子。
## 用法：godot --headless --path . -s tests/integration/main_unit_attack_check.gd

const BattleUnitScript = preload("res://core/model/battle_unit.gd")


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
	if not is_instance_valid(main._attack_gesture):
		_fail("main did not build attack gesture")
		return

	var flow = main._local_turn_flow
	var board = main._board
	var state = flow.director.state
	if state == null:
		_fail("missing match state")
		return
	state.get_player("player").shop_level = 3

	var config = root.get_node_or_null("ConfigDB")
	if config == null:
		_fail("ConfigDB missing")
		return
	_add_piece(state, config, "player", "p_blade", "ink_blade", Vector2i(2, 2))
	_add_piece(state, config, "enemy", "e_blade", "ink_blade", Vector2i(2, 3))
	_add_piece(state, config, "player", "p_scribe", "ink_scribe", Vector2i(0, 0))
	_add_piece(state, config, "enemy", "e_dummy", "ink_blade", Vector2i(3, 0))
	_add_piece(state, config, "enemy", "e_dummy2", "ink_blade", Vector2i(3, 6))
	_add_piece(state, config, "player", "p_warden", "jade_warden", Vector2i(4, 1))
	main._sync_all()
	await process_frame

	var seen_ranged := {"value": false}
	flow.director.unit_attacked.connect(
		func(_a: String, _t: String, _d: int, _hp: int, ranged: bool, _bonus: int) -> void:
			seen_ranged["value"] = ranged
	)

	# 1) 普通棋子近战：ATK 12 → 敌方 70 → 58。
	if not board._unit_views["p_blade"].active:
		_fail("normal melee piece should be actionable")
		return
	seen_ranged["value"] = true
	if not _attack(main, "p_blade", Vector2i(2, 3)):
		_fail("normal melee attack should commit")
		return
	if state.find_unit("e_blade").hp != 58:
		_fail("normal melee should deal ATK damage, got hp %d" % state.find_unit("e_blade").hp)
		return
	var e_blade_view = board.unit_view("e_blade")
	if e_blade_view == null or e_blade_view.hp != 58:
		_fail("normal piece view should show synced HP 58")
		return
	if seen_ranged["value"]:
		_fail("rng=1 attack must not be marked ranged")
		return
	if not state.find_unit("p_blade").has_acted_this_turn:
		_fail("normal attack must consume action")
		return

	# 2) 普通棋子击杀：目标永久移除，攻击动画不应因视图移除而报错。
	state.find_unit("e_blade").hp = 5
	state.find_unit("p_blade").has_acted_this_turn = false
	board.set_actionable_units(flow.director.actionable_unit_ids())
	await process_frame
	if not _attack(main, "p_blade", Vector2i(2, 3)):
		_fail("lethal normal attack should commit")
		return
	if state.find_unit("e_blade") != null:
		_fail("dead normal target should be removed from state")
		return
	await process_frame
	if board.unit_view("e_blade") != null:
		_fail("dead normal target view should be removed")
		return

	# 3) 远程普通棋子：rng 3 → 3C 目标，ATK 24，ranged=true。
	if not board._unit_views["p_scribe"].active:
		_fail("ranged piece should still be actionable")
		return
	seen_ranged["value"] = false
	if not _attack(main, "p_scribe", Vector2i(3, 0)):
		_fail("ranged attack should commit")
		return
	if state.find_unit("e_dummy").hp != 46:
		_fail("ranged attack should deal ATK damage, got hp %d" % state.find_unit("e_dummy").hp)
		return
	if not seen_ranged["value"]:
		_fail("rng>1 attack should be marked ranged")
		return
	if not state.find_unit("p_scribe").has_acted_this_turn:
		_fail("ranged attack must consume action")
		return
	var e_dummy_view = board.unit_view("e_dummy")
	if e_dummy_view == null or e_dummy_view.hp != 46:
		_fail("ranged target view should show synced HP 46")
		return

	# 4) 英雄攻击普通棋子：左上角星级（商店等级 3）→ 70 → 67。
	seen_ranged["value"] = true
	if not _attack(main, "player_hero", Vector2i(3, 6)):
		_fail("hero→normal attack should commit")
		return
	if state.find_unit("e_dummy2").hp != 67:
		_fail("hero should deal shop-level damage, got hp %d" % state.find_unit("e_dummy2").hp)
		return
	if seen_ranged["value"]:
		_fail("hero rng=1 attack must not be marked ranged")
		return
	if not state.get_hero("player").has_acted_this_turn:
		_fail("hero attack must consume action")
		return
	var e_dummy2_view = board.unit_view("e_dummy2")
	if e_dummy2_view == null or e_dummy2_view.hp != 67:
		_fail("hero→normal target view should show synced HP 67")
		return

	# 5) 普通棋子攻击英雄：rarity 4 → 敌方英雄 30 → 26。
	if not board._unit_views["p_warden"].active:
		_fail("high-rarity normal piece should be actionable")
		return
	seen_ranged["value"] = true
	if not _attack(main, "p_warden", Vector2i(4, 0)):
		_fail("normal→hero attack should commit")
		return
	if state.get_hero("enemy").hp != 26:
		_fail("normal→hero should deal rarity damage, got hp %d" % state.get_hero("enemy").hp)
		return
	if seen_ranged["value"]:
		_fail("normal rng=1 hero attack must not be marked ranged")
		return
	if not state.find_unit("p_warden").has_acted_this_turn:
		_fail("normal→hero attack must consume action")
		return

	print("main unit attack check: OK")
	quit(0)


func _attack(main, unit_id: String, target_cell: Vector2i) -> bool:
	main._board.unit_press_started.emit(unit_id)
	main._attack_gesture._begin_aim()
	if not main._attack_gesture.is_aiming():
		return false
	var center: Vector2 = main._board.cell_global_center(target_cell)
	return main._attack_gesture.finish_aim_at(center)


func _add_piece(state, config, side: String, unit_id: String, piece_id: String, cell: Vector2i) -> void:
	var data: Dictionary = config.get_piece(piece_id)
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, piece_id, data, side, cell)
	state.get_player(side).add_unit(unit)
	if not state.board.place(unit_id, cell):
		_fail("cannot place %s at %s" % [unit_id, str(cell)])


func _fail(message: String) -> void:
	printerr("main unit attack check FAIL: " + message)
	quit(1)
