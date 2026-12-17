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
		func(_a: String, _t: String, _d: int, _hp: int, ranged: bool, _bonus: int, _true: bool, _cut: int, _fx: String) -> void:
			seen_ranged["value"] = ranged
	)

	# 1) 普通棋子近战：ATK 12 → 敌方 70 → 58。
	# 拉出箭头时射程内 8 格铺淡红底色，且在棋子视图下层；松手后清掉。
	if not board._unit_views["p_blade"].active:
		_fail("normal melee piece should be actionable")
		return
	board.unit_press_started.emit("p_blade")
	main._attack_gesture._begin_aim()
	if not main._attack_gesture.is_aiming():
		_fail("attack aim should start for p_blade")
		return
	await process_frame
	var range_highlight_count := 0
	for tile in board._tiles:
		var pos: Vector2i = tile.grid_position
		var in_range: bool = maxi(absi(pos.x - 2), absi(pos.y - 2)) == 1
		if tile._attack_range_highlight.visible != in_range:
			_fail("attack range highlight mismatch at %s" % str(pos))
			return
		if in_range:
			range_highlight_count += 1
			if tile.z_index >= board._unit_views["p_blade"].z_index:
				_fail("attack range highlight must render below pieces")
				return
			var range_style = tile._attack_range_highlight.get_theme_stylebox("panel")
			if not (range_style is StyleBoxFlat) \
				or range_style.border_width_left != 1 \
				or range_style.border_color.a <= 0.0:
				_fail("attack range highlight should have a thin red border")
				return
	if range_highlight_count != 8:
		_fail("rng=1 attack range should highlight 8 surrounding cells, got %d" % range_highlight_count)
		return
	seen_ranged["value"] = true
	if not main._attack_gesture.finish_aim_at(board.cell_global_center(Vector2i(2, 3))):
		_fail("normal melee attack should commit")
		return
	for tile in board._tiles:
		if tile._attack_range_highlight.visible:
			_fail("attack range highlight should clear after release")
			return
	if state.find_unit("e_blade").hp != 58:
		_fail("normal melee should deal ATK damage, got hp %d" % state.find_unit("e_blade").hp)
		return
	# HP 徽记在命中帧才更新：等攻击表现播完再断言。
	await create_timer(0.35).timeout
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
	# 视图保留到命中表现播完，再等队列空闲同步。
	await create_timer(0.9).timeout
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
	await create_timer(0.4).timeout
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
	await create_timer(0.4).timeout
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

	# 战斗表现期间全锁：等上一段攻击表现播完再继续。
	await create_timer(0.35).timeout

	# 6) 嘲讽拦截：射程内有嘲讽时攻击别人不提交，手势发出提示信号。
	_add_piece(state, config, "player", "p_probe", "ink_blade", Vector2i(1, 4))
	_add_piece(state, config, "enemy", "e_taunt", "ink_blade", Vector2i(1, 5))
	_add_piece(state, config, "enemy", "e_free", "ink_blade", Vector2i(2, 5))
	state.find_unit("e_taunt").add_trait("taunt")
	main._sync_all()
	await process_frame
	var taunt_hints: Array = []
	main._attack_gesture.attack_blocked_by_taunt.connect(
		func(attacker_id: String, target_id: String) -> void:
			taunt_hints.append([attacker_id, target_id])
	)
	if _attack(main, "p_probe", Vector2i(2, 5)):
		_fail("attack on a non-taunt target should be blocked by taunt")
		return
	if taunt_hints.size() != 1 or taunt_hints[0][1] != "e_free":
		_fail("taunt hint should name the attempted target")
		return
	if main._toast.text != "请 攻 击 带 有 嘲 讽 的 棋 子":
		_fail("taunt hint toast text, got '%s'" % main._toast.text)
		return
	var target_center: Vector2 = board.cell_global_center(Vector2i(2, 5))
	var toast_center: Vector2 = main._toast.position + main._toast.size * 0.5
	if absf(toast_center.x - target_center.x) > 8.0:
		_fail("taunt hint should be horizontally centered on the target")
		return
	if main._toast.position.y >= target_center.y \
		or main._toast.position.y < target_center.y - 120.0:
		_fail("taunt hint should sit just above the target")
		return
	var flashed := false
	for tile in board._tiles:
		if tile.grid_position == Vector2i(1, 5) and tile._taunt_highlight.visible:
			flashed = true
	if not flashed:
		_fail("in-range taunt cell should flash")
		return
	if state.find_unit("p_probe").has_acted_this_turn:
		_fail("blocked taunt attack must not consume action")
		return
	if not _attack(main, "p_probe", Vector2i(1, 5)):
		_fail("the taunt itself should be attackable")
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
