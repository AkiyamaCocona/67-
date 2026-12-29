extends SceneTree

## 小雪 `xiaoxue` 外部插画 4 图接入的实渲染预览（不进 git 的图片输出到 preview/）：
## - 商店 5 格（含镜像第 2/4 格、圆牌 head 特写、整卡 shop_bg + 文字区宣纸渐隐）；
## - 备战席 1★/2★/3★ + 棋盘令牌 1★/2★/3★/2★ 召唤失调（真实 token.png + 星级牌 / 沙漏 / 「闪」印章 / 稀有度点）；
## - 介绍框 `full.png` 大图（悬停备战席 3★）。
## 用法（需要真实渲染，不能 --headless）：
##   F:\godot\Godot_v4.7-stable_win64_console.exe --path . -s tests/visual/xiaoxue_art_preview.gd
## 输出：preview/xiaoxue_*_preview*.png（preview 产物不进仓库）。

const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const StarRulesScript = preload("res://core/rules/star_rules.gd")

const OUT_DIR := "res://preview"
const SCREEN := Vector2i(1600, 1000)
const BENCH_ONE_STAR := 0
const BENCH_TWO_STAR := 1
const BENCH_THREE_STAR := 4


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
		{"piece_id": "xiaoxue", "star": 1},
		{"piece_id": "xiaoxue", "star": 1},
		{"piece_id": "xiaoxue", "star": 1},
		{"piece_id": "xiaoxue", "star": 1},
		{"piece_id": "xiaoxue", "star": 1},
	]
	player.set_bench_piece(BENCH_ONE_STAR, "xiaoxue", 1)
	player.set_bench_piece(BENCH_TWO_STAR, "xiaoxue", 2)
	player.set_bench_piece(BENCH_THREE_STAR, "xiaoxue", 3)
	_add_unit(state, config, "preview_xue_1", "xiaoxue", "player", Vector2i(1, 5), 1, false)
	_add_unit(state, config, "preview_xue_2", "xiaoxue", "player", Vector2i(2, 5), 2, false)
	_add_unit(state, config, "preview_xue_3", "xiaoxue", "player", Vector2i(3, 5), 3, false)
	_add_unit(state, config, "preview_xue_sick", "xiaoxue", "player", Vector2i(4, 5), 2, true)
	main._sync_all()
	await create_timer(0.6).timeout

	var board = main._board
	var image := root.get_texture().get_image()
	_save_image(image, "xiaoxue_art_preview_1600x1000.png")
	var shop_crop: Rect2 = main._shop.panel_rect()
	if main._shop.has_method("slot_global_rect"):
		shop_crop = shop_crop.merge(main._shop.slot_global_rect(4))
	for i in 8:
		shop_crop = shop_crop.merge(main._bench.slot_global_rect(i))
	_save_region(image, shop_crop.grow(12.0).intersection(Rect2(0, 0, 1600, 1000)), "xiaoxue_shop_bench_preview.png")
	var board_crop: Rect2 = board.cell_global_rect(Vector2i(1, 5))
	board_crop = board_crop.merge(board.cell_global_rect(Vector2i(4, 5)))
	_save_region(image, board_crop.grow(10.0), "xiaoxue_board_tokens_preview.png")

	# 介绍框完整大图：悬停备战席 3★。
	main._bench._hits[BENCH_THREE_STAR].mouse_entered.emit()
	await create_timer(0.7).timeout
	var info_image := root.get_texture().get_image()
	_save_image(info_image, "xiaoxue_info_full_preview.png")
	var panel: Rect2 = main._piece_info.panel_rect()
	_save_region(info_image, panel.grow(24.0).intersection(Rect2(0, 0, 1600, 1000)), "xiaoxue_info_close_preview.png")
	main._bench._hits[BENCH_THREE_STAR].mouse_exited.emit()
	await create_timer(0.25).timeout
	print("xiaoxue art preview: OK")
	quit(0)


func _add_unit(
	state, config, unit_id: String, def_id: String, side: String,
	cell: Vector2i, star: int, sick: bool
) -> void:
	var data: Dictionary = config.get_piece(def_id)
	if data.is_empty():
		return
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, def_id, data, side, cell, star)
	StarRulesScript.apply_to_unit(unit, data, state.star_scaling)
	unit.entered_board_this_turn = sick
	unit.summoned_this_turn = sick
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
	push_error("xiaoxue art preview FAIL: " + message)
	print("xiaoxue art preview FAIL: " + message)
	quit(1)
