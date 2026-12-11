extends SceneTree

## 视觉检查：悬停商店/备战席/棋盘棋子时的介绍框，各截一张全图 + 介绍框特写。
## 用法（需要渲染，不要加 --headless）：
##   godot --path . -s tests/visual/main_piece_info_snapshot.gd

const PIECES := ["ink_blade", "jade_spirit", "ink_scribe", "jade_warden", "ink_dragon"]


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var scene: PackedScene = load("res://main.tscn")
	var main = scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame

	var state = main._local_turn_flow.director.state
	var player = state.get_player("player")
	player.gold = 100
	player.shop_level = 5
	player.shop_slots = []
	for piece_id in PIECES:
		player.shop_slots.append({"piece_id": piece_id, "star": 1})
	player.set_bench_piece(0, "ink_scribe", 2, {"hp": 10})
	player.set_bench_piece(1, "ink_dragon", 3, {"atk": 5})
	main._sync_all()
	await process_frame

	main._shop._slots[4]._hit.mouse_entered.emit()
	await create_timer(0.9).timeout
	await _save(main, "piece_info_shop")

	main._shop._slots[4]._hit.mouse_exited.emit()
	main._bench._hits[0].mouse_entered.emit()
	await create_timer(0.9).timeout
	await _save(main, "piece_info_bench")

	main._bench._hits[0].mouse_exited.emit()
	var hero_cell: Vector2i = main._board.hero_cell("player")
	main._board._tiles[hero_cell.y * 8 + hero_cell.x].mouse_entered.emit()
	await create_timer(0.9).timeout
	await _save(main, "piece_info_hero")

	quit(0)


func _save(main, name: String) -> void:
	await process_frame
	var image := root.get_texture().get_image()
	var path := ProjectSettings.globalize_path("user://%s.png" % name)
	var error := image.save_png(path)
	print("SNAPSHOT %s error=%s" % [path, str(error)])

	var panel: Rect2 = main._piece_info.panel_rect()
	var crop := Rect2i(panel.grow(24.0))
	crop = crop.intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	var close_path := ProjectSettings.globalize_path("user://%s_close.png" % name)
	var close_error := image.get_region(crop).save_png(close_path)
	print("SNAPSHOT %s error=%s" % [close_path, str(close_error)])
