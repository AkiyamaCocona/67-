extends SceneTree

## 卵神抛硬币「结果文字 + 倍率文字醒目化」视觉预览（真实渲染，不要加 --headless）：
## - coin_flip_result_1366x768.png / _1600x1000.png：六套盘面（净涂 / 墨框 / 厚涂 / 墨莲 / 敦煌 / 素面）
##   × 正(×3) / 反(÷3) × 帧 0.64（淡入中）/ 0.70（pop 峰）/ 0.80（全显）/ 1.06（全显）/ 1.30（淡出中）；
## - coin_flip_result_flip180.png：180° 翻转视角 0.80 帧（底衬/文字不旋转）；
## - coin_flip_result_old_vs_new_1366x768.png：旧版 / 上一版 / 新版 三列对照（净涂·墨框 × 正/反）；
## - coin_flip_result_avoid_1366x768.png：还原截图场景（墨框盘，上下相邻两棋子：卵神在下、被攻击单位在上）——
##   左：铜钱落上方格（牌避让到上方空位）、右：铜钱落下方格（牌落在下方空位），均不遮挡两枚棋子。
## 用法：F:\godot\Godot_v4.7-stable_win64_console.exe --path . -s tests/visual/coin_flip_result_preview.gd

const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const FX := preload("res://scripts/board/coin_flip_fx.gd")
const ART := preload("res://scripts/art/coin_flip_art.gd")
const RESULT := preload("res://scripts/art/coin_flip_result_art.gd")
const PALETTE := preload("res://scripts/art/coin_flip_tails_palette.gd")

const OUT_DIR := "res://preview"
const LUAN_ID := "preview_luan_shen"
const LUAN_CELL := Vector2i(3, 6)
const TARGET_ID := "preview_target"
const TARGET_CELL := Vector2i(3, 4)
const STYLE_ORDER := [
	{"index": 5, "name": "净涂"},
	{"index": 0, "name": "墨框"},
	{"index": 4, "name": "厚涂"},
	{"index": 3, "name": "墨莲"},
	{"index": 2, "name": "敦煌"},
	{"index": 1, "name": "素面"},
]
const STATES := [
	{"result": "heads", "num": 3, "den": 1, "kind": "grow", "mult": "×3"},
	{"result": "tails", "num": 1, "den": 3, "kind": "shrink", "mult": "÷3"},
]
const FRAMES := [0.64, 0.70, 0.80, 1.06, 1.30]
const CROP_HALF_W := 0.85
const CROP_TOP_CELLS := 0.78
const CROP_BOTTOM_CELLS := 1.62


class OldOverlay extends Control:
	var draw_fn: Callable

	func _draw() -> void:
		if draw_fn.is_valid():
			draw_fn.call(self)


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var bgs := ["#262c31", "#c4b795", "#efe5cc", "#b04a2e", "#8e938c"]
	for hex in bgs:
		var bg := Color(hex)
		var eff: Color = bg.lerp(RESULT.RIBBON_FILL, RESULT.RIBBON_CORE_ALPHA)
		print("RESULT_PREVIEW bg=%s eff=%s grow=%.2f shrink=%.2f fallback=%.2f" % [
			hex, eff.to_html(false),
			PALETTE.contrast_ratio(RESULT.GROW_INK, eff),
			PALETTE.contrast_ratio(RESULT.SHRINK_INK, eff),
			PALETTE.contrast_ratio(RESULT.MULT_FALLBACK_INK, eff),
		])
	await _run_resolution(Vector2i(1366, 768), "1366x768", true)
	await _run_resolution(Vector2i(1600, 1000), "1600x1000", false)
	await _capture_avoid_scene()
	print("COIN_FLIP_RESULT preview: OK")
	quit(0)


## 还原实机截图场景：上下相邻两枚棋子（上=被攻击单位、下=卵神），铜钱落上方 / 下方各截一帧。
func _capture_avoid_scene() -> void:
	root.size = Vector2i(1366, 768)
	var main = load("res://main.tscn").instantiate()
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
		return
	var upper := Vector2i(3, 4)
	var lower := Vector2i(3, 5)
	_add_unit(state, config, LUAN_ID, "luan_shen", "player", lower)
	_add_unit(state, config, TARGET_ID, "ink_blade", "enemy", upper)
	main._sync_all()
	await process_frame
	await process_frame
	var board = main._board
	var cell: float = board.cell_global_rect(upper).size.x
	var c_upper: Vector2 = board.cell_global_center(upper)
	var box := Rect2(c_upper.x - cell * 2.45, c_upper.y - cell * 1.6, cell * 4.9, cell * 4.0)
	var tiles: Array = []
	var st_a := {"result": "heads", "num": 3, "den": 1, "kind": "grow", "mult": "×3"}
	var shot_a: Dictionary = await _capture_fx(main, board, st_a, 0.80, box, upper, LUAN_ID)
	tiles.append(shot_a["crop"])
	var st_b := {"result": "tails", "num": 1, "den": 3, "kind": "shrink", "mult": "÷3"}
	var shot_b: Dictionary = await _capture_fx(main, board, st_b, 0.80, box, lower, TARGET_ID)
	tiles.append(shot_b["crop"])
	_save_image(_compose_sheet(tiles, 2), "coin_flip_result_avoid_1366x768.png")
	main.queue_free()
	await process_frame
	await process_frame


func _run_resolution(target: Vector2i, tag: String, extras: bool) -> void:
	root.size = target
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	main._finish_entrance()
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
	var cell: float = board.cell_global_rect(TARGET_CELL).size.x
	var box := _cell_box(board)
	var rows: Array = []
	for style in STYLE_ORDER:
		main._set_board_style(int(style["index"]), false)
		await process_frame
		await process_frame
		for st in STATES:
			var tiles: Array = []
			for t in FRAMES:
				var shot: Dictionary = await _capture_fx(main, board, st, float(t), box)
				tiles.append(shot["crop"])
			rows.append(_compose_sheet(tiles, FRAMES.size()))
	_save_image(_compose_sheet(rows, 1), "coin_flip_result_%s.png" % tag)
	if extras:
		await _capture_comparisons(main, board, cell, box)
		await _capture_flip180(main, board)
	main.queue_free()
	await process_frame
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


func _cell_box(board) -> Rect2:
	var center: Vector2 = board.cell_global_center(TARGET_CELL)
	var cell: float = board.cell_global_rect(TARGET_CELL).size.x
	return Rect2(
		center.x - cell * CROP_HALF_W, center.y - cell * CROP_TOP_CELLS,
		cell * CROP_HALF_W * 2.0, cell * (CROP_TOP_CELLS + CROP_BOTTOM_CELLS)
	)


func _capture_fx(
	main, board, st: Dictionary, time: float, box: Rect2,
	landing_cell := TARGET_CELL, roller_id := LUAN_ID
) -> Dictionary:
	var fx = FX.new()
	board.add_fx(fx)
	var cell_global: Vector2 = board.cell_global_center(landing_cell)
	var rect: Rect2 = board.cell_global_rect(landing_cell)
	var from_global := Vector2(-1.0, -1.0)
	if roller_id != "" and board.has_method("unit_global_center") and board.has_method("unit_edge_point"):
		var roller_center: Vector2 = board.unit_global_center(roller_id)
		var dir := cell_global - roller_center
		if roller_center != Vector2.ZERO and dir != Vector2.ZERO:
			from_global = board.unit_edge_point(roller_id, dir)
	fx.play(board, cell_global, rect.size.x, str(st["result"]), str(st["mult"]), from_global, {
		"morph_unit_id": roller_id, "morph_kind": str(st["kind"]),
		"num": int(st["num"]), "den": int(st["den"]),
	})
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


func _capture_overlay(main, board, cell: float, st: Dictionary, box: Rect2, draw_fn: Callable) -> Image:
	var overlay := OldOverlay.new()
	overlay.draw_fn = func(canvas: CanvasItem) -> void:
		draw_fn.call(canvas, board, cell, st)
	root.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	await process_frame
	var full: Image = root.get_texture().get_image()
	var crop := _crop_box(main, full, box)
	overlay.queue_free()
	await process_frame
	return crop


## 旧版视觉复刻（仅对照复刻，非生产路径）：无底衬、0.26w/0.20w 字号、0.42w/0.72w 基线、
## 倍率亮粉彩 TINT + 深墨 0.12fs 描边。
func _draw_old_visual(canvas: CanvasItem, board, cell: float, st: Dictionary) -> void:
	var center: Vector2 = board.cell_global_center(TARGET_CELL)
	var width := cell * 1.5
	var font := ART.coin_font()
	var coin_state := ART.coin_state(0.80, center, center, false, cell, str(st["result"]))
	ART.draw_coin(
		canvas, center + (coin_state["offset"] as Vector2), float(coin_state["radius"]),
		float(coin_state["spin"]), float(coin_state["glow"]), font, 1.0
	)
	var text_x := center.x - width * 0.5
	var label_size := maxf(12.0, width * 0.26)
	var mult_size := maxf(11.0, width * 0.20)
	var label := "正 面" if str(st["result"]) == "heads" else "反 面"
	canvas.draw_string(
		font, Vector2(text_x, center.y + width * 0.42), label,
		HORIZONTAL_ALIGNMENT_CENTER, width, label_size, Color("#a64230")
	)
	var tint := Color("#f2c659") if int(st["num"]) > int(st["den"]) else Color("#9fb0ab")
	var mpos := Vector2(text_x, center.y + width * 0.72)
	var outline := maxi(2, int(round(mult_size * 0.12)))
	canvas.draw_string_outline(
		font, mpos, str(st["mult"]), HORIZONTAL_ALIGNMENT_CENTER, width,
		int(round(mult_size)), outline, Color("#242b24")
	)
	canvas.draw_string(
		font, mpos, str(st["mult"]), HORIZONTAL_ALIGNMENT_CENTER, width, mult_size, tint
	)


## 上一版视觉复刻（仅对照复刻，非生产路径）：不透明宣纸牌 + 红字「正 面 / 反 面」+ 分隔线 + 粗边框。
func _draw_prev_visual(canvas: CanvasItem, board, cell: float, st: Dictionary) -> void:
	var center: Vector2 = board.cell_global_center(TARGET_CELL)
	var width := cell * 1.5
	var font := ART.coin_font()
	var coin_state := ART.coin_state(0.80, center, center, false, cell, str(st["result"]))
	ART.draw_coin(
		canvas, center + (coin_state["offset"] as Vector2), float(coin_state["radius"]),
		float(coin_state["spin"]), float(coin_state["glow"]), font, 1.0
	)
	var rect := Rect2(center.x - width * 0.5, center.y + width * 0.29, width, width * 0.689)
	var radius := width * 0.06
	_draw_prev_plate(canvas, rect, radius, width)
	canvas.draw_string(
		font, Vector2(center.x - width * 0.5, center.y + width * 0.60),
		"正 面" if str(st["result"]) == "heads" else "反 面",
		HORIZONTAL_ALIGNMENT_CENTER, width, maxf(12.0, width * 0.32), Color("#a64230")
	)
	var dy := center.y + width * 0.66
	var half := width * 0.25
	canvas.draw_line(Vector2(center.x - half, dy), Vector2(center.x + half, dy),
		Color(0.541, 0.416, 0.165, 0.60), maxf(1.0, width * 0.007), true)
	_draw_prev_mult(canvas, center, width, font, st)


func _draw_prev_mult(canvas: CanvasItem, center: Vector2, width: float, font: Font, st: Dictionary) -> void:
	var fs := maxf(11.0, width * 0.26)
	var mpos := Vector2(center.x - width * 0.5, center.y + width * 0.904)
	var ink: Color = ART.mult_color(int(st["num"]), int(st["den"]))
	var outline := RESULT.mult_outline_color(ink)
	canvas.draw_string_outline(font, mpos, str(st["mult"]), HORIZONTAL_ALIGNMENT_CENTER, width,
		int(round(fs)), maxi(1, int(round(fs * 0.06))), outline)
	canvas.draw_string(font, mpos, str(st["mult"]), HORIZONTAL_ALIGNMENT_CENTER, width, fs, ink)


func _draw_prev_plate(canvas: CanvasItem, rect: Rect2, radius: float, width: float) -> void:
	var pts := RESULT._rounded_rect(rect, radius)
	canvas.draw_colored_polygon(pts, Color("#f4edda", 0.97))
	canvas.draw_line(Vector2(rect.position.x + radius, rect.position.y + 1.0),
		Vector2(rect.end.x - radius, rect.position.y + 1.0), Color("#fdf8ea", 0.70), 1.0, true)
	var edge := PackedVector2Array(pts)
	edge.append(pts[0])
	canvas.draw_polyline(edge, Color("#2a2520", 0.70), maxf(1.0, width * 0.008), true)
	var inner := RESULT._rounded_rect(rect.grow(-width * 0.018), radius - width * 0.018)
	var inner_edge := PackedVector2Array(inner)
	inner_edge.append(inner[0])
	canvas.draw_polyline(inner_edge, Color("#8a6a2a", 0.85), maxf(1.0, width * 0.010), true)


func _capture_comparisons(main, board, cell: float, box: Rect2) -> void:
	var rows: Array = []
	for style_index in [5, 0]:
		main._set_board_style(style_index, false)
		await process_frame
		await process_frame
		for st in STATES:
			var new_shot: Dictionary = await _capture_fx(main, board, st, 0.80, box)
			var prev_crop: Image = await _capture_overlay(main, board, cell, st, box, Callable(self, "_draw_prev_visual"))
			var old_crop: Image = await _capture_overlay(main, board, cell, st, box, Callable(self, "_draw_old_visual"))
			rows.append(_compose_sheet([old_crop, prev_crop, new_shot["crop"]], 3))
	_save_image(_compose_sheet(rows, 1), "coin_flip_result_old_vs_new_1366x768.png")


func _capture_flip180(main, board) -> void:
	board.set_board_flip(true)
	main._sync_all()
	await process_frame
	await process_frame
	var box := _cell_box(board)
	var tiles: Array = []
	for st in STATES:
		var shot: Dictionary = await _capture_fx(main, board, st, 0.80, box)
		tiles.append(shot["crop"])
		print("  flip180 %s fx.rotation=%.4f (must stay 0)" % [
			str(st["result"]), float(shot["rotation"]),
		])
	_save_image(_compose_sheet(tiles, 2), "coin_flip_result_flip180.png")
	board.set_board_flip(false)
	main._sync_all()
	await process_frame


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
