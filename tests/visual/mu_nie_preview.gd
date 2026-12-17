extends SceneTree

## 视觉自查：目涅（mu_nie）在商店宽卡（普通格 + 镜像第 2 格）、备战席 1/2/3★、
## 棋盘令牌 1/2/3★（含关键词印章「减」+ 数值）、拖拽影子与 3★ 介绍框。
## 用法（需要真实渲染，不要加 --headless）：
##   godot --path . -s tests/visual/mu_nie_preview.gd

const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const StarRulesScript = preload("res://core/rules/star_rules.gd")

const OUT_DIR := "res://preview"


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1600, 1000)
	var scene: PackedScene = load("res://main.tscn")
	var main = scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame

	var state = main._local_turn_flow.director.state
	var config = root.get_node_or_null("ConfigDB")
	if state == null or config == null:
		_fail("missing state/config")
		return

	var player = state.get_player("player")
	player.gold = 100
	player.shop_level = 5
	player.shop_slots = [
		{"piece_id": "mu_nie", "star": 1},
		{"piece_id": "mu_nie", "star": 1},
		{"piece_id": "ink_scribe", "star": 1},
		{"piece_id": "ink_dragon", "star": 1},
		{"piece_id": "ink_blade", "star": 1},
	]
	player.set_bench_piece(0, "mu_nie", 1)
	player.set_bench_piece(1, "mu_nie", 2)
	player.set_bench_piece(4, "mu_nie", 3)

	var mu_nie: Dictionary = config.get_piece("mu_nie")
	_add_unit(state, mu_nie, "player", "p_munie_1", Vector2i(0, 6), 1)
	_add_unit(state, mu_nie, "player", "p_munie_2", Vector2i(1, 6), 2)
	_add_unit(state, mu_nie, "player", "p_munie_3", Vector2i(2, 6), 3)
	_add_unit(state, mu_nie, "enemy", "e_munie_2", Vector2i(5, 1), 2)
	main._sync_all()
	await create_timer(0.6).timeout

	var image := root.get_texture().get_image()
	_save_image(image, "mu_nie_preview_1600x1000.png")

	# 商店 + 备战席特写。
	var crop: Rect2 = main._shop.panel_rect()
	if main._shop.has_method("slot_global_rect"):
		crop = crop.merge(main._shop.slot_global_rect(4))
	for i in 8:
		crop = crop.merge(main._bench.slot_global_rect(i))
	crop = crop.grow(12.0).intersection(Rect2(0, 0, 1600, 1000))
	_save_region(image, crop, "mu_nie_shop_bench_preview.png")

	# 棋盘令牌特写（1/2/3★ 目涅 + 关键词印章）。
	var board_crop: Rect2 = main._board.cell_global_rect(Vector2i(0, 6))
	board_crop = board_crop.merge(main._board.cell_global_rect(Vector2i(2, 6)))
	board_crop = board_crop.merge(main._board.cell_global_rect(Vector2i(5, 1)))
	_save_region(image, board_crop.grow(10.0), "mu_nie_board_tokens_preview.png")

	# 3★ 目涅介绍框。
	main._bench._hits[4].mouse_entered.emit()
	await create_timer(0.7).timeout
	var info_image := root.get_texture().get_image()
	_save_image(info_image, "mu_nie_info_3star_preview.png")
	var panel: Rect2 = main._piece_info.panel_rect()
	_save_region(info_image, panel.grow(24.0), "mu_nie_info_3star_close.png")
	main._bench._hits[4].mouse_exited.emit()
	await create_timer(0.25).timeout

	# 拖拽影子（商店 1★ 目涅）。
	main._drag_wiring.on_shop_drag_started(0)
	var drop_pos: Vector2 = main._board.cell_global_rect(Vector2i(3, 6)).get_center() + Vector2(36, -34)
	main._drop_wiring.on_drag_moved(drop_pos)
	await create_timer(0.4).timeout
	var drag_image := root.get_texture().get_image()
	_save_image(drag_image, "mu_nie_drag_ghost_preview.png")
	var ghost = main._drag_layer._ghost
	var ghost_rect := Rect2(drop_pos - Vector2(110, 110), Vector2(220, 220))
	if is_instance_valid(ghost):
		ghost_rect = ghost.get_global_rect().grow(24.0)
	_save_region(drag_image, ghost_rect, "mu_nie_drag_ghost_close.png")
	quit(0)


func _add_unit(state, data: Dictionary, side: String, unit_id: String, cell: Vector2i, star: int) -> void:
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, "mu_nie", data, side, cell, star)
	StarRulesScript.apply_to_unit(unit, data, state.star_scaling)
	state.get_player(side).add_unit(unit)
	state.board.place(unit_id, cell)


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


func _fail(message: String) -> void:
	printerr("mu_nie preview FAIL: " + message)
	quit(1)
