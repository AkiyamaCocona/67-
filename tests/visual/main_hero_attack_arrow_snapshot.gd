extends SceneTree

## 临时视觉检查：英雄攻击红色箭头 + 目标格十字准星。
## 用法（不要加 --headless，需要真实渲染）：godot --path . -s tests/visual/main_hero_attack_arrow_snapshot.gd

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1600, 1000)
	var scene: PackedScene = load("res://main.tscn")
	var node := scene.instantiate()
	root.add_child(node)
	await process_frame
	await process_frame

	var state = node._current_match_state()
	if state != null:
		_move_hero(state, "player", Vector2i(3, 3))
		_move_hero(state, "enemy", Vector2i(4, 4))
		state.get_player("player").shop_level = 3
		node._sync_all()

	await process_frame
	var board = node._board
	var gesture = node._attack_gesture
	board.unit_press_started.emit("player_hero")
	gesture._begin_aim()
	if gesture.is_aiming():
		var target_center: Vector2 = board.cell_global_center(Vector2i(4, 4))
		var target_rect: Rect2 = board.cell_global_rect(Vector2i(4, 4))
		node._attack_arrow.set_aim(target_center, true, target_center, target_rect)

	await create_timer(0.5).timeout
	var image := root.get_texture().get_image()
	var path := ProjectSettings.globalize_path("user://main_hero_attack_arrow_snapshot.png")
	var error := image.save_png(path)
	print("SNAPSHOT %s error=%s" % [path, str(error)])
	quit(0)


func _move_hero(state, side: String, cell: Vector2i) -> void:
	var hero = state.get_hero(side)
	state.board.remove_at(hero.pos)
	hero.pos = cell
	state.board.place(hero.battle_unit_id, cell)
