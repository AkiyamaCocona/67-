extends TestCase

## 目涅（mu_nie）、保安（bao_an）、小雪（xiaoxue）、肾王（shen_wang）的矢量徽记：数据用专属 motif
## （`ink_eye` / `guard` / `penguin` / `kidney`），不与其他棋子撞图案。目涅仍无外部 PNG、全部回退矢量；
## 保安 / 小雪 / 肾王 4 张外部插画已入库（head/token/full/shop_bg），矢量徽记保留作缺图回退；
## 无外部图的合成 kidney 棋子仍走 kidney 矢量徽记（缺图回退路径照旧）。纯表现层检查。
## guard / penguin / kidney 的真实画布绘制验证在 tests/integration/main_counterattack_check.gd /
## main_xiaoxue_check.gd / main_shen_wang_check.gd（真实 Control._draw 内直接调用 Emblems.draw）。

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


func _xiaoxue() -> Dictionary:
	return _piece_json("res://data/pieces/zoo/xiaoxue.json")


func _shen_wang() -> Dictionary:
	return _piece_json("res://data/pieces/juan_wang/shen_wang.json")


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


## 小雪（xiaoxue）：专属 motif `penguin`（企鹅圆身 / 白肚 / 橙喙脚 / 红围巾）；外部 4 图已入库，
## 无外部图的合成 penguin 棋子仍按 motif 回退矢量企鹅徽记（缺图兜底路径保留）。
func test_xiaoxue_uses_penguin_motif_and_keeps_vector_fallback() -> void:
	var piece := _xiaoxue()
	assert_false(piece.is_empty(), "xiaoxue data is readable")
	var motif := str(piece.get("visual", {}).get("motif", ""))
	assert_eq(motif, "penguin", "xiaoxue motif is the dedicated penguin")
	assert_false(EXISTING_MOTIFS.has(motif), "penguin does not reuse an existing emblem")
	assert_eq(Emblems.motif_for(piece), "penguin", "dispatcher resolves the penguin motif")
	assert_eq(str(piece.get("visual", {}).get("theme", "")), "snow", "snow theme kept")
	PieceArtAssets.clear_cache()
	assert_eq(
		PieceArtAssets.missing_slots(piece), [],
		"xiaoxue external 4-slot art is installed"
	)
	assert_true(PieceArtAssets.token_texture(piece) != null, "xiaoxue token.png loads")
	assert_true(PieceArtAssets.full_texture(piece) != null, "xiaoxue full.png loads")
	var penguin_script = load("res://scripts/art/piece_emblem_penguin.gd")
	assert_true(penguin_script != null, "penguin emblem draw module loads")
	assert_true((penguin_script as Script).can_instantiate(), "penguin emblem draw module instantiates")
	var synthetic := {
		"id": "synthetic_penguin_tmp",
		"faction": "synthetic",
		"visual": {"motif": "penguin", "theme": "snow"},
	}
	assert_eq(
		PieceArtAssets.missing_slots(synthetic),
		["head", "shop_bg", "token", "full"],
		"no PNG -> every slot falls back"
	)
	assert_eq(PieceArtAssets.token_texture(synthetic), null, "token falls back to vector penguin emblem")
	assert_eq(PieceArtAssets.shop_head_texture(synthetic), null, "shop head falls back to vector penguin emblem")
	assert_eq(Emblems.motif_for(synthetic), "penguin", "fallback still dispatches to penguin motif")


## 肾王（shen_wang）：专属 motif `kidney`（豆形肾 + 金色方孔钱）；外部 4 图已入库，
## 无外部图的合成 kidney 棋子仍按 motif 回退矢量徽记（缺图兜底路径保留）。
func test_shen_wang_uses_kidney_motif_and_keeps_vector_fallback() -> void:
	var piece := _shen_wang()
	assert_false(piece.is_empty(), "shen_wang data is readable")
	var motif := str(piece.get("visual", {}).get("motif", ""))
	assert_eq(motif, "kidney", "shen_wang motif is the dedicated kidney")
	assert_false(EXISTING_MOTIFS.has(motif), "kidney does not reuse an existing emblem")
	assert_eq(Emblems.motif_for(piece), "kidney", "dispatcher resolves the kidney motif")
	assert_eq(str(piece.get("visual", {}).get("theme", "")), "earth", "earth theme kept")
	var kidney_script = load("res://scripts/art/piece_emblem_kidney.gd")
	assert_true(kidney_script != null, "kidney emblem draw module loads")
	assert_true((kidney_script as Script).can_instantiate(), "kidney emblem draw module instantiates")
	var has_draw := false
	for method in (kidney_script as Script).get_script_method_list():
		if str(method.get("name", "")) == "draw":
			has_draw = true
	assert_true(has_draw, "kidney emblem exposes draw(canvas, center, r, pal)")
	PieceArtAssets.clear_cache()
	assert_eq(
		PieceArtAssets.missing_slots(piece), [],
		"shen_wang external 4-slot art is installed"
	)
	assert_eq(
		PieceArtAssets.missing_report({"shen_wang": piece}), [],
		"shen_wang is omitted from the missing-art report"
	)
	assert_true(PieceArtAssets.token_texture(piece) != null, "shen_wang token.png loads")
	assert_true(PieceArtAssets.full_texture(piece) != null, "shen_wang full.png loads")
	var synthetic := {
		"id": "synthetic_kidney_tmp",
		"faction": "synthetic",
		"visual": {"motif": "kidney", "theme": "earth"},
	}
	assert_eq(
		PieceArtAssets.missing_slots(synthetic),
		["head", "shop_bg", "token", "full"],
		"no PNG -> every slot falls back"
	)
	assert_eq(PieceArtAssets.token_texture(synthetic), null, "token falls back to vector kidney emblem")
	assert_eq(PieceArtAssets.shop_head_texture(synthetic), null, "shop head falls back to vector kidney emblem")
	assert_eq(Emblems.motif_for(synthetic), "kidney", "fallback still dispatches to kidney motif")


func _pang_zi() -> Dictionary:
	return _piece_json("res://data/pieces/juan_wang/pang_zi.json")


func _nai_cha_mei() -> Dictionary:
	return _piece_json("res://data/pieces/juan_wang/nai_cha_mei.json")


## 胖子（pang_zi）：专属 motif `chubby`（圆胖身躯 + 软尺 + 方孔钱）；无外部 4 图，
## 全部走缺图回退矢量；模块暴露 draw(canvas, center, r, pal)。
func test_pang_zi_uses_own_chubby_motif_and_falls_back_to_vector() -> void:
	var piece := _pang_zi()
	assert_false(piece.is_empty(), "pang_zi data is readable")
	var motif := str(piece.get("visual", {}).get("motif", ""))
	assert_eq(motif, "chubby", "pang_zi motif is the dedicated chubby")
	assert_false(EXISTING_MOTIFS.has(motif), "chubby does not reuse an existing emblem")
	assert_false(["guard", "penguin", "kidney", "ink_eye", "egg_stone", "shell", "rhino_jade", "milk_tea"].has(motif),
		"chubby is distinct from other dedicated motifs")
	assert_eq(Emblems.motif_for(piece), "chubby", "dispatcher resolves the chubby motif")
	assert_eq(str(piece.get("visual", {}).get("theme", "")), "earth", "earth theme kept")
	var chubby_script = load("res://scripts/art/piece_emblem_chubby.gd")
	assert_true(chubby_script != null, "chubby emblem draw module loads")
	assert_true((chubby_script as Script).can_instantiate(), "chubby emblem draw module instantiates")
	var has_draw := false
	for method in (chubby_script as Script).get_script_method_list():
		if str(method.get("name", "")) == "draw":
			has_draw = true
	assert_true(has_draw, "chubby emblem exposes draw(canvas, center, r, pal)")
	PieceArtAssets.clear_cache()
	assert_eq(
		PieceArtAssets.missing_slots(piece),
		["head", "shop_bg", "token", "full"],
		"pang_zi has no external PNG: all four slots fall back"
	)
	var synthetic := {
		"id": "synthetic_chubby_tmp",
		"faction": "synthetic",
		"visual": {"motif": "chubby", "theme": "earth"},
	}
	assert_eq(PieceArtAssets.token_texture(synthetic), null, "token falls back to vector chubby emblem")
	assert_eq(Emblems.motif_for(synthetic), "chubby", "fallback still dispatches to chubby motif")


## 奶茶妹（nai_cha_mei）：专属 motif `milk_tea`（奶茶杯 + 吸管 + 珍珠 + 奶盖/杯套）；无外部 4 图，
## 全部走缺图回退矢量；模块暴露 draw(canvas, center, r, pal)。
func test_nai_cha_mei_uses_own_milk_tea_motif_and_falls_back_to_vector() -> void:
	var piece := _nai_cha_mei()
	assert_false(piece.is_empty(), "nai_cha_mei data is readable")
	var motif := str(piece.get("visual", {}).get("motif", ""))
	assert_eq(motif, "milk_tea", "nai_cha_mei motif is the dedicated milk_tea")
	assert_false(EXISTING_MOTIFS.has(motif), "milk_tea does not reuse an existing emblem")
	assert_false(["guard", "penguin", "kidney", "ink_eye", "egg_stone", "shell", "rhino_jade", "chubby"].has(motif),
		"milk_tea is distinct from other dedicated motifs")
	assert_eq(Emblems.motif_for(piece), "milk_tea", "dispatcher resolves the milk_tea motif")
	assert_eq(str(piece.get("visual", {}).get("theme", "")), "earth", "earth theme kept")
	var milk_tea_script = load("res://scripts/art/piece_emblem_milk_tea.gd")
	assert_true(milk_tea_script != null, "milk_tea emblem draw module loads")
	assert_true((milk_tea_script as Script).can_instantiate(), "milk_tea emblem draw module instantiates")
	var has_draw := false
	for method in (milk_tea_script as Script).get_script_method_list():
		if str(method.get("name", "")) == "draw":
			has_draw = true
	assert_true(has_draw, "milk_tea emblem exposes draw(canvas, center, r, pal)")
	PieceArtAssets.clear_cache()
	assert_eq(
		PieceArtAssets.missing_slots(piece),
		["head", "shop_bg", "token", "full"],
		"nai_cha_mei has no external PNG: all four slots fall back"
	)
	var synthetic := {
		"id": "synthetic_milk_tea_tmp",
		"faction": "synthetic",
		"visual": {"motif": "milk_tea", "theme": "earth"},
	}
	assert_eq(PieceArtAssets.token_texture(synthetic), null, "token falls back to vector milk_tea emblem")
	assert_eq(Emblems.motif_for(synthetic), "milk_tea", "fallback still dispatches to milk_tea motif")


func _beining() -> Dictionary:
	return _piece_json("res://data/pieces/juan_wang/beining.json")


func _xiyu() -> Dictionary:
	return _piece_json("res://data/pieces/juan_wang/xiyu.json")


## 贝宁（beining）：专属 motif `shell`（扇贝 + 珍珠，theme earth）；无外部 4 图，全部走缺图回退矢量。
func test_beining_uses_own_shell_motif_and_falls_back_to_vector() -> void:
	var piece := _beining()
	assert_false(piece.is_empty(), "beining data is readable")
	var motif := str(piece.get("visual", {}).get("motif", ""))
	assert_eq(motif, "shell", "beining motif is the dedicated shell")
	assert_false(EXISTING_MOTIFS.has(motif), "shell does not reuse an existing emblem")
	assert_false(["guard", "penguin", "kidney", "ink_eye", "egg_stone", "rhino_jade"].has(motif),
		"shell is distinct from other dedicated motifs")
	assert_eq(Emblems.motif_for(piece), "shell", "dispatcher resolves the shell motif")
	assert_eq(str(piece.get("visual", {}).get("theme", "")), "earth", "earth theme kept")
	var shell_script = load("res://scripts/art/piece_emblem_shell.gd")
	assert_true(shell_script != null, "shell emblem draw module loads")
	assert_true((shell_script as Script).can_instantiate(), "shell emblem draw module instantiates")
	var has_draw := false
	for method in (shell_script as Script).get_script_method_list():
		if str(method.get("name", "")) == "draw":
			has_draw = true
	assert_true(has_draw, "shell emblem exposes draw(canvas, center, r, pal)")
	PieceArtAssets.clear_cache()
	assert_eq(
		PieceArtAssets.missing_slots(piece),
		["head", "shop_bg", "token", "full"],
		"beining has no external PNG: all four slots fall back"
	)
	var synthetic := {
		"id": "synthetic_shell_tmp",
		"faction": "synthetic",
		"visual": {"motif": "shell", "theme": "earth"},
	}
	assert_eq(PieceArtAssets.token_texture(synthetic), null, "token falls back to vector shell emblem")
	assert_eq(Emblems.motif_for(synthetic), "shell", "fallback still dispatches to shell motif")


## 犀玉（xiyu）：专属 motif `rhino_jade`（玉璧 + 犀角，theme jade）；无外部 4 图，全部走缺图回退矢量。
func test_xiyu_uses_own_rhino_jade_motif_and_falls_back_to_vector() -> void:
	var piece := _xiyu()
	assert_false(piece.is_empty(), "xiyu data is readable")
	var motif := str(piece.get("visual", {}).get("motif", ""))
	assert_eq(motif, "rhino_jade", "xiyu motif is the dedicated rhino_jade")
	assert_false(EXISTING_MOTIFS.has(motif), "rhino_jade does not reuse an existing emblem")
	assert_false(["guard", "penguin", "kidney", "ink_eye", "egg_stone", "shell"].has(motif),
		"rhino_jade is distinct from other dedicated motifs")
	assert_eq(Emblems.motif_for(piece), "rhino_jade", "dispatcher resolves the rhino_jade motif")
	assert_eq(str(piece.get("visual", {}).get("theme", "")), "jade", "jade theme kept")
	var rhino_script = load("res://scripts/art/piece_emblem_rhino_jade.gd")
	assert_true(rhino_script != null, "rhino_jade emblem draw module loads")
	assert_true((rhino_script as Script).can_instantiate(), "rhino_jade emblem draw module instantiates")
	var has_draw := false
	for method in (rhino_script as Script).get_script_method_list():
		if str(method.get("name", "")) == "draw":
			has_draw = true
	assert_true(has_draw, "rhino_jade emblem exposes draw(canvas, center, r, pal)")
	PieceArtAssets.clear_cache()
	assert_eq(
		PieceArtAssets.missing_slots(piece),
		["head", "shop_bg", "token", "full"],
		"xiyu has no external PNG: all four slots fall back"
	)
	var synthetic := {
		"id": "synthetic_rhino_jade_tmp",
		"faction": "synthetic",
		"visual": {"motif": "rhino_jade", "theme": "jade"},
	}
	assert_eq(PieceArtAssets.token_texture(synthetic), null, "token falls back to vector rhino_jade emblem")
	assert_eq(Emblems.motif_for(synthetic), "rhino_jade", "fallback still dispatches to rhino_jade motif")


## 峰哥（feng_ge）：专属 motif `peak`（墨峰 + 金线 + 圣盾意象，theme earth）；无外部 4 图走缺图回退矢量。
func test_feng_ge_uses_own_peak_motif_and_falls_back_to_vector() -> void:
	var piece := _piece_json("res://data/pieces/juan_wang/feng_ge.json")
	assert_false(piece.is_empty(), "feng_ge data is readable")
	var motif := str(piece.get("visual", {}).get("motif", ""))
	assert_eq(motif, "peak", "feng_ge motif is the dedicated peak")
	assert_false(EXISTING_MOTIFS.has(motif), "peak does not reuse an existing emblem")
	assert_false(
		["guard", "penguin", "kidney", "ink_eye", "egg_stone", "shell",
			"rhino_jade", "chubby", "milk_tea"].has(motif),
		"peak is distinct from other dedicated motifs"
	)
	assert_eq(Emblems.motif_for(piece), "peak", "dispatcher resolves the peak motif")
	assert_eq(str(piece.get("visual", {}).get("theme", "")), "earth", "earth theme kept")
	var peak_script = load("res://scripts/art/piece_emblem_peak.gd")
	assert_true(peak_script != null, "peak emblem draw module loads")
	assert_true((peak_script as Script).can_instantiate(), "peak emblem draw module instantiates")
	var has_draw := false
	for method in (peak_script as Script).get_script_method_list():
		if str(method.get("name", "")) == "draw":
			has_draw = true
	assert_true(has_draw, "peak emblem exposes draw(canvas, center, r, pal)")
	PieceArtAssets.clear_cache()
	assert_eq(
		PieceArtAssets.missing_slots(piece),
		["head", "shop_bg", "token", "full"],
		"feng_ge has no external PNG: all four slots fall back"
	)
	var synthetic := {
		"id": "synthetic_peak_tmp",
		"faction": "synthetic",
		"visual": {"motif": "peak", "theme": "earth"},
	}
	assert_eq(PieceArtAssets.token_texture(synthetic), null, "token falls back to vector peak emblem")
	assert_eq(Emblems.motif_for(synthetic), "peak", "fallback still dispatches to peak motif")
