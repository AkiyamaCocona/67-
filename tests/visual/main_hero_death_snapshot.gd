extends SceneTree

## 视觉检查：英雄最后一击与阵亡动画。
## 需要真实渲染，不要加 --headless：
##   godot --path . -s tests/visual/main_hero_death_snapshot.gd

const SCREEN := Vector2(1600, 1000)


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var host := Control.new()
	host.size = SCREEN
	root.add_child(host)

	var main = load("res://scripts/main.gd").new()
	main.size = SCREEN
	host.add_child(main)
	await process_frame
	await process_frame
	await create_timer(0.4).timeout

	var flow = main._local_turn_flow
	var board = main._board
	var state = flow.director.state
	_move_hero(state, "player", Vector2i(3, 3))
	_move_hero(state, "enemy", Vector2i(4, 4))
	state.get_player("player").shop_level = 3
	state.get_hero("enemy").hp = 1
	main._sync_all()
	await process_frame

	board.unit_press_started.emit("player_hero")
	main._attack_gesture._begin_aim()
	main._attack_gesture.finish_aim_at(board.cell_global_center(Vector2i(4, 4)))
	await create_timer(0.32).timeout
	_save("user://main_hero_death_mid.png")
	await create_timer(0.60).timeout
	_save("user://main_hero_death_after.png")
	quit(0)


func _move_hero(state, side: String, cell: Vector2i) -> void:
	var hero = state.get_hero(side)
	state.board.remove_at(hero.pos)
	hero.pos = cell
	state.board.place(hero.battle_unit_id, cell)


func _save(name: String) -> void:
	var image := root.get_texture().get_image()
	var path := ProjectSettings.globalize_path(name)
	var error := image.save_png(path)
	print("SNAPSHOT %s error=%s" % [path, str(error)])
