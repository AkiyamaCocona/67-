extends SceneTree

## 临时视觉检查：棋盘右侧双方竖排名字 + 右下角联机状态条。

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1600, 1000)
	var scene: PackedScene = load("res://main.tscn")
	var node := scene.instantiate()
	root.add_child(node)
	await process_frame
	await process_frame

	node._apply_side_names("123", "123")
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
	status.layout_for(node.size)
	await create_timer(1.1).timeout

	var image := root.get_texture().get_image()
	var path := ProjectSettings.globalize_path("user://online_status_snapshot.png")
	var error := image.save_png(path)
	print("SNAPSHOT %s error=%s" % [path, str(error)])

	node._apply_side_names("一二三四五六七八", "一二三四五六七八")
	await create_timer(0.4).timeout
	var long_image := root.get_texture().get_image()
	var long_path := ProjectSettings.globalize_path("user://online_status_long_names_snapshot.png")
	var long_error := long_image.save_png(long_path)
	print("SNAPSHOT %s error=%s" % [long_path, str(long_error)])

	node._apply_side_names("一二三四五六七八九十甲乙丙丁戊己", "一二三四五六七八九十甲乙丙丁戊己")
	await create_timer(0.4).timeout
	var max_image := root.get_texture().get_image()
	var max_path := ProjectSettings.globalize_path("user://online_status_max_names_snapshot.png")
	var max_error := max_image.save_png(max_path)
	print("SNAPSHOT %s error=%s" % [max_path, str(max_error)])
	quit(0)
