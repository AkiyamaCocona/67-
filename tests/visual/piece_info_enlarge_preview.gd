extends SceneTree

## 视觉自查：介绍框放大后的棋子图片（令牌金框 + 人物大图），同步覆盖所有普通棋子。
## 猴哥（full.png 人物大图）/ 目涅（矢量令牌回退）/ 墨渊龙将（5★ 令牌回退）/ 英雄对照；
## 1366×768 小屏另出一张猴哥。
## 用法（需要真实渲染，不要加 --headless）：
##   godot --path . -s tests/visual/piece_info_enlarge_preview.gd

const OUT_DIR := "res://preview"
const SLOT_PIECES := [
	{"piece_id": "monkey_king", "star": 1},
	{"piece_id": "mu_nie", "star": 2},
	{"piece_id": "ink_dragon", "star": 1},
]


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var main = await _spawn_main(root)
	var image := root.get_texture().get_image()

	for i in SLOT_PIECES.size():
		var piece_id: String = str(SLOT_PIECES[i]["piece_id"])
		await _show_shop(main, i)
		await RenderingServer.frame_post_draw
		image = root.get_texture().get_image()
		_save_image(image, "piece_info_enlarge_%s_1600x1000.png" % piece_id)
		_save_region(image, _panel_area(main), "piece_info_enlarge_%s_1600x1000_close.png" % piece_id)
		_hide(main)

	# 英雄对照（紧凑布局，令牌金框随之放大）。
	var hero_cell: Vector2i = main._board.hero_cell("player")
	main._board._tiles[hero_cell.y * 8 + hero_cell.x].mouse_entered.emit()
	await create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	image = root.get_texture().get_image()
	_save_image(image, "piece_info_enlarge_hero_1600x1000.png")
	_save_region(image, _panel_area(main), "piece_info_enlarge_hero_1600x1000_close.png")
	_hide(main)

	# 1366×768 小屏：猴哥，验证 ui 缩放下不溢出、不重叠。
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1366, 768)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var main_1366 = await _spawn_main(viewport)
	await _show_shop(main_1366, 0)
	await RenderingServer.frame_post_draw
	var image_1366 := viewport.get_texture().get_image()
	_save_image(image_1366, "piece_info_enlarge_monkey_king_1366x768.png")
	_save_region(image_1366, _panel_area(main_1366), "piece_info_enlarge_monkey_king_1366x768_close.png")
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


func _show_shop(main, index: int) -> void:
	var slot = main._shop._slots[index]
	slot._hit.mouse_entered.emit()
	await create_timer(0.5).timeout


func _hide(main) -> void:
	main._piece_info_wiring.hide_info()
	await create_timer(0.2).timeout


func _panel_area(main) -> Rect2:
	var rect: Rect2 = main._piece_info.panel_rect()
	return rect.grow(24.0)


func _save_image(image: Image, file_name: String) -> void:
	var path := ProjectSettings.globalize_path(OUT_DIR.path_join(file_name))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var error := image.save_png(path)
	print("SNAPSHOT %s error=%s" % [path, str(error)])


func _save_region(image: Image, region: Rect2, file_name: String) -> void:
	var crop := Rect2i(region).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	if crop.size.x <= 0 or crop.size.y <= 0:
		printerr("empty crop for %s" % file_name)
		return
	_save_image(image.get_region(crop), file_name)
