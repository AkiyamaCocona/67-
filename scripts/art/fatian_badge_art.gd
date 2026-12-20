extends RefCounted

## 法天象地徽记绘制（decisions/0040 + 2026-12-20 第二轮表现调整；从 fatian_art.gd 拆出守 300 行）：
## - HP 放整个 3×3 外框右下角、ATK 放左下角，沿用普通棋子的数字样式（字号/白色/深墨描边）；
## - 状态印章（定/金）保持画在中心格不动（用户明确例外，不随关键词挪走）；
## - 关键词菱形印章挪到 3×3 左上角，按固定顺序纵向等距向下堆叠；
## - 数字保留半透明墨底衬 + 描边，提升在法相大图上的可读性（数值规则不变）。
## 纯静态绘制：不读规则、不改状态、不碰输入；数据由调用方从公开字段读入。
## 180° 只翻格位（box/center_cell 由 cell_local_rect 派生），图案文字自身不旋转。

const HpBadgeScript := preload("res://scripts/art/hp_badge.gd")
const AtkBadgeScript := preload("res://scripts/art/atk_badge.gd")
const STATUS_SEAL_VIEW := preload("res://scripts/art/status_seal_view.gd")
const KEYWORD_STAMPS := preload("res://scripts/art/keyword_stamps.gd")

const GOLD_LIGHT := Color("#e8cf86")
const JADE := Color("#3fbf63")


## 外框下角徽记中心：ATK 左下、HP 右下（与普通棋子 ATK 左下 / HP 右下约定一致）。
## cell 为单格边长，inset 以单格为尺度，随九宫整体缩放。
static func badge_centers(box: Rect2, cell: float) -> Dictionary:
	# 底衬半径约 0.142×cell，inset 取 0.16×cell 保证整枚徽记收在外框内。
	var inset := cell * 0.16
	return {
		"atk": box.position + Vector2(inset, box.size.y - inset),
		"hp": box.position + Vector2(box.size.x - inset, box.size.y - inset),
	}


## 关键词竖排第一枚中心：整个 3×3 的左上角内侧。
static func keyword_origin(box: Rect2, cell: float) -> Vector2:
	return box.position + Vector2(cell * 0.16, cell * 0.16)


## 状态印章锚点：仍在中心格（沿用 status_seal_view 的 CENTER_Y），不随关键词移动。
static func status_seal_anchor(center_cell: Rect2, cell: float) -> Vector2:
	return center_cell.position + Vector2(cell * 0.5, cell * STATUS_SEAL_VIEW.CENTER_Y)


## 自下而上：徽记底衬/描边 → HP/ATK 数字（外框下角）→ 状态印章（中心）→ 关键词（左上竖排）。
## base_hp/base_atk 用于加成绿字（法天象地基准传 -1、不显绿字）；status_keys/keywords 来自公开字段。
static func draw_center_badges(
	canvas: CanvasItem, box: Rect2, center_cell: Rect2, hp: int, atk: int, font: Font,
	base_hp := -1, base_atk := -1,
	status_keys: Array = [], keywords: Dictionary = {}, pal: Dictionary = {}, sick := false
) -> void:
	var cell := minf(center_cell.size.x, center_cell.size.y)
	if cell <= 12.0 or font == null:
		return
	var centers := badge_centers(box, cell)
	var hp_center: Vector2 = centers["hp"]
	var atk_center: Vector2 = centers["atk"]
	var rad := cell * 0.10
	_draw_badge_plate(canvas, hp_center, rad)
	_draw_badge_plate(canvas, atk_center, rad)
	canvas.draw_circle(hp_center, rad, Color(0.12, 0.03, 0.02, 0.86))
	canvas.draw_arc(hp_center, rad, 0.0, TAU, 28, GOLD_LIGHT, maxf(1.4, cell * 0.010), true)
	canvas.draw_circle(atk_center, rad, Color(0.10, 0.09, 0.06, 0.86))
	canvas.draw_arc(atk_center, rad, 0.0, TAU, 28, GOLD_LIGHT, maxf(1.4, cell * 0.010), true)
	var hp_col := Color("#f7f7f1")
	if hp > base_hp and base_hp >= 0:
		hp_col = JADE
	var atk_col := Color("#f7f7f1")
	if atk > base_atk and base_atk >= 0:
		atk_col = JADE
	_draw_number(canvas, hp_center, HpBadgeScript.format_hp(hp), font, cell, hp_col)
	_draw_number(canvas, atk_center, AtkBadgeScript.format_atk(atk), font, cell, atk_col)
	# 状态印章容器（定/金）：用户明确保持中心不动；centers 以 (0,0) 为原点，平移到中心格。
	if not status_keys.is_empty():
		canvas.draw_set_transform(center_cell.position)
		STATUS_SEAL_VIEW.draw(canvas, center_cell.size, status_keys, font)
		canvas.draw_set_transform(Vector2.ZERO)
	# 关键词菱形印章：挪到 3×3 左上角，按固定顺序纵向等距堆叠。
	if not keywords.is_empty() and pal.has("ink") and pal.has("paper"):
		KEYWORD_STAMPS.draw_column(canvas, keyword_origin(box, cell), cell, keywords, pal)


## 徽记暗墨底衬：外圈淡墨晕 + 内圈略深描边，压在法相大图上托住数字。
static func _draw_badge_plate(canvas: CanvasItem, center: Vector2, radius: float) -> void:
	var plate := Color(0.10, 0.07, 0.05, 0.62)
	canvas.draw_circle(center, radius * 1.42, Color(plate.r, plate.g, plate.b, plate.a * 0.55))
	canvas.draw_arc(center, radius * 1.42, 0.0, TAU, 28, plate, maxf(1.0, radius * 0.22), true)


## 普通棋子同款数字样式：字号 0.20×单格、700 粗体由字体本身给出、深墨多向描边 +
## 白色（加成时翠绿），缩写走 HpBadge/AtkBadge 的 format。
static func _draw_number(
	canvas: CanvasItem, center: Vector2, text: String, font: Font, cell: float, color: Color
) -> void:
	var font_size := maxi(10, int(round(cell * 0.20)))
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var max_width := cell * 0.26
	if tw > max_width:
		font_size = maxi(8, int(round(float(font_size) * max_width / tw)))
		tw = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var pos := center + Vector2(-tw * 0.5,
		(font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5)
	var outline := Color(0.02, 0.02, 0.02, 0.92)
	for off in [Vector2(1.3, 0.0), Vector2(-1.3, 0.0), Vector2(0.0, 1.3), Vector2(0.0, -1.3),
		Vector2(1.1, 1.1), Vector2(-1.1, -1.1)]:
		canvas.draw_string(font, pos + off, text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			font_size, outline)
	canvas.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
