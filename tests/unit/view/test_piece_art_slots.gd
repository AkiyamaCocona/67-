extends TestCase

## 棋子 4 个外部用图位置（head / shop_bg / token / full）的路径解析、回退与缺图清单。
## 纯表现层资源解析，不涉及规则。

const PieceArtAssets := preload("res://scripts/art/piece_art_assets.gd")
const MONKEY_TOKEN := "res://assets/art/pieces/zoo/monkey_king/token.png"


func test_convention_paths_follow_faction_and_piece_id() -> void:
	var piece := {"id": "ink_blade", "faction": "ink_court"}
	assert_eq(
		PieceArtAssets.shop_head_path(piece),
		"res://assets/art/pieces/ink_court/ink_blade/head.png",
		"head.png convention path"
	)
	assert_eq(
		PieceArtAssets.shop_bg_path(piece),
		"res://assets/art/pieces/ink_court/ink_blade/shop_bg.png",
		"shop_bg.png convention path"
	)
	assert_eq(
		PieceArtAssets.token_path(piece),
		"res://assets/art/pieces/ink_court/ink_blade/token.png",
		"token.png convention path"
	)
	assert_eq(
		PieceArtAssets.full_path(piece),
		"res://assets/art/pieces/ink_court/ink_blade/full.png",
		"full.png convention path"
	)


func test_missing_identity_returns_empty_paths() -> void:
	assert_eq(PieceArtAssets.shop_head_path({}), "", "no faction/id -> no head path")
	assert_eq(PieceArtAssets.shop_bg_path({}), "", "no faction/id -> no shop_bg path")
	assert_eq(PieceArtAssets.full_path({}), "", "no faction/id -> no full path")


func test_explicit_visual_overrides_convention() -> void:
	var piece := {
		"id": "ink_blade",
		"faction": "ink_court",
		"visual": {
			"shop_head": "res://custom/head.png",
			"shop_bg": "res://custom/bg.png",
			"token": "res://custom/token.png",
			"full": "res://custom/full.png",
		},
	}
	assert_eq(PieceArtAssets.shop_head_path(piece), "res://custom/head.png", "visual.shop_head wins")
	assert_eq(PieceArtAssets.shop_bg_path(piece), "res://custom/bg.png", "visual.shop_bg wins")
	assert_eq(PieceArtAssets.token_path(piece), "res://custom/token.png", "visual.token wins")
	assert_eq(PieceArtAssets.full_path(piece), "res://custom/full.png", "visual.full wins")


func test_showcase_falls_back_to_token_when_full_missing() -> void:
	PieceArtAssets.clear_cache()
	var piece := {
		"id": "synthetic_tmp",
		"faction": "synthetic",
		"visual": {"token": MONKEY_TOKEN},
	}
	var showcase := PieceArtAssets.showcase_texture(piece)
	assert_eq(PieceArtAssets.full_texture(piece), null, "missing full.png -> null")
	assert_true(showcase != null, "showcase falls back to token.png")
	assert_true(showcase == PieceArtAssets.token_texture(piece), "token texture reused")


func test_missing_slots_report_all_four_files() -> void:
	var piece := {"id": "synthetic_tmp", "faction": "synthetic"}
	assert_eq(
		PieceArtAssets.missing_slots(piece),
		["head", "shop_bg", "token", "full"],
		"all four slots reported missing"
	)
	var report := PieceArtAssets.missing_report({"synthetic_tmp": piece})
	assert_eq(report.size(), 1, "one piece in report")
	assert_eq(report[0]["id"], "synthetic_tmp", "report lists piece id")
	assert_eq(report[0]["labels"].size(), 4, "each missing slot labeled")


func test_heroes_are_excluded_from_external_art_plan() -> void:
	var hero := {"id": "hero_ink_general", "faction": "ink_court", "is_hero": true}
	assert_eq(PieceArtAssets.missing_slots(hero), [], "hero has no four-slot requirement")
	assert_eq(PieceArtAssets.missing_report({"hero_ink_general": hero}), [], "hero omitted from report")


func test_monkey_king_art_set_is_complete() -> void:
	var file := FileAccess.open("res://data/pieces/zoo/monkey_king.json", FileAccess.READ)
	assert_true(file != null, "monkey_king data readable")
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var piece: Dictionary = parsed
	PieceArtAssets.clear_cache()
	assert_eq(PieceArtAssets.missing_slots(piece), [], "monkey_king has all four art files")
	var head := PieceArtAssets.shop_head_texture(piece)
	var bg := PieceArtAssets.shop_bg_texture(piece)
	var token := PieceArtAssets.token_texture(piece)
	var full := PieceArtAssets.full_texture(piece)
	assert_true(head != null, "head.png loads")
	assert_true(bg != null, "shop_bg.png loads")
	assert_true(token != null, "token.png loads")
	assert_true(full != null, "full.png loads")
	if head != null:
		assert_eq(head.get_width(), 256, "head width")
		assert_eq(head.get_height(), 256, "head height")
	if token != null:
		assert_eq(token.get_width(), 512, "token width")
		assert_eq(token.get_height(), 512, "token height")
	if full != null and token != null:
		assert_true(
			PieceArtAssets.showcase_texture(piece) == full,
			"info panel prefers dedicated full.png over token.png"
		)


func test_bao_an_art_set_is_complete() -> void:
	var file := FileAccess.open("res://data/pieces/ink_court/bao_an.json", FileAccess.READ)
	assert_true(file != null, "bao_an data readable")
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var piece: Dictionary = parsed
	PieceArtAssets.clear_cache()
	assert_eq(PieceArtAssets.missing_slots(piece), [], "bao_an has all four art files")
	assert_eq(
		PieceArtAssets.missing_report({"bao_an": piece}), [],
		"bao_an is omitted from the missing-art report"
	)
	var head := PieceArtAssets.shop_head_texture(piece)
	var bg := PieceArtAssets.shop_bg_texture(piece)
	var token := PieceArtAssets.token_texture(piece)
	var full := PieceArtAssets.full_texture(piece)
	assert_true(head != null, "head.png loads")
	assert_true(bg != null, "shop_bg.png loads")
	assert_true(token != null, "token.png loads")
	assert_true(full != null, "full.png loads")
	if head != null:
		assert_eq(head.get_width(), 512, "head width")
		assert_eq(head.get_height(), 512, "head height")
	if token != null:
		assert_eq(token.get_width(), 512, "token width")
		assert_eq(token.get_height(), 512, "token height")
	if full != null:
		assert_eq(full.get_width(), 1024, "full width")
		assert_eq(full.get_height(), 1024, "full height")
	if bg != null:
		assert_eq(bg.get_width(), 1024, "shop_bg width")
		assert_eq(bg.get_height(), 256, "shop_bg height")
	if full != null and token != null:
		assert_true(
			PieceArtAssets.showcase_texture(piece) == full,
			"info panel prefers dedicated full.png over token.png"
		)
	# 外部图按约定目录解析，与 motif/矢量回退解耦：改主题/清 motif 仍命中同一套 4 图，矢量 guard 仅作缺图兜底。
	var motif_swapped: Dictionary = piece.duplicate(true)
	motif_swapped["visual"]["motif"] = "blade"
	assert_eq(
		PieceArtAssets.missing_slots(motif_swapped), [],
		"motif change does not affect external art lookup"
	)
	assert_true(
		PieceArtAssets.token_texture(motif_swapped) == token,
		"motif change still resolves the same token.png"
	)
	assert_eq(
		PieceArtAssets.token_bg_color(piece, Color("#3f493f")),
		Color("#f5f1e6"),
		"bao_an uses warm paper token background"
	)


func test_xiaoxue_art_set_is_complete() -> void:
	var file := FileAccess.open("res://data/pieces/zoo/xiaoxue.json", FileAccess.READ)
	assert_true(file != null, "xiaoxue data readable")
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var piece: Dictionary = parsed
	PieceArtAssets.clear_cache()
	assert_eq(PieceArtAssets.missing_slots(piece), [], "xiaoxue has all four art files")
	assert_eq(
		PieceArtAssets.missing_report({"xiaoxue": piece}), [],
		"xiaoxue is omitted from the missing-art report"
	)
	var head := PieceArtAssets.shop_head_texture(piece)
	var bg := PieceArtAssets.shop_bg_texture(piece)
	var token := PieceArtAssets.token_texture(piece)
	var full := PieceArtAssets.full_texture(piece)
	assert_true(head != null, "head.png loads")
	assert_true(bg != null, "shop_bg.png loads")
	assert_true(token != null, "token.png loads")
	assert_true(full != null, "full.png loads")
	if head != null:
		assert_eq(head.get_width(), 512, "head width")
		assert_eq(head.get_height(), 512, "head height")
	if token != null:
		assert_eq(token.get_width(), 512, "token width")
		assert_eq(token.get_height(), 512, "token height")
	if full != null:
		assert_eq(full.get_width(), 1024, "full width")
		assert_eq(full.get_height(), 1024, "full height")
	if bg != null:
		assert_eq(bg.get_width(), 1024, "shop_bg width")
		assert_eq(bg.get_height(), 256, "shop_bg height")
	if full != null and token != null:
		assert_true(
			PieceArtAssets.showcase_texture(piece) == full,
			"info panel prefers dedicated full.png over token.png"
		)
	# 外部图按约定目录解析，与 motif/矢量回退解耦：改 motif 仍命中同一套 4 图，矢量 penguin 仅作缺图兜底。
	var motif_swapped: Dictionary = piece.duplicate(true)
	motif_swapped["visual"]["motif"] = "blade"
	assert_eq(
		PieceArtAssets.missing_slots(motif_swapped), [],
		"motif change does not affect external art lookup"
	)
	assert_true(
		PieceArtAssets.token_texture(motif_swapped) == token,
		"motif change still resolves the same token.png"
	)
	assert_eq(
		PieceArtAssets.token_bg_color(piece, Color("#3f493f")),
		Color("#f5f1e6"),
		"xiaoxue uses warm paper token background"
	)


func test_shen_wang_art_set_is_complete() -> void:
	var file := FileAccess.open("res://data/pieces/juan_wang/shen_wang.json", FileAccess.READ)
	assert_true(file != null, "shen_wang data readable")
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var piece: Dictionary = parsed
	PieceArtAssets.clear_cache()
	assert_eq(PieceArtAssets.missing_slots(piece), [], "shen_wang has all four art files")
	assert_eq(
		PieceArtAssets.missing_report({"shen_wang": piece}), [],
		"shen_wang is omitted from the missing-art report"
	)
	var head := PieceArtAssets.shop_head_texture(piece)
	var bg := PieceArtAssets.shop_bg_texture(piece)
	var token := PieceArtAssets.token_texture(piece)
	var full := PieceArtAssets.full_texture(piece)
	assert_true(head != null, "head.png loads")
	assert_true(bg != null, "shop_bg.png loads")
	assert_true(token != null, "token.png loads")
	assert_true(full != null, "full.png loads")
	if head != null:
		assert_eq(head.get_width(), 512, "head width")
		assert_eq(head.get_height(), 512, "head height")
	if token != null:
		assert_eq(token.get_width(), 512, "token width")
		assert_eq(token.get_height(), 512, "token height")
	if full != null:
		assert_eq(full.get_width(), 1024, "full width")
		assert_eq(full.get_height(), 1024, "full height")
	if bg != null:
		assert_eq(bg.get_width(), 1024, "shop_bg width")
		assert_eq(bg.get_height(), 256, "shop_bg height")
	if full != null and token != null:
		assert_true(
			PieceArtAssets.showcase_texture(piece) == full,
			"info panel prefers dedicated full.png over token.png"
		)
	# 外部图按约定目录解析，与 motif/矢量回退解耦：改 motif 仍命中同一套 4 图，矢量 kidney 仅作缺图兜底。
	var motif_swapped: Dictionary = piece.duplicate(true)
	motif_swapped["visual"]["motif"] = "blade"
	assert_eq(
		PieceArtAssets.missing_slots(motif_swapped), [],
		"motif change does not affect external art lookup"
	)
	assert_true(
		PieceArtAssets.token_texture(motif_swapped) == token,
		"motif change still resolves the same token.png"
	)
	assert_eq(
		PieceArtAssets.token_bg_color(piece, Color("#3f493f")),
		Color("#f5f1e6"),
		"shen_wang uses warm paper token background"
	)


func test_missing_report_lists_only_the_remaining_thirteen_pieces() -> void:
	var pieces := {}
	_collect_piece_data("res://data/pieces", pieces)
	var report := PieceArtAssets.missing_report(pieces)
	var ids: Array = []
	for row in report:
		ids.append(str(row["id"]))
	assert_eq(
		ids,
		[
			"beining", "feng_ge", "huge_root", "ink_blade", "ink_dragon", "ink_scribe",
			"jade_spirit", "jade_warden", "mu_nie", "nai_cha_mei", "pang_zi",
			"xiyu", "zhe_yu",
		],
		"only the thirteen pieces without external art remain in the missing report"
	)


## 新普通棋子贝宁（beining）/ 犀玉（xiyu）：无外部 4 图，4 个位置全部回退矢量（缺图提醒 7 → 9 枚）。
func test_beining_xiyu_art_falls_back_to_vector() -> void:
	for spec in [
		["res://data/pieces/juan_wang/beining.json", "beining", "shell"],
		["res://data/pieces/juan_wang/xiyu.json", "xiyu", "rhino_jade"],
	]:
		var file := FileAccess.open(str(spec[0]), FileAccess.READ)
		assert_true(file != null, "%s data readable" % str(spec[1]))
		if file == null:
			continue
		var parsed: Variant = JSON.parse_string(file.get_as_text())
		assert_true(typeof(parsed) == TYPE_DICTIONARY, "%s parses" % str(spec[1]))
		if typeof(parsed) != TYPE_DICTIONARY:
			continue
		var piece: Dictionary = parsed
		PieceArtAssets.clear_cache()
		assert_eq(
			PieceArtAssets.missing_slots(piece),
			["head", "shop_bg", "token", "full"],
			"%s has no external PNG: all four slots fall back to vector" % str(spec[1])
		)
		assert_eq(PieceArtAssets.token_texture(piece), null, "%s token falls back" % str(spec[1]))
		assert_eq(PieceArtAssets.shop_head_texture(piece), null, "%s head falls back" % str(spec[1]))
		assert_eq(PieceArtAssets.full_texture(piece), null, "%s full falls back" % str(spec[1]))
		assert_eq(
			PieceArtAssets.showcase_texture(piece), null,
			"%s showcase falls back to vector token" % str(spec[1])
		)
		var report := PieceArtAssets.missing_report({str(spec[1]): piece})
		assert_eq(report.size(), 1, "%s appears in the missing-art report" % str(spec[1]))
		if report.size() == 1:
			assert_eq(report[0]["slots"].size(), 4, "%s reports all four missing slots" % str(spec[1]))
			assert_eq(report[0]["labels"].size(), 4, "%s labels all four missing slots" % str(spec[1]))
		assert_eq(
			str(piece.get("visual", {}).get("motif", "")), str(spec[2]),
			"%s keeps its dedicated motif" % str(spec[1])
		)


## 新普通棋子胖子（pang_zi）/ 奶茶妹（nai_cha_mei）：无外部 4 图，4 个位置全部回退矢量
## （缺图提醒 9 → 11 枚；普通棋子 14 → 16 枚）。
func test_pang_zi_nai_cha_mei_art_falls_back_to_vector() -> void:
	for spec in [
		["res://data/pieces/juan_wang/pang_zi.json", "pang_zi", "chubby"],
		["res://data/pieces/juan_wang/nai_cha_mei.json", "nai_cha_mei", "milk_tea"],
	]:
		var file := FileAccess.open(str(spec[0]), FileAccess.READ)
		assert_true(file != null, "%s data readable" % str(spec[1]))
		if file == null:
			continue
		var parsed: Variant = JSON.parse_string(file.get_as_text())
		assert_true(typeof(parsed) == TYPE_DICTIONARY, "%s parses" % str(spec[1]))
		if typeof(parsed) != TYPE_DICTIONARY:
			continue
		var piece: Dictionary = parsed
		PieceArtAssets.clear_cache()
		assert_eq(
			PieceArtAssets.missing_slots(piece),
			["head", "shop_bg", "token", "full"],
			"%s has no external PNG: all four slots fall back to vector" % str(spec[1])
		)
		assert_eq(PieceArtAssets.token_texture(piece), null, "%s token falls back" % str(spec[1]))
		assert_eq(PieceArtAssets.shop_head_texture(piece), null, "%s head falls back" % str(spec[1]))
		assert_eq(PieceArtAssets.full_texture(piece), null, "%s full falls back" % str(spec[1]))
		assert_eq(
			PieceArtAssets.showcase_texture(piece), null,
			"%s showcase falls back to vector token" % str(spec[1])
		)
		var report := PieceArtAssets.missing_report({str(spec[1]): piece})
		assert_eq(report.size(), 1, "%s appears in the missing-art report" % str(spec[1]))
		if report.size() == 1:
			assert_eq(report[0]["slots"].size(), 4, "%s reports all four missing slots" % str(spec[1]))
			assert_eq(report[0]["labels"].size(), 4, "%s labels all four missing slots" % str(spec[1]))
		assert_eq(
			str(piece.get("visual", {}).get("motif", "")), str(spec[2]),
			"%s keeps its dedicated motif" % str(spec[1])
		)
		assert_eq(
			str(piece.get("visual", {}).get("theme", "")), "earth",
			"%s keeps the earth theme" % str(spec[1])
		)


## 峰哥（feng_ge）：无外部 4 图，全部走缺图回退矢量 peak 徽记（缺图提醒 11 → 12 枚）。
func test_feng_ge_art_falls_back_to_vector() -> void:
	var file := FileAccess.open("res://data/pieces/juan_wang/feng_ge.json", FileAccess.READ)
	assert_true(file != null, "feng_ge data readable")
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	assert_true(typeof(parsed) == TYPE_DICTIONARY, "feng_ge parses")
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var piece: Dictionary = parsed
	PieceArtAssets.clear_cache()
	assert_eq(
		PieceArtAssets.missing_slots(piece),
		["head", "shop_bg", "token", "full"],
		"feng_ge has no external PNG: all four slots fall back to vector"
	)
	assert_eq(PieceArtAssets.token_texture(piece), null, "feng_ge token falls back")
	assert_eq(PieceArtAssets.shop_head_texture(piece), null, "feng_ge head falls back")
	assert_eq(PieceArtAssets.showcase_texture(piece), null, "feng_ge showcase falls back")
	var report := PieceArtAssets.missing_report({"feng_ge": piece})
	assert_eq(report.size(), 1, "feng_ge appears in missing-art report")
	assert_eq(str(piece.get("visual", {}).get("motif", "")), "peak", "feng_ge keeps peak motif")
	assert_eq(str(piece.get("visual", {}).get("theme", "")), "earth", "feng_ge keeps earth theme")


func _collect_piece_data(dir_path: String, out: Dictionary) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if entry.begins_with("."):
			entry = dir.get_next()
			continue
		var full_path := dir_path.path_join(entry)
		if dir.current_is_dir():
			_collect_piece_data(full_path, out)
		elif entry.ends_with(".json"):
			var file := FileAccess.open(full_path, FileAccess.READ)
			if file != null:
				var parsed: Variant = JSON.parse_string(file.get_as_text())
				if typeof(parsed) == TYPE_DICTIONARY and (parsed as Dictionary).has("id"):
					out[str((parsed as Dictionary)["id"])] = parsed
		entry = dir.get_next()
	dir.list_dir_end()
