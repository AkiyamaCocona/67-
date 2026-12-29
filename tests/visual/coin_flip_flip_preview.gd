extends SceneTree

## 卵神抛硬币「翻面连帧」视觉预览（D1–D8，真实渲染，不要加 --headless）：
## 1366×768 真实主场景 FX（墨框盘）：上排 heads 结果（×3）、下排 tails 结果（÷3）；
## 帧：0.00 / 0.10 / 0.20 / 0.30 / 0.35 / 0.42 / 0.485 / 0.52 / 0.62 / 0.80 / 1.06 / 1.26 / 1.30。
## 用法：F:\godot\Godot_v4.7-stable_win64_console.exe --path . -s tests/visual/coin_flip_flip_preview.gd
## 产物（preview/，图片不进 git）：
## - coin_flip_flip_frames_1366x768.png：两面结果 × 13 关键帧（含 0.485 边立 / 侧壁、0.35 非结果面全宽、
##   0.62 结果面全宽 + 结果组 0 起淡入、0.80 全显、1.06 仍全显、1.26 全显结束、1.30 淡出中）；
## - coin_flip_flip_edge_zoom.png：0.485 过边立（侧壁）放大 4× 对照（heads / tails）；
## - coin_flip_flip_flip180.png：180° 翻转视角 0.62 帧（铜钱 / 结果牌与倍率字 / 侧壁不旋转）。

const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const FX := preload("res://scripts/board/coin_flip_fx.gd")
const ART := preload("res://scripts/art/coin_flip_art.gd")
const RIM := preload("res://scripts/art/coin_flip_rim_art.gd")

const OUT_DIR := "res://preview"
const LUAN_ID := "preview_luan_shen"
const LUAN_CELL := Vector2i(3, 6)
const TARGET_ID := "preview_target"
const TARGET_CELL := Vector2i(3, 4)
const FRAMES := [0.00, 0.10, 0.20, 0.30, 0.35, 0.42, 0.485, 0.52, 0.62, 0.80, 1.06, 1.26, 1.30]
const STATES := [
	{"kind": "grow", "result": "heads", "num": 3, "den": 1},
	{"kind": "shrink", "result": "tails", "num": 1, "den": 3},
]
const CROP_PAD_CELLS := 0.45
const EDGE_ZOOM := 4


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1366, 768)
	var scene: PackedScene = load("res://main.tscn")
	var main = scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	main._finish_entrance()
	main._set_board_style(0, false)
	await process_frame
	await process_frame
	var state = main._current_match_state()
	var config = root.get_node_or_null("ConfigDB")
	if state == null or config == null:
		push_error("preview: missing state / ConfigDB")
		quit(1)
		return
	_add_unit(state, config, LUAN_ID, "luan_shen", "player", LUAN_CELL)
	_add_unit(state, config, TARGET_ID, "ink_blade", "enemy", TARGET_CELL)
	main._sync_all()
	await process_frame
	await process_frame
	var board = main._board
	var cell: float = board.cell_global_rect(LUAN_CELL).size.x
	var luan_rect: Rect2 = board.cell_global_rect(LUAN_CELL)
	var target_rect: Rect2 = board.cell_global_rect(TARGET_CELL)
	var box: Rect2 = luan_rect.merge(target_rect).grow(cell * CROP_PAD_CELLS)
	var rows: Array = []
	var edge_tiles: Array = []
	for st in STATES:
		var tiles: Array = []
		for t in FRAMES:
			var shot: Dictionary = await _capture(main, board, st, float(t), box)
			tiles.append(shot["crop"])
			if t in [0.0, 0.35, 0.485, 0.62, 1.06, 1.26, 1.30]:
				_print_frame(st, float(t))
			if is_equal_approx(float(t), 0.485):
				var tight: Rect2 = target_rect.grow(cell * 0.15)
				var edge_shot: Dictionary = await _capture(main, board, st, 0.485, tight)
				var img: Image = edge_shot["crop"]
				img.resize(img.get_width() * EDGE_ZOOM, img.get_height() * EDGE_ZOOM,
					Image.INTERPOLATE_NEAREST)
				edge_tiles.append(img)
		rows.append(_compose_sheet(tiles, FRAMES.size()))
	_save_image(_compose_sheet(rows, 1), "coin_flip_flip_frames_1366x768.png")
	_save_image(_compose_sheet(edge_tiles, 2), "coin_flip_flip_edge_zoom.png")
	await _capture_flip180(main, board)
	main.queue_free()
	await process_frame
	await process_frame
	print("COIN_FLIP_FLIP preview: OK")
	quit(0)


func _print_frame(st: Dictionary, t: float) -> void:
	var result := str(st["result"])
	var spin := ART.spin_angle(t, result)
	print("  %s t=%.3f spin=%.2fπ face=%-5s squash=%.3f rim=%.2f result_alpha=%.2f" % [
		result, t, spin / PI, ART.face_at(spin), ART.squash_for(spin),
		RIM.rim_alpha(ART.squash_for(spin)), FX.result_alpha(t),
	])


func _capture_flip180(main, board) -> void:
	board.set_board_flip(true)
	main._sync_all()
	await process_frame
	await process_frame
	var cell: float = board.cell_global_rect(LUAN_CELL).size.x
	var luan_rect: Rect2 = board.cell_global_rect(LUAN_CELL)
	var target_rect: Rect2 = board.cell_global_rect(TARGET_CELL)
	var box: Rect2 = luan_rect.merge(target_rect).grow(cell * CROP_PAD_CELLS)
	var tiles: Array = []
	for st in STATES:
		var shot: Dictionary = await _capture(main, board, st, 0.62, box)
		tiles.append(shot["crop"])
		print("  flip180 %s fx.rotation=%.4f (must stay 0)" % [str(st["result"]), shot["rotation"]])
	_save_image(_compose_sheet(tiles, 2), "coin_flip_flip_flip180.png")
	board.set_board_flip(false)
	main._sync_all()
	await process_frame


func _add_unit(state, config, unit_id: String, def_id: String, side: String, cell: Vector2i) -> void:
	var data: Dictionary = config.get_piece(def_id)
	if data.is_empty():
		return
	var unit = BattleUnitScript.new()
	unit.setup_from_data(unit_id, def_id, data, side, cell, 1)
	unit.entered_board_this_turn = false
	unit.entry_seq = state.next_entry_seq()
	state.board.place(unit_id, cell)
	state.get_player(side).add_unit(unit)


func _capture(main, board, st: Dictionary, time: float, box: Rect2) -> Dictionary:
	var fx = FX.new()
	board.add_fx(fx)
	var cell_global: Vector2 = board.cell_global_center(TARGET_CELL)
	var rect: Rect2 = board.cell_global_rect(TARGET_CELL)
	var luan_center: Vector2 = board.unit_global_center(LUAN_ID)
	var target_center: Vector2 = board.unit_global_center(TARGET_ID)
	var from_global: Vector2 = board.unit_edge_point(LUAN_ID, target_center - luan_center)
	var num := int(st["num"])
	var den := int(st["den"])
	fx.play(
		board, cell_global, rect.size.x, str(st["result"]),
		ART.multiplier_text(num, den), from_global,
		{"morph_unit_id": LUAN_ID, "morph_kind": str(st["kind"]), "num": num, "den": den}
	)
	fx.set_process(false)
	fx._t = time
	fx._apply_morph()
	fx.queue_redraw()
	await process_frame
	await process_frame
	var rotation: float = fx.rotation
	var full: Image = root.get_texture().get_image()
	var crop := _crop_box(main, full, box)
	fx.cancel_play()
	await process_frame
	return {"crop": crop, "rotation": rotation}


func _crop_box(main, image: Image, box: Rect2) -> Image:
	var scale := Vector2(image.get_size()) / Vector2(main.size)
	var origin := box.position * scale
	var size := box.size * scale
	var img_size := Vector2(image.get_size())
	origin.x = clampf(origin.x, 0.0, maxf(0.0, img_size.x - size.x))
	origin.y = clampf(origin.y, 0.0, maxf(0.0, img_size.y - size.y))
	size.x = minf(size.x, img_size.x)
	size.y = minf(size.y, img_size.y)
	var region := Rect2i(
		int(round(origin.x)), int(round(origin.y)), int(round(size.x)), int(round(size.y))
	)
	return image.get_region(region)


func _compose_sheet(tiles: Array, cols: int) -> Image:
	if tiles.is_empty():
		return Image.create(1, 1, false, Image.FORMAT_RGBA8)
	var tile_w := 0
	var tile_h := 0
	for tile in tiles:
		tile_w = maxi(tile_w, (tile as Image).get_width())
		tile_h = maxi(tile_h, (tile as Image).get_height())
	var rows := int(ceil(float(tiles.size()) / float(maxi(1, cols))))
	var sheet := Image.create(tile_w * cols, tile_h * rows, false, (tiles[0] as Image).get_format())
	sheet.fill(Color("#141613"))
	for i in tiles.size():
		var tile: Image = tiles[i]
		sheet.blit_rect(tile, Rect2i(Vector2i.ZERO, tile.get_size()),
			Vector2i((i % cols) * tile_w, (i / cols) * tile_h))
	return sheet


func _save_image(image: Image, file_name: String) -> void:
	var path := ProjectSettings.globalize_path(OUT_DIR.path_join(file_name))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var error := image.save_png(path)
	print("PREVIEW %s error=%s size=%dx%d" % [path, str(error), image.get_width(), image.get_height()])
