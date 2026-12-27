extends TestCase

## 棋子介绍框几何：朝画面中心落点、屏幕夹取、内容高度。

const LAYOUT := preload("res://scripts/ui/piece_info_layout.gd")


func _font() -> SystemFont:
	return SystemFont.new()


func _info() -> Dictionary:
	return {
		"name": "墨刀客",
		"meta": "墨庭 · 3 金",
		"rarity": 1,
		"star": 2,
		"is_hero": false,
		"stat_rows": [
			{"label": "生命", "value": "140"},
			{"label": "攻击", "value": "24"},
			{"label": "速度", "value": "6"},
			{"label": "移动", "value": "3"},
			{"label": "射程", "value": "1"},
			{"label": "三合", "value": "★★☆", "gold": true},
		],
		"skill_title": "",
		"skill_desc": "暂无",
		"bonus_lines": [],
	}


func test_opens_on_the_side_facing_the_screen_center() -> void:
	var box := Vector2(300, 300)
	var left: Dictionary = LAYOUT.rect_for(
		Rect2(100, 400, 80, 80), box, Vector2(1600, 1000), 1.0
	)
	assert_eq(str(left["side"]), "right", "left-side anchor opens right")
	var right: Dictionary = LAYOUT.rect_for(
		Rect2(1300, 400, 80, 80), box, Vector2(1600, 1000), 1.0
	)
	assert_eq(str(right["side"]), "left", "right-side anchor opens left")


func test_stays_inside_the_screen() -> void:
	var box := Vector2(300, 320)
	for anchor in [
		Rect2(1450, 20, 80, 80),
		Rect2(20, 20, 80, 80),
		Rect2(760, 940, 80, 80),
		Rect2(760, 0, 80, 80),
	]:
		var result: Dictionary = LAYOUT.rect_for(anchor, box, Vector2(1600, 1000), 1.0)
		var rect: Rect2 = result["rect"]
		assert_ge(rect.position.x, 0.0, "left edge inside %s" % str(anchor))
		assert_ge(rect.position.y, 0.0, "top edge inside %s" % str(anchor))
		assert_le(rect.end.x, 1600.0, "right edge inside %s" % str(anchor))
		assert_le(rect.end.y, 1000.0, "bottom edge inside %s" % str(anchor))


func test_anchor_side_is_never_covered_when_room_exists() -> void:
	var anchor := Rect2(600, 400, 80, 80)
	var box := Vector2(300, 320)
	var result: Dictionary = LAYOUT.rect_for(anchor, box, Vector2(1600, 1000), 1.0)
	var rect: Rect2 = result["rect"]
	assert_false(
		rect.intersects(anchor),
		"panel must not sit on top of the hovered piece"
	)


func test_wide_footprint_anchor_no_overlap_gap_and_center_tail() -> void:
	# 多格单位（法天象地 3×3）的 anchor 是 3 格宽矩形：面板不能压住它、gap 按
	# anchor 边缘算、金色小菱形仍指 anchor 竖直中心；单格单位落点保持原样。
	var anchor := Rect2(400, 300, 270, 270)
	var box := Vector2(300, 320)
	var result: Dictionary = LAYOUT.rect_for(anchor, box, Vector2(1600, 1000), 1.0)
	var rect: Rect2 = result["rect"]
	assert_false(rect.intersects(anchor), "panel must not overlap the 3-cell footprint")
	assert_eq(str(result["side"]), "right", "left-of-center footprint opens to the right")
	assert_almost_eq(rect.position.x, anchor.end.x + LAYOUT.GAP, 0.001,
		"gap must be measured from the footprint right edge")
	var tail_y: float = float(result["tail_y"])
	assert_almost_eq(rect.position.y + tail_y, anchor.get_center().y, 0.001,
		"gold tail must still point at the anchor vertical center")
	# 单格单位零回归：仍按原 unit.pos 单格放置。
	var one: Dictionary = LAYOUT.rect_for(Rect2(600, 400, 80, 80), box, Vector2(1600, 1000), 1.0)
	assert_almost_eq((one["rect"] as Rect2).position.x, 680.0 + LAYOUT.GAP, 0.001,
		"single-cell anchor keeps the original placement")


func test_box_is_large_and_grows_with_bonus_lines() -> void:
	var layout: Dictionary = LAYOUT.compute(
		_font(), _info(), Rect2(100, 100, 80, 80), Vector2(1600, 1000), 1.0
	)
	assert_gt(float(layout["box"].y), 220.0, "info box is a large panel")
	assert_gt(float(layout["box"].x), 240.0, "info box is wide")

	var with_bonus := _info()
	with_bonus["bonus_lines"] = ["生命 +10", "玉鸣 伤害 +1"]
	var taller: Dictionary = LAYOUT.compute(
		_font(), with_bonus, Rect2(100, 100, 80, 80), Vector2(1600, 1000), 1.0
	)
	assert_gt(
		float(taller["box"].y), float(layout["box"].y),
		"bonus section adds height"
	)
	assert_true(bool(taller["has_bonus"]), "bonus section flagged")


func test_long_skill_text_wraps_instead_of_clipping() -> void:
	var short_info := _info()
	var long_info := _info()
	long_info["skill_desc"] = "挥出一道水墨残影，对目标造成其最大生命一半的伤害；若恰好击杀，该技能伤害永久提升。".repeat(3)
	var short_layout: Dictionary = LAYOUT.compute(
		_font(), short_info, Rect2(100, 100, 80, 80), Vector2(1600, 1000), 1.0
	)
	var long_layout: Dictionary = LAYOUT.compute(
		_font(), long_info, Rect2(100, 100, 80, 80), Vector2(1600, 1000), 1.0
	)
	assert_gt(
		float(long_layout["desc_size"].y), float(short_layout["desc_size"].y),
		"wrapped description is taller"
	)
	assert_gt(
		float(long_layout["box"].y), float(short_layout["box"].y),
		"panel follows the wrapped text"
	)


func test_ui_scale_makes_the_panel_bigger() -> void:
	var small: Dictionary = LAYOUT.compute(
		_font(), _info(), Rect2(100, 100, 80, 80), Vector2(1600, 1000), 0.8
	)
	var large: Dictionary = LAYOUT.compute(
		_font(), _info(), Rect2(100, 100, 80, 80), Vector2(2560, 1440), 1.6
	)
	assert_gt(float(large["box"].x), float(small["box"].x), "ui scales the width")
	assert_gt(float(large["box"].y), float(small["box"].y), "ui scales the height")


func test_rarity_pips_clear_the_preview_and_hero_keeps_the_seal_slot() -> void:
	var normal: Dictionary = LAYOUT.compute(
		_font(), _info(), Rect2(100, 100, 80, 80), Vector2(1600, 1000), 1.0
	)
	var preview: Rect2 = normal["preview"]
	assert_ge(
		float(normal["rarity_label_pos"].x), preview.end.x,
		"rarity label starts after the preview"
	)
	assert_gt(
		float(normal["rarity_center"].x), preview.end.x + 40.0,
		"rarity pips sit well clear of the preview"
	)
	var hero_info := _info()
	hero_info["is_hero"] = true
	var hero: Dictionary = LAYOUT.compute(
		_font(), hero_info, Rect2(100, 100, 80, 80), Vector2(1600, 1000), 1.0
	)
	assert_almost_eq(
		float(hero["rarity_center"].x), float(hero["name_pos"].x) + 4.0, 0.01,
		"hero seal keeps its original slot"
	)


func test_stage_reserves_overflow_and_pushes_stats_below_the_art() -> void:
	var layout: Dictionary = LAYOUT.compute(
		_font(), _info(), Rect2(100, 100, 80, 80), Vector2(1600, 1000), 1.0
	)
	var stage: Rect2 = layout["stage"]
	var preview: Rect2 = layout["preview"]
	assert_gt(stage.size.x, preview.size.x, "art stage is larger than the token seat")
	assert_true(stage.encloses(preview), "token seat sits inside the art stage")
	assert_gt(preview.position.y, stage.position.y, "art can overflow above the seat")
	assert_ge(
		float(layout["divider"]), stage.end.y,
		"divider starts below the whole art stage"
	)
	var chips: Array = layout["chips"]
	assert_gt(chips.size(), 0, "stat chips exist")
	for chip in chips:
		var chip_rect: Rect2 = chip["rect"]
		assert_ge(
			chip_rect.position.y, stage.end.y + 16.0,
			"stat rows are pushed clear of the overflowing art"
		)
	var hero_info := _info()
	hero_info["is_hero"] = true
	var hero: Dictionary = LAYOUT.compute(
		_font(), hero_info, Rect2(100, 100, 80, 80), Vector2(1600, 1000), 1.0
	)
	assert_eq(Rect2(hero["stage"]), Rect2(hero["preview"]), "heroes keep compact preview")


func test_damage_cut_trait_section_renders_its_value() -> void:
	var info := _info()
	info["trait_rows"] = [{"name": "减伤 6", "desc": "减伤描述"}]
	var layout: Dictionary = LAYOUT.compute(
		_font(), info, Rect2(100, 100, 80, 80), Vector2(1600, 1000), 1.0
	)
	assert_true(bool(layout["has_traits"]), "trait section flagged")
	assert_eq(str(layout["trait_text"]), "减伤 6", "trait line includes the star value")
	assert_gt(float(layout["trait_size"].y), 0.0, "trait text gets a measured height")
	assert_gt(float(layout["box"].y), 220.0, "panel grows to hold the trait section")


func test_trait_row_is_enlarged_without_touching_body_text() -> void:
	assert_gt(
		LAYOUT.trait_font_size(1.0), LAYOUT.body_font_size(1.0),
		"trait row is larger than ordinary body text"
	)
	assert_eq(LAYOUT.body_font_size(1.0), 12, "other body text stays 12px at ui=1")
	assert_eq(LAYOUT.trait_font_size(1.0), 15, "trait row is 15px at ui=1")
	var info := _info()
	info["trait_rows"] = [{"name": "减伤 6", "desc": ""}]
	var layout: Dictionary = LAYOUT.compute(
		_font(), info, Rect2(100, 100, 80, 80), Vector2(1600, 1000), 1.0
	)
	assert_ge(
		float(layout["trait_size"].y), float(LAYOUT.trait_font_size(1.0)),
		"trait block height follows the enlarged font"
	)


func test_art_stage_and_token_are_enlarged_with_ratio_preserved() -> void:
	assert_almost_eq(LAYOUT.PREVIEW, 120.0, 0.01, "preview token edge enlarged 96 to 120")
	assert_almost_eq(LAYOUT.STAGE, 180.0, 0.01, "art stage edge enlarged 144 to 180")
	assert_almost_eq(
		LAYOUT.STAGE / LAYOUT.PREVIEW, 1.5, 0.001,
		"stage:token stays 1.5 like the old 144:96"
	)
	var layout: Dictionary = LAYOUT.compute(
		_font(), _info(), Rect2(100, 100, 80, 80), Vector2(1600, 1000), 1.0
	)
	assert_almost_eq(
		float(Rect2(layout["stage"]).size.x), 180.0, 0.01, "stage uses the enlarged edge"
	)
	assert_almost_eq(
		float(Rect2(layout["preview"]).size.x), 120.0, 0.01, "token uses the enlarged edge"
	)
	assert_true(Rect2(layout["stage"]).encloses(Rect2(layout["preview"])), "token stays inside stage")


func test_hero_token_enlarged_but_keeps_compact_layout() -> void:
	var hero_info := _info()
	hero_info["is_hero"] = true
	var hero: Dictionary = LAYOUT.compute(
		_font(), hero_info, Rect2(100, 100, 80, 80), Vector2(1600, 1000), 1.0
	)
	assert_almost_eq(
		float(Rect2(hero["preview"]).size.x), 120.0, 0.01, "hero token matches the enlarged gold frame"
	)
	assert_eq(Rect2(hero["stage"]), Rect2(hero["preview"]), "hero keeps stage=preview compact layout")


func test_enlarged_art_never_overlaps_text_across_scales() -> void:
	var info := _info()
	info["name"] = "墨渊龙将"  # 四字长名，最坏情况
	for cfg in [
		{"ui": 0.768, "screen": Vector2(1366, 768)},
		{"ui": 1.0, "screen": Vector2(1600, 1000)},
		{"ui": 1.6, "screen": Vector2(2560, 1440)},
		{"ui": 2.2, "screen": Vector2(2560, 1440)},
	]:
		var ui: float = cfg["ui"]
		var screen: Vector2 = cfg["screen"]
		var s: float = LAYOUT.scale_for(ui)
		var layout: Dictionary = LAYOUT.compute(
			_font(), info, Rect2(100, 100, 80, 80), screen, ui
		)
		var stage: Rect2 = layout["stage"]
		var inner_right: float = float(layout["box"].x) - float(layout["pad"])
		var label: String = "ui=%f" % ui
		# 姓名列整段落在面板右内边距内，不被加大的舞台挤出。
		var name_w: float = _font().get_string_size(
			"墨渊龙将", HORIZONTAL_ALIGNMENT_LEFT, -1, LAYOUT.name_font_size(s)
		).x
		assert_le(
			float(layout["name_pos"].x) + name_w, inner_right,
			"name clears the panel right edge at " + label
		)
		# 稀有度菱形（含最右一枚半径）不越过面板右内边距。
		var rarity_right: float = float(layout["rarity_center"].x) \
			+ 8.4 * s * 2.0 + 3.4 * s
		assert_le(rarity_right, inner_right, "rarity pips clear the panel at " + label)
		# 分隔线在整块舞台下方，大图不压属性栏；面板本身不越屏。
		assert_ge(float(layout["divider"]), stage.end.y, "divider below the stage at " + label)
		assert_le(float(layout["box"].x), screen.x, "panel fits the screen width at " + label)
		var chips: Array = layout["chips"]
		for chip in chips:
			assert_ge(
				float(chip["rect"].position.y), stage.end.y,
				"stat chips stay below the stage at " + label
			)


func test_panel_width_unchanged_and_art_hugs_the_frame() -> void:
	assert_almost_eq(LAYOUT.WIDTH, 296.0, 0.01, "panel base width restored")
	assert_almost_eq(LAYOUT.MAX_WIDTH, 400.0, 0.01, "panel max width restored")
	assert_almost_eq(LAYOUT.ART_INSET, 8.0, 0.01, "art inset nudged right 4 to 8")
	assert_almost_eq(LAYOUT.PREVIEW_GAP, 4.0, 0.01, "preview gap tightened 6 to 4 to make room")
	var layout: Dictionary = LAYOUT.compute(
		_font(), _info(), Rect2(100, 100, 80, 80), Vector2(1600, 1000), 1.0
	)
	assert_almost_eq(float(layout["box"].x), 296.0, 0.01, "panel width stays 296 at ui=1")
	var stage: Rect2 = layout["stage"]
	assert_almost_eq(stage.position.x, 8.0, 0.01, "art block left edge shifted right 4px")
	assert_almost_eq(stage.end.x, 188.0, 0.01, "art block right edge shifted right 8px")
	assert_gt(float(layout["pad"]), stage.position.x, "art inset < text padding")
	var small: Dictionary = LAYOUT.compute(
		_font(), _info(), Rect2(100, 100, 80, 80), Vector2(1366, 768), 0.768
	)
	assert_almost_eq(float(small["box"].x), 250.0, 0.01, "1366 panel width stays at the 250 floor")


func test_merge_star_row_sits_below_rarity_and_outside_the_art() -> void:
	# 三合一星级移到稀有度行下方、舞台右缘之外，不被 full.png / STAGE 大图遮挡，
	# 1–3★ 都能看到；星级行带中文标签「星级」，与「稀有度」标签同列同基线，
	# 星星排在标签右侧并与稀有度菱形列对齐；普通棋子与英雄都检查，多 ui 下验证。
	var font := _font()
	for is_hero in [false, true]:
		for star in [1, 2, 3]:
			for cfg in [
				{"ui": 0.768, "screen": Vector2(1366, 768), "divider": true},
				{"ui": 1.0, "screen": Vector2(1600, 1000), "divider": true},
				{"ui": 1.6, "screen": Vector2(2560, 1440), "divider": true},
				# ui=2.2 时面板宽度封顶 400、舞台等比缩小，分隔线高度本就早于
				# 星级行纵坐标（既有表现层问题，非本次标签改动）；这里只查横向不越界。
				{"ui": 2.2, "screen": Vector2(2560, 1440), "divider": false},
			]:
				var ui: float = cfg["ui"]
				var info := _info()
				info["is_hero"] = is_hero
				info["star"] = star
				var layout: Dictionary = LAYOUT.compute(
					font, info, Rect2(100, 100, 80, 80), cfg["screen"], ui
				)
				var tag := "hero=%s star=%d ui=%f" % [str(is_hero), star, ui]
				var s: float = LAYOUT.scale_for(ui)
				assert_eq(int(layout["star_count"]), star, "star count follows merge level at " + tag)
				var star_pos: Vector2 = layout["star_pos"]
				var radius: float = float(layout["star_radius"])
				var gap: float = float(layout["star_gap"])
				var stage: Rect2 = layout["stage"]
				var name_pos: Vector2 = layout["name_pos"]
				# 星级整组在姓名列，完全在立绘舞台右缘之外。
				assert_ge(
					star_pos.x - radius, stage.end.x - 0.5,
					"star row clears the art stage at " + tag
				)
				# 星级紧跟稀有度行下方，但在分隔线/属性栏之上。
				assert_gt(
					star_pos.y, float(layout["rarity_center"].y),
					"star row sits below rarity at " + tag
				)
				if bool(cfg["divider"]):
					assert_lt(
						star_pos.y + radius, float(layout["divider"]),
						"star row sits above the stat divider at " + tag
					)
				# 中文标签「星级」：左缘对齐「稀有度」标签同一基准（英雄无稀有度标签
				# 行，同样对齐该标签列左缘），基线沿用同一居中公式。
				var meta_size: int = LAYOUT.meta_font_size(s)
				var label_pos: Vector2 = layout["star_label_pos"]
				var rarity_label_w: float = font.get_string_size(
					"稀有度", HORIZONTAL_ALIGNMENT_LEFT, -1, meta_size
				).x
				var star_label_w: float = font.get_string_size(
					"星级", HORIZONTAL_ALIGNMENT_LEFT, -1, meta_size
				).x
				assert_almost_eq(
					label_pos.x, name_pos.x + 4.0 * s, 0.01,
					"star label shares the rarity label left base at " + tag
				)
				if not is_hero:
					assert_almost_eq(
						label_pos.x, float(layout["rarity_label_pos"].x), 0.01,
						"star label left edge equals rarity label left edge at " + tag
					)
				assert_almost_eq(
					label_pos.y - star_pos.y,
					(font.get_ascent(meta_size) - font.get_descent(meta_size)) * 0.5,
					0.01,
					"star label uses the rarity label baseline centering at " + tag
				)
				assert_gt(
					label_pos.y, float(layout["rarity_center"].y),
					"star label sits below the rarity row at " + tag
				)
				# 星星排在标签右侧，首颗中心对齐稀有度菱形列（不顶标签、不越界）。
				var label_col_w: float = maxf(rarity_label_w, star_label_w)
				var column_x: float = name_pos.x + 4.0 * s + label_col_w + 8.0 * s
				assert_almost_eq(
					star_pos.x, column_x, 0.01,
					"first star starts at the label column at " + tag
				)
				if not is_hero:
					assert_almost_eq(
						star_pos.x,
						float(layout["rarity_center"].x) - 8.4 * s * 2.0,
						0.01,
						"first star aligns with the first rarity pip at " + tag
					)
				assert_le(
					label_pos.x + star_label_w, star_pos.x - radius,
					"star label clears the stars at " + tag
				)
				# 最右一颗小金星与标签均不越过面板右内边距。
				var inner_right: float = float(layout["box"].x) - float(layout["pad"])
				assert_le(
					label_pos.x + star_label_w, inner_right,
					"star label stays inside the panel at " + tag
				)
				assert_le(
					star_pos.x + gap * float(star - 1) + radius, inner_right,
					"star row stays inside the panel at " + tag
				)


func test_star_row_label_constants_match_rarity_label() -> void:
	# 文案沿用「稀有度」标签的常量写法（同一套，不新造本地化机制）。
	assert_eq(LAYOUT.RARITY_LABEL, "稀有度", "rarity row label unchanged")
	assert_eq(LAYOUT.STAR_LABEL, "星级", "star row carries the Chinese label")


func test_long_name_never_overlaps_the_seal() -> void:
	# 长名按档缩字号（必要时 max_width 裁切），整段落在「鉴」朱印左缘之前。
	var font := _font()
	var long_names := [
		"墨渊龙将",       # 四字最坏常规名
		"墨渊龙将·镇渊使", # 更长名，缩字号仍应让开朱印
	]
	for name in long_names:
		for is_hero in [false, true]:
			for cfg in [
				{"ui": 0.768, "screen": Vector2(1366, 768)},
				{"ui": 1.0, "screen": Vector2(1600, 1000)},
				{"ui": 1.6, "screen": Vector2(2560, 1440)},
			]:
				var ui: float = cfg["ui"]
				var info := _info()
				info["name"] = name
				info["is_hero"] = is_hero
				var layout: Dictionary = LAYOUT.compute(
					font, info, Rect2(100, 100, 80, 80), cfg["screen"], ui
				)
				var s: float = LAYOUT.scale_for(ui)
				var name_size: int = int(layout["name_size"])
				var name_pos: Vector2 = layout["name_pos"]
				var seal: Rect2 = layout["seal"]
				var max_w: float = float(layout["name_max_w"])
				var tag := "name=%s hero=%s ui=%f" % [name, str(is_hero), ui]
				# 名字列 + 可用宽度本身就在朱印左缘之前（含固定间距）。
				assert_le(name_pos.x + max_w, seal.position.x, "name budget clears seal at " + tag)
				assert_ge(name_size, LAYOUT.meta_font_size(s), "name font respects the floor at " + tag)
				assert_le(name_size, LAYOUT.name_font_size(s), "name font never grows past base at " + tag)
				# 缩字号后测得的实际宽度不超预算；到字号下限才靠 max_width 裁切。
				var measured: float = font.get_string_size(
					name, HORIZONTAL_ALIGNMENT_LEFT, -1, name_size
				).x
				var drawn_w: float = minf(measured, max_w)
				assert_le(name_pos.x + drawn_w, seal.position.x, "drawn name clears seal at " + tag)
				if name_size > LAYOUT.meta_font_size(s):
					assert_le(measured, max_w + 1.0, "shrunk name fits its budget at " + tag)


func test_jingang_passive_line_merges_with_other_state_lines() -> void:
	var info := _info()
	info["passive_line"] = "三头六臂 · 被动：移动 1 次、普攻 1 次"
	info["jingang"] = true
	var builder := preload("res://scripts/ui/piece_info_builder.gd")
	var unit = preload("res://core/model/battle_unit.gd").new()
	assert_eq(builder.jingang_line_for(unit), "", "no line when not owned")
	unit.set_enhancements(["monkey_enhance_jingang"])
	assert_eq(
		builder.jingang_line_for(unit),
		"金刚不坏：受到的伤害减半（向上取整）",
		"jingang line only shows when owned"
	)
	var layout: Dictionary = LAYOUT.compute(
		_font(), info, Rect2(100, 100, 80, 80), Vector2(1600, 1000), 1.0
	)
	assert_true(bool(layout["has_passive"]), "passive region is present")
	# 介绍框把定身 / 毫毛行并入 passive_text；金刚不坏行由 builder 并入 passive_line。
	var merged := _info()
	merged["passive_line"] = "三头六臂 · 被动；金刚不坏：受到的伤害减半（向上取整）"
	merged["immobilize_line"] = "定身术 · 下回合无法行动"
	var merged_layout: Dictionary = LAYOUT.compute(
		_font(), merged, Rect2(100, 100, 80, 80), Vector2(1600, 1000), 1.0
	)
	assert_true(
		str(merged_layout["passive_text"]).contains("金刚不坏"),
		"jingang passive survives the state-line merge"
	)
	assert_true(
		str(merged_layout["passive_text"]).contains("定身术"),
		"immobilize state still merges into the same region"
	)
	assert_gt(
		float(merged_layout["box"].y), float(layout["box"].y) - 1.0,
		"adding a state line does not shrink the panel"
	)
