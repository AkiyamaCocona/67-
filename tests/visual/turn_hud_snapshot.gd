extends SceneTree

## 临时视觉检查：主场景的回合按钮、回合横幅、平局提示。

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var scene: PackedScene = load("res://main.tscn")
	var node := scene.instantiate()
	root.add_child(node)
	await process_frame
	await process_frame
	await create_timer(0.55).timeout
	_save("turn_hud_turn1.png")

	var flow = node._local_turn_flow
	flow._on_end_turn_pressed()
	await create_timer(0.55).timeout
	_save("turn_hud_turn2.png")

	var state = flow.director.state
	var guard := 0
	while state.winner == "" and guard < 30:
		flow._on_end_turn_pressed()
		guard += 1
	await create_timer(0.55).timeout
	_save("turn_hud_draw.png")

	quit(0)


func _save(file_name: String) -> void:
	var image := root.get_texture().get_image()
	var path := ProjectSettings.globalize_path("user://" + file_name)
	var error := image.save_png(path)
	print("SNAPSHOT %s error=%s" % [path, str(error)])
