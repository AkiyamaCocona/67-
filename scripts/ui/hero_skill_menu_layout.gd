extends RefCounted

## 英雄技能菜单的几何计算（纯静态，不建节点）。
## 所有尺寸以 ui 为倍率；面板优先在棋子右侧，右侧放不下时翻到左侧并夹在屏幕内。

const PANEL_WIDTH := 210.0
const ROW_HEIGHT := 50.0
const HEADER_HEIGHT := 30.0
const FOOTER_HEIGHT := 14.0
const ROW_GAP := 7.0


static func metrics(
	hero_rect: Rect2,
	screen: Vector2,
	ui: float,
	skill_count: int
) -> Dictionary:
	var pad := 12.0 * ui
	var row_pad := 10.0 * ui
	var panel_w := clampf(PANEL_WIDTH * ui, 180.0, 300.0)
	var row_h := ROW_HEIGHT * ui
	var row_gap := ROW_GAP * ui
	var header_h := HEADER_HEIGHT * ui
	var footer_h := FOOTER_HEIGHT * ui
	var count := maxi(1, skill_count)
	var rows_h := float(count) * row_h + float(maxi(0, count - 1)) * row_gap
	var content_top := pad + header_h + 10.0 * ui
	var panel_h := content_top + rows_h + 8.0 * ui + footer_h + 10.0 * ui

	var gap := maxf(8.0, 12.0 * ui)
	var margin := 8.0 * ui
	var side := "right"
	var x := hero_rect.end.x + gap
	if x + panel_w > screen.x - margin:
		x = hero_rect.position.x - gap - panel_w
		side = "left"
	x = clampf(x, margin, maxf(margin, screen.x - panel_w - margin))
	var y := hero_rect.get_center().y - panel_h * 0.5
	y = clampf(y, margin, maxf(margin, screen.y - panel_h - margin))
	var panel_rect := Rect2(Vector2(x, y), Vector2(panel_w, panel_h))

	var seal_size := 24.0 * ui
	var inner_inset := 4.0 * ui
	return {
		"ui": ui,
		"pad": pad,
		"row_pad": row_pad,
		"side": side,
		"panel": panel_rect,
		"paper": panel_rect.grow(-maxf(2.0, 3.0 * ui)),
		"inner": Rect2(panel_rect.position + Vector2(inner_inset, inner_inset),
			panel_rect.size - Vector2(inner_inset * 2.0, inner_inset * 2.0)),
		"seal": Rect2(Vector2(x + pad, y + 9.0 * ui), Vector2(seal_size, seal_size)),
		"title": Rect2(
			Vector2(x + pad + seal_size + 8.0 * ui, y + 4.0 * ui),
			Vector2(maxf(1.0, panel_w - pad * 2.0 - seal_size - 8.0 * ui), header_h)
		),
		"rule": Rect2(
			Vector2(x + pad, y + pad + header_h - 1.0 * ui),
			Vector2(maxf(1.0, panel_w - pad * 2.0), maxf(1.0, 1.0 * ui))
		),
		"footer": Rect2(
			Vector2(x + pad, y + panel_h - 10.0 * ui - footer_h),
			Vector2(maxf(1.0, panel_w - pad * 2.0), footer_h)
		),
		"rows": Rect2(
			Vector2(x + row_pad, y + content_top),
			Vector2(maxf(1.0, panel_w - row_pad * 2.0), rows_h)
		),
		"row_size": Vector2(maxf(1.0, panel_w - row_pad * 2.0), row_h),
		"row_gap": row_gap,
	}
