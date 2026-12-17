extends RefCounted

## 商店面板的纯几何/显示规则：不依赖场景树，便于单测覆盖不同分辨率。

## 基准/后备宽度：主场景传 left_x 时面板会向右加宽（但不超过 PANEL_MAX_WIDTH 上限），
## 此常量只在无左锚点的独立预览/单测后备布局中使用（仍保持可读宽度）。
const PANEL_WIDTH := 320.0
## 面板最大宽度 / ui（2026-12-17 新增）：防止 16:9 宽屏面板吃满过宽；
## 面板宽 = min(左缘到「结束回合」按钮左侧 END_TURN_GAP 的可用宽, PANEL_MAX_WIDTH * ui)，
## 左缘不动，余量留在面板右侧与按钮之间。364ui 时卡宽 = (364-32)ui = 4.0×83ui（约 4.0h）。
const PANEL_MAX_WIDTH := 364.0
## 面板向上延伸到接近画面顶部，给 5 个货位更多高度；下沿保持不变，避免顶到备战席。
const PANEL_HEIGHT := 638.0
const TOP_OFFSET := 16.0
## 面板右缘到右上角「结束回合」按钮左缘的最小间距 / ui（与面板顶边/货位内边距 16ui 协调，
## 同时让开按钮的阴影与 ESC 设置行）。实际右缘由 TurnHud 按钮矩形派生，不写死像素。
const END_TURN_GAP := 20.0
const TURN_HUD_SCRIPT := preload("res://scripts/match/turn_hud.gd")
const SLOT_COUNT := 5
const MAX_STARS := 5
const LEVEL_CHARS := ["一", "二", "三", "四", "五", "六", "七", "八"]
## 左右镜像的货位索引（第 2、4 格：从 0 起算 1、3）；空位/售罄与宝箱候选卡不镜像。
const MIRRORED_SLOT_INDICES := [1, 3]
## 面板内部纵向布局（相对 ui）：圆牌直径 1.24h（外缘 0.628h，单边越卡 0.128h≈10.624ui）。
## 相邻货位行圆牌一左一右（第 1/3/5 格在左、第 2/4 格镜像到右），纵向越卡交叠不会相撞，
## 因此行距收紧为 13ui（兼顾紧凑与卡片间可见间隙；卡片矩形本身不重叠）。
## 纵向重新分配并回到原控件行：CONTROLS_TOP=52ui（两行控件底 120ui）、SLOTS_TOP=145.5ui、
## SLOT_ROW_GAP=13ui、SLOT_BOTTOM_MARGIN=25.5ui；
## 145.5 + 5×83 + 4×13 + 25.5 = 638ui。
## 首格圆牌顶缘 145.5−10.624=134.876ui，距控件底 120ui 留约 14.88ui 余量（不侵控件区）；
## 末格卡底 612.5ui（底部留白 25.5ui），末格圆牌外缘 623.124ui ≤638ui（余量约 14.88ui，不超出面板底）——
## 首尾圆牌到控件底/面板底的留白完全对称；
## 相邻行圆牌纵向交叠约 8.25ui，但相邻格圆牌一左一右水平净距充足（见测试断言）；
## 同侧隔行圆牌纵向中心距 2×(83+13)=192ui，远大于圆牌外径 104.248ui，不会相碰。
const HEADER_HEIGHT := 46.0
const CONTROLS_TOP := 52.0
const CONTROLS_ROW_HEIGHT := 30.0
const CONTROLS_ROW_GAP := 8.0
const SLOT_HEIGHT := 83.0
const SLOTS_TOP := 145.5
const SLOT_ROW_GAP := 13.0
const SLOT_BOTTOM_MARGIN := 25.5


## 5 个货位的纵向几何（货位顶 y、卡高、行距、底部边界）：卡高固定 83ui 不变，
## 行距 17ui 与首格 139ui 吃下删行后的多余高度；大屏/小屏使用同一组相对 ui 的常量，
## 5 格正好排到面板底部内边距（638 − 16 = 139 + 5×83 + 4×17）。
static func slots_metrics(panel_size: Vector2, ui: float) -> Dictionary:
	var slots_y := SLOTS_TOP * ui
	var bottom := panel_size.y - SLOT_BOTTOM_MARGIN * ui
	var avail_h := maxf(1.0, bottom - slots_y)
	var row_gap := SLOT_ROW_GAP * ui
	var row_h := SLOT_HEIGHT * ui
	return {
		"slots_y": slots_y,
		"row_gap": row_gap,
		"row_h": row_h,
		"bottom": bottom,
		"avail_h": avail_h,
	}


## 与商店共用一套缩放：main 用它在面板变高后仍把书法块留在原顶线。
static func ui_for(screen_size: Vector2) -> float:
	return clampf(minf(screen_size.x / 1600.0, screen_size.y / 1000.0), 0.62, 2.2)


## 屏幕尺寸 -> 面板几何。left_x >= 0 时用它作为面板左边（把商店放在棋盘与右侧留白之间），
## 面板向右加宽，宽度 = min(到「结束回合」按钮左缘 END_TURN_GAP*ui 的可用宽, PANEL_MAX_WIDTH*ui)；
## 按钮左缘取自实际 TurnHud 矩形，也可由 main_layout 通过 button_left 传入；宽度封顶后多余空档
## 留在面板右侧与按钮之间（左缘固定）。否则保持 PANEL_WIDTH 后备宽（同样 ≤ 上限且右缘避开按钮）。
## 左边缘、顶边、高度（638ui）、5 格卡高 83ui 与底部位置保持原值。
static func metrics_for(
	screen_size: Vector2,
	left_x := -1.0,
	button_left := -1.0
) -> Dictionary:
	var ui := ui_for(screen_size)
	var top := TOP_OFFSET * ui
	var available_h := maxf(1.0, screen_size.y - top - 24.0 * ui)
	var panel_h := clampf(PANEL_HEIGHT * ui, minf(400.0, available_h), available_h)

	var end_turn_left := button_left
	if end_turn_left <= 0.0:
		var button_rect: Rect2 = TURN_HUD_SCRIPT.metrics_for(screen_size)["button"]
		end_turn_left = button_rect.position.x
	var panel_right := end_turn_left - END_TURN_GAP * ui
	var max_w := maxf(1.0, PANEL_MAX_WIDTH * ui)
	var panel_w := minf(
		clampf(PANEL_WIDTH * ui, 236.0, maxf(236.0, screen_size.x * 0.42)),
		max_w
	)
	var panel_x := maxf(0.0, panel_right - panel_w)
	if left_x >= 0.0:
		panel_x = left_x
		# 左锚点固定：宽度吃满到按钮左侧间距，但不超过最大宽度；右缘不越过按钮/不出屏。
		panel_w = clampf(panel_right - panel_x, 1.0, max_w)
	elif panel_x + panel_w > panel_right:
		panel_w = clampf(panel_right - panel_x, 1.0, max_w)
	var panel_rect := Rect2(
		Vector2(panel_x, top),
		Vector2(panel_w, panel_h)
	)
	return {
		"ui": ui,
		"panel": panel_rect,
		"margin": 16.0 * ui,
	}


static func star_count(level: int, max_stars := MAX_STARS) -> int:
	return clampi(level, 1, maxi(1, max_stars))


## 货位索引是否使用镜像宽卡（仅第 2、4 格，即索引 1、3）。
static func is_mirrored_slot(index: int) -> bool:
	return MIRRORED_SLOT_INDICES.has(index)


static func level_char_for(level: int) -> String:
	var index := clampi(level - 1, 0, LEVEL_CHARS.size() - 1)
	return String(LEVEL_CHARS[index])
