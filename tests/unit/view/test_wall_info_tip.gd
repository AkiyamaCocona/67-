extends TestCase

## 安检墙悬停介绍栏单测（纯文本/布局/显隐；不加载主场景）：
## - 标题「安检墙」、说明含三句硬性要求（只能被敌方普通攻击伤害 / 技能不能选墙 / 己方无法攻击）；
## - 血量显示「当前 hp / max_hp」，受损红色强调、满血白；归属按视角显示己方/敌方；
## - 落点在墙朝画面中心一侧（左半屏向右、右半屏向左）且夹在屏幕安全边距内；
## - 显示/离开 80ms 收起；纯被动层（MOUSE_FILTER_IGNORE / HOVER_HINT 层级）。

const WallInfoTip := preload("res://scripts/ui/wall_info_tip.gd")
const UiLayers := preload("res://scripts/ui/ui_layers.gd")
const WallArt := preload("res://scripts/art/wall_art.gd")


func _wall_info_cells(count: int, hp: int, max_hp: int, owner_side := "player") -> Dictionary:
	var cells: Array = []
	for i in count:
		cells.append(Vector2i(2 + i, 3))
	return {
		"wall_id": "wall_1",
		"owner_id": "u_1",
		"owner_side": owner_side,
		"cells": cells,
		"hp": hp,
		"max_hp": max_hp,
	}


func _wall_info(hp: int, max_hp: int, owner_side := "player") -> Dictionary:
	return _wall_info_cells(3, hp, max_hp, owner_side)


func test_title_and_desc_carry_the_three_mandatory_statements() -> void:
	var previous := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	assert_eq(WallInfoTip.title_text(), "安检墙", "title comes from zh_CN wall.anjian.name")
	var desc := WallInfoTip.desc_text()
	assert_true(desc != "", "wall.anjian.desc is localized (run --import after editing csv)")
	assert_true(desc.contains("只能被敌方普通攻击伤害"), "desc states only enemy basic attacks hurt it")
	assert_true(desc.contains("技能不能选墙"), "desc states skills cannot target it")
	assert_true(desc.contains("己方无法攻击"), "desc states allies cannot attack it")
	assert_true(desc.contains("整面墙共用一个血池"), "desc states shared hp pool")
	assert_false(desc.contains("每格 30"), "wall desc no longer hardcodes per-cell 30")
	var info: Dictionary = WallInfoTip.build_info(_wall_info(86, 90), "己方")
	var info_desc := str(info.get("desc", ""))
	assert_true(info_desc.contains("只能被敌方普通攻击伤害"), "tip data keeps mandatory sentence 1")
	assert_true(info_desc.contains("技能不能选墙"), "tip data keeps mandatory sentence 2")
	assert_true(info_desc.contains("己方无法攻击"), "tip data keeps mandatory sentence 3")
	TranslationServer.set_locale(previous)


func test_missing_translation_falls_back_to_chinese_final_text() -> void:
	# 翻译缺失（空串或返回 key）时仍必须带三句硬性说明；正常翻译优先用 tr()。
	for missing in ["", WallInfoTip.DESC_KEY]:
		var desc := WallInfoTip.resolve_desc(missing)
		assert_true(desc.contains("只能被敌方普通攻击伤害"), "fallback keeps sentence 1")
		assert_true(desc.contains("技能不能选墙"), "fallback keeps sentence 2")
		assert_true(desc.contains("己方无法攻击"), "fallback keeps sentence 3")
		assert_true(desc.contains("整面墙共用一个血池"), "fallback keeps shared hp pool text")
		assert_false(desc.contains("每格 30"), "new fallback desc has no static per-cell 30")
	assert_eq(WallInfoTip.resolve_desc("translated text"), "translated text",
		"normal translation is preferred over fallback")
	var previous := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	var zh := WallInfoTip.desc_text()
	assert_true(zh.contains("只能被敌方普通攻击伤害") and zh.contains("技能不能选墙")
		and zh.contains("己方无法攻击"), "zh_CN translation path still carries three statements")
	TranslationServer.set_locale(previous)


func test_dynamic_per_cell_line_30_and_60() -> void:
	var previous := str(TranslationServer.get_locale())
	TranslationServer.set_locale("zh_CN")
	# 2★ 3 格 90 → 每格 30；3★ 5 格 300 → 每格 60；受损后每格仍显示满值。
	var three: Dictionary = WallInfoTip.build_info(_wall_info(90, 90), "己方")
	assert_eq(int(three.get("per_cell", 0)), 30, "3-cell wall per cell = 90 / 3")
	assert_eq(str(three.get("per_cell_text", "")), "每格 30 点生命", "3-cell wall text 30")

	var five: Dictionary = WallInfoTip.build_info(_wall_info_cells(5, 300, 300), "敌方")
	assert_eq(int(five.get("per_cell", 0)), 60, "5-cell wall per cell = 300 / 5")
	assert_eq(str(five.get("per_cell_text", "")), "每格 60 点生命", "5-cell wall text 60")
	assert_eq(str(five.get("hp_text", "")), "300 / 300", "5-cell wall hp 300 / 300")
	assert_eq(str(five.get("title", "")), "安检墙", "title preserved")
	var five_desc := str(five.get("desc", ""))
	for phrase in ["只能被敌方普通攻击伤害", "技能不能选墙", "己方无法攻击"]:
		assert_true(five_desc.contains(phrase), "5-cell desc keeps '%s'" % phrase)
	assert_true(five_desc.contains("整面墙共用一个血池"), "5-cell desc keeps shared hp pool")
	assert_eq(five.get("owner_color", null), WallArt.FRAME_ENEMY, "enemy owner color preserved")

	var hurt_five: Dictionary = WallInfoTip.build_info(_wall_info_cells(5, 200, 300), "敌方")
	assert_eq(int(hurt_five.get("per_cell", 0)), 60, "hurt 5-cell wall still shows per-cell max 60")
	assert_true(bool(hurt_five.get("hurt", false)), "hurt flag on damaged wall")
	assert_eq(str(hurt_five.get("hp_text", "")), "200 / 300", "hurt wall shows current / max")
	assert_eq(str(hurt_five.get("per_cell_text", "")), "每格 60 点生命", "hurt wall per-cell text")

	var one: Dictionary = WallInfoTip.build_info(_wall_info_cells(1, 60, 60), "player")
	assert_eq(int(one.get("per_cell", 0)), 60, "1-cell 3★ wall per cell = 60")

	# 无 cells → 不显示该行。
	var omitted: Dictionary = WallInfoTip.build_info(_wall_info_cells(0, 300, 300), "己方")
	assert_eq(int(omitted.get("per_cell", -1)), 0, "no cells -> per_cell 0")
	assert_eq(str(omitted.get("per_cell_text", "x")), "", "no cells -> empty per-cell text")
	# 翻译缺失 / 返回 key / 缺 %d 占位时中文回退；正常模板照用。
	assert_eq(WallInfoTip.per_cell_text_for(60, WallInfoTip.PER_CELL_KEY), "每格 60 点生命",
		"missing translation falls back to Chinese per-cell text")
	assert_eq(WallInfoTip.per_cell_text_for(60, ""), "每格 60 点生命",
		"empty template uses zh_CN or Chinese fallback")
	assert_eq(WallInfoTip.per_cell_text_for(60, "HP per cell: %d"), "HP per cell: 60",
		"translation template with %d is used")
	assert_eq(WallInfoTip.per_cell_text_for(60, "no placeholder"), "每格 60 点生命",
		"template without %d falls back to Chinese")
	assert_eq(WallInfoTip.per_cell_text_for(0), "", "per_cell 0 omits the line")
	TranslationServer.set_locale(previous)


func test_hp_text_and_hurt_highlight() -> void:
	assert_eq(WallInfoTip.hp_text(86, 90), "86 / 90", "hp shows current / max")
	assert_eq(WallInfoTip.hp_text(90, 90), "90 / 90", "full hp still shows current / max")
	var hurt: Dictionary = WallInfoTip.build_info(_wall_info(86, 90), "己方")
	assert_true(bool(hurt.get("hurt", false)), "hurt flag for hp < max_hp")
	assert_eq(str(hurt.get("hp_text", "")), "86 / 90", "hurt hp text")
	assert_eq(hurt.get("hp_color", null), WallArt.HP_HURT, "hurt hp is emphasized red")
	var full: Dictionary = WallInfoTip.build_info(_wall_info(90, 90), "己方")
	assert_false(bool(full.get("hurt", true)), "full hp is not hurt")
	assert_eq(full.get("hp_color", null), WallArt.HP_FULL, "full hp is white")


func test_owner_label_follows_board_view_side() -> void:
	assert_eq(WallInfoTip.owner_text("player", "player"), "己方", "own wall on player view")
	assert_eq(WallInfoTip.owner_text("enemy", "player"), "敌方", "enemy wall on player view")
	assert_eq(WallInfoTip.owner_text("player", "enemy"), "敌方", "flipped view swaps owner label")
	assert_eq(WallInfoTip.owner_text("enemy", "enemy"), "己方", "flipped view enemy is own side")
	assert_eq(WallInfoTip.owner_text("", "player"), "", "unknown side has no owner label")
	var enemy_info: Dictionary = WallInfoTip.build_info(_wall_info(86, 90, "enemy"), "敌方")
	assert_eq(enemy_info.get("owner_color", null), WallArt.FRAME_ENEMY,
		"enemy owner label matches enemy red frame")
	var friend_info: Dictionary = WallInfoTip.build_info(_wall_info(86, 90, "player"), "己方")
	assert_ne(friend_info.get("owner_color", null), WallArt.FRAME_ENEMY,
		"friendly owner label keeps ink color")


func test_layout_places_panel_toward_screen_center() -> void:
	var font := SystemFont.new()
	var info: Dictionary = WallInfoTip.build_info(_wall_info(86, 90), "己方")
	var screen := Vector2(1600, 1000)
	var left_anchor := Rect2(40, 420, 240, 80)
	var left_layout: Dictionary = WallInfoTip.compute_layout(font, info, left_anchor, screen, 1.0)
	var left_rect: Rect2 = left_layout["rect"]
	assert_eq(str(left_layout.get("side", "")), "right", "wall on left half opens to the right")
	assert_ge(left_rect.position.x, left_anchor.end.x, "panel sits to the right of the wall")
	assert_ge(left_rect.position.x, 0.0, "panel stays on screen (left)")
	assert_le(left_rect.end.x, screen.x, "panel stays on screen (right)")
	assert_ge(left_rect.position.y, 0.0, "panel stays on screen (top)")
	assert_le(left_rect.end.y, screen.y, "panel stays on screen (bottom)")
	var right_anchor := Rect2(screen.x - 280, 420, 240, 80)
	var right_layout: Dictionary = WallInfoTip.compute_layout(font, info, right_anchor, screen, 1.0)
	var right_rect: Rect2 = right_layout["rect"]
	assert_eq(str(right_layout.get("side", "")), "left", "wall on right half opens to the left")
	assert_le(right_rect.end.x, right_anchor.position.x, "panel sits to the left of the wall")
	assert_le(right_rect.end.x, screen.x, "panel stays on screen")
	assert_le(right_rect.end.y, screen.y, "panel stays on screen")
	assert_gt(float(left_layout["box"].y), 0.0, "panel has measured height")
	assert_eq(left_layout["desc_h"], right_layout["desc_h"], "desc height independent of side")
	assert_eq(str(left_layout.get("per_cell_text", "")), "每格 30 点生命",
		"layout carries the per-cell line")
	assert_gt(float(left_layout.get("per_cell_y", 0.0)), float(left_layout.get("hp_y", 0.0)),
		"per-cell line sits below the hp line")
	assert_gt(float(left_layout.get("divider_y", 0.0)), float(left_layout.get("per_cell_y", 0.0)),
		"divider sits below the per-cell line")
	var bare: Dictionary = WallInfoTip.build_info(_wall_info_cells(0, 86, 90), "己方")
	var bare_layout: Dictionary = WallInfoTip.compute_layout(font, bare, left_anchor, screen, 1.0)
	assert_gt(float(left_layout["box"].y), float(bare_layout["box"].y),
		"per-cell line adds a row to the measured panel")


func test_show_and_hide_with_delay() -> void:
	var tip = WallInfoTip.new()
	tip.setup(SystemFont.new())
	assert_eq(tip.mouse_filter, Control.MOUSE_FILTER_IGNORE, "tip never blocks clicks")
	assert_eq(tip.z_index, UiLayers.HOVER_HINT, "tip uses passive hover hint layer")
	assert_false(tip.is_showing(), "hidden initially")
	var info: Dictionary = WallInfoTip.build_info(_wall_info(86, 90), "敌方")
	tip.show_info(info, Rect2(100, 200, 240, 80), Vector2(1600, 1000), 1.0)
	assert_true(tip.is_showing(), "shown after show_info")
	assert_true(tip.visible, "node visible")
	assert_eq(str(tip.current_info().get("title", "")), "安检墙", "current info carries title")
	tip.hide_info()
	assert_true(tip.is_showing(), "hide is delayed ~80ms")
	tip.advance(WallInfoTip.HIDE_DELAY * 0.5)
	assert_true(tip.is_showing(), "still visible before the 80ms timer")
	tip.advance(WallInfoTip.HIDE_DELAY * 0.6)
	assert_false(tip.is_showing(), "hidden after the ~80ms delay")
	assert_false(tip.visible, "node hidden")
	# 立即收起路径（进入选点聚焦/技能栏/拖拽等让位）。
	tip.show_info(info, Rect2(100, 200, 240, 80), Vector2(1600, 1000), 1.0)
	tip.hide_info(0.0)
	assert_false(tip.is_showing(), "immediate hide works")
	tip.free()
