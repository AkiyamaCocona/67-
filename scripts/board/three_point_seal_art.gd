extends RefCounted

## 「打 铁」朱砂字（纯程序 Control._draw）：朱砂 #a64230 + 纸白描边 #f7f4ea，
## 位于目标格上方外侧留白（避开己方棋子令牌 / HP·ATK 徽记 / 星级 / 关键词印章与弹飞轨迹），
## 按屏幕竖直正立绘制，180° 只翻显示格位坐标；单一权威几何供 FX 与单测 / 集成探针共用。

const TEXT := "打 铁"
const FONT_SCALE := 0.24
const ALPHA := 0.60
const COLOR := Color("#a64230")
const OUTLINE := Color("#f7f4ea")
## 与项目飘字口径（字号 ×0.14，下限 2px）一致或略粗一档，不糊字。
const OUTLINE_SCALE := 0.16
const OFFSET_Y := -0.78
const BOARD_PAD := 2.0


static func plan(
	font: Font, to: Vector2, cell: float, progress: float, bounds: Vector2 = Vector2.ZERO
) -> Dictionary:
	var size := maxi(10, int(round(cell * FONT_SCALE)))
	var width := font.get_string_size(TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var outline_size := maxi(2, int(round(float(size) * OUTLINE_SCALE)))
	var alpha := (1.0 - clampf(progress, 0.0, 1.0)) * ALPHA
	var pos := to + Vector2(-width * 0.5, cell * OFFSET_Y)
	# 贴顶 / 贴边时夹在棋盘可视区域内，文字与描边始终正立不旋转。
	if bounds.x > 0.0 and bounds.y > 0.0:
		var slack := float(outline_size) + BOARD_PAD
		pos.x = clampf(pos.x, slack, maxf(slack, bounds.x - width - slack))
		pos.y = clampf(pos.y, slack + size * 0.15, maxf(slack, bounds.y - size - slack))
	var glyph_rect := Rect2(pos.x - outline_size, pos.y - outline_size,
		width + outline_size * 2.0, float(size) + outline_size * 2.0)
	return {
		"text": TEXT,
		"alpha": alpha,
		"pos": pos,
		"size": size,
		"width": width,
		"outline_size": outline_size,
		"outline_color": Color(OUTLINE.r, OUTLINE.g, OUTLINE.b, clampf(alpha * 1.35, 0.0, 1.0)),
		"rect": glyph_rect,
	}


static func draw(canvas, plan_data: Dictionary, font: Font) -> void:
	var alpha := float(plan_data["alpha"])
	if alpha <= 0.01:
		return
	var pos: Vector2 = plan_data["pos"]
	var size := int(plan_data["size"])
	canvas.draw_string_outline(
		font, pos, str(plan_data["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1.0, size,
		int(plan_data["outline_size"]), plan_data["outline_color"]
	)
	canvas.draw_string(
		font, pos, str(plan_data["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1.0, size,
		Color(COLOR.r, COLOR.g, COLOR.b, alpha)
	)
