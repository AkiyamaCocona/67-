extends RefCounted

## 沙盒仓库面板的纯几何：面板尺寸 + ui 缩放 → 各控件矩形。
## 不依赖场景树，便于单测与窄屏兜底。

const MARGIN := 14.0
const GAP := 6.0
const ROW_HEIGHT := 26.0
const CLOSE_SIZE := 26.0
const HINT_HEIGHT := 16.0
## 稀有度筛选按钮按 2 行 × 3 列排布：上排 全部/稀一/稀二，下排 稀三/稀四/稀五。
const RARITY_COLUMNS := 3
const RARITY_ROWS := 2


static func metrics(panel_size: Vector2, ui: float) -> Dictionary:
	var margin := MARGIN * ui
	var gap := GAP * ui
	var row_h := ROW_HEIGHT * ui
	var w := panel_size.x
	var h := panel_size.y
	var close_size := CLOSE_SIZE * ui
	var title := Rect2(
		Vector2(margin, 8.0 * ui),
		Vector2(maxf(1.0, w - margin * 2.0 - close_size - 6.0 * ui), 30.0 * ui)
	)
	var close := Rect2(
		Vector2(w - margin - close_size, 10.0 * ui),
		Vector2(close_size, close_size)
	)

	var avail := maxf(1.0, w - margin * 2.0)
	var star_w := (avail - gap * 2.0) / 3.0
	var star_y := 44.0 * ui
	var stars: Array = []
	for i in 3:
		stars.append(Rect2(
			Vector2(margin + i * (star_w + gap), star_y),
			Vector2(star_w, row_h)
		))

	var rarity_w := (
		(avail - gap * float(RARITY_COLUMNS - 1)) / float(RARITY_COLUMNS)
	)
	var rarity_y := star_y + row_h + gap
	var rarities: Array = []
	for i in RARITY_COLUMNS * RARITY_ROWS:
		var col := i % RARITY_COLUMNS
		var row := i / RARITY_COLUMNS
		rarities.append(Rect2(
			Vector2(margin + col * (rarity_w + gap), rarity_y + row * (row_h + gap)),
			Vector2(rarity_w, row_h)
		))

	var side_y := rarity_y + RARITY_ROWS * (row_h + gap)
	var side_w := avail * 0.28
	var sides: Array = []
	for i in 2:
		sides.append(Rect2(
			Vector2(margin + i * (side_w + gap), side_y),
			Vector2(side_w, row_h)
		))
	var clear := Rect2(
		Vector2(margin + 2.0 * (side_w + gap), side_y),
		Vector2(avail - 2.0 * (side_w + gap), row_h)
	)

	var immediate_y := side_y + row_h + gap
	var immediate := Rect2(Vector2(margin, immediate_y), Vector2(avail, row_h))
	var hint_h := HINT_HEIGHT * ui
	var list_y := immediate_y + row_h + gap
	var list_h := maxf(1.0, h - list_y - hint_h - margin)
	var list := Rect2(Vector2(margin, list_y), Vector2(avail, list_h))
	var hint := Rect2(Vector2(margin, h - hint_h - 6.0 * ui), Vector2(avail, hint_h))

	return {
		"margin": margin,
		"gap": gap,
		"row_height": row_h,
		"title": title,
		"close": close,
		"stars": stars,
		"rarities": rarities,
		"sides": sides,
		"clear": clear,
		"immediate": immediate,
		"list": list,
		"hint": hint,
	}
