extends SceneTree

## 临时视觉检查：打开大厅二级面板并保存截图。
## 用法：godot --path . --resolution 1600x1000 -s tests/visual/panel_snapshot.gd -- --panel=lan|steam

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var panel := "lan"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--panel="):
			panel = arg.substr("--panel=".length())

	var scene: PackedScene = load("res://scenes/lobby/Lobby.tscn")
	var lobby := scene.instantiate()
	root.add_child(lobby)
	await process_frame
	await process_frame
	await create_timer(0.8).timeout

	lobby._on_card_pressed(1 if panel == "lan" else 2)
	await create_timer(1.0).timeout

	var image := root.get_texture().get_image()
	var path := ProjectSettings.globalize_path("user://panel_%s.png" % panel)
	var error := image.save_png(path)
	print("PANEL_SNAPSHOT %s error=%s" % [path, str(error)])
	quit(0)
