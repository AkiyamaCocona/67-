extends SceneTree

## 手动/CI 用的棋盘样式检查：
## 实例化 board.gd，确认双方英雄棋子位于 D1/E8（中心对称），
## 并在 6 种样式与客机翻转下保持有效尺寸/位置。
## 运行：godot --headless --path . -s tests/integration/board_style_check.gd

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var host := Control.new()
	host.size = Vector2(800, 800)
	root.add_child(host)

	var board = load("res://scripts/board.gd").new()
	board.size = Vector2(800, 800)
	host.add_child(board)
	await process_frame

	var player_hero = board.get_node_or_null("HeroPlayer")
	var enemy_hero = board.get_node_or_null("HeroEnemy")
	if player_hero == null or enemy_hero == null:
		printerr("hero views missing")
		quit(1)
		return

	var player_hero_cell: Vector2i = board.hero_cell("player")
	var enemy_hero_cell: Vector2i = board.hero_cell("enemy")
	if player_hero_cell != Vector2i(3, 7) or enemy_hero_cell != Vector2i(4, 0):
		printerr("hero start cells are not D1/E8: player=%s enemy=%s" % [
			str(player_hero_cell), str(enemy_hero_cell),
		])
		quit(1)
		return

	for style_index in range(6):
		board.set_style(style_index)
		board._layout()
		print("style %d: player=%s enemy=%s size=%s" % [
			style_index,
			str(player_hero.position),
			str(enemy_hero.position),
			str(player_hero.size),
		])
		for hero in [player_hero, enemy_hero]:
			if hero.size.x <= 20.0:
				printerr("hero size broken for style %d" % style_index)
				quit(1)
				return
			if hero.position.x < 0.0 or hero.position.y < 0.0:
				printerr("hero out of board for style %d" % style_index)
				quit(1)
				return
		if not (player_hero.position.x < enemy_hero.position.x and player_hero.position.y > enemy_hero.position.y):
			printerr("heroes are not on opposite baselines for style %d" % style_index)
			quit(1)
			return

	var player_view_pos: Vector2 = player_hero.position
	var enemy_view_pos: Vector2 = enemy_hero.position
	board.set_board_flip(true)
	board._layout()
	var player_swapped: bool = player_hero.position.distance_to(enemy_view_pos) < 0.01
	var enemy_swapped: bool = enemy_hero.position.distance_to(player_view_pos) < 0.01
	if not player_swapped or not enemy_swapped:
		printerr("flipped heroes did not swap to the opposite sides")
		quit(1)
		return

	print("board hero check: OK")
	quit(0)
