extends SceneTree

## 视觉检查：连买 3 枚 ink_blade 触发三合，分别截取聚拢中/爆闪两张图。
## 用法（需要渲染，不要加 --headless）：
##   godot --path . -s tests/visual/main_merge_animation_snapshot.gd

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
	await create_timer(1.0).timeout

	var state = main._local_turn_flow.director.state
	var player = state.get_player("player")
	player.gold = 100
	player.shop_level = 5
	main._sync_all()
	await process_frame

	for cell in [Vector2i(0, 7), Vector2i(1, 7), Vector2i(2, 7)]:
		player.shop_slots[0] = {"piece_id": "ink_blade", "star": 1}
		main._sync_all()
		await process_frame
		main._drag_wiring.on_shop_drag_started(0)
		main._drop_wiring.on_drag_dropped(main._board.cell_global_rect(cell).get_center())
		await process_frame

	await create_timer(0.20).timeout
	_save("user://main_merge_animation_mid.png")
	await create_timer(0.34).timeout
	_save("user://main_merge_animation_burst.png")
	quit(0)


func _save(name: String) -> void:
	var image := root.get_texture().get_image()
	var path := ProjectSettings.globalize_path(name)
	var error := image.save_png(path)
	print("SNAPSHOT %s error=%s" % [path, str(error)])
