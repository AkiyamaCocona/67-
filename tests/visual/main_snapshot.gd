extends SceneTree

## 临时视觉检查：单机棋盘 + 返回大厅按钮。

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var scene: PackedScene = load("res://main.tscn")
	var node := scene.instantiate()
	root.add_child(node)
	await process_frame
	await process_frame
	await create_timer(1.2).timeout
	var image := root.get_texture().get_image()
	var path := ProjectSettings.globalize_path("user://main_snapshot.png")
	var error := image.save_png(path)
	print("SNAPSHOT %s error=%s" % [path, str(error)])
	quit(0)
