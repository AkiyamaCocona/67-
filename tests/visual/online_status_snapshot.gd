extends SceneTree

## 临时视觉检查：联机状态条在结束回合按钮左侧的紧凑排版。

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var scene: PackedScene = load("res://main.tscn")
	var node := scene.instantiate()
	root.add_child(node)
	await process_frame
	await process_frame

	var status = load("res://scenes/match/online_match_status.gd").new()
	node.add_child(status)
	status.set_info({
		"local_name": "123",
		"remote_name": "123",
		"is_host": false,
		"local_side": "enemy",
		"mode_text": "局域网",
		"match_id": "lan_1796615985",
	})
	status.layout_for(Vector2(1600, 1000))
	await create_timer(1.1).timeout

	var image := root.get_texture().get_image()
	var path := ProjectSettings.globalize_path("user://online_status_snapshot.png")
	var error := image.save_png(path)
	print("SNAPSHOT %s error=%s" % [path, str(error)])
	quit(0)
