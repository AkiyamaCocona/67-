extends SceneTree

## Headless check：三合/宝箱待处理时，商店按钮、拖拽、结束回合、命令入口都不能改变状态；
## 落点/选奖励仍然可用，处理完后按钮恢复。
## 用法：godot --headless --path . -s tests/integration/main_pending_guard_check.gd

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
	var state = flow.director.state
	if state == null:
		_fail("director state is null")
		return
	var player = state.get_player("player")

	# 1) 正常状态：可以操作、按钮可用。
	if not main._can_place_now():
		_fail("baseline should allow placement")
		return
	if flow.hud._button.disabled:
		_fail("baseline end-turn button should be enabled")
		return
	if main._shop._refresh_button.disabled or main._shop._upgrade_button.disabled:
		_fail("baseline shop buttons should be enabled")
		return

	var gold_before := int(player.gold)
	var level_before := int(player.shop_level)
	var slots_before: Array = player.shop_slots.duplicate(true)
	var units_before: int = state.get_units().size()

	# 2) 三合待放置：所有常规入口被拦，落点仍允许。
	state.pending_merge = {
		"side": "player",
		"piece_id": "ink_blade",
		"star": 2,
		"bonuses": {},
	}
	main._sync_all()
	if main._can_place_now():
		_fail("pending merge must block placement/drag/attack")
		return
	if not flow.hud._button.disabled:
		_fail("pending merge must disable end-turn button")
		return
	if not main._shop._refresh_button.disabled or not main._shop._upgrade_button.disabled:
		_fail("pending merge must disable shop buttons")
		return
	if not main._shop._lock_button.disabled:
		_fail("pending merge must disable shop lock")
		return

	main._shop_actions.on_upgrade_requested()
	main._shop_actions.on_refresh_requested()
	main._shop_actions.on_lock_toggled(true)
	main._drag_wiring.on_shop_drag_started(0)
	await process_frame
	if main._drag_layer.dragging:
		_fail("pending merge must not start a drag")
		return

	var upgrade_result: Dictionary = flow.upgrade_shop()
	var buy_result: Dictionary = flow.buy_piece(0, {"kind": "bench", "index": 0})
	var attack_result: Dictionary = flow.attack_unit("x", "y")
	await process_frame
	if bool(upgrade_result.get("ok", false)) \
		or bool(buy_result.get("ok", false)) \
		or bool(attack_result.get("ok", false)):
		_fail("pending merge must reject upgrade/buy/attack")
		return
	if int(player.gold) != gold_before:
		_fail("gold changed during pending merge")
		return
	if int(player.shop_level) != level_before:
		_fail("shop level changed during pending merge")
		return
	if player.shop_slots != slots_before:
		_fail("shop slots changed during pending merge")
		return
	if state.get_units().size() != units_before:
		_fail("units changed during pending merge")
		return

	var placed: Dictionary = flow.place_merged_piece(Vector2i(0, 7))
	if not bool(placed.get("ok", false)):
		_fail("pending merge placement should still work: " + str(placed.get("error_code", "")))
		return
	main._sync_all()
	if state.is_pending_merge():
		_fail("placement did not clear pending merge")
		return
	if not main._can_place_now() or flow.hud._button.disabled:
		_fail("state should recover after placement")
		return

	# 3) 宝箱待选择：常规入口被拦，选奖励仍允许。
	state.pending_chest = {"side": "player", "index": 0}
	main._sync_all()
	if main._can_place_now():
		_fail("pending chest must block placement")
		return
	if not flow.hud._button.disabled:
		_fail("pending chest must disable end-turn button")
		return
	if not main._shop._refresh_button.disabled:
		_fail("pending chest must disable shop buttons")
		return
	var open_other: Dictionary = flow.open_chest(1)
	if bool(open_other.get("ok", false)):
		_fail("pending chest must reject opening another chest")
		return

	state.pending_chest = {}
	main._sync_all()
	if not main._can_place_now():
		_fail("state should recover after chest cleared")
		return

	print("main pending guard check: OK")
	quit(0)


func _fail(message: String) -> void:
	printerr("main pending guard check FAIL: " + message)
	quit(1)
