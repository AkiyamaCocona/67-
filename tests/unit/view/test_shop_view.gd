extends TestCase

## 商店 UI 的纯几何/显示规则：不依赖场景树，验证不同分辨率下面板位置与星级钳制。

const ShopLayoutScript := preload("res://scripts/shop/shop_layout.gd")
const ShopViewBuild := preload("res://scripts/shop/shop_view_build.gd")
const ShopViewScript := preload("res://scripts/shop/shop_view.gd")
const ShopViewLayoutScript := preload("res://scripts/shop/shop_view_layout.gd")
const ShopHeaderScript := preload("res://scripts/shop/shop_header_view.gd")
const ShopSlotScript := preload("res://scripts/shop/shop_slot_view.gd")
const LobbyThemeScript := preload("res://scenes/lobby/lobby_theme.gd")
const TurnHudScript := preload("res://scripts/match/turn_hud.gd")


func test_panel_sits_in_right_column_at_1600x1000() -> void:
	# 无左锚点的后备布局：宽度保持基准 320ui，右缘同样避开「结束回合」按钮。
	var metrics: Dictionary = ShopLayoutScript.metrics_for(Vector2(1600, 1000))
	var panel: Rect2 = metrics["panel"]
	var button: Rect2 = TurnHudScript.metrics_for(Vector2(1600, 1000))["button"]
	assert_almost_eq(panel.position.x, 1082.0, 0.01, "fallback panel left")
	assert_almost_eq(panel.position.y, 16.0, 0.01, "panel top")
	assert_almost_eq(panel.size.x, 320.0, 0.01, "fallback panel width")
	assert_almost_eq(panel.size.y, 638.0, 0.01, "panel height")
	assert_almost_eq(panel.end.y, 654.0, 0.01, "panel bottom stays above the bench")
	assert_almost_eq(
		panel.end.x,
		button.position.x - ShopLayoutScript.END_TURN_GAP,
		0.01,
		"fallback panel stops clear of end-turn button"
	)
	assert_lt(panel.end.x, 1600.0, "panel must stay inside the screen")
	assert_lt(panel.end.y, 1000.0, "panel must stay inside the screen")
	assert_lt(panel.position.y, 26.0, "panel should start near the top of the screen")
	assert_gt(panel.position.y, 8.0, "panel keeps a small top margin for its shadow")


func test_panel_keeps_bench_clear_at_1366x768() -> void:
	var screen := Vector2(1366, 768)
	var metrics: Dictionary = ShopLayoutScript.metrics_for(screen)
	var panel: Rect2 = metrics["panel"]
	var button: Rect2 = TurnHudScript.metrics_for(screen)["button"]
	var ui: float = float(metrics["ui"])
	assert_almost_eq(
		panel.end.x,
		button.position.x - ShopLayoutScript.END_TURN_GAP * ui,
		0.01,
		"fallback panel keeps clear of end-turn at small screen"
	)
	assert_gt(panel.position.x, 900.0, "panel should stay in the right column")
	assert_lt(panel.end.x, 1366.0, "panel must not overflow right")
	assert_lt(panel.end.y, 768.0, "panel must not overflow bottom")
	assert_gt(panel.size.x, 236.0, "panel should remain readable")
	assert_gt(panel.size.y, 480.0, "panel should keep room for five taller slots")


func test_panel_keeps_right_margin_at_1920x1080() -> void:
	var screen := Vector2(1920, 1080)
	var metrics: Dictionary = ShopLayoutScript.metrics_for(screen)
	var panel: Rect2 = metrics["panel"]
	var ui: float = float(metrics["ui"])
	var button: Rect2 = TurnHudScript.metrics_for(screen)["button"]
	assert_almost_eq(
		panel.end.x,
		button.position.x - ShopLayoutScript.END_TURN_GAP * ui,
		0.01,
		"fallback panel keeps clear of the end-turn button"
	)
	assert_false(panel.intersects(button), "fallback panel never overlaps end-turn button")
	assert_lt(panel.end.y, 1080.0, "panel must fit vertically")


func test_explicit_left_x_places_panel_next_to_board() -> void:
	var screen := Vector2(1600, 1000)
	var button: Rect2 = TurnHudScript.metrics_for(screen)["button"]
	var metrics: Dictionary = ShopLayoutScript.metrics_for(screen, 1040.0)
	var panel: Rect2 = metrics["panel"]
	var expected_right := button.position.x - ShopLayoutScript.END_TURN_GAP
	assert_almost_eq(panel.position.x, 1040.0, 0.01, "explicit left x")
	assert_almost_eq(panel.end.x, expected_right, 0.01, "right edge reaches near end-turn button")
	assert_almost_eq(panel.size.x, expected_right - 1040.0, 0.01, "widened panel fills available width")
	assert_gt(panel.size.x, 320.0, "panel widens beyond the old 320ui width")
	assert_le(panel.size.x, ShopLayoutScript.PANEL_MAX_WIDTH, "available width here stays below max width")
	assert_almost_eq(panel.position.y, 16.0, 0.01, "top hugs the screen top")
	assert_almost_eq(panel.end.y, 654.0, 0.01, "bottom stays clear of the bench")
	assert_false(panel.intersects(button), "widened panel leaves the end-turn button clear")


func test_expanded_panel_max_width_keeps_card_ratio_and_leaves_gap_at_all_resolutions() -> void:
	var cases := [
		{"screen": Vector2(1600, 1000), "left_x": 1039.26},
		{"screen": Vector2(1366, 768), "left_x": 809.13},
		{"screen": Vector2(1920, 1080), "left_x": 1137.76},
		{"screen": Vector2(2560, 1440), "left_x": 1516.32},
	]
	for cfg in cases:
		var screen: Vector2 = cfg["screen"]
		var left_x: float = float(cfg["left_x"])
		var ui: float = ShopLayoutScript.ui_for(screen)
		var button: Rect2 = TurnHudScript.metrics_for(screen)["button"]
		var metrics: Dictionary = ShopLayoutScript.metrics_for(screen, left_x)
		var panel: Rect2 = metrics["panel"]
		var max_w := ShopLayoutScript.PANEL_MAX_WIDTH * ui
		var button_edge := button.position.x - ShopLayoutScript.END_TURN_GAP * ui
		var expected_w := minf(button_edge - left_x, max_w)
		assert_almost_eq(panel.position.x, left_x, 0.01, "panel left anchor stays fixed at %s" % str(screen))
		assert_almost_eq(panel.size.x, expected_w, 0.02, "panel width = min(available, max) at %s" % str(screen))
		assert_le(panel.size.x, max_w + 0.01, "panel width never exceeds PANEL_MAX_WIDTH at %s" % str(screen))
		assert_le(panel.end.x, button_edge + 0.01, "panel right edge never crosses end-turn clearance at %s" % str(screen))
		if expected_w < max_w - 0.01:
			assert_almost_eq(panel.end.x, button_edge, 0.02, "uncapped panel stops at button gap at %s" % str(screen))
		else:
			assert_almost_eq(panel.end.x, left_x + max_w, 0.02, "capped panel leaves spare room before button at %s" % str(screen))
			assert_ge(button.position.x - panel.end.x, ShopLayoutScript.END_TURN_GAP * ui - 0.01, "capped panel keeps at least minimum gap at %s" % str(screen))
		assert_false(panel.intersects(button), "widened panel stays off end-turn button at %s" % str(screen))
		assert_gt(panel.size.x, ShopLayoutScript.PANEL_WIDTH * ui + 1.0, "panel widens beyond fallback at %s" % str(screen))
		assert_almost_eq(panel.position.y, ShopLayoutScript.TOP_OFFSET * ui, 0.01, "top offset at %s" % str(screen))
		assert_almost_eq(panel.size.y, ShopLayoutScript.PANEL_HEIGHT * ui, 0.01, "height stays 638ui at %s" % str(screen))
		assert_lt(panel.end.x, screen.x, "expanded panel stays inside screen at %s" % str(screen))
		assert_lt(panel.end.y, screen.y, "expanded panel stays above screen bottom at %s" % str(screen))
		var geo: Dictionary = ShopLayoutScript.slots_metrics(panel.size, ui)
		assert_almost_eq(float(geo["row_h"]), ShopLayoutScript.SLOT_HEIGHT * ui, 0.01, "card height 83ui at %s" % str(screen))
		var last_bottom := float(geo["slots_y"]) + float(geo["row_h"]) * 5.0 + float(geo["row_gap"]) * 4.0
		assert_almost_eq(
			last_bottom,
			panel.size.y - ShopLayoutScript.SLOT_BOTTOM_MARGIN * ui,
			0.01,
			"5 slots fill the panel bottom at %s" % str(screen)
		)
		# 加宽后货位宽度 = 面板宽 - 左右 16ui 内边距；卡宽/卡高落在约 4h（3.8–4.2h）保持横向协调。
		var slot_w := panel.size.x - 32.0 * ui
		assert_gt(slot_w, 288.0 * ui, "slot card widens with the panel at %s" % str(screen))
		var card_ratio := slot_w / (ShopLayoutScript.SLOT_HEIGHT * ui)
		assert_ge(card_ratio, 3.8, "card width/height ratio around 4h at %s" % str(screen))
		assert_le(card_ratio, 4.2, "card width/height ratio not overly wide at %s" % str(screen))


func test_ui_scale_matches_shop_layout() -> void:
	assert_almost_eq(ShopLayoutScript.ui_for(Vector2(1600, 1000)), 1.0, 0.001, "reference ui")
	assert_almost_eq(ShopLayoutScript.ui_for(Vector2(1920, 1080)), 1.08, 0.001, "scaled ui")
	assert_almost_eq(ShopLayoutScript.ui_for(Vector2(640, 480)), 0.62, 0.001, "ui clamps low")


func test_star_level_is_clamped_to_one_and_five() -> void:
	assert_eq(ShopLayoutScript.star_count(0, 5), 1, "level below 1 clamps up")
	assert_eq(ShopLayoutScript.star_count(1, 5), 1, "level 1")
	assert_eq(ShopLayoutScript.star_count(3, 5), 3, "level 3")
	assert_eq(ShopLayoutScript.star_count(8, 5), 5, "level above cap clamps down")


func test_level_chinese_numeral() -> void:
	assert_eq(ShopLayoutScript.level_char_for(1), "一")
	assert_eq(ShopLayoutScript.level_char_for(5), "五")
	assert_eq(ShopLayoutScript.level_char_for(99), "八", "out of range falls back to last known numeral")


func test_slots_keep_83ui_height_and_freed_space_only_adds_gaps() -> void:
	var panel_size := Vector2(320.0, 638.0)
	var geo: Dictionary = ShopLayoutScript.slots_metrics(panel_size, 1.0)
	# 行距定为 13ui，纵向重新分配：控件行回 52ui（底 120ui）、首格 145.5ui、卡高 83ui、底部 25.5ui；
	# 145.5 + 5×83 + 4×13 + 25.5 = 638，首尾圆牌到控件底/面板底留白均为 14.876ui；
	# 相邻行圆牌一左一右，纵向允许交叠约 8.25ui（水平错开不相交）。
	assert_almost_eq(float(geo["slots_y"]), 145.5, 0.01, "first slot y rebalanced for 13ui row gap")
	assert_lt(float(geo["slots_y"]), 165.0, "old slot start was 165ui")
	assert_gt(float(geo["slots_y"]), ShopLayoutScript.CONTROLS_TOP + ShopLayoutScript.CONTROLS_ROW_HEIGHT * 2.0 + ShopLayoutScript.CONTROLS_ROW_GAP, "slots stay below two control rows")
	assert_almost_eq(ShopLayoutScript.CONTROLS_TOP, 52.0, 0.001, "controls row returns to 52ui")
	assert_almost_eq(float(geo["row_gap"]), 13.0, 0.01, "row gap tuned to 13ui between card rectangles")
	assert_lt(float(geo["row_gap"]), 17.0, "row gap smaller than the previous 17ui layout")
	assert_almost_eq(float(geo["row_h"]), 83.0, 0.01, "card height stays 83ui")
	assert_almost_eq(float(geo["row_h"]), ShopLayoutScript.SLOT_HEIGHT, 0.01, "slot height constant is 83ui")
	assert_almost_eq(float(geo["bottom"]), 612.5, 0.01, "slot area ends 25.5ui above panel bottom")
	var last_bottom := float(geo["slots_y"]) + float(geo["row_h"]) * 5.0 + float(geo["row_gap"]) * 4.0
	assert_almost_eq(
		last_bottom,
		float(geo["bottom"]),
		0.01,
		"145.5 + 5*83 + 4*13 ends at 612.5ui (638 - 25.5)"
	)
	assert_le(last_bottom, panel_size.y - ShopLayoutScript.SLOT_BOTTOM_MARGIN + 0.01, "slots never overflow the panel")
	assert_almost_eq(last_bottom + ShopLayoutScript.SLOT_BOTTOM_MARGIN, panel_size.y, 0.01, "vertical layout sums to panel height")
	assert_almost_eq(panel_size.x, ShopLayoutScript.PANEL_WIDTH, 0.01, "fallback panel width unchanged")
	assert_almost_eq(panel_size.y, ShopLayoutScript.PANEL_HEIGHT, 0.01, "panel height unchanged")
	assert_almost_eq(ShopLayoutScript.SLOT_BOTTOM_MARGIN, 25.5, 0.001, "bottom margin rebalanced to 25.5ui")
	# 1.24h 圆牌：越卡 0.128h≈10.624ui；末格圆牌外缘 ≤638ui，首格圆牌顶缘不侵控件底 120ui。
	var overhang_ui := 0.128 * ShopLayoutScript.SLOT_HEIGHT
	var outer_diameter_ui := 2.0 * (0.62 + 0.008) * ShopLayoutScript.SLOT_HEIGHT
	assert_le(last_bottom + overhang_ui, panel_size.y + 0.01, "last medallion outer edge stays inside panel bottom")
	assert_gt(panel_size.y - (last_bottom + overhang_ui), 10.0, "last medallion keeps generous bottom margin")
	var controls_bottom := ShopLayoutScript.CONTROLS_TOP \
		+ ShopLayoutScript.CONTROLS_ROW_HEIGHT * 2.0 \
		+ ShopLayoutScript.CONTROLS_ROW_GAP
	var first_ring_top := float(geo["slots_y"]) - overhang_ui
	assert_gt(first_ring_top, controls_bottom + 10.0, "first medallion clears controls bottom with margin")
	# 相邻行圆牌纵向越叠但左右错开：卡宽 288ui 时水平中心距 (288 - 2×0.82×83)=151.88ui > 外径 104.25ui。
	var center_step_ui := ShopLayoutScript.SLOT_HEIGHT + ShopLayoutScript.SLOT_ROW_GAP
	assert_lt(center_step_ui, outer_diameter_ui, "adjacent rows allow vertical medallion overlap")
	assert_almost_eq(outer_diameter_ui - center_step_ui, 8.248, 0.01, "13ui row gap leaves about 8.25ui vertical medallion overlap")
	var min_card_w := 288.0
	var horiz_center_dist := min_card_w - 2.0 * 0.82 * ShopLayoutScript.SLOT_HEIGHT
	assert_gt(horiz_center_dist, outer_diameter_ui, "alternating-row medallions stay horizontally separated")
	assert_gt(center_step_ui * 2.0, outer_diameter_ui, "same-side rows two apart stay vertically separated")
	assert_almost_eq(first_ring_top - controls_bottom, panel_size.y - (last_bottom + overhang_ui), 0.01, "top and bottom medallion margins are symmetric")


func test_shop_slots_and_removed_ui_in_real_view_layout() -> void:
	var header = ShopHeaderScript.new()
	header.setup(LobbyThemeScript.make_font())
	header.layout_for(320.0, 1.0)
	assert_almost_eq(header.size.y, ShopLayoutScript.HEADER_HEIGHT, 0.01, "header compressed to 46ui")
	assert_eq(header.get_child_count(), 2, "header keeps only title and seal")
	assert_true(header.find_child("ShopTitle", true, false) != null, "商肆 title stays")
	assert_eq(header.get("_subtitle"), null, "private-shop subtitle removed")
	assert_eq(header.get("_rule"), null, "gold rule removed")
	assert_eq(header.get("_rule_dot"), null, "diamond rule dot removed")
	header.free()

	var view = ShopViewScript.new()
	view._font = LobbyThemeScript.make_font()
	view._build()
	var layout = ShopViewLayoutScript.new()
	layout.setup(view)
	layout.layout_for(Vector2(1600, 1000), 1040.0)
	assert_eq(view._slots.size(), 5, "still five slots")
	assert_almost_eq(view._panel.position.x, 1040.0, 0.01, "panel left stays anchored")
	assert_almost_eq(view._panel.size.x, 362.0, 0.01, "panel widens right up to the end-turn button gap")
	assert_almost_eq(view._panel.size.y, 638.0, 0.01, "panel height unchanged")
	assert_eq(view.get("_footer"), null, "footer hint removed")
	var texts := _collect_label_texts(view._panel)
	assert_false(texts.has("按 住 拖 到 友 方 区 域"), "drag hint text removed")
	assert_false(texts.has("私 店 · 奇 货 可 居"), "subtitle text removed")
	assert_true(texts.has("商 肆"), "title text remains")
	assert_almost_eq(view._header.size.y, ShopLayoutScript.HEADER_HEIGHT, 0.01, "header height compact")
	assert_almost_eq(view._level_caption.position.y, ShopLayoutScript.CONTROLS_TOP, 0.01, "controls move up under compact header")

	var geo: Dictionary = ShopLayoutScript.slots_metrics(view._panel.size, 1.0)
	var row_h := float(geo["row_h"])
	var row_gap := float(geo["row_gap"])
	for i in view._slots.size():
		var slot = view._slots[i]
		assert_almost_eq(slot.position.x, 16.0, 0.01, "slot %d left margin" % i)
		assert_almost_eq(slot.position.y, float(geo["slots_y"]) + i * (row_h + row_gap), 0.01, "slot %d y" % i)
		assert_almost_eq(slot.size.x, 330.0, 0.01, "slot %d width follows widened panel" % i)
		assert_almost_eq(slot.size.y, 83.0, 0.01, "slot %d keeps original 83ui height" % i)
	var last = view._slots[4]
	assert_almost_eq(last.position.y + last.size.y, float(geo["bottom"]), 0.01, "last slot ends at bottom boundary")
	assert_le(
		last.position.y + last.size.y,
		view._panel.size.y - ShopLayoutScript.SLOT_BOTTOM_MARGIN + 0.01,
		"slots stay above panel bottom / bench"
	)
	view.free()


func test_1366x768_slot_height_restored_and_text_still_fits() -> void:
	# 主场景 1366×768：左锚点 809.13、面板封顶 364ui×0.768=279.552px，卡宽 254.976px。
	var metrics: Dictionary = ShopLayoutScript.metrics_for(Vector2(1366, 768), 809.13)
	var ui: float = float(metrics["ui"])
	var panel: Rect2 = metrics["panel"]
	assert_almost_eq(panel.size.x, ShopLayoutScript.PANEL_MAX_WIDTH * ui, 0.01, "1366x768 panel capped at max width")
	var geo: Dictionary = ShopLayoutScript.slots_metrics(panel.size, ui)
	assert_almost_eq(ui, 0.768, 0.001, "1366x768 ui")
	assert_almost_eq(float(geo["row_h"]), 83.0 * ui, 0.01, "small-screen slot keeps original 83ui height")
	assert_almost_eq(float(geo["row_h"]), 63.744, 0.01, "1366x768 card height restored to 63.74px")
	assert_almost_eq(float(geo["row_gap"]), 13.0 * ui, 0.01, "small-screen gap scales to 9.98px")
	assert_almost_eq(float(geo["slots_y"]), 145.5 * ui, 0.01, "small-screen first slot y")
	var last_bottom := float(geo["slots_y"]) + float(geo["row_h"]) * 5.0 + float(geo["row_gap"]) * 4.0
	assert_almost_eq(
		last_bottom,
		panel.size.y - ShopLayoutScript.SLOT_BOTTOM_MARGIN * ui,
		0.01,
		"small-screen five slots plus gaps fill panel bottom boundary"
	)
	assert_le(
		last_bottom,
		panel.size.y - ShopLayoutScript.SLOT_BOTTOM_MARGIN * ui + 0.01,
		"small-screen slots stay inside panel"
	)
	var slot_w := panel.size.x - 32.0 * ui
	var slot_h := float(geo["row_h"])
	for mirrored in [false, true]:
		var slot = ShopSlotScript.new()
		slot.setup(1 if mirrored else 0, LobbyThemeScript.make_font())
		slot.set_banner_mirror(mirrored)
		slot.set_piece_full(
			"墨 渊 龙 将",
			"稀有度 五 · 1 星",
			"3 金",
			"货",
			{"id": "dummy", "rarity": 5},
			Color("#3f493f")
		)
		slot.layout_for(Vector2(slot_w, slot_h), ui)
		var name_font: Font = slot._name_label.get_theme_font("font")
		var sub_font: Font = slot._sub_label.get_theme_font("font")
		var name_fs: int = int(slot._name_label.get_theme_font_size("font_size"))
		var sub_fs: int = int(slot._sub_label.get_theme_font_size("font_size"))
		var name_w: float = name_font.get_string_size("墨 渊 龙 将", HORIZONTAL_ALIGNMENT_LEFT, -1, name_fs).x
		var sub_w: float = sub_font.get_string_size("稀有度 五 · 1 星", HORIZONTAL_ALIGNMENT_LEFT, -1, sub_fs).x
		assert_le(name_w, slot._name_label.size.x + 0.01, "name fits new taller small slot (mirror=%s)" % str(mirrored))
		assert_le(sub_w, slot._sub_label.size.x + 0.01, "subtitle fits new taller small slot (mirror=%s)" % str(mirrored))
		slot.free()


func _collect_label_texts(node: Node) -> Array:
	var out: Array = []
	if node is Label:
		out.append((node as Label).text)
	for child in node.get_children():
		out.append_array(_collect_label_texts(child))
	return out
