extends SceneTree

## 卵神抛硬币令牌形变视觉预览（方案 A「蛋裂金 / 石凝灰」）：
## - 关键帧 0.00 / 0.35 / 0.62 / 0.67 / 0.72 / 0.83 / 0.94 / 1.26（grow ×3 / shrink ÷3）拼成联系表
##   （D6 M2-甲：0–0.62 无形变；0.62–0.72 ease-out 峰值；0.72–0.94 cubic InOut 复原）；
## - 1600×1000 与 1366×768 两个分辨率各一份；至少 6 套盘面的 0.72 峰值联系表；
## - 另外保存每个分辨率 grow/shrink 峰值整屏图，便于核对 HUD / 商店 / 棋盘布局。
## 用法（需要真实渲染，不要加 --headless）：
##   F:\godot\Godot_v4.7-stable_win64_console.exe --path . -s tests/visual/coin_flip_morph_preview.gd
## 产物：preview/coin_flip_morph_*.png（图片不进 git）

const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const FX := preload("res://scripts/board/coin_flip_fx.gd")
const ART := preload("res://scripts/art/coin_flip_art.gd")
const PieceArtAssets := preload("res://scripts/art/piece_art_assets.gd")

const OUT_DIR := "res://preview"
const LUAN_ID := "preview_luan_shen"
const LUAN_CELL := Vector2i(3, 6)
const TARGET_ID := "preview_target"
const TARGET_CELL := Vector2i(3, 4)
const KEYFRAMES := [0.0, 0.35, 0.62, 0.67, 0.72, 0.83, 0.94, 1.26]
const STATES := [
	{"kind": "grow", "result": "heads", "num": 3, "den": 1},
	{"kind": "shrink", "result": "tails", "num": 1, "den": 3},
]
const PEAK_TIME := 0.72
## FX 层最大半径 ≤1.2 格（grow 金环 1.10 / shrink 墨弧 1.20）：裁切留 1.25 格余量。
const CROP_CELLS := 1.25
const SHEET_COLS := 4


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	print("COIN_FLIP_MORPH fx: duration=%.3f toss=%.3f land=%.3f peak_end=%.3f restore=%.3f span=%.3f" % [
		FX.DURATION, FX.TOSS_END, FX.LAND_END, FX.PEAK_END, FX.MORPH_RESTORE_END, FX.FX_SPAN,
	])
	for t in KEYFRAMES:
		print("  keyframe t=%.2f morph_t=%.3f body_fade=%.3f result_alpha=%.3f fx_k=%.2f" % [
			t, FX.morph_t_at(t), FX.fade_alpha(t), FX.result_alpha(t), FX.fx_progress(t),
		])
	await _run_resolution(Vector2i(1600, 1000), "1600x1000", true)
	await _run_resolution(Vector2i(1366, 768), "1366x768", false)
	quit(0)


func _run_resolution(target: Vector2i, tag: String, with_styles: bool) -> void:
	var main = await _build_scene(target)
	if main == null:
		return
	var board = main._board
	for state in STATES:
		var tiles: Array = []
		for t in KEYFRAMES:
			var shot: Dictionary = await _capture_frame(main, board, state, float(t))
			tiles.append(shot["crop"])
			if is_equal_approx(float(t), PEAK_TIME):
				_save_image(shot["full"], "coin_flip_morph_%s_peak_%s.png" % [state["kind"], tag])
		var sheet := _compose_sheet(tiles, SHEET_COLS)
		_save_image(sheet, "coin_flip_morph_%s_frames_%s.png" % [state["kind"], tag])
	if with_styles:
		await _capture_styles(main, board)
	main.queue_free()
	await process_frame
	await process_frame


## 6 套盘面（墨框/素面/敦煌/墨莲/厚涂/净涂）在 0.72 峰值的 grow / shrink 联系表（2 行 × 6 列）。
func _capture_styles(main, board) -> void:
	var rows: Array = []
	for state in STATES:
		var tiles: Array = []
		for style_index in main.BOARD_STYLES.size():
			main._set_board_style(style_index, false)
			await process_frame
			await process_frame
			var shot: Dictionary = await _capture_frame(main, board, state, PEAK_TIME)
			tiles.append(shot["crop"])
		rows.append(_compose_sheet(tiles, main.BOARD_STYLES.size()))
	var sheet := _compose_sheet(rows, 1)
	_save_image(sheet, "coin_flip_morph_styles_peak_1600x1000.png")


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
	var luan_data: Dictionary = config.get_piece("luan_shen")
	PieceArtAssets.clear_cache()
	print("COIN_FLIP_MORPH image_token=%s full=%s head=%s shop_bg=%s" % [
		str(PieceArtAssets.token_texture(luan_data) != null),
		str(PieceArtAssets.full_texture(luan_data) != null),
		str(PieceArtAssets.shop_head_texture(luan_data) != null),
		str(PieceArtAssets.shop_bg_texture(luan_data) != null),
	])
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


## 在指定时间点冻结一帧 FX + 令牌形变并截屏；返回 {full: Image, crop: Image}。
func _capture_frame(main, board, state: Dictionary, time: float) -> Dictionary:
	var fx = FX.new()
	board.add_fx(fx)
	# 落点 = 对方单位（target）格心；起飞点 = 掷骰方卵神令牌边缘朝目标。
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
	# 铜钱/FX 与结果牌 alpha 已在 FX._draw 内按时间独立处理（不再整节点 modulate）。
	fx.queue_redraw()
	await process_frame
	await process_frame
	var full: Image = root.get_texture().get_image()
	var crop := _crop_around(main, board, full)
	fx.cancel_play()
	await process_frame
	return {"full": full, "crop": crop}


## 裁切：覆盖掷骰方令牌（形变 + FX 外沿脉冲）与铜钱落点（对方单位 + 单行倍率牌）两格及外沿余量。
func _crop_around(main, board, image: Image) -> Image:
	var luan_rect: Rect2 = board.cell_global_rect(LUAN_CELL)
	var target_rect: Rect2 = board.cell_global_rect(TARGET_CELL)
	var scale := Vector2(image.get_size()) / Vector2(main.size)
	var grow := luan_rect.size.x * CROP_CELLS
	var box := luan_rect.merge(target_rect).grow(grow)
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
		var col := i % cols
		var row := i / cols
		var dst := Vector2i(col * tile_w, row * tile_h)
		sheet.blit_rect(tile, Rect2i(Vector2i.ZERO, tile.get_size()), dst)
	return sheet


func _save_image(image: Image, file_name: String) -> void:
	var path := ProjectSettings.globalize_path(OUT_DIR.path_join(file_name))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var error := image.save_png(path)
	print("PREVIEW %s error=%s size=%dx%d" % [path, str(error), image.get_width(), image.get_height()])
