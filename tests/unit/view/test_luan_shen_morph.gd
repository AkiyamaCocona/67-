extends TestCase

## 卵神抛硬币令牌形变单测（纯表现，不加载主场景）：
## - 时间轴（D6 M2-甲）：0–0.62 恒 0、0.62–0.72 ease-out 到峰值 1.0、0.72–0.94 cubic InOut 回 0（完全复原）；
## - 按 num/den 判 grow/shrink（1:1 / 非法不形变），不按正/反分色；
## - 按 motif 分发（egg_stone 才形变，禁止按棋子 id 硬编码；复制体同 motif 自动适用）；
## - PieceView set/clear/clear_morph 不动 Control.scale/position，不进入枚举的语义边框；
## - 颜色常量与「方案 A 蛋裂金 / 石凝灰」定稿一致；FX.cancel_play 还原形变；
## - 缩小态徽记半径 r×(1-0.035t)。

const FX := preload("res://scripts/board/coin_flip_fx.gd")
const ART := preload("res://scripts/art/coin_flip_art.gd")
const EggStone := preload("res://scripts/art/piece_emblem_egg_stone.gd")
const Morph := preload("res://scripts/art/piece_emblem_egg_stone_morph.gd")
const Emblems := preload("res://scripts/art/piece_emblems.gd")
const PieceArt := preload("res://scripts/art/piece_art.gd")
const PieceView := preload("res://scripts/art/piece_view.gd")
const PieceArtAssets := preload("res://scripts/art/piece_art_assets.gd")
const Overlay := preload("res://scripts/art/piece_emblem_egg_stone_overlay.gd")


class FakeView extends RefCounted:
	var kind := ""
	var t := 0.0
	var clear_calls := 0

	func set_coin_flip_morph(next_kind: String, next_t: float) -> void:
		kind = next_kind
		t = next_t

	func clear_morph() -> void:
		kind = ""
		t = 0.0
		clear_calls += 1


class FakeBoard extends RefCounted:
	var view = null

	func unit_view(_unit_id: String):
		return view


func _piece(motif := "egg_stone", piece_id := "luan_shen") -> Dictionary:
	return {
		"id": piece_id,
		"rarity": 3,
		"stats": {"hp": 6, "atk": 6, "mov": 2, "rng": 1},
		"visual": {"motif": motif, "theme": "earth"},
	}


func test_timeline_zero_and_restored_have_no_morph_and_peak_at_0_72() -> void:
	assert_almost_eq(FX.morph_t_at(0.0), 0.0, 0.0001, "start: no morph")
	assert_almost_eq(FX.morph_t_at(0.35), 0.0, 0.0001, "P0 no morph (M2-甲: morph delayed)")
	assert_almost_eq(FX.morph_t_at(0.62), 0.0, 0.0001, "landing: morph starts at 0.62")
	assert_almost_eq(FX.morph_t_at(0.67), 0.75, 0.001, "0.62–0.72 ease-out midpoint = 0.75")
	assert_almost_eq(FX.morph_t_at(0.70), 0.96, 0.03, "ramp approaching peak")
	assert_almost_eq(FX.morph_t_at(0.72), 1.0, 0.001, "peak morph_t = 1.0 at 0.72")
	assert_almost_eq(FX.morph_t_at(0.83), 0.5, 0.02, "P3 cubic InOut midpoint ~0.5")
	assert_almost_eq(FX.morph_t_at(0.94), 0.0, 0.0001, "0.94 fully restored")
	assert_almost_eq(FX.morph_t_at(1.0), 0.0, 0.0001, "1.00 no morph left")
	# 0–0.62 恒 0；0.62–0.72 单调递增；0.72–0.94 单调递减。
	for i in range(0, 63):
		assert_almost_eq(
			FX.morph_t_at(float(i) * 0.01), 0.0, 0.0001, "no morph before landing"
		)
	var prev := 0.0
	for i in range(62, 73):
		var value := FX.morph_t_at(float(i) * 0.01)
		assert_true(value >= prev - 0.0001, "ramp monotonic non-decreasing")
		prev = value
	for i in range(73, 95):
		var value := FX.morph_t_at(float(i) * 0.01)
		assert_true(value <= prev + 0.0001, "restore monotonic non-increasing")
		prev = value


func test_fade_alpha_between_0_88_and_1_00() -> void:
	assert_almost_eq(FX.fade_alpha(0.0), 1.0, 0.0001)
	assert_almost_eq(FX.fade_alpha(0.88), 1.0, 0.0001, "no fade before 0.88")
	assert_almost_eq(FX.fade_alpha(0.94), 0.5, 0.001, "mid fade")
	assert_almost_eq(FX.fade_alpha(1.0), 0.0, 0.0001, "fully faded at 1.00")
	assert_almost_eq(FX.fade_alpha(1.1), 0.0, 0.0001, "stays 0 after 1.00 (result label decoupled)")
	assert_almost_eq(FX.result_alpha(0.0), 0.0, 0.0001)
	assert_almost_eq(FX.result_alpha(0.20), 0.0, 0.0001, "no result text before landing (D5)")
	assert_almost_eq(FX.result_alpha(0.61), 0.0, 0.0001, "still hidden at 0.61")
	assert_almost_eq(FX.result_alpha(0.62), 0.0, 0.0001, "fade-in starts at 0.62")
	assert_almost_eq(FX.result_alpha(0.64), 0.5, 0.001, "fade-in midpoint 0.62–0.66")
	assert_almost_eq(FX.result_alpha(0.66), 1.0, 0.0001, "full at 0.66")
	assert_almost_eq(FX.result_alpha(0.80), 1.0, 0.0001)
	assert_almost_eq(FX.result_alpha(1.0), 1.0, 0.0001, "still full after coin faded at 1.00")
	assert_almost_eq(FX.result_alpha(1.06), 1.0, 0.0001, "still full at 1.06")
	assert_almost_eq(FX.result_alpha(1.26), 1.0, 0.0001, "full hold ends at 1.26 (0.60s)")
	assert_almost_eq(FX.result_alpha(1.305), 0.5, 0.005, "fade-out midpoint 1.26–1.35")
	assert_almost_eq(FX.result_alpha(1.35), 0.0, 0.0001, "faded out at 1.35")


func test_result_text_layout_is_centered_on_coin_center() -> void:
	var center := Vector2(200.0, 300.0)
	var width := 90.0
	var layout := ART.result_text_layout(center, width)
	var box: Rect2 = layout["box"]
	var ribbon: Rect2 = layout["ribbon"]
	assert_false(layout.has("label_pos"), "red result label removed (single-line multiplier only)")
	assert_false(layout.has("label_size"), "no label size")
	# draw_string 的 x 是文本盒左缘：必须传 center.x - width/2，单行倍率水平居中于铜钱中心。
	assert_almost_eq(box.position.x, 155.0, 0.0001, "card left edge = center.x - width/2")
	assert_almost_eq(box.get_center().x, center.x, 0.0001, "card centered on coin center")
	assert_almost_eq(float(layout["text_x"]), 155.0, 0.0001)
	# 单行半透明宣纸小牌：x=center.x−0.5w、y=center.y+0.36w、宽 w、高 0.40w。
	assert_almost_eq(ribbon.position.y, center.y + width * 0.36, 0.0001)
	assert_almost_eq(ribbon.size.x, width, 0.0001)
	assert_almost_eq(ribbon.size.y, width * 0.40, 0.0001)
	var mult_pos: Vector2 = layout["mult_pos"]
	assert_almost_eq(mult_pos.x, box.position.x, 0.0001, "mult draw_string/outline x is box left edge")
	assert_almost_eq(mult_pos.y, center.y + width * 0.654, 0.0001, "mult baseline 0.654w (single line centered)")
	assert_almost_eq(float(layout["mult_size"]), 23.4, 0.01, "mult size width*0.26")
	var gc: Vector2 = layout["group_center"]
	assert_almost_eq(gc.x, center.x, 0.0001)
	assert_almost_eq(gc.y, center.y + width * 0.56, 0.0001, "pop/rise group center = card center 0.56w")
	var layout2 := ART.result_text_layout(Vector2(50.5, 10.0), 120.0)
	assert_almost_eq((layout2["box"] as Rect2).get_center().x, 50.5, 0.0001, "centered for other width/center")
	assert_almost_eq(float(layout2["text_x"]), 50.5 - 60.0, 0.0001)
	assert_almost_eq((layout2["mult_pos"] as Vector2).x, 50.5 - 60.0, 0.0001)


func test_morph_kind_follows_num_den_direction() -> void:
	assert_eq(FX.morph_kind_for(3, 1), "grow", "×3 grows")
	assert_eq(FX.morph_kind_for(1, 3), "shrink", "÷3 shrinks")
	assert_eq(FX.morph_kind_for(1, 1), "", "1:1 no morph")
	assert_eq(FX.morph_kind_for(0, 1), "", "invalid no morph")
	assert_eq(FX.morph_kind_for(2, 0), "", "invalid no morph")
	assert_eq(ART.mult_color(3, 1), Color("#8a560c"), "×N deep ochre ink on paper")
	assert_eq(ART.mult_color(1, 3), Color("#33605c"), "÷N deep teal ink on paper")


func test_morph_constants_match_design_lock() -> void:
	assert_eq(Morph.GOLD_CRACK, Color("#f2dfa0"))
	assert_eq(Morph.GOLD_CRACK_EDGE, Color("#7a5526"))
	assert_eq(Morph.GOLD_ROCK_EDGE, Color("#d9b660"))
	assert_eq(Morph.GROW_MULT, Color("#f2c659"))
	assert_eq(Morph.SHRINK_PAPER, Color("#d5d2c8"))
	assert_eq(Morph.SHRINK_LINE, Color("#6f7671"))
	assert_eq(Morph.SHRINK_ROCK, Color("#7d7f78"))
	assert_eq(Morph.SHRINK_MULT, Color("#9fb0ab"))
	var art_script: GDScript = load("res://scripts/art/coin_flip_art.gd")
	assert_false(art_script.get_script_constant_map().has("SEAL"), "正/反 red result label removed")
	assert_false(art_script.get_script_constant_map().has("HEADS_LABEL"), "no face label text constant left")
	assert_almost_eq(Morph.CRACK_WIDTH_RATIO, 0.060, 0.0001, "crack width r×0.060")
	assert_almost_eq(Morph.CRACK_MIN_WIDTH, 1.2, 0.0001, "min crack width 1.2")
	assert_almost_eq(Morph.GROW_SEAM_WIDTH_RATIO, 0.06, 0.0001, "seam gap 0.06r")
	assert_almost_eq(Morph.GROW_SHELL_SHIFT_RATIO, 0.03, 0.0001, "shell shift 0.03r")
	assert_almost_eq(Morph.GROW_SHARD_FLY_RATIO, 0.10, 0.0001, "shard fly 0.10r")
	assert_almost_eq(Morph.SHRINK_RADIUS_RATE, 0.035, 0.0001, "shrink radius 0.035")
	assert_almost_eq(Morph.SHRINK_PAPER_MIX, 0.55, 0.0001, "paper mix peak 0.55")
	assert_almost_eq(Morph.SHRINK_HIGHLIGHT_FROM, 0.55, 0.0001)
	assert_almost_eq(Morph.SHRINK_HIGHLIGHT_TO, 0.15, 0.0001)
	assert_almost_eq(Morph.SHRINK_FOG_MAX_ALPHA, 0.22, 0.0001, "fog α≤0.22")
	assert_almost_eq(Morph.SHRINK_ROCK_LINE_GROW, 0.02, 0.0001, "stone lines +0.02r")
	assert_almost_eq(FX.DURATION, 1.35, 0.0001, "tail extended to 1.35 for 0.60s result hold")
	assert_almost_eq(FX.FADE_END, 1.0, 0.0001, "coin/FX fade still ends at 1.00")
	assert_almost_eq(FX.RESULT_FADE_IN_START, 0.62, 0.0001, "D5: result fade-in starts at landing 0.62")
	assert_almost_eq(FX.RESULT_FADE_IN_END, 0.66, 0.0001, "result full at 0.66")
	assert_almost_eq(FX.RESULT_HOLD_END, 1.26, 0.0001, "result label holds full to 1.26")
	assert_almost_eq(FX.TOSS_END, 0.35, 0.0001)
	assert_almost_eq(FX.LAND_END, 0.62, 0.0001)
	assert_almost_eq(FX.PEAK_END, 0.72, 0.0001)
	assert_almost_eq(FX.MORPH_RESTORE_END, 0.94, 0.0001)
	assert_almost_eq(FX.FX_SPAN, 0.15, 0.0001)
	assert_almost_eq(FX.GROW_PULSE_START_CELLS, 0.98, 0.0001)
	assert_almost_eq(FX.GROW_PULSE_END_CELLS, 1.10, 0.0001)
	assert_almost_eq(FX.SHRINK_ARC_START_CELLS, 1.20, 0.0001)
	assert_almost_eq(FX.SHRINK_ARC_END_CELLS, 1.06, 0.0001)
	assert_almost_eq(FX.SHRINK_ARC_ALPHA, 0.5, 0.0001)
	assert_true(FX.GROW_PULSE_END_CELLS <= 1.2, "grow FX pulse stays within 1.2 cells")
	assert_true(FX.SHRINK_ARC_START_CELLS <= 1.2, "shrink FX arc stays within 1.2 cells")
	assert_true(FX.SHRINK_ARC_START_CELLS > FX.SHRINK_ARC_END_CELLS, "shrink arc contracts inward")
	assert_eq(FX.GROW_FLECK_COUNT, 6)
	assert_eq(FX.SHRINK_FLECK_COUNT, 4)
	assert_almost_eq(FX.SHRINK_FLECK_SINK_RATIO, 0.12, 0.0001)
	# 基础蛋+岩绘制留在主模块；形变模块不重复定义 ROCK_FILL。
	assert_eq(EggStone.ROCK_FILL, Color("#9a9b93"))
	assert_eq(EggStone.BASE_CRACK.size(), 3)
	assert_eq(Emblems.EGG_STONE_MORPH, Morph, "piece_emblems dispatches morph to split module")


func test_shrink_radius_contracts_about_center() -> void:
	assert_almost_eq(Morph.emblem_radius(100.0, "grow", 1.0), 100.0, 0.0001)
	assert_almost_eq(Morph.emblem_radius(100.0, "shrink", 0.0), 100.0, 0.0001)
	assert_almost_eq(Morph.emblem_radius(100.0, "shrink", 0.5), 98.25, 0.0001)
	assert_almost_eq(Morph.emblem_radius(100.0, "shrink", 1.0), 96.5, 0.0001)
	assert_almost_eq(Morph.emblem_radius(100.0, "shrink", 0.62), 97.83, 0.0001)


func _luan_data() -> Dictionary:
	var file := FileAccess.open("res://data/pieces/juan_wang/luan_shen.json", FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


func test_luan_shen_art_slots_are_complete_and_morph_scales_image_token() -> void:
	var piece := _luan_data()
	assert_false(piece.is_empty(), "luan_shen data readable")
	PieceArtAssets.clear_cache()
	assert_eq(PieceArtAssets.missing_slots(piece), [], "all four art slots present")
	assert_true(PieceArtAssets.missing_report({"luan_shen": piece}).is_empty(), "not listed in missing report")
	assert_true(
		PieceArtAssets.token_path(piece).ends_with("assets/art/pieces/juan_wang/luan_shen/token.png"),
		"token.png resolved by convention"
	)
	assert_true(PieceArtAssets.token_texture(piece) != null, "token.png loads")
	assert_true(PieceArtAssets.shop_head_texture(piece) != null, "head.png loads")
	assert_true(PieceArtAssets.shop_bg_texture(piece) != null, "shop_bg.png loads")
	assert_true(PieceArtAssets.full_texture(piece) != null, "full.png loads")
	assert_true(PieceArtAssets.showcase_texture(piece) == PieceArtAssets.full_texture(piece),
		"info panel uses dedicated full.png")
	# 图片令牌形变：shrink 缩放与矢量同一口径 r×(1−0.035t)；grow 1.0；t=0 / 非 egg_stone 1.0。
	assert_almost_eq(PieceArt.token_morph_scale_for(piece, {"kind": "grow", "t": 1.0}), 1.0, 0.0001)
	assert_almost_eq(PieceArt.token_morph_scale_for(piece, {"kind": "shrink", "t": 1.0}), 0.965, 0.0001)
	assert_almost_eq(PieceArt.token_morph_scale_for(piece, {"kind": "shrink", "t": 0.62}), 0.9783, 0.0001)
	assert_almost_eq(PieceArt.token_morph_scale_for(piece, {"kind": "shrink", "t": 0.0}), 1.0, 0.0001)
	assert_true(PieceArt.token_uses_morph_overlay(piece, {"kind": "grow", "t": 1.0}),
		"image token path must take the morph overlay branch (not silently drop morph)")
	assert_true(PieceArt.token_uses_morph_overlay(piece, {"kind": "shrink", "t": 0.62}),
		"image token shrink peak also uses overlay branch")
	assert_false(PieceArt.token_uses_morph_overlay(_piece("monkey", "monkey_king"), {"kind": "grow", "t": 1.0}),
		"non egg_stone motif never uses the overlay")
	assert_almost_eq(Overlay.token_scale("shrink", 1.0), 0.965, 0.0001)
	assert_almost_eq(Overlay.token_scale("grow", 1.0), 1.0, 0.0001)
	var monkey := _piece("monkey", "monkey_king")
	assert_almost_eq(PieceArt.token_morph_scale_for(monkey, {"kind": "shrink", "t": 1.0}), 1.0, 0.0001,
		"non egg_stone motif never scales/morphs")
	assert_eq(Overlay.MORPH, Morph, "image-token overlay reuses the same morph module/constants")


func test_morph_dispatches_by_motif_not_piece_id() -> void:
	assert_true(Emblems.supports_coin_flip_morph("egg_stone"))
	assert_false(Emblems.supports_coin_flip_morph("monkey"))
	assert_false(Emblems.supports_coin_flip_morph("blade"))
	# 复制体（七十二变）同 egg_stone motif：任意 id 都适用。
	var copied := PieceArt.coin_flip_morph_options(_piece("egg_stone", "monkey_king"), {"kind": "grow", "t": 0.6})
	assert_eq(copied.get("kind", ""), "grow", "motif egg_stone with any piece id morphs")
	# 反向：id 叫 luan_shen 但 motif 不是 egg_stone 不形变（无 id 硬编码）。
	var mismatch := PieceArt.coin_flip_morph_options(_piece("monkey", "luan_shen"), {"kind": "grow", "t": 0.6})
	assert_true(mismatch.is_empty(), "piece id alone never triggers morph")
	# 无效形变入参不形变。
	assert_true(PieceArt.coin_flip_morph_options(_piece(), {"kind": "grow", "t": 0.0}).is_empty())
	assert_true(PieceArt.coin_flip_morph_options(_piece(), {"kind": "other", "t": 0.5}).is_empty())
	assert_true(PieceArt.coin_flip_morph_options(_piece(), null).is_empty())
	var ok := PieceArt.coin_flip_morph_options(_piece(), {"kind": "shrink", "t": 1.4})
	assert_eq(ok.get("kind", ""), "shrink")
	assert_almost_eq(float(ok.get("t", 0.0)), 1.0, 0.0001, "t clamped to 0..1")


func test_piece_view_morph_state_and_clear_without_touching_transform() -> void:
	var view = PieceView.new()
	view.setup(_piece(), Color("#b08a3e"), "u1")
	view.position = Vector2(12, 34)
	view.scale = Vector2(1.08, 1.08)
	assert_false(view.coin_flip_morph_active(), "starts without morph")
	view.set_coin_flip_morph("grow", 1.0)
	assert_true(view.coin_flip_morph_active(), "peak morph active")
	assert_eq(view.coin_flip_morph_kind, "grow")
	assert_almost_eq(view.coin_flip_morph_t, 1.0, 0.0001)
	assert_eq(view.coin_flip_morph_opts().get("kind", ""), "grow")
	assert_eq(view.position, Vector2(12, 34), "position untouched by morph")
	assert_eq(view.scale, Vector2(1.08, 1.08), "hover scale untouched by morph")
	assert_false(view.immobilized, "semantic states untouched")
	assert_false(view.enemy)
	view.set_coin_flip_morph("shrink", 0.5)
	assert_eq(view.coin_flip_morph_kind, "shrink")
	assert_almost_eq(view.coin_flip_morph_t, 0.5, 0.0001)
	# t<=0 / 未知 kind 等价 clear_morph。
	view.set_coin_flip_morph("shrink", 0.0)
	assert_false(view.coin_flip_morph_active(), "t=0 clears morph")
	assert_true(view.coin_flip_morph_opts().is_empty())
	view.set_coin_flip_morph("grow", 0.7)
	view.set_coin_flip_morph("bogus", 0.7)
	assert_false(view.coin_flip_morph_active(), "unknown kind clears morph")
	view.set_coin_flip_morph("grow", 0.8)
	assert_true(view.coin_flip_morph_active())
	view.clear_morph()
	assert_false(view.coin_flip_morph_active(), "clear_morph restores original emblem")
	assert_true(view.coin_flip_morph_opts().is_empty())


func test_fx_drives_morph_timeline_and_clears_on_restore_and_cancel() -> void:
	var board := FakeBoard.new()
	var view := FakeView.new()
	board.view = view
	var fx = FX.new()
	fx.play(board, Vector2(200, 200), 64.0, "heads", "×3", Vector2(140, 200), {
		"morph_unit_id": "u1", "morph_kind": "grow", "num": 3, "den": 1,
	})
	fx._process(0.62)
	assert_eq(view.kind, "", "no morph before landing (M2-甲: morph delayed to 0.62+)")
	fx._process(0.10)
	assert_eq(view.kind, "grow", "FX drives grow morph at peak 0.72")
	assert_almost_eq(view.t, 1.0, 0.001, "peak morph_t 1.0 at 0.72")
	var calls_at_peak := view.clear_calls
	fx._process(0.22)
	assert_almost_eq(view.t, 0.0, 0.0001, "0.94 clears morph via t=0")
	assert_true(view.clear_calls > calls_at_peak, "0.94 explicitly clears morph")
	fx._process(0.08)
	assert_true(fx.is_playing(), "still alive at 1.02 (result label held full, coin faded)")
	fx._process(0.13)
	assert_true(fx.is_playing(), "still alive at 1.15 (0.60s full hold extends to 1.26)")
	fx._process(0.25)
	assert_false(fx.is_playing(), "1.35 frees FX")
	# cancel_play（重赛 / 返回大厅）静默还原形变。
	view.clear_calls = 0
	fx.play(board, Vector2(200, 200), 64.0, "tails", "÷3", Vector2(140, 200), {
		"morph_unit_id": "u1", "morph_kind": "shrink", "num": 1, "den": 3,
	})
	fx._process(0.72)
	assert_eq(view.kind, "shrink", "M2-甲: shrink morph shows at peak 0.72")
	fx.cancel_play()
	assert_false(view.kind != "", "cancel_play restores original emblem")
	assert_true(view.clear_calls >= 1)
	assert_false(fx.is_playing())
	fx.free()
