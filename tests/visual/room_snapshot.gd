extends SceneTree

## 临时视觉检查：大厅房间视图 / 联机主棋盘。
## 用法：godot --path . --resolution 1600x1000 -s tests/visual/room_snapshot.gd -- --view=room|match

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var view := "room"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--view="):
			view = arg.substr("--view=".length())

	if view == "room":
		var scene: PackedScene = load("res://scenes/lobby/Lobby.tscn")
		var lobby := scene.instantiate()
		root.add_child(lobby)
		await process_frame
		await process_frame
		await create_timer(0.6).timeout
		lobby._on_card_pressed(1)
		await create_timer(0.5).timeout
		var net := root.get_node_or_null("NetSession")
		net.host_lan(27015, "墨玉测试房")
		await create_timer(0.8).timeout
		await _snapshot("room")
	else:
		var net := root.get_node_or_null("NetSession")
		net.host_lan(27015, "墨玉测试房")
		net.remote_name = "墨客"
		net.match_running = true
		var scene: PackedScene = load("res://main.tscn")
		var node := scene.instantiate()
		root.add_child(node)
		await create_timer(1.2).timeout
		await _snapshot("match")
	quit(0)


func _snapshot(name: String) -> void:
	await process_frame
	await process_frame
	var image := root.get_texture().get_image()
	var path := ProjectSettings.globalize_path("user://%s_snapshot.png" % name)
	var error := image.save_png(path)
	print("SNAPSHOT %s error=%s" % [path, str(error)])
