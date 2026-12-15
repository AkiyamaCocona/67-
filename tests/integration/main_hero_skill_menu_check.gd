extends SceneTree

## Headless check: 右键英雄/其所在格 → 右侧技能菜单；右键其他区域关闭；
## 点击「墨锋」进入选目标，松开在合法目标上 → 扣 2 金、造成目标最大生命 50%（向上取整）伤害、
## 消耗英雄本回合行动。
## 用法：godot --headless --path . -s tests/integration/main_hero_skill_menu_check.gd

const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const UiLayers := preload("res://scripts/ui/ui_layers.gd")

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
	if not is_instance_valid(main._skill_menu):
		_fail("main did not build hero skill menu")
		return
	if not is_instance_valid(main._sell_shovel) \
		or main._skill_menu.z_index <= main._sell_shovel.z_index:
		_fail("skill menu must render above the sell shovel")
		return

	var flow = main._local_turn_flow
	var board = main._board
	var state = flow.director.state
	var hero = state.get_hero("player")
	if state == null or hero == null:
		_fail("missing match state or player hero")
		return
	if str(state.active_side) != "player":
		_fail("player should start the turn")
		return

	var hero_cell: Vector2i = board.hero_cell("player")
	var hero_pos: Vector2 = board.cell_global_rect(hero_cell).get_center()
	var gold_before := int(state.get_player("player").gold)
	var acted_before := bool(hero.has_acted_this_turn)

	_right_click(main, hero_pos)
	if not main._skill_menu.is_showing():
		_fail("right-clicking the hero should open the skill menu")
		return
	if main._skill_menu.skill_button_count() != 1:
		_fail("player hero should have exactly one skill row for now")
		return
	if main._skill_menu.skill_name_at(0) != "墨锋":
		_fail("unexpected skill name: %s" % main._skill_menu.skill_name_at(0))
		return
	if main._skill_menu.skill_cost_at(0) != 2:
		_fail("unexpected skill cost: %d" % main._skill_menu.skill_cost_at(0))
		return
	if int(state.get_player("player").gold) != gold_before:
		_fail("opening the skill menu must not change gold")
		return
	if bool(hero.has_acted_this_turn) != acted_before:
		_fail("opening the skill menu must not consume the hero action")
		return

	# 悬停技能行：弹出描述框；墨锋显示真实描述；位置不出屏。
	main._skill_menu._rows[0].mouse_entered.emit()
	var desc_tip = main._skill_menu._desc_tooltip
	if not desc_tip.is_tip_showing():
		_fail("hovering a skill row should show the description tooltip")
		return
	if desc_tip.tip_text().find("最大生命 50%") < 0:
		_fail("墨锋 description should mention 50%% max HP, got: %s" % desc_tip.tip_text())
		return
	var tip_rect: Rect2 = desc_tip.tip_rect()
	if tip_rect.position.x < 0.0 or tip_rect.position.y < 0.0 \
		or tip_rect.end.x > 1600.0 or tip_rect.end.y > 1000.0:
		_fail("description tooltip should stay on screen: %s" % str(tip_rect))
		return

	# 左键点在技能面板内部：不关闭（按钮/面板属于技能区域）。
	var panel_center: Vector2 = main._skill_menu._panel_view.get_global_rect().get_center()
	_left_click(main, panel_center)
	if not main._skill_menu.is_showing():
		_fail("left-clicking inside the skill panel must not close it")
		return

	# 左键点在面板外：关闭，且不吞掉这次左键（测试里只验证关闭）。
	_left_click(main, board.cell_global_rect(Vector2i(0, 0)).get_center())
	if main._skill_menu.is_showing():
		_fail("left-clicking elsewhere should close the skill menu")
		return

	# ESC 方案 C：技能栏开着时只关技能栏，不打开设置；再按一次才打开设置。
	_right_click(main, hero_pos)
	if not main._skill_menu.is_showing():
		_fail("menu should reopen before ESC test")
		return
	_press_key(main, KEY_ESCAPE)
	if main._skill_menu.is_showing():
		_fail("ESC should close the skill menu")
		return
	if main._settings.is_open():
		_fail("first ESC should not open settings while the skill menu was open")
		return
	_press_key(main, KEY_ESCAPE)
	if not main._settings.is_open():
		_fail("second ESC should open settings")
		return
	main._settings.close()

	# B 键：先收技能栏，再切换盘面。
	var style_before: int = main._style_index
	_right_click(main, hero_pos)
	if not main._skill_menu.is_showing():
		_fail("menu should reopen before B test")
		return
	_press_key(main, KEY_B)
	if main._skill_menu.is_showing():
		_fail("B should close the skill menu before changing the board style")
		return
	if main._style_index == style_before:
		_fail("B should still change the board style after closing the menu")
		return

	# 右键空白格关闭。
	_right_click(main, hero_pos)
	if not main._skill_menu.is_showing():
		_fail("menu should reopen before right-click close test")
		return
	_right_click(main, board.cell_global_rect(Vector2i(0, 0)).get_center())
	if main._skill_menu.is_showing():
		_fail("right-clicking elsewhere should close the skill menu")
		return

	# 再次打开后右键同一英雄：关闭（切换）。
	_right_click(main, hero_pos)
	if not main._skill_menu.is_showing():
		_fail("menu should reopen")
		return
	_right_click(main, hero_pos)
	if main._skill_menu.is_showing():
		_fail("right-clicking the same hero should close the menu")
		return

	# 放一个相邻的敌方普通棋子作为靶子。
	var target_cell: Vector2i = hero_cell + Vector2i(1, 0)
	var config = main.get_node_or_null("/root/ConfigDB")
	var target = BattleUnitScript.new()
	target.setup_from_data(
		"e_skill_target", "ink_blade", config.get_piece("ink_blade"), "enemy", target_cell
	)
	state.get_player("enemy").add_unit(target)
	state.board.place("e_skill_target", target_cell)
	main._sync_all()

	# 点击「墨锋」：菜单关闭，进入瞄准，合法目标亮红框。
	_right_click(main, hero_pos)
	if not main._skill_menu.is_showing():
		_fail("menu should open before pressing a skill")
		return
	main._skill_menu.press_skill(0)
	await create_timer(0.32).timeout
	if main._skill_menu.is_showing():
		_fail("menu should close after choosing a skill")
		return
	if not main._skill_targeting_active():
		_fail("choosing 墨锋 should enter target selection")
		return
	if not board.has_skill_targets():
		_fail("valid targets should be highlighted")
		return
	if not main._targeting_focus.is_active():
		_fail("target selection should dim the scene through the focus layer")
		return
	if not main._targeting_focus.is_prompt_visible():
		_fail("the focus layer should prompt for a target before aiming")
		return
	var target_tile = board._tiles[board._cell_index(target_cell)]
	if target_tile._skill_highlight.visible:
		_fail("tile skill highlight should yield to the focus frame")
		return

	# 按住左键瞄准 → 松开在目标上：扣 2 金、造成 70 的 50% = 35、消耗行动。
	var target_pos: Vector2 = board.cell_global_center(target_cell)
	var target_view = board.unit_view("e_skill_target")
	if target_view.z_index != 880 or not target_view.z_as_relative:
		_fail("target piece should start at the board's relative layer")
		return
	main._skill_target_gesture.press_at(target_pos)
	if main._targeting_focus.is_prompt_visible():
		_fail("the target prompt should hide once aiming starts")
		return
	if target_view.z_as_relative \
		or target_view.z_index != UiLayers.TARGETING_HOVER_PIECE:
		_fail("the aimed target piece should be raised above the dim layer")
		return
	if not main._skill_target_gesture.release_at(target_pos):
		_fail("releasing on a valid target should cast the skill")
		return
	if not target_view.z_as_relative or target_view.z_index != 880:
		_fail("target piece should return to its layer after casting")
		return
	if int(state.get_player("player").gold) != gold_before - 2:
		_fail("墨锋 should cost 2 gold, gold=%d" % int(state.get_player("player").gold))
		return
	if not bool(hero.has_acted_this_turn):
		_fail("墨锋 should consume the hero action")
		return
	if int(target.hp) != 35:
		_fail("墨锋 should deal ceil(70 * 0.5) = 35, target hp=%d" % int(target.hp))
		return
	if int(state.ability_seq) != 1:
		_fail("ability event should be recorded once")
		return
	if main._skill_target_gesture.is_active():
		_fail("target selection should end after casting")
		return
	if main._targeting_focus.is_active():
		_fail("the focus layer should restore the scene after casting")
		return

	print("main hero skill menu check: OK")
	quit(0)


func _left_click(main, position: Vector2) -> void:
	_click(main, position, MOUSE_BUTTON_LEFT)


func _right_click(main, position: Vector2) -> void:
	_click(main, position, MOUSE_BUTTON_RIGHT)


func _click(main, position: Vector2, index: int) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = index
	event.pressed = true
	event.position = position
	event.global_position = position
	main._input(event)


func _press_key(main, keycode: int) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.pressed = true
	main._unhandled_input(event)


func _fail(message: String) -> void:
	printerr("main hero skill menu check FAIL: " + message)
	quit(1)
