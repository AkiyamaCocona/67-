extends RefCounted

## 法天象地中心格徽记绘制（decisions/0040；从 fatian_art.gd 拆出以守 300 行阈值）：
## - 整块法相中央只画一次 HP/ATK，字号随形态放大；
## - 数字加半透明墨底衬 + 深墨描边，提升在不透明法相大图上的可读性（数值/位置大意不变）；
## - 同层补画状态印章容器（定/金）与关键词菱形印章，与棋盘普通令牌同款、同层级语义；
## - 不做「法」印章；「徽记之下」的绿格层级由 z 序保证（本层在最上）。
## 纯静态绘制：不读规则、不改状态、不碰输入；数据由调用方从公开字段读入。

const HpBadgeScript := preload("res://scripts/art/hp_badge.gd")
const AtkBadgeScript := preload("res://scripts/art/atk_badge.gd")
const STATUS_SEAL_VIEW := preload("res://scripts/art/status_seal_view.gd")
const KEYWORD_STAMPS := preload("res://scripts/art/keyword_stamps.gd")

const GOLD_LIGHT := Color("#e8cf86")
const JADE := Color("#3fbf63")


## 自下而上：徽记底衬/描边 → HP/ATK 数字 → 状态印章容器 → 关键词菱形印章。
## base_hp/base_atk 用于加成绿字（法天象地基准传 -1、不显绿字）；status_keys/keywords 来自公开字段。
static func draw_center_badges(
	canvas: CanvasItem, center_cell: Rect2, hp: int, atk: int, font: Font,
	base_hp := -1, base_atk := -1,
	status_keys: Array = [], keywords: Dictionary = {}, pal: Dictionary = {}, sick := false
) -> void:
	if center_cell.size.x <= 12.0 or font == null:
		return
	var v := center_cell.size
	# 血滴（右下）与剑盾（左下）沿竖直中轴对称；字号随九宫放大。
	var hp_center := v - Vector2(v.x * 0.10, v.y * 0.10) + center_cell.position
	var atk_center := Vector2(v.x * 0.10, v.y * 0.10) + center_cell.position
	var rad := v.x * 0.085
	_draw_badge_plate(canvas, hp_center, rad)
	_draw_badge_plate(canvas, atk_center, rad)
	canvas.draw_circle(hp_center, rad, Color(0.12, 0.03, 0.02, 0.86))
	canvas.draw_arc(hp_center, rad, 0.0, TAU, 28, GOLD_LIGHT, maxf(1.4, v.x * 0.010), true)
	canvas.draw_circle(atk_center, rad, Color(0.10, 0.09, 0.06, 0.86))
	canvas.draw_arc(atk_center, rad, 0.0, TAU, 28, GOLD_LIGHT, maxf(1.4, v.x * 0.010), true)
	var hp_col := Color("#f7f7f1")
	if hp > base_hp and base_hp >= 0:
		hp_col = JADE
	var atk_col := Color("#f7f7f1")
	if atk > base_atk and base_atk >= 0:
		atk_col = JADE
	_draw_number(canvas, hp_center, HpBadgeScript.format_hp(hp), font, v, hp_col)
	_draw_number(canvas, atk_center, AtkBadgeScript.format_atk(atk), font, v, atk_col)
	# 状态印章容器（定/金）：centers 以 (0,0) 为原点，需平移到中心格。
	if not status_keys.is_empty():
		canvas.draw_set_transform(center_cell.position)
		STATUS_SEAL_VIEW.draw(canvas, v, status_keys, font)
		canvas.draw_set_transform(Vector2.ZERO)
	# 关键词菱形印章：stamp_center 自带 rect.position，直接传中心格矩形。
	if not keywords.is_empty() and pal.has("ink") and pal.has("paper"):
		KEYWORD_STAMPS.draw(canvas, center_cell, minf(v.x, v.y), keywords, pal, sick)


## 徽记暗墨底衬：外圈淡墨晕 + 内圈略深描边，压在法相大图上托住数字。
static func _draw_badge_plate(canvas: CanvasItem, center: Vector2, radius: float) -> void:
	var plate := Color(0.10, 0.07, 0.05, 0.62)
	canvas.draw_circle(center, radius * 1.42, Color(plate.r, plate.g, plate.b, plate.a * 0.55))
	canvas.draw_arc(center, radius * 1.42, 0.0, TAU, 28, plate, maxf(1.0, radius * 0.22), true)


static func _draw_number(
	canvas: CanvasItem, center: Vector2, text: String, font: Font, view_size: Vector2, color: Color
) -> void:
	var s := minf(view_size.x, view_size.y)
	var font_size := maxi(10, int(round(s * 0.16)))
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var max_width := s * 0.15
	if tw > max_width:
		font_size = maxi(8, int(round(float(font_size) * max_width / tw)))
		tw = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var pos := center + Vector2(-tw * 0.5,
		(font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5)
	# 深墨多向描边（不只右下阴影）：压在法相大图上仍能辨字，字号/数值不变。
	var outline := Color(0.02, 0.02, 0.02, 0.92)
	for off in [Vector2(1.3, 0.0), Vector2(-1.3, 0.0), Vector2(0.0, 1.3), Vector2(0.0, -1.3),
		Vector2(1.1, 1.1), Vector2(-1.1, -1.1)]:
		canvas.draw_string(font, pos + off, text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			font_size, outline)
	canvas.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
