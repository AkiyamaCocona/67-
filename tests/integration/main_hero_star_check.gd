extends SceneTree

## Headless check: 英雄左上角星级 = 己方商店等级，升级后即时变化。
## 覆盖：开局 1 星；玩家升级变 2 星且敌方不变；敌方升级独立变化；跨回合保持；封顶 5 星。
## 用法：godot --headless --path . -s tests/integration/main_hero_star_check.gd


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
	var state = main._local_turn_flow.director.state
	if state == null:
		_fail("director state is null")
		return
	var player_view = main._board._hero_views.get("player", null)
	var enemy_view = main._board._hero_views.get("enemy", null)
	if not is_instance_valid(player_view) or not is_instance_valid(enemy_view):
		_fail("both hero views should exist")
		return

	# 1. 开局双方商店 1 星，英雄都显示 1 星。
	if player_view.stars != 1 or enemy_view.stars != 1:
		_fail("heroes should start at 1 star, got player=%d enemy=%d" % [
			player_view.stars, enemy_view.stars,
		])
		return

	# 2. 玩家升级商店 → 玩家英雄 2 星，敌方仍 1 星。
	main._shop_actions.on_upgrade_requested()
	await process_frame
	if int(state.get_player("player").shop_level) != 2:
		_fail("player shop should be level 2, got %d" % int(
			state.get_player("player").shop_level
		))
		return
	if player_view.stars != 2:
		_fail("player hero star should follow shop level 2, got %d" % player_view.stars)
		return
	if enemy_view.stars != 1:
		_fail("upgrading one shop must not change the other hero, got %d" % enemy_view.stars)
		return

	# 3. 换到敌方回合升级 → 敌方英雄 2 星，玩家保持 2 星（直接走 director 跳过换手保护）。
	main._local_turn_flow.director.end_turn()
	await process_frame
	main._shop_actions.on_upgrade_requested()
	await process_frame
	if enemy_view.stars != 2:
		_fail("enemy hero star should follow enemy shop level 2, got %d" % enemy_view.stars)
		return
	if player_view.stars != 2:
		_fail("player hero star should persist at 2, got %d" % player_view.stars)
		return

	# 4. 回到玩家回合，双方星级保持。
	main._local_turn_flow.director.end_turn()
	await process_frame
	if player_view.stars != 2 or enemy_view.stars != 2:
		_fail("stars should persist across turns, got player=%d enemy=%d" % [
			player_view.stars, enemy_view.stars,
		])
		return

	# 5. 权威状态改到 9 星，同步后徽记封顶 5 星。
	state.get_player("player").shop_level = 9
	main._sync_hero_stars()
	if player_view.stars != 5:
		_fail("badge should cap at 5 stars, got %d" % player_view.stars)
		return

	print("main hero star check: OK")
	quit(0)


func _fail(message: String) -> void:
	printerr("main hero star check FAIL: " + message)
	quit(1)
