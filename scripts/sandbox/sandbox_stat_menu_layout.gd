extends RefCounted

## 沙盒调整面板几何计算（纯静态，不建节点）。
##
## 与技能栏 / 宝器栏同时打开时贴同一列堆叠（同左缘；上方放得下有放上方，否则下方）；
## 单独打开时贴棋子 / footprint 右侧，右侧放不下翻左侧，仍放不下退上方 / 下方。
## 所有尺寸以 ui 为倍率，并夹在屏幕安全边距内。

const PANEL_WIDTH := 276.0
const PANEL_HEIGHT := 202.0
const MIN_WIDTH := 232.0
const MAX_WIDTH := 420.0
const MIN_HEIGHT := 176.0
const MAX_HEIGHT := 340.0
## 行内 5 格槽位中当前值按钮的位置（第 3 格：−5 / −1 / 值 / +1 / +5）。
const VALUE_SLOT_INDEX := 2


static func metrics(
	anchor: Rect2,
	screen: Vector2,
	ui: float,
	column_rect: Rect2 = Rect2(),
	has_column: bool = false
) -> Dictionary:
	var scale := clampf(ui, 0.72, 2.6)
	var pad := 12.0 * scale
	var panel_w := clampf(PANEL_WIDTH * scale, MIN_WIDTH, MAX_WIDTH)
	var panel_h := clampf(PANEL_HEIGHT * scale, MIN_HEIGHT, MAX_HEIGHT)
	var gap := maxf(8.0, 12.0 * scale)
	var margin := 8.0 * scale
	var side := "right"
	var x := 0.0
	var y := 0.0
	if has_column and column_rect.size.x > 0.0 and column_rect.size.y > 0.0:
		x = clampf(
			column_rect.position.x, margin, maxf(margin, screen.x - panel_w - margin)
		)
		var above_y := column_rect.position.y - gap - panel_h
		if above_y >= margin:
			side = "above"
			y = above_y
		else:
			var below_y := column_rect.end.y + gap
			if below_y + panel_h <= screen.y - margin:
				side = "below"
				y = below_y
			elif column_rect.position.y >= screen.y - column_rect.end.y:
				side = "above"
				y = margin
			else:
				side = "below"
				y = maxf(margin, screen.y - panel_h - margin)
	else:
		var right_x := anchor.end.x + gap
		var left_x := anchor.position.x - gap - panel_w
		if right_x + panel_w <= screen.x - margin:
			x = right_x
			y = anchor.get_center().y - panel_h * 0.5
		elif left_x >= margin:
			side = "left"
			x = left_x
			y = anchor.get_center().y - panel_h * 0.5
		else:
			x = clampf(
				anchor.get_center().x - panel_w * 0.5,
				margin, maxf(margin, screen.x - panel_w - margin)
			)
			var above := anchor.position.y - gap - panel_h
			if above >= margin:
				side = "above"
				y = above
			else:
				side = "below"
				y = anchor.end.y + gap
	y = clampf(y, margin, maxf(margin, screen.y - panel_h - margin))
	x = clampf(x, margin, maxf(margin, screen.x - panel_w - margin))
	var panel_rect := Rect2(Vector2(x, y), Vector2(panel_w, panel_h))

	var seal_size := 24.0 * scale
	var inner_inset := 4.0 * scale
	var header_h := 30.0 * scale
	var content_top := pad + header_h + 10.0 * scale
	var content_w := maxf(1.0, panel_w - pad * 2.0)
	var row_h := 34.0 * scale
	var row_gap := 8.0 * scale
	var label_w := 52.0 * scale
	var label_gap := 6.0 * scale
	var item_gap := 4.0 * scale
	var value_w := maxf(48.0 * scale, content_w * 0.22)
	var controls_x := x + pad + label_w + label_gap
	var controls_w := maxf(1.0, x + pad + content_w - controls_x)
	var step_w := maxf(1.0, (controls_w - value_w - item_gap * 4.0) / 4.0)
	var row_y0 := y + content_top
	var row_y1 := row_y0 + row_h + row_gap
	var footer_h := 14.0 * scale
	var footer_y := y + panel_h - 10.0 * scale - footer_h
	var reset_h := 32.0 * scale
	var reset_y := footer_y - 8.0 * scale - reset_h
	var reset_w := minf(content_w, 132.0 * scale)
	return {
		"ui": scale,
		"pad": pad,
		"side": side,
		"panel": panel_rect,
		"paper": panel_rect.grow(-maxf(2.0, 3.0 * scale)),
		"inner": Rect2(
			panel_rect.position + Vector2(inner_inset, inner_inset),
			panel_rect.size - Vector2(inner_inset * 2.0, inner_inset * 2.0)
		),
		"seal": Rect2(Vector2(x + pad, y + 9.0 * scale), Vector2(seal_size, seal_size)),
		"title": Rect2(
			Vector2(x + pad + seal_size + 8.0 * scale, y + 4.0 * scale),
			Vector2(
				maxf(1.0, panel_w - pad * 2.0 - seal_size - 8.0 * scale),
				header_h
			)
		),
		"rule": Rect2(
			Vector2(x + pad, y + pad + header_h - 1.0 * scale),
			Vector2(content_w, maxf(1.0, 1.0 * scale))
		),
		"label_atk": Rect2(
			Vector2(x + pad, row_y0), Vector2(label_w, row_h)
		),
		"label_hp": Rect2(
			Vector2(x + pad, row_y1), Vector2(label_w, row_h)
		),
		"slots_atk": _row_slots(controls_x, row_y0, step_w, value_w, item_gap, row_h),
		"slots_hp": _row_slots(controls_x, row_y1, step_w, value_w, item_gap, row_h),
		"reset": Rect2(
			Vector2(x + (panel_w - reset_w) * 0.5, reset_y),
			Vector2(reset_w, reset_h)
		),
		"footer": Rect2(
			Vector2(x + pad, footer_y), Vector2(content_w, footer_h)
		),
	}


static func _row_slots(
	x0: float, y0: float, step_w: float, value_w: float, gap: float, h: float
) -> Array:
	var slots: Array = []
	var cursor := x0
	for i in 5:
		var w := value_w if i == VALUE_SLOT_INDEX else step_w
		slots.append(Rect2(Vector2(cursor, y0), Vector2(w, h)))
		cursor += w + gap
	return slots
