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
