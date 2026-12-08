extends SceneTree

## 临时视觉检查：双方英雄左上角展示星级（玩家 5 星、敌方 1 星）。
## 用法（不要加 --headless，需要真实渲染）：godot --path . -s tests/visual/main_hero_star_snapshot.gd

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
		var player = state.get_player("player")
		var enemy = state.get_player("enemy")
		if player != null:
			player.shop_level = 5
		if enemy != null:
			enemy.shop_level = 1
		node._sync_all()

	await create_timer(1.0).timeout
	var image := root.get_texture().get_image()
	var path := ProjectSettings.globalize_path("user://main_hero_star_snapshot.png")
	var error := image.save_png(path)
	print("SNAPSHOT %s error=%s" % [path, str(error)])
	quit(0)
