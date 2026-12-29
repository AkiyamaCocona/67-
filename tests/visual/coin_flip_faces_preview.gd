extends SceneTree

## 卵神铜钱两面美术区分（方案 A「卵阳 / 石阴」）视觉预览（真实渲染，不要加 --headless）：
## 用法：F:\godot\Godot_v4.7-stable_win64_console.exe --path . -s tests/visual/coin_flip_faces_preview.gd
## 产物（preview/，图片不进 git）：coin_flip_faces_sizes.png（48/59/77px 1:1 两面）/
## coin_flip_faces_zoom.png（×3 放大）/ coin_flip_faces_keyframes_<tag>.png（0.20–1.30 关键帧）/
## coin_flip_faces_flip180.png（180° 不旋转）/ coin_flip_faces_composite_<kind>_<tag>.png（主场景合成）/
## coin_flip_faces_scene_<kind>_<tag>.png（1366×768 整屏 grow / shrink）。

const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const FX := preload("res://scripts/board/coin_flip_fx.gd")
const ART := preload("res://scripts/art/coin_flip_art.gd")

const OUT_DIR := "res://preview"
const LUAN_ID := "preview_luan_shen"
const LUAN_CELL := Vector2i(3, 6)
const TARGET_ID := "preview_target"
const TARGET_CELL := Vector2i(3, 4)
const KEYFRAMES := [0.20, 0.35, 0.485, 0.62, 0.80, 1.06, 1.26, 1.30]
const STATES := [
	{"kind": "grow", "result": "heads", "num": 3, "den": 1},
	{"kind": "shrink", "result": "tails", "num": 1, "den": 3},
]
const SIZE_SHEET := Vector2i(1600, 1000)
const ZOOM_SHEET := Vector2i(1600, 1000)
const ZOOM := 3.0
const SIZES_PX := [48.0, 59.0, 77.0]
const SIZE_COLS_X := [430.0, 800.0, 1170.0]
const CROP_CELLS := 1.25


class Painter extends Control:
	var draw_fn: Callable

	func _draw() -> void:
		if draw_fn.is_valid():
			draw_fn.call(self)


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	print("COIN_FLIP_FACES duration=%.3f radius_ratio=%.3f coin_diam=%.2f cells" % [
		FX.DURATION, ART.COIN_RADIUS_RATIO, ART.COIN_RADIUS_RATIO * 2.0,
	])
	await _paint_and_save(SIZE_SHEET, Callable(self, "_draw_size_sheet"), "coin_flip_faces_sizes.png")
	await _paint_and_save(ZOOM_SHEET, Callable(self, "_draw_zoom_sheet"), "coin_flip_faces_zoom.png")
	await _run_main_capture(Vector2i(1366, 768), "1366x768", true)
	await _run_main_capture(Vector2i(1600, 1000), "1600x1000", false)
	print("COIN_FLIP_FACES preview: OK")
	quit(0)


## ---------- 48 / 59 / 77px 两面 1:1 与 ×3 放大对照 ----------

func _draw_paper_bg(canvas: CanvasItem, size: Vector2i, title: String, sub: String) -> void:
	canvas.draw_rect(Rect2(Vector2.ZERO, Vector2(size)), Color("#e6d8bd"))
	for x in range(0, size.x, 96):
		canvas.draw_line(Vector2(x, 0), Vector2(x, size.y), Color(0.35, 0.28, 0.16, 0.10), 1.0)
	for y in range(0, size.y, 96):
		canvas.draw_line(Vector2(0, y), Vector2(size.x, y), Color(0.35, 0.28, 0.16, 0.10), 1.0)
	var font := ART.coin_font()
	canvas.draw_string(font, Vector2(48, 72), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 36, Color("#2b2418"))
	canvas.draw_string(font, Vector2(48, 118), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("#6b5a3c"))


func _draw_size_sheet(canvas: CanvasItem) -> void:
	_draw_paper_bg(
		canvas, SIZE_SHEET,
		"卵神铜钱两面 · 方案 A「卵阳 / 石阴」· 真实尺寸 1:1（48 / 59 / 77 px）",
		"正面：亮铜 + 闭合双环 + 正方孔 + 阳文圆珠；反面（默认「灰」）：灰铜 + 残石缺口 + 断环 + 菱形孔 + 碎三角 + 裂纹"
	)
	var font := ART.coin_font()
	for row in [["heads", 320.0, "正面 卵阳"], ["tails", 690.0, "反面 石阴"]]:
		for i in range(SIZES_PX.size()):
			_draw_coin_with_label(canvas, font, row[0], Vector2(SIZE_COLS_X[i], row[1]),
				float(SIZES_PX[i]) * 0.5, "%s · %d px" % [row[2], int(SIZES_PX[i])])


func _draw_zoom_sheet(canvas: CanvasItem) -> void:
	_draw_paper_bg(
		canvas, ZOOM_SHEET,
		"卵神铜钱两面 · 48 / 59 / 77 px ×3 放大对照",
		"检查 6 条线索：明暗 / 外轮廓 / 外环 / 方孔形状 / 面纹 / 裂纹"
	)
	var font := ART.coin_font()
	for row in [["heads", 300.0, "正面 卵阳"], ["tails", 690.0, "反面 石阴"]]:
		for i in range(SIZES_PX.size()):
			_draw_coin_with_label(canvas, font, row[0], Vector2(SIZE_COLS_X[i], row[1]),
				float(SIZES_PX[i]) * 0.5 * ZOOM, "%s · %d px ×3" % [row[2], int(SIZES_PX[i])])


func _draw_coin_with_label(
	canvas: CanvasItem, font: Font, result: String, center: Vector2, r: float, label: String
) -> void:
	ART.draw_coin(canvas, center, r, ART.spin_angle(0.62, result), 0.0, font, 1.0)
	canvas.draw_string(
		font, Vector2(center.x - 150.0, center.y + r + 46.0), label,
		HORIZONTAL_ALIGNMENT_CENTER, 300.0, 24, Color("#2b2418")
	)


func _paint_and_save(size: Vector2i, fn: Callable, file_name: String) -> void:
	root.size = size
	var painter := Painter.new()
	painter.size = Vector2(size)
	painter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	painter.draw_fn = fn
	root.add_child(painter)
	await process_frame
	await process_frame
	var image: Image = root.get_texture().get_image()
	_save_image(image, file_name)
	painter.queue_free()
	await process_frame


## ---------- 真实主场景：关键帧 / 180° / 合成示意 ----------

func _run_main_capture(target: Vector2i, tag: String, full: bool) -> void:
	var main = await _build_scene(target)
	if main == null:
		return
	var board = main._board
	main._set_board_style(0, false)  # 墨框（最差可辨度盘面）
	await process_frame
	await process_frame
	var cell: float = board.cell_global_rect(Vector2i(0, 0)).size.x
	print("COIN_FLIP_FACES %s cell=%.2f coin_diam=%.2f px" % [
		tag, cell, cell * ART.COIN_RADIUS_RATIO * 2.0,
	])
	if full:
		await _capture_keyframes(main, board, tag)
		await _capture_flip(main, board)
	for state in STATES:
		var shot: Dictionary = await _capture_frame(main, board, state, 0.62)
		_save_image(shot["crop"], "coin_flip_faces_composite_%s_%s.png" % [str(state["kind"]), tag])
		if full:
			_save_image(shot["full"], "coin_flip_faces_scene_%s_%s.png" % [str(state["kind"]), tag])
	main.queue_free()
	await process_frame
	await process_frame


func _build_scene(target: Vector2i):
	root.size = target
	var scene: PackedScene = load("res://main.tscn")
	var main = scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	main._finish_entrance()
	var state = main._current_match_state()
	var config = root.get_node_or_null("ConfigDB")
	if state == null or config == null:
		push_error("preview: missing state / ConfigDB")
		return null
	_add_unit(state, config, LUAN_ID, "luan_shen", "player", LUAN_CELL)
	_add_unit(state, config, TARGET_ID, "ink_blade", "enemy", TARGET_CELL)
	main._sync_all()
	await process_frame
	await process_frame
	return main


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


func _capture_keyframes(main, board, tag: String) -> void:
	var luan_rect: Rect2 = board.cell_global_rect(LUAN_CELL)
	var target_rect: Rect2 = board.cell_global_rect(TARGET_CELL)
	var box: Rect2 = luan_rect.merge(target_rect).grow(luan_rect.size.x * CROP_CELLS)
	var rows: Array = []
	for state in STATES:
		var tiles: Array = []
		for t in KEYFRAMES:
			var shot: Dictionary = await _capture_frame(main, board, state, float(t), box)
			tiles.append(shot["crop"])
			print("  keyframe %s t=%.2f body=%.3f result=%.3f morph=%.3f" % [
				str(state["kind"]), float(t), FX.fade_alpha(float(t)),
				FX.result_alpha(float(t)), FX.morph_t_at(float(t)),
			])
		rows.append(_compose_sheet(tiles, KEYFRAMES.size()))
	var sheet := _compose_sheet(rows, 1)
	_save_image(sheet, "coin_flip_faces_keyframes_%s.png" % tag)


func _capture_flip(main, board) -> void:
	board.set_board_flip(true)
	main._sync_all()
	await process_frame
	await process_frame
	var tiles: Array = []
	for state in STATES:
		var shot: Dictionary = await _capture_frame(main, board, state, 0.62)
		tiles.append(shot["crop"])
		print("  flip180 %s fx.rotation=%.4f (must stay 0)" % [
			str(state["kind"]), float(shot.get("rotation", 0.0)),
		])
	_save_image(_compose_sheet(tiles, 2), "coin_flip_faces_flip180.png")
	board.set_board_flip(false)
	main._sync_all()
	await process_frame


## 在指定时间点冻结一帧 FX + 令牌形变并截屏；返回 {full, crop, rotation}。
func _capture_frame(main, board, state: Dictionary, time: float, box := Rect2()) -> Dictionary:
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
	var rotation: float = fx.rotation
	var full: Image = root.get_texture().get_image()
	var crop: Image
	if box.has_area():
		crop = _crop_box(main, full, box)
	else:
		crop = _crop_around(main, board, full)
	fx.cancel_play()
	await process_frame
	return {"full": full, "crop": crop, "rotation": rotation}


## 裁切：覆盖掷骰方令牌（形变 + FX 外沿脉冲）与铜钱落点（对方单位 + 单行倍率牌）两格及外沿余量。
func _crop_around(main, board, image: Image) -> Image:
	var luan_rect: Rect2 = board.cell_global_rect(LUAN_CELL)
	var target_rect: Rect2 = board.cell_global_rect(TARGET_CELL)
	var grow := luan_rect.size.x * CROP_CELLS
	return _crop_box(main, image, luan_rect.merge(target_rect).grow(grow))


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
		int(round(origin.x)), int(round(origin.y)),
		int(round(size.x)), int(round(size.y))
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
		var dst := Vector2i((i % cols) * tile_w, (i / cols) * tile_h)
		sheet.blit_rect(tile, Rect2i(Vector2i.ZERO, tile.get_size()), dst)
	return sheet


func _save_image(image: Image, file_name: String) -> void:
	var path := ProjectSettings.globalize_path(OUT_DIR.path_join(file_name))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var error := image.save_png(path)
	print("PREVIEW %s error=%s size=%dx%d" % [path, str(error), image.get_width(), image.get_height()])
