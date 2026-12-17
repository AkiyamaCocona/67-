extends TestCase

## 目涅（mu_nie）的矢量徽记：数据用专属 motif `ink_eye`，不与其他棋子撞图案；
## 外部 4 张图片缺省时全部回退矢量（不要求新建 PNG）。纯表现层检查。

const Emblems := preload("res://scripts/art/piece_emblems.gd")
const PieceArtAssets := preload("res://scripts/art/piece_art_assets.gd")

const EXISTING_MOTIFS := ["blade", "orb", "brush", "jade_sword", "dragon", "monkey", "root"]


func _mu_nie() -> Dictionary:
	var file := FileAccess.open("res://data/pieces/ink_court/mu_nie.json", FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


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
