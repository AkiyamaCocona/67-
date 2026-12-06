extends SceneTree

## 临时视觉检查：渲染大厅并保存截图。
## 用法：godot --path . -s tests/visual/lobby_snapshot.gd

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var scene: PackedScene = load("res://scenes/lobby/Lobby.tscn")
	var lobby := scene.instantiate()
	root.add_child(lobby)
	await process_frame
	await process_frame
	await create_timer(1.4).timeout

	var image := root.get_texture().get_image()
	var path := ProjectSettings.globalize_path("user://lobby_snapshot.png")
	var error := image.save_png(path)
	print("SNAPSHOT %s error=%s" % [path, str(error)])
	quit(0)
