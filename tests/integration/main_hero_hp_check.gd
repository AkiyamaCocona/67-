extends SceneTree

## Headless check: main.tscn 的英雄视图从权威状态同步点数生命。
## 覆盖：开局 30/30 白字；受伤 26/30 红字；回满 30/30 恢复白字。
## 用法：godot --headless --path . -s tests/integration/main_hero_hp_check.gd

const HeroPieceView := preload("res://scripts/board/hero_piece_view.gd")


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

	# 1. 开局双方满血：30/30，数字白色。
	if player_view.hp != 30 or player_view.max_hp != 30:
		_fail("player hero should start at 30/30, got %d/%d" % [
			player_view.hp, player_view.max_hp
		])
		return
	if enemy_view.hp != 30 or enemy_view.max_hp != 30:
		_fail("enemy hero should start at 30/30, got %d/%d" % [
			enemy_view.hp, enemy_view.max_hp
		])
		return
	if HeroPieceView.hp_text_color(player_view.hp, player_view.max_hp) \
			!= HeroPieceView.HP_FULL_COLOR:
		_fail("full hp must render white text")
		return

	# 2. 权威状态掉血后同步：26/30，数字红色。
	var player_hero = state.get_hero("player")
	player_hero.hp = 26
	main._sync_all()
	await process_frame
	if player_view.hp != 26:
		_fail("hero view should follow damaged hp, got %d" % player_view.hp)
		return
	if HeroPieceView.hp_text_color(player_view.hp, player_view.max_hp) \
			!= HeroPieceView.HP_HURT_COLOR:
		_fail("damaged hp must render red text")
		return
	if enemy_view.hp != 30:
		_fail("syncing one hero must not damage the other")
		return

	# 3. 回满后恢复白字。
	player_hero.hp = 30
	main._sync_all()
	await process_frame
	if HeroPieceView.hp_text_color(player_view.hp, player_view.max_hp) \
			!= HeroPieceView.HP_FULL_COLOR:
		_fail("healed hero must return to white text")
		return

	print("main hero hp check: OK")
	quit(0)


func _fail(message: String) -> void:
	printerr("main hero hp check FAIL: " + message)
	quit(1)
