extends SceneTree

## 视觉自查：介绍框预览令牌不再绘制底部稀有度菱形点（卵神 / 5 稀有度墨渊龙将）。
## 用法（需要真实渲染，不要加 --headless）：
##   godot --path . -s tests/visual/piece_info_preview_rarity.gd

const OUT_DIR := "res://preview"
const BUILDER := preload("res://scripts/ui/piece_info_builder.gd")


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var main = await _spawn_main(root)
	var config = root.get_node_or_null("/root/ConfigDB")
	var state = main._local_turn_flow.director.state
	var screen := Vector2(1600, 1000)
	var anchor := Rect2(520, 470, 80, 80)

	var cases := [
		{"file": "piece_info_no_rarity_luan_shen.png", "piece": "luan_shen", "star": 1, "name": "卵 神"},
		{"file": "piece_info_no_rarity_ink_dragon.png", "piece": "ink_dragon", "star": 2, "name": "墨渊龙将"},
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
		print("EDGE show_rarity=%s" % str(main._piece_info._preview_piece.show_rarity))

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
