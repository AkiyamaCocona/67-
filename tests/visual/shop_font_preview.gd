extends SceneTree

## 视觉自查：商店区域仿宋字体（商店面板 + 货位宽卡 + 金币牌 + 宝箱候选卡）。
## 1366×768 用 SubViewport 按设计尺寸布局（与主场景 ui=0.768 一致）。
## 用法（需要真实渲染，不要加 --headless）：
##   godot --path . -s tests/visual/shop_font_preview.gd

const OUT_DIR := "res://preview"
const SLOT_PIECES := [
	{"piece_id": "ink_dragon", "star": 1},
	{"piece_id": "jade_warden", "star": 1},
	{"piece_id": "mu_nie", "star": 1},
	{"piece_id": "ink_scribe", "star": 1},
	{},
]


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var main_1600 = await _spawn_main(root)
	var image_1600 := root.get_texture().get_image()
	_save_image(image_1600, "shop_fang_song_1600x1000.png")
	_save_region(image_1600, _shop_area(main_1600, Vector2(1600, 1000)), "shop_fang_song_1600x1000_crop.png")

	# 宝箱候选卡（复用商店宽卡、字体跟随商店仿宋）。
	var pieces := {}
	for piece_id in ["ink_dragon", "jade_warden", "mu_nie"]:
		pieces[piece_id] = _config().get_piece(piece_id)
	main_1600._chest_reward.layout_for(Vector2(1600, 1000), 1.0)
	main_1600._chest_reward.show_choices(4, ["ink_dragon", "jade_warden", "mu_nie"], pieces)
	await create_timer(0.5).timeout
	var chest_image := root.get_texture().get_image()
	_save_image(chest_image, "shop_fang_song_chest_1600x1000.png")
	var chest_panel: Rect2 = main_1600._chest_reward._panel.get_global_rect()
	_save_region(chest_image, chest_panel.grow(16.0), "shop_fang_song_chest_cards.png")
	main_1600._chest_reward.hide_overlay()

	# 1366×768：合成设计尺寸，检查镜像第 2/4 格、锁定按钮与金币牌不挤不裁。
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1366, 768)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var main_1366 = await _spawn_main(viewport)
	await RenderingServer.frame_post_draw
	var image_1366 := viewport.get_texture().get_image()
	_save_image(image_1366, "shop_fang_song_1366x768.png")
	var crop_1366 := _shop_area(main_1366, Vector2(1366, 768))
	_save_region(image_1366, crop_1366, "shop_fang_song_1366x768_crop.png")
	_save_zoom(image_1366, crop_1366, 3, "shop_fang_song_1366x768_zoom.png")
	quit(0)


func _spawn_main(parent: Node):
	var scene: PackedScene = load("res://main.tscn")
	var main = scene.instantiate()
	parent.add_child(main)
	await process_frame
	await process_frame
	var state = main._local_turn_flow.director.state
	var player = state.get_player("player")
	player.gold = 100
	player.shop_level = 5
	player.shop_slots = SLOT_PIECES.duplicate(true)
	main._sync_all()
	await create_timer(0.8).timeout
	return main


func _config():
	return root.get_node_or_null("ConfigDB")


func _shop_area(main, screen: Vector2) -> Rect2:
	var rect: Rect2 = main._shop.panel_rect()
	if is_instance_valid(main._gold_purse) and main._gold_purse.visible:
		rect = rect.merge(Rect2(main._gold_purse.position, main._gold_purse.size))
	rect = rect.grow(10.0)
	return rect.intersection(Rect2(Vector2.ZERO, screen))


func _save_image(image: Image, file_name: String) -> void:
	var path := ProjectSettings.globalize_path(OUT_DIR.path_join(file_name))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var error := image.save_png(path)
	print("SNAPSHOT %s error=%s" % [path, str(error)])


func _save_region(image: Image, region: Rect2, file_name: String) -> void:
	var crop := Rect2i(region).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	if crop.size.x <= 0 or crop.size.y <= 0:
		_fail("empty crop for %s" % file_name)
		return
	_save_image(image.get_region(crop), file_name)


func _save_zoom(image: Image, region: Rect2, factor: int, file_name: String) -> void:
	var crop := Rect2i(region).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	if crop.size.x <= 0 or crop.size.y <= 0:
		_fail("empty zoom crop for %s" % file_name)
		return
	var part := image.get_region(crop)
	part.resize(part.get_width() * factor, part.get_height() * factor, Image.INTERPOLATE_NEAREST)
	_save_image(part, file_name)


func _fail(message: String) -> void:
	printerr("shop font preview FAIL: " + message)
	quit(1)
