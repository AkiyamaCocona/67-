extends SceneTree

## Headless check: main.tscn 英雄长按瞄准 → 松手攻击 → 英雄扣血/消耗行动/英雄死亡结束。
## 用法：godot --headless --path . -s tests/integration/main_hero_attack_check.gd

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
	if not is_instance_valid(main._attack_arrow):
		_fail("main did not build attack arrow layer")
		return

	var flow = main._local_turn_flow
	var board = main._board
	var state = flow.director.state
	var player_hero = state.get_hero("player")
	var enemy_hero = state.get_hero("enemy")
	if state == null or player_hero == null or enemy_hero == null:
		_fail("missing match state or heroes")
		return

	# 把双方英雄移到相邻位置，便于测试 1C 攻击。
	_move_hero(state, "player", Vector2i(3, 3))
	_move_hero(state, "enemy", Vector2i(4, 4))
	state.get_player("player").shop_level = 3
	main._sync_all()
	if player_hero.pos != Vector2i(3, 3) or enemy_hero.pos != Vector2i(4, 4):
		_fail("heroes were not relocated for the attack test")
		return
	if board.hero_cell("player") != Vector2i(3, 3) or board.hero_cell("enemy") != Vector2i(4, 4):
		_fail("board views did not follow relocated heroes")
		return
	if not board._hero_views["player"].active:
		_fail("player hero should be actionable before attacking")
		return

	# 1. 瞄准后松在非目标格：取消，不扣血、不消耗行动。
	board.unit_press_started.emit("player_hero")
	main._attack_gesture._begin_aim()
	if not main._attack_gesture.is_aiming():
		_fail("holding an actionable hero should enter attack aiming")
		return
	if main._attack_gesture.finish_aim_at(board.cell_global_center(Vector2i(0, 0))):
		_fail("releasing off-target must not attack")
		return
	if enemy_hero.hp != 30 or player_hero.has_acted_this_turn:
		_fail("cancelled attack must not damage or consume action")
		return

	# 2. 松在相邻敌方英雄格：造成攻击方商店等级点伤害，并消耗行动。
	board.unit_press_started.emit("player_hero")
	main._attack_gesture._begin_aim()
	if not main._attack_gesture.finish_aim_at(board.cell_global_center(Vector2i(4, 4))):
		_fail("releasing on the adjacent enemy hero should attack")
		return
	if enemy_hero.hp != 27:
		_fail("expected 3 damage from shop level 3, got hp %d" % enemy_hero.hp)
		return
	if not player_hero.has_acted_this_turn:
		_fail("hero attack must consume the hero action")
		return
	if board._hero_views["player"].active:
		_fail("acted hero must stop being highlighted")
		return
	if board.has_move_targets():
		_fail("move targets should be cleared after aiming")
		return
	if main._attack_gesture.is_aiming():
		_fail("attack gesture should end after release")
		return

	# 3. 已行动英雄不能再拉出攻击瞄准。
	board.unit_press_started.emit("player_hero")
	main._attack_gesture._begin_aim()
	if main._attack_gesture.is_aiming():
		_fail("acted hero must not enter attack aiming")
		return

	# 战斗表现期间全锁：等上一段攻击表现播完再继续。
	await create_timer(0.35).timeout

	# 4. 击杀敌方英雄：立即结束对局，不等结束回合。
	enemy_hero.hp = 1
	player_hero.has_acted_this_turn = false
	board.set_actionable_units(flow.director.actionable_unit_ids())
	board.unit_press_started.emit("player_hero")
	main._attack_gesture._begin_aim()
	if not main._attack_gesture.finish_aim_at(board.cell_global_center(Vector2i(4, 4))):
		_fail("lethal hero attack should commit")
		return
	if str(state.winner) != "player":
		_fail("lethal attack should make the player win, got '%s'" % str(state.winner))
		return
	if not state.is_match_over():
		_fail("hero death must end the match immediately")
		return
	if not bool(state.hero_dead.get("enemy", false)):
		_fail("enemy hero should be marked dead")
		return
	if not flow.director.actionable_unit_ids().is_empty():
		_fail("no unit should be actionable after the match ends")
		return
	if main._result_view.is_showing():
		_fail("result view must wait for the hero death animation")
		return
	if not board.is_unit_dying("enemy_hero"):
		_fail("lethal hero hit should start the death animation")
		return
	# 战斗表现队列可能让最后一击排在上一段动画之后，结算层按剩余时长保守延迟。
	await create_timer(2.0).timeout
	if not main._result_view.is_showing():
		_fail("result view should appear after the death animation")
		return
	if is_instance_valid(board.unit_view("enemy_hero")):
		_fail("dead hero view should be removed after the death animation")
		return

	print("main hero attack check: OK")
	quit(0)


func _move_hero(state, side: String, cell: Vector2i) -> void:
	var hero = state.get_hero(side)
	state.board.remove_at(hero.pos)
	hero.pos = cell
	state.board.place(hero.battle_unit_id, cell)


func _fail(message: String) -> void:
	printerr("main hero attack check FAIL: " + message)
	quit(1)
