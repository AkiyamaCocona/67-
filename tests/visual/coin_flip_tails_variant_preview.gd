extends SceneTree

## 反面「石阴」配色变体对照预览（真实渲染，不要加 --headless）：
## 行 = 现行暗铜（对照）/ 变体 1「灰」/ 变体 2「铜绿锈」；几何 / 时间轴完全不变，只换反面配色。
## 用法：F:\godot\Godot_v4.7-stable_win64_console.exe --path . -s tests/visual/coin_flip_tails_variant_preview.gd
## 产物（preview/，图片不进 git）：
## - coin_flip_tails_variants_sizes.png：三变体 48/59/77px 1:1 + 正面亮铜 77px 参照；
## - coin_flip_tails_variants_zoom.png：同三档 ×3 放大；
## - coin_flip_tails_variants_composite_1366x768.png：三行 × 四列（tails ×3/÷3 的 0.80 / 1.06）；
## - coin_flip_tails_<变体>_composite_1366x768.png：每变体单独一张（2×2：0.80/1.06 与 ×3/÷3）。

const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const FX := preload("res://scripts/board/coin_flip_fx.gd")
const ART := preload("res://scripts/art/coin_flip_art.gd")
const PALETTE := preload("res://scripts/art/coin_flip_tails_palette.gd")

const OUT_DIR := "res://preview"
const LUAN_ID := "preview_luan_shen"
const LUAN_CELL := Vector2i(3, 6)
const TARGET_ID := "preview_target"
const TARGET_CELL := Vector2i(3, 4)
const VARIANTS := [
	{"id": "copper", "label": "原暗铜（对照）"},
	{"id": "stone", "label": "变体 1「灰」定稿"},
	{"id": "verdigris", "label": "变体 2「铜绿锈」"},
]
const STATES := [
	{"kind": "grow", "result": "tails", "num": 3, "den": 1},
	{"kind": "shrink", "result": "tails", "num": 1, "den": 3},
]
const SIZES_PX := [48.0, 59.0, 77.0]
const SIZE_COLS_X := [360.0, 620.0, 880.0, 1250.0]
const ZOOM_COLS_X := [380.0, 700.0, 1020.0, 1400.0]
const SIZE_ROWS_Y := [290.0, 590.0, 865.0]
const ZOOM_ROWS_Y := [250.0, 555.0, 840.0]
const ZOOM := 3.0
const CROP_CELLS := 1.25
const SHEET := Vector2i(1600, 1000)


class Painter extends Control:
	var draw_fn: Callable

	func _draw() -> void:
		if draw_fn.is_valid():
			draw_fn.call(self)


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_print_palettes()
	await _paint_and_save(Callable(self, "_draw_sizes_sheet"), "coin_flip_tails_variants_sizes.png")
	await _paint_and_save(Callable(self, "_draw_zoom_sheet"), "coin_flip_tails_variants_zoom.png")
	await _run_composites()
	PALETTE.reset_variant()
	print("TAILS_VARIANT_PREVIEW OK")
	quit(0)


func _print_palettes() -> void:
	var heads_l := PALETTE.luma(PALETTE.COPPER)
	var heads_h := PALETTE.hue_deg(PALETTE.COPPER)
	for item in VARIANTS:
		var pal: Dictionary = PALETTE.palette(str(item["id"]))
		var base: Color = pal["base"]
		print("TAILS_VARIANT %s base=#%s luma=%.1f (heads %.1f, diff %+.1f) hue=%.0f° (heads %.0f°)" % [
			str(item["id"]), base.to_html(false), PALETTE.luma(base), heads_l,
			PALETTE.luma(base) - heads_l, PALETTE.hue_deg(base), heads_h,
		])


## ---------- 静态对照表：48 / 59 / 77px 1:1 与 ×3 放大 ----------

func _draw_paper_bg(canvas: CanvasItem, title: String, sub: String) -> void:
	canvas.draw_rect(Rect2(Vector2.ZERO, Vector2(SHEET)), Color("#e6d8bd"))
	for x in range(0, SHEET.x, 96):
		canvas.draw_line(Vector2(x, 0), Vector2(x, SHEET.y), Color(0.35, 0.28, 0.16, 0.10), 1.0)
	for y in range(0, SHEET.y, 96):
		canvas.draw_line(Vector2(0, y), Vector2(SHEET.x, y), Color(0.35, 0.28, 0.16, 0.10), 1.0)
	var font := ART.coin_font()
	canvas.draw_string(font, Vector2(44, 64), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 32, Color("#2b2418"))
	canvas.draw_string(font, Vector2(44, 104), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("#6b5a3c"))


func _draw_sizes_sheet(canvas: CanvasItem) -> void:
	_draw_paper_bg(
		canvas,
		"反面「石阴」配色变体对照 · 48 / 59 / 77 px 真实尺寸 1:1（+ 正面亮铜参照）",
		"每行：变体名 → 反面 48 / 59 / 77 px → 正面亮铜 77 px；几何（8 缺口 / 断环 / 菱形孔 / 裂纹 / 碎三角）不变"
	)
	var font := ART.coin_font()
	for r in VARIANTS.size():
		_draw_variant_row(canvas, font, str(VARIANTS[r]["id"]), str(VARIANTS[r]["label"]),
			SIZE_ROWS_Y[r], SIZE_COLS_X, 1.0, true)
	_draw_column_headers(canvas, font, SIZE_COLS_X, 148.0, "48px", "59px", "77px", "正面亮铜 77px")


func _draw_zoom_sheet(canvas: CanvasItem) -> void:
	_draw_paper_bg(
		canvas,
		"反面「石阴」配色变体对照 · 48 / 59 / 77 px ×3 放大",
		"检查残石缺口 / 4 段断环 / 菱形孔 / 主裂纹与支裂 / 4 碎三角 / 内阴影在三种配色下是否清晰"
	)
	var font := ART.coin_font()
	for r in VARIANTS.size():
		_draw_variant_row(canvas, font, str(VARIANTS[r]["id"]), str(VARIANTS[r]["label"]),
			ZOOM_ROWS_Y[r], ZOOM_COLS_X, ZOOM, true)
	_draw_column_headers(canvas, font, ZOOM_COLS_X, 136.0, "48px ×3", "59px ×3", "77px ×3", "正面亮铜 77px ×3")


func _draw_column_headers(
	canvas: CanvasItem, font: Font, cols: Array, y: float,
	c0: String, c1: String, c2: String, c3: String
) -> void:
	var labels := [c0, c1, c2, c3]
	for i in range(cols.size()):
		canvas.draw_string(
			font, Vector2(float(cols[i]) - 140.0, y), str(labels[i]),
			HORIZONTAL_ALIGNMENT_CENTER, 280.0, 20, Color("#6b5a3c")
		)


func _draw_variant_row(
	canvas: CanvasItem, font: Font, variant: String, label: String,
	row_y: float, cols: Array, zoom: float, with_heads_ref: bool
) -> void:
	PALETTE.set_variant(variant)
	canvas.draw_string(font, Vector2(28, row_y + 8.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("#2b2418"))
	for i in range(SIZES_PX.size()):
		var r := float(SIZES_PX[i]) * 0.5 * zoom
		var tails_spin := ART.spin_angle(0.62, "tails")
		ART.draw_coin(canvas, Vector2(float(cols[i]), row_y), r, tails_spin, 0.0, font, 1.0)
		var tag := "%dpx" % int(SIZES_PX[i]) + (" ×3" if zoom > 1.0 else "")
		canvas.draw_string(
			font, Vector2(float(cols[i]) - 100.0, row_y + r + 30.0), tag,
			HORIZONTAL_ALIGNMENT_CENTER, 200.0, 18, Color("#6b5a3c")
		)
	if with_heads_ref and cols.size() > 3:
		var rr := float(SIZES_PX[2]) * 0.5 * zoom
		var heads_spin := ART.spin_angle(0.62, "heads")
		ART.draw_coin(canvas, Vector2(float(cols[3]), row_y), rr, heads_spin, 0.0, font, 1.0)
		var ref_tag := "正面亮铜 77px" + (" ×3" if zoom > 1.0 else "")
		canvas.draw_string(
			font, Vector2(float(cols[3]) - 130.0, row_y + rr + 30.0), ref_tag,
			HORIZONTAL_ALIGNMENT_CENTER, 260.0, 18, Color("#6b5a3c")
		)
	PALETTE.reset_variant()


func _paint_and_save(fn: Callable, file_name: String) -> void:
	root.size = SHEET
	var painter := Painter.new()
	painter.size = Vector2(SHEET)
	painter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	painter.draw_fn = fn
	root.add_child(painter)
	await process_frame
	await process_frame
	_save_image(root.get_texture().get_image(), file_name)
	painter.queue_free()
	await process_frame


## ---------- 1366×768 真实主场景（墨框盘）：tails ×3 / ÷3 在 0.80（全显）/ 1.06（红字保持） ----------

func _run_composites() -> void:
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
	var luan_rect: Rect2 = board.cell_global_rect(LUAN_CELL)
	var target_rect: Rect2 = board.cell_global_rect(TARGET_CELL)
	var box: Rect2 = luan_rect.merge(target_rect).grow(luan_rect.size.x * CROP_CELLS)
	var compare_rows: Array = []
	for item in VARIANTS:
		PALETTE.set_variant(str(item["id"]))
		await process_frame
		var t080_grow: Dictionary = await _capture(main, board, STATES[0], 0.80, box)
		var t080_shrink: Dictionary = await _capture(main, board, STATES[1], 0.80, box)
		var t106_grow: Dictionary = await _capture(main, board, STATES[0], 1.06, box)
		var t106_shrink: Dictionary = await _capture(main, board, STATES[1], 1.06, box)
		var row_a := _compose_sheet([t080_grow["crop"], t106_grow["crop"]], 2)
		var row_b := _compose_sheet([t080_shrink["crop"], t106_shrink["crop"]], 2)
		_save_image(_compose_sheet([row_a, row_b], 1),
			"coin_flip_tails_%s_composite_1366x768.png" % str(item["id"]))
		compare_rows.append(_compose_sheet([
			t080_grow["crop"], t080_shrink["crop"], t106_grow["crop"], t106_shrink["crop"],
		], 4))
	PALETTE.reset_variant()
	_save_image(_compose_sheet(compare_rows, 1), "coin_flip_tails_variants_composite_1366x768.png")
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


func _capture(main, board, state: Dictionary, time: float, box: Rect2) -> Dictionary:
	var fx = FX.new()
	board.add_fx(fx)
	var cell_global: Vector2 = board.cell_global_center(TARGET_CELL)
	var rect: Rect2 = board.cell_global_rect(TARGET_CELL)
	var luan_center: Vector2 = board.unit_global_center(LUAN_ID)
	var target_center: Vector2 = board.unit_global_center(TARGET_ID)
	var from_global: Vector2 = board.unit_edge_point(LUAN_ID, target_center - luan_center)
	var num := int(state["num"])
	var den := int(state["den"])
	fx.play(
		board, cell_global, rect.size.x, str(state["result"]),
		ART.multiplier_text(num, den), from_global,
		{"morph_unit_id": LUAN_ID, "morph_kind": str(state["kind"]), "num": num, "den": den}
	)
	fx.set_process(false)
	fx._t = time
	fx._apply_morph()
	fx.queue_redraw()
	await process_frame
	await process_frame
	var full: Image = root.get_texture().get_image()
	var crop := _crop_box(main, full, box)
	fx.cancel_play()
	await process_frame
	return {"full": full, "crop": crop}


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
