extends RefCounted

## 技能描述框的几何计算（纯静态，不建节点）。
## 宽度按 ui 缩放并夹在上下限内；高度由描述文本的换行尺寸决定。
## 描述框优先出现在技能行外侧；放不下时翻到另一侧，并始终夹在屏幕安全边距内。

const WIDTH := 250.0
const MIN_WIDTH := 190.0
const MAX_WIDTH := 330.0
const PAD := 13.0
const GAP := 10.0
const MARGIN := 8.0
const TITLE_HEIGHT := 20.0
const TEXT_GAP := 6.0
const TAIL_INSET := 14.0


static func title_font_size(ui: float) -> int:
	return maxi(10, int(round(14.0 * maxf(0.5, ui))))


static func text_font_size(ui: float) -> int:
	return maxi(9, int(round(12.5 * maxf(0.5, ui))))


static func box_size(font: Font, text: String, ui: float) -> Vector2:
	var scale := maxf(0.5, ui)
	var width := clampf(WIDTH * scale, MIN_WIDTH, MAX_WIDTH)
	var inner_w := maxf(1.0, width - PAD * 2.0 * scale)
	var measured := Vector2.ZERO
	if font != null:
		measured = font.get_multiline_string_size(
			text, HORIZONTAL_ALIGNMENT_LEFT, inner_w, text_font_size(scale)
		)
	var height := PAD * 2.0 * scale + TITLE_HEIGHT * scale + TEXT_GAP * scale \
		+ maxf(measured.y, 16.0 * scale)
	return Vector2(width, height)


## 返回 { rect: Rect2, side: "right"/"left", tail_y: float }。
## side 是描述框相对技能行的一侧；tail_y 是连接小菱形在框内的纵向位置。
static func rect_for(
	anchor: Rect2,
	box: Vector2,
	screen: Vector2,
	ui: float,
	prefer: String
) -> Dictionary:
	var scale := maxf(0.5, ui)
	var margin := MARGIN * scale
	var gap := GAP * scale
	var side := "left" if prefer == "left" else "right"
	var x := anchor.position.x - gap - box.x if side == "left" else anchor.end.x + gap

	if side == "right" and x + box.x > screen.x - margin:
		side = "left"
		x = anchor.position.x - gap - box.x
	elif side == "left" and x < margin:
		side = "right"
		x = anchor.end.x + gap

	x = clampf(x, margin, maxf(margin, screen.x - box.x - margin))
	var y := clampf(
		anchor.get_center().y - box.y * 0.5,
		margin,
		maxf(margin, screen.y - box.y - margin)
	)
	var rect := Rect2(Vector2(x, y), box)
	var inset := minf(TAIL_INSET * scale, box.y * 0.5)
	var tail_y := clampf(anchor.get_center().y - y, inset, maxf(inset, box.y - inset))
	return {"rect": rect, "side": side, "tail_y": tail_y}
