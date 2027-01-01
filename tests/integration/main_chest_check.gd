extends SceneTree

## Headless check: main.tscn 的宝箱 UI 接线。
## 用量：godot --headless --path . -s tests/integration/main_chest_check.gd

const SCREEN := Vector2(1600, 1000)


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var host := Control.new()
	host.size = SCREEN
	root.add_child(host)

	var main = load("res://scripts/main.gd").new()
	main.size = SCREEN
	host.add_child(main)
	await process_frame
	await process_frame

	if not is_instance_valid(main._chest_reward) or not is_instance_valid(main._bench):
		_fail("main did not build chest overlay/bench")
		return
	if not is_instance_valid(main._chest_animation):
		_fail("main did not build chest animation layer")
		return
	if main._chest_animation.z_index <= main._sell_shovel.z_index:
		_fail("chest animation must render above the sell shovel")
		return
	if main._chest_animation.z_index >= main._chest_reward.z_index:
		_fail("chest animation must render below the chest overlay")
		return

	var state = main._local_turn_flow.director.state
	var player = state.get_player("player")
	player.gold = 100
	player.shop_level = 1
	player.set_bench_piece(0, "ink_blade", 2)
	main._sync_all()
	await process_frame

	# 2★ 从备战席部署 → 刚空出的 0 号格变成宝箱。
	main._drag_wiring.on_bench_drag_started(0, "ink_blade")
	if main._bench._dimmed_index != 0:
		_fail("dragging a bench piece should dim the source slot")
		return
	if absf(main._bench._piece_views[0].modulate.a - 0.30) > 0.01:
		_fail("dragged source piece should be ghosted")
		return
	# 取消拖拽要恢复源棋子。
	main._drop_wiring.on_drag_cancelled()
	if main._bench._dimmed_index != -1:
		_fail("cancelling drag should clear the dim")
		return
	if absf(main._bench._piece_views[0].modulate.a - 1.0) > 0.01:
		_fail("cancelled source piece should return to full opacity")
		return

	main._drag_wiring.on_bench_drag_started(0, "ink_blade")
	main._drop_wiring.on_drag_dropped(main._board.cell_global_rect(Vector2i(0, 6)).get_center())
	await process_frame
	await process_frame
	if main._bench._dimmed_index != -1:
		_fail("deploying should clear the source dim")
		return

	if not player.bench_is_chest(0):
		_fail("deploying a 2-star should leave a chest in the freed slot")
		return
	if not main._bench.bench_is_chest(0):
		_fail("bench view should show a chest")
		return
	if player.bench_chest_rarity(0) != 2:
		_fail("chest rarity should be shop level 1 + 1")
		return
	if main._chest_animation._bursts.is_empty():
		_fail("chest spawn should play a burst animation")
		return

	# 右键 → 打开按钮浮层。
	main._chest_wiring.on_pressed(0)
	await process_frame
	if not main._chest_reward.visible or main._chest_reward.mode() != "prompt":
		_fail("right-click should show the open prompt")
		return
	if main._sell_shovel.visible:
		_fail("sell shovel must hide under the chest prompt")
		return
	if main._sell_shovel.z_index >= main._chest_reward.z_index:
		_fail("chest overlay must render above the sell shovel")
		return

	main._chest_wiring.on_open_pressed()
	await process_frame
	await process_frame
	if not state.is_pending_chest():
		_fail("opening the chest should enter pending_chest")
		return
	if main._chest_reward.mode() != "choices" or not main._chest_reward.visible:
		_fail("open should show the reward cards")
		return
	if main._can_place_now():
		_fail("pending chest must block other placement")
		return
	if main._sell_shovel.visible:
		_fail("sell shovel must stay hidden while choosing")
		return

	# 关闭候选：保留常驻「打开」按钮 + 光环 + 透明挡板。
	main._chest_wiring.on_close_pressed()
	await process_frame
	if not main._chest_reward.visible or main._chest_reward.mode() != "reopen":
		_fail("close should keep the reopen button visible")
		return
	if not main._chest_reward._reopen_button.visible:
		_fail("reopen button should stay visible")
		return
	if not main._chest_reward._blocker.visible:
		_fail("closed chest should keep a full-screen input blocker")
		return
	if not main._chest_reward._reopen_halo.visible:
		_fail("reopen button should have a halo animation")
		return
	if not state.is_pending_chest():
		_fail("close must not clear pending_chest")
		return
	if main._can_place_now():
		_fail("closed overlay still must block operations")
		return
	if main._sell_shovel.visible:
		_fail("sell shovel must stay hidden while pending chest is closed")
		return
	# A：hover 放行（视图/挡板 IGNORE，按钮仍可点）。
	if main._chest_reward.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		_fail("reopen view should let hover through")
		return
	if main._chest_reward._blocker.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		_fail("reopen blocker should let hover through")
		return
	if main._chest_reward._reopen_button.mouse_filter != Control.MOUSE_FILTER_STOP:
		_fail("reopen button must still receive clicks")
		return
	# B2：商店货位保留 hover 金光/提示，但不可拖拽。
	var shop_slot = main._shop._slots[0]
	if not shop_slot._hover_only:
		_fail("shop slots should enter hover-only mode")
		return
	if shop_slot._hit.mouse_filter != Control.MOUSE_FILTER_STOP:
		_fail("hover-only shop slot should still receive hover")
		return
	# B1：棋盘可行动英雄保留 hover，但不点亮可行动边框。
	var hero_view = main._board._unit_views.get("player_hero")
	if hero_view == null or not hero_view.hoverable:
		_fail("actionable hero should stay hoverable")
		return
	if hero_view.active:
		_fail("hoverable hero must not be active")
		return
	if hero_view.mouse_filter != Control.MOUSE_FILTER_STOP:
		_fail("hoverable hero should receive mouse")
		return
	# A1：棋盘格子 hover 仍能正常触发。
	var tile = main._board._tiles[0]
	tile._on_mouse_entered()
	if not tile.hovered:
		_fail("board tile hover should still work")
		return
	tile._on_mouse_exited()

	# 右键不再重开；只给红色提示。
	main._chest_wiring.on_pressed(0)
	await process_frame
	if main._chest_reward.mode() != "reopen":
		_fail("right-click must not reopen the choices")
		return
	if not main._toast.text.contains("请 先 选 择 宝 箱 中 的 奖 励"):
		_fail("blocked interaction should show the red chest hint")
		return
	if main._toast.get_theme_color("font_color") != Color("#df5a48"):
		_fail("chest required hint should be red")
		return
	# 挡板点击拦截：按钮外红提示，按钮内放行给按钮。
	var outside := InputEventMouseButton.new()
	outside.button_index = MOUSE_BUTTON_LEFT
	outside.pressed = true
	outside.position = Vector2(10, 10)
	main._toast.text = ""
	main._input(outside)
	if not main._toast.text.contains("请 先 选 择 宝 箱 中 的 奖 励"):
		_fail("click outside reopen button should show the red chest hint")
		return
	var inside := InputEventMouseButton.new()
	inside.button_index = MOUSE_BUTTON_LEFT
	inside.pressed = true
	inside.position = main._chest_reward.reopen_button_global_rect().get_center()
	main._toast.text = ""
	main._input(inside)
	if main._toast.text != "":
		_fail("click on reopen button must not show the blocked hint")
		return
	if main._chest_reward.mode() != "reopen":
		_fail("reopen button click should not be consumed by the blocker")
		return
	# 左键设置齿轮放行（实际由按钮 pressed 打开设置）。
	var gear_event := InputEventMouseButton.new()
	gear_event.button_index = MOUSE_BUTTON_LEFT
	gear_event.pressed = true
	gear_event.position = main._gear_button.get_global_rect().get_center()
	main._toast.text = ""
	main._input(gear_event)
	if main._toast.text != "":
		_fail("left click on settings gear must not be blocked")
		return

	# 点常驻「打开」按钮才重新显示候选。
	main._chest_wiring.on_reopen_pressed()
	await process_frame
	if not main._chest_reward.visible or main._chest_reward.mode() != "choices":
		_fail("reopen button should show the choices again")
		return
	if main._chest_reward._blocker.visible:
		_fail("reopened choices should hide the blocker")
		return

	# 选 1 张 → 宝箱格变成所选 1★ 奖励，状态解除。
	# 稀有度 2 现有玉灵、目涅、保安、肾王与哲宇五枚，候选为其中 3 枚不重复（最多 3 张，按份数加权随机）。
	var rarity_two := ["jade_spirit", "mu_nie", "bao_an", "shen_wang", "zhe_yu"]
	var choices: Array = player.bench_chest_choices(0)
	var distinct: Array = []
	for raw_choice in choices:
		var choice_id := str(raw_choice)
		if not rarity_two.has(choice_id):
			_fail("unexpected rarity-2 chest candidate: %s (all=%s)" % [choice_id, str(choices)])
			return
		if not distinct.has(choice_id):
			distinct.append(choice_id)
	if choices.size() != 3 or distinct.size() != 3:
		_fail("expected three distinct rarity-2 candidates, got %s" % str(choices))
		return
	var chosen_id := str(choices[0])
	var chosen_index := choices.find(chosen_id)
	main._chest_wiring.on_choice_pressed(chosen_index)
	await process_frame
	if state.is_pending_chest():
		_fail("choosing should clear pending_chest")
		return
	if player.bench_is_chest(0):
		_fail("chest should be replaced by the reward")
		return
	if player.bench_piece(0) != chosen_id or player.bench_star(0) != 1:
		_fail("reward should be a 1-star %s, got %s" % [chosen_id, player.bench_piece(0)])
		return
	if player.shop_owned.get(chosen_id, 0) != 1:
		_fail("chosen reward %s should count as owned" % chosen_id)
		return
	if main._chest_reward.visible:
		_fail("overlay should hide after choosing")
		return
	if not main._chest_flight_active:
		_fail("choosing should start the reward flight")
		return
	if main._chest_animation._flights.is_empty():
		_fail("reward flight should be visible")
		return
	# 等飞行动画结束，备战席才从宝箱变成奖励棋子。
	await create_timer(0.9).timeout
	if main._chest_flight_active:
		_fail("reward flight should finish")
		return
	if main._bench.bench_is_chest(0):
		_fail("bench view should replace the chest after the flight")
		return
	if main._bench.bench_piece(0) != chosen_id:
		_fail("bench view should show the reward %s after the flight" % chosen_id)
		return
	if not main._sell_shovel.visible:
		_fail("sell shovel should return after the flight")
		return
	if shop_slot._hover_only:
		_fail("shop slots should leave hover-only mode after choosing")
		return
	if hero_view.hoverable:
		_fail("hero should leave hover-only mode after choosing")
		return

	print("main chest check: OK")
	quit(0)


func _fail(message: String) -> void:
	printerr("main chest check FAIL: " + message)
	quit(1)
