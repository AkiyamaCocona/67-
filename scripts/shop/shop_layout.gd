extends RefCounted

## 商店面板的纯几何/显示规则：不依赖场景树，便于单测覆盖不同分辨率。

const PANEL_WIDTH := 320.0
## 面板向上延伸到接近画面顶部，给 5 个货位更多高度；下沿保持不变，避免顶到备战席。
const PANEL_HEIGHT := 638.0
const RIGHT_MARGIN := 28.0
const TOP_OFFSET := 16.0
const SLOT_COUNT := 5
const MAX_STARS := 5
const LEVEL_CHARS := ["一", "二", "三", "四", "五", "六", "七", "八"]


## 与商店共用一套缩放：main 用它在面板变高后仍把书法块留在原顶线。
static func ui_for(screen_size: Vector2) -> float:
	return clampf(minf(screen_size.x / 1600.0, screen_size.y / 1000.0), 0.62, 2.2)


## 屏幕尺寸 -> 面板几何。left_x >= 0 时用它作为面板左边（把商店放在棋盘与书法之间）；
## 否则贴右上，作为无主场景时的后备布局。
static func metrics_for(screen_size: Vector2, left_x := -1.0) -> Dictionary:
	var ui := ui_for(screen_size)
	var panel_w := clampf(PANEL_WIDTH * ui, 236.0, maxf(236.0, screen_size.x * 0.42))
	var top := TOP_OFFSET * ui
	var available_h := maxf(1.0, screen_size.y - top - 24.0 * ui)
	var panel_h := clampf(PANEL_HEIGHT * ui, minf(400.0, available_h), available_h)
	var panel_x := screen_size.x - RIGHT_MARGIN * ui - panel_w
	if left_x >= 0.0:
		panel_x = left_x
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


static func level_char_for(level: int) -> String:
	var index := clampi(level - 1, 0, LEVEL_CHARS.size() - 1)
	return String(LEVEL_CHARS[index])
