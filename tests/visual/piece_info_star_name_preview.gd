extends SceneTree

## 视觉自查：介绍框「星级移到稀有度行下方」+「长名不压鉴印」修复。
## 用法（需要真实渲染，不要加 --headless）：
##   godot --path . -s tests/visual/piece_info_star_name_preview.gd

const OUT_DIR := "res://preview"
const BUILDER := preload("res://scripts/ui/piece_info_builder.gd")


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var main = await _spawn_main(root)
	var config = root.get_node_or_null("/root/ConfigDB")
	var state = main._local_turn_flow.director.state
	var font: Font = main._kai_font
	var screen := Vector2(1600, 1000)
	var anchor := Rect2(520, 470, 80, 80)

	var cases := [
		{"file": "piece_info_star_monkey_3star.png", "piece": "monkey_king", "star": 3, "name": "猴哥"},
		{"file": "piece_info_star_monkey_longname.png", "piece": "monkey_king", "star": 3, "name": "墨渊龙将·镇渊使"},
		{"file": "piece_info_star_dragon_2star.png", "piece": "ink_dragon", "star": 2, "name": "墨渊龙将"},
	]
	for c in cases:
		var info: Dictionary = BUILDER.for_shop(
			config, str(c["piece"]), int(c["star"]), state.star_scaling
		).duplicate(true)
		info["name"] = str(c["name"])
		main._piece_info.show_info(info, str(c["file"]), anchor, screen, 1.0)
		await create_timer(0.55).timeout
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var panel: Rect2 = main._piece_info.panel_rect().grow(20.0)
		_save_region(image, panel, str(c["file"]))

	quit(0)


func _spawn_main(parent: Node):
	var scene: PackedScene = load("res://main.tscn")
	var main = scene.instantiate()
	parent.add_child(main)
	await process_frame
	await process_frame
	return main


func _save_region(image: Image, region: Rect2, file_name: String) -> void:
	var crop := Rect2i(region).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	if crop.size.x <= 0 or crop.size.y <= 0:
		printerr("empty crop for %s" % file_name)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var path := ProjectSettings.globalize_path(OUT_DIR.path_join(file_name))
	var error := image.get_region(crop).save_png(path)
	print("SNAPSHOT %s error=%s" % [path, str(error)])
