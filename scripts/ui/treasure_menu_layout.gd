extends RefCounted

## 宝器栏几何计算（纯静态，不建节点）。
##
## 默认贴在棋子左侧；左侧放不下时（棋子贴近屏幕左边缘），
## 若同时显示技能栏，则放到技能栏的上面或下面（不翻到棋子右侧去挤技能栏）。
## 没有技能栏时退回棋子右侧/上方/下方，保证不越界。

const PANEL_WIDTH := 204.0
const PANEL_HEIGHT := 236.0
const MIN_WIDTH := 176.0
const MAX_WIDTH := 286.0
const MIN_HEIGHT := 190.0
const MAX_HEIGHT := 430.0


static func metrics(
	anchor: Rect2,
	screen: Vector2,
	ui: float,
	skill_rect: Rect2 = Rect2(),
	has_skill: bool = false
) -> Dictionary:
	var scale := clampf(ui, 0.72, 2.6)
	var pad := 12.0 * scale
	var panel_w := clampf(PANEL_WIDTH * scale, MIN_WIDTH, MAX_WIDTH)
	var panel_h := clampf(PANEL_HEIGHT * scale, MIN_HEIGHT, MAX_HEIGHT)
	var gap := maxf(8.0, 12.0 * scale)
	var margin := 8.0 * scale
	var side := "left"
	var x := anchor.position.x - gap - panel_w
	var y := anchor.get_center().y - panel_h * 0.5
	var left_blocked := x < margin
	if not left_blocked and has_skill and skill_rect.size.x > 0.0:
		# 棋子贴近右边缘时技能栏会翻到棋子左侧，占用同一区域：宝器栏改叠在技能栏上/下。
		if x < skill_rect.end.x and x + panel_w > skill_rect.position.x:
			left_blocked = true
	if left_blocked:
		if has_skill and skill_rect.size.x > 0.0:
			# 放到技能栏上面；上方放不下再放下面，仍放不下取空间较大一侧并夹在屏内。
			x = clampf(
				skill_rect.position.x, margin, maxf(margin, screen.x - panel_w - margin)
			)
			var above_y := skill_rect.position.y - gap - panel_h
			if above_y >= margin:
				side = "above"
				y = above_y
			else:
				var below_y := skill_rect.end.y + gap
				if below_y + panel_h <= screen.y - margin:
					side = "below"
					y = below_y
				elif skill_rect.position.y >= screen.y - skill_rect.end.y:
					side = "above"
					y = margin
				else:
					side = "below"
					y = maxf(margin, screen.y - panel_h - margin)
		else:
			var right_x := anchor.end.x + gap
			if right_x + panel_w <= screen.x - margin:
				side = "right"
				x = right_x
			else:
				x = clampf(
					anchor.get_center().x - panel_w * 0.5,
					margin,
					maxf(margin, screen.x - panel_w - margin)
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
	var footer_h := 14.0 * scale
	var footer_y := y + panel_h - 10.0 * scale - footer_h
	var art_h := 42.0 * scale
	var status_h := 20.0 * scale
	var desc_h := maxf(1.0, footer_y - 8.0 * scale - (content_top + art_h + status_h + 10.0 * scale))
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
			Vector2(maxf(1.0, panel_w - pad * 2.0), maxf(1.0, 1.0 * scale))
		),
		"art": Rect2(
			Vector2(x + pad, y + content_top),
			Vector2(maxf(1.0, panel_w - pad * 2.0), art_h)
		),
		"status": Rect2(
			Vector2(x + pad, y + content_top + art_h + 4.0 * scale),
			Vector2(maxf(1.0, panel_w - pad * 2.0), status_h)
		),
		"desc": Rect2(
			Vector2(x + pad, y + content_top + art_h + status_h + 10.0 * scale),
			Vector2(maxf(1.0, panel_w - pad * 2.0), desc_h)
		),
		"footer": Rect2(
			Vector2(x + pad, footer_y),
			Vector2(maxf(1.0, panel_w - pad * 2.0), footer_h)
		),
	}
