extends SceneTree

## Headless check: 玉主「玉鸣」端到端。
## 右键玉主 → 技能栏（3 金、伤 3）→ 点技能 → 3C 内敌方非英雄亮框 →
## 按住/松开 → 扣 3 金、造成 3 点伤害、恰好击杀 +1、英雄消耗行动、记录技能事件；
## 重新打开技能栏显示「伤 4」。
## 用法：godot --headless --path . -s tests/integration/main_jade_skill_check.gd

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
	var flow = main._local_turn_flow
	var board = main._board
	var state = flow.director.state
	if state == null:
		_fail("missing match state")
		return

	# 直接切到玉主一方行动（单机热座，视角不翻转）。
	state.active_side = "enemy"
	state.get_player("enemy").gold = 20
	main._sync_all()
	await process_frame

	var hero = state.get_hero("enemy")
	if hero == null:
		_fail("missing jade hero")
		return
	var hero_cell: Vector2i = board.hero_cell("enemy")
	var hero_pos: Vector2 = board.cell_global_rect(hero_cell).get_center()

	# 3C 内放一个 3 HP 的敌方普通棋子，用于恰好击杀。
	var target_cell: Vector2i = hero.pos + Vector2i(2, 2)
	var config = main.get_node_or_null("/root/ConfigDB")
	var target = BattleUnitScript.new()
	target.setup_from_data(
		"p_jade_target", "ink_blade", config.get_piece("ink_blade"), "player", target_cell
	)
	target.max_hp = 3
	target.hp = 3
	state.get_player("player").add_unit(target)
	state.board.place("p_jade_target", target_cell)
	var gold_before := int(state.get_player("enemy").gold)
	main._sync_all()
	await process_frame

	_right_click(main, hero_pos)
	if not main._skill_menu.is_showing():
		_fail("right-clicking the jade hero should open the skill menu")
		return
	if main._skill_menu.skill_name_at(0) != "玉鸣":
		_fail("unexpected skill name: %s" % main._skill_menu.skill_name_at(0))
		return
	if main._skill_menu.skill_cost_at(0) != 3:
		_fail("玉鸣 should cost 3 gold")
		return
	if main._skill_menu._rows[0].detail != "伤 3":
		_fail("skill row should show 伤 3, got '%s'" % main._skill_menu._rows[0].detail)
		return

	main._skill_menu.press_skill(0)
	await create_timer(0.32).timeout
	if main._skill_menu.is_showing():
		_fail("menu should close after choosing 玉鸣")
		return
	if not main._skill_targeting_active():
		_fail("choosing 玉鸣 should enter target selection")
		return
	if not board.has_skill_targets():
		_fail("3C target should be highlighted")
		return

	var target_pos: Vector2 = board.cell_global_center(target_cell)
	main._skill_target_gesture.press_at(target_pos)
	if not main._skill_target_gesture.release_at(target_pos):
		_fail("releasing on a valid target should cast 玉鸣")
		return
	if int(state.get_player("enemy").gold) != gold_before - 3:
		_fail("玉鸣 should cost 3 gold, gold=%d" % int(state.get_player("enemy").gold))
		return
	if not bool(hero.has_acted_this_turn):
		_fail("玉鸣 should consume the hero action")
		return
	if state.find_unit("p_jade_target") != null:
		_fail("exact 3 damage should kill the 3 HP target")
		return
	if hero.ability_bonus("hero_jade_sovereign_skill") != 1:
		_fail("honorable kill should permanently grant +1")
		return
	if int(state.ability_seq) != 1:
		_fail("ability event should be recorded once")
		return
	var event: Dictionary = state.ability_events[0]
	if not bool(event.get("honorable", false)):
		_fail("event should mark the honorable kill")
		return
	if int(event.get("damage_bonus_after", 0)) != 1 \
		or int(event.get("damage_bonus_delta", 0)) != 1:
		_fail("event should carry bonus total=1 delta=1")
		return

	# HP 徽记必须等到音刃命中帧（约 0.89s）才掉，而不是松手瞬间。
	var target_view = board.unit_view("p_jade_target")
	if target_view == null:
		_fail("killed target view should be held during the jade animation")
		return
	if int(target_view.get("hp")) != 3:
		_fail("HP badge must not drop before the jade impact, hp=%d" % int(target_view.get("hp")))
		return
	# 表现期间全锁：棋盘、商店、结束回合都不接受操作。
	if main._can_place_now():
		_fail("combat presentation should lock input")
		return
	if not board._locked:
		_fail("board should be locked during the combat presentation")
		return
	var hud = main._current_hud()
	if hud == null or not hud._button.disabled:
		_fail("end turn should be disabled during the combat presentation")
		return
	if main._shop._interactive:
		_fail("shop should be locked during the combat presentation")
		return
	await create_timer(1.0).timeout
	if not is_instance_valid(target_view) or int(target_view.get("hp")) != 0:
		_fail("HP badge should drop at the jade impact")
		return
	await create_timer(1.15).timeout
	if not main._can_place_now() or board._locked:
		_fail("input should recover after the combat presentation")
		return
	hud = main._current_hud()
	if hud != null and hud._button.disabled:
		_fail("end turn should recover after the combat presentation")
		return
	if not main._shop._interactive:
		_fail("shop should recover after the combat presentation")
		return

	# 重新打开：伤害已永久变为 4。
	_right_click(main, hero_pos)
	if not main._skill_menu.is_showing():
		_fail("menu should reopen after the cast")
		return
	if main._skill_menu._rows[0].detail != "伤 4":
		_fail("skill row should show 伤 4 after +1, got '%s'" % main._skill_menu._rows[0].detail)
		return

	print("main jade skill check: OK")
	quit(0)


func _right_click(main, position: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = true
	event.position = position
	event.global_position = position
	main._input(event)


func _fail(message: String) -> void:
	printerr("main jade skill check FAIL: " + message)
	quit(1)
