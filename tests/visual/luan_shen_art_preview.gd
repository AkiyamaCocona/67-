extends SceneTree

## 卵神 `luan_shen` 外部插画 4 槽位预览（真实渲染）：
## - 商店宽卡（普通格 + 镜像第 2/4 格）与备战席 1/2/3★；
## - 棋盘令牌 1/2/3★（真实 token.png）；
## - 介绍框 full.png 大图（悬停备战席 3★）；
## - 图片令牌上的抛硬币形变峰值（grow ×3 / shrink ÷3）局部特写。
## 用法（需要真实渲染，不要加 --headless）：
##   F:\godot\Godot_v4.7-stable_win64_console.exe --path . -s tests/visual/luan_shen_art_preview.gd
## 产物：preview/luan_shen_*_preview*.png（图片不进 git）

const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const StarRulesScript = preload("res://core/rules/star_rules.gd")
const FX := preload("res://scripts/board/coin_flip_fx.gd")
const ART := preload("res://scripts/art/coin_flip_art.gd")

const OUT_DIR := "res://preview"
const SCREEN := Vector2i(1600, 1000)
const LUAN_ID := "preview_luan_shen"
const LUAN_CELL := Vector2i(3, 6)
const TARGET_ID := "preview_target"
const TARGET_CELL := Vector2i(3, 4)


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = SCREEN
	var scene: PackedScene = load("res://main.tscn")
	var main = scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	main._finish_entrance()
	var state = main._current_match_state()
	var config = root.get_node_or_null("ConfigDB")
	if state == null or config == null:
		_fail("missing state / ConfigDB")
		return
	var player = state.get_player("player")
	player.gold = 100
	player.shop_level = 5
	player.shop_slots = [
		{"piece_id": "luan_shen", "star": 1},
		{"piece_id": "luan_shen", "star": 1},
		{"piece_id": "ink_blade", "star": 1},
		{"piece_id": "luan_shen", "star": 1},
		{"piece_id": "mu_nie", "star": 1},
	]
	for bench_plan in [[0, 1], [1, 2], [4, 3]]:
		player.set_bench_piece(int(bench_plan[0]), "luan_shen", int(bench_plan[1]))
	_add_unit(state, config, LUAN_ID, "luan_shen", "player", LUAN_CELL, 1)
	_add_unit(state, config, "preview_luan_2", "luan_shen", "player", Vector2i(1, 6), 2)
	_add_unit(state, config, "preview_luan_3", "luan_shen", "player", Vector2i(2, 6), 3)
	_add_unit(state, config, TARGET_ID, "ink_blade", "enemy", TARGET_CELL, 1)
	main._sync_all()
	await create_timer(0.6).timeout

	var board = main._board
	var image := root.get_texture().get_image()
	_save_image(image, "luan_shen_art_preview_1600x1000.png")
	var shop_crop: Rect2 = main._shop.panel_rect()
	if main._shop.has_method("slot_global_rect"):
		shop_crop = shop_crop.merge(main._shop.slot_global_rect(4))
	for i in 8:
		shop_crop = shop_crop.merge(main._bench.slot_global_rect(i))
	_save_region(image, shop_crop.grow(12.0).intersection(Rect2(0, 0, 1600, 1000)), "luan_shen_shop_bench_preview.png")
	var board_crop: Rect2 = board.cell_global_rect(Vector2i(1, 6))
	board_crop = board_crop.merge(board.cell_global_rect(Vector2i(3, 6)))
	_save_region(image, board_crop.grow(10.0), "luan_shen_board_tokens_preview.png")

	# 图片令牌上的形变峰值特写（grow / shrink）。
	await _freeze_morph_capture(main, board, LUAN_CELL, "grow", "heads", 3, 1, "luan_shen_token_morph_grow_preview.png")
	await _freeze_morph_capture(main, board, LUAN_CELL, "shrink", "tails", 1, 3, "luan_shen_token_morph_shrink_preview.png")

	# 介绍框（悬停备战席 3★ 卵神）。
	main._bench._hits[4].mouse_entered.emit()
	await create_timer(0.7).timeout
	var info_image := root.get_texture().get_image()
	_save_image(info_image, "luan_shen_info_full_preview.png")
	var panel: Rect2 = main._piece_info.panel_rect()
	_save_region(info_image, panel.grow(24.0).intersection(Rect2(0, 0, 1600, 1000)), "luan_shen_info_close_preview.png")
	main._bench._hits[4].mouse_exited.emit()
	await create_timer(0.25).timeout
	print("luan shen art preview: OK")
	quit(0)


func _freeze_morph_capture(main, board, cell: Vector2i, kind: String, result: String, num: int, den: int, file_name: String) -> void:
	var fx = FX.new()
	board.add_fx(fx)
	var cell_global: Vector2 = board.cell_global_center(TARGET_CELL)
	var rect: Rect2 = board.cell_global_rect(TARGET_CELL)
	var luan_center: Vector2 = board.unit_global_center(LUAN_ID)
	var target_center: Vector2 = board.unit_global_center(TARGET_ID)
	var from_global: Vector2 = board.unit_edge_point(LUAN_ID, target_center - luan_center)
	fx.play(
		board, cell_global, rect.size.x, result, ART.multiplier_text(num, den), from_global,
		{"morph_unit_id": LUAN_ID, "morph_kind": kind, "num": num, "den": den}
	)
	fx.set_process(false)
	fx._t = 0.62
	fx._apply_morph()
	fx.modulate.a = 1.0
	fx.queue_redraw()
	await process_frame
	await process_frame
	var image: Image = root.get_texture().get_image()
	_save_image(image, "luan_shen_token_morph_%s_peak_full.png" % kind)
	var cell_rect: Rect2 = board.cell_global_rect(cell)
	_save_region(image, cell_rect.grow(cell_rect.size.x * 0.15), file_name)
	fx.cancel_play()
	await process_frame


func _add_unit(state, config, unit_id: String, def_id: String, side: String, cell: Vector2i, star: int) -> void:
	var data: Dictionary = config.get_piece(def_id)
	if data.is_empty():
		return
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, def_id, data, side, cell, star)
	StarRulesScript.apply_to_unit(unit, data, state.star_scaling)
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.has_acted_this_turn = false
	unit.entry_seq = state.next_entry_seq()
	state.board.place(unit_id, cell)
	state.get_player(side).add_unit(unit)


func _save_image(image: Image, file_name: String) -> void:
	var path := ProjectSettings.globalize_path(OUT_DIR.path_join(file_name))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var error := image.save_png(path)
	print("PREVIEW %s error=%s size=%dx%d" % [path, str(error), image.get_width(), image.get_height()])


func _save_region(image: Image, region: Rect2, file_name: String) -> void:
	var img_size := Rect2(Vector2.ZERO, Vector2(image.get_size()))
	var clipped := region.intersection(img_size)
	if clipped.size.x < 1.0 or clipped.size.y < 1.0:
		return
	var rect := Rect2i(
		int(round(clipped.position.x)), int(round(clipped.position.y)),
		int(round(clipped.size.x)), int(round(clipped.size.y))
	)
	_save_image(image.get_region(rect), file_name)


func _fail(message: String) -> void:
	push_error("luan shen art preview FAIL: " + message)
	print("luan shen art preview FAIL: " + message)
	quit(1)
