extends SceneTree

## 临时视觉检查：大血量缩写（1.5K / 1M）在棋子右下角的排版。
## 用法：godot --path . -s tests/visual/main_hero_hp_big_snapshot.gd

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
		var player_hero = state.get_hero("player")
		player_hero.max_hp = 1500
		player_hero.hp = 1500
		var enemy_hero = state.get_hero("enemy")
		enemy_hero.max_hp = 1000000
		enemy_hero.hp = 1000000
		node._sync_all()

	await create_timer(1.0).timeout
	var image := root.get_texture().get_image()
	var path := ProjectSettings.globalize_path("user://main_hero_hp_big_snapshot.png")
	var error := image.save_png(path)
	print("SNAPSHOT %s error=%s" % [path, str(error)])
	quit(0)
