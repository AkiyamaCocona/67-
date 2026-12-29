extends TestCase

## 目涅（mu_nie）与保安（bao_an）的矢量徽记：数据用专属 motif（`ink_eye` / `guard`），
## 不与其他棋子撞图案。目涅仍无外部 PNG、全部回退矢量；保安 4 张外部插画已入库（head/token/full/shop_bg），
## 矢量 guard 徽记保留作缺图回退（缺 slot 时按 motif 回退绘制）。纯表现层检查。
## guard 的真实画布绘制验证（S4-7）在 tests/integration/main_counterattack_check.gd
## （真实 Control._draw 内调用 Emblems.draw / PieceArt.draw_board_token）。

const Emblems := preload("res://scripts/art/piece_emblems.gd")
const PieceArtAssets := preload("res://scripts/art/piece_art_assets.gd")

const EXISTING_MOTIFS := ["blade", "orb", "brush", "jade_sword", "dragon", "monkey", "root"]


func _piece_json(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


func _mu_nie() -> Dictionary:
	return _piece_json("res://data/pieces/ink_court/mu_nie.json")


func _bao_an() -> Dictionary:
	return _piece_json("res://data/pieces/ink_court/bao_an.json")


func test_mu_nie_uses_its_own_ink_eye_motif() -> void:
	var piece := _mu_nie()
	assert_false(piece.is_empty(), "mu_nie data is readable")
	var motif := str(piece.get("visual", {}).get("motif", ""))
	assert_eq(motif, "ink_eye", "mu_nie motif is the dedicated ink_eye")
	assert_false(EXISTING_MOTIFS.has(motif), "motif does not reuse an existing emblem")
	assert_eq(
		Emblems.motif_for(piece), "ink_eye",
		"emblem dispatcher resolves the mu_nie motif"
	)
	assert_eq(str(piece.get("visual", {}).get("theme", "")), "ink", "ink theme kept")


func test_mu_nie_falls_back_to_vector_until_images_are_imported() -> void:
	PieceArtAssets.clear_cache()
	var piece := _mu_nie()
	assert_eq(
		PieceArtAssets.missing_slots(piece),
		["head", "shop_bg", "token", "full"],
		"no external PNG yet: every slot falls back to vector"
	)
	assert_eq(PieceArtAssets.token_texture(piece), null, "token falls back to vector emblem")
	assert_eq(PieceArtAssets.shop_head_texture(piece), null, "shop head falls back to vector emblem")
	assert_eq(PieceArtAssets.full_texture(piece), null, "full falls back to vector token")


## 保安（bao_an）：专属 motif `guard`（墨盾 + 短棍）；外部 4 图已入库，矢量徽记仅作缺图回退；未知 motif 仍回落 blade。
func test_bao_an_uses_its_own_guard_motif() -> void:
	var piece := _bao_an()
	assert_false(piece.is_empty(), "bao_an data is readable")
	var motif := str(piece.get("visual", {}).get("motif", ""))
	assert_eq(motif, "guard", "bao_an motif is the dedicated guard")
	assert_false(EXISTING_MOTIFS.has(motif), "guard does not reuse an existing emblem")
	assert_eq(Emblems.motif_for(piece), "guard", "dispatcher resolves the guard motif")
	assert_eq(str(piece.get("visual", {}).get("theme", "")), "ink", "ink theme kept")
	PieceArtAssets.clear_cache()
	assert_eq(
		PieceArtAssets.missing_slots(piece), [],
		"bao_an external 4-slot art is installed"
	)
	assert_true(PieceArtAssets.token_texture(piece) != null, "bao_an token.png loads")
	assert_true(PieceArtAssets.full_texture(piece) != null, "bao_an full.png loads")


## 无外部图的 guard 棋子仍按 motif 回退矢量徽记（保安缺图时的兜底路径保留）。
func test_guard_vector_emblem_remains_as_missing_image_fallback() -> void:
	PieceArtAssets.clear_cache()
	var synthetic := {
		"id": "synthetic_guard_tmp",
		"faction": "synthetic",
		"visual": {"motif": "guard", "theme": "ink"},
	}
	assert_eq(
		PieceArtAssets.missing_slots(synthetic),
		["head", "shop_bg", "token", "full"],
		"no PNG -> every slot falls back"
	)
	assert_eq(PieceArtAssets.token_texture(synthetic), null, "token falls back to vector guard emblem")
	assert_eq(PieceArtAssets.shop_head_texture(synthetic), null, "shop head falls back to vector guard emblem")
	assert_eq(Emblems.motif_for(synthetic), "guard", "fallback still dispatches to guard motif")


## S4-7：真实 `Emblems.draw(..., "guard", ...)` + 统一令牌入口的离屏画布绘制验证
## 需要帧循环触发 CanvasItem._draw，放在 tests/integration/main_counterattack_check.gd 的
## `_check_guard_emblem_real_draw`；本单测只保留纯数据/分派契约（不再用 get_source_code）。
func test_guard_motif_dispatch_and_blade_fallback() -> void:
	assert_eq(Emblems.motif_for(_bao_an()), "guard", "motif_for resolves bao_an to guard")
	var guard_script = load("res://scripts/art/piece_emblem_guard.gd")
	assert_true(guard_script != null, "guard emblem draw module loads")
	assert_true((guard_script as Script).can_instantiate(), "guard emblem draw module instantiates")
	var fallback_piece := {"id": "synthetic_tmp", "visual": {"motif": "", "theme": "ink"}}
	assert_eq(Emblems.motif_for(fallback_piece), "blade", "empty motif falls back to blade")
