extends RefCounted

## 法天象地徽记绘制（decisions/0040 + 2026-12-20 第二轮 / 第三轮表现调整；从 fatian_art.gd 拆出守 300 行）：
## - HP / ATK 两枚角标改走普通棋子默认脚本 hp_badge.gd / atk_badge.gd（圆盾+剑 / 血滴+数字），
##   整枚徽记视图等比放大 BADGE_SCALE 倍；内部比例/样式/缩写/两位缩放与共享脚本零改动；
## - 关键技术点：两个默认脚本内部会自行 draw_set_transform 并复位到 ZERO，外层 transform 会被冲掉，
##   所以两枚角标画在「专属子 CanvasItem」上——子节点 position 承担偏移、view_size 承担等比。
##   共享画布上绝不包 draw_set_transform。
## - 状态印章（定/金）保持画在中心格不动（用户明确例外，不随关键词挪走）；
## - 关键词菱形印章挪到 3×3 左上角，按固定顺序纵向等距向下堆叠；
## - 数字保留半透明墨底衬 + 描边（底衬不放大、不挪位），提升在法相大图上的可读性（数值规则不变）。
## 纯静态绘制：不读规则、不改状态、不碰输入；数据由调用方从公开字段读入。
## 180° 只翻格位（box/center_cell 由 cell_local_rect 派生），图案文字自身不旋转。

const HpBadgeScript := preload("res://scripts/art/hp_badge.gd")
const AtkBadgeScript := preload("res://scripts/art/atk_badge.gd")
const STATUS_SEAL_VIEW := preload("res://scripts/art/status_seal_view.gd")
const KEYWORD_STAMPS := preload("res://scripts/art/keyword_stamps.gd")

## 两枚角标视图整体放大系数（照抄默认样式、等比放大；底衬仍按原尺寸绘制）。
## 1.3× 是上限：剑尖外扩约 0.154 cell，距 3×3 外框仅约 0.006 cell 余量；≥1.4× 须另议。
const BADGE_SCALE := 1.3


## 专属子 CanvasItem：在自身局部坐标里画一枚默认徽记；position 由 _setup_corner 计算，
## 让徽记内部中心正好落在 badge_centers() 的目标中心。共享脚本保持零改动。
class CornerBadge extends Control:
	const HP := preload("res://scripts/art/hp_badge.gd")
	const ATK := preload("res://scripts/art/atk_badge.gd")

	var kind: String = "hp"
	var view_size: Vector2 = Vector2.ZERO
	var value: int = 0
	var max_value: int = 0
	var font: Font = null
	var base_value: int = -1

	func _draw() -> void:
		if font == null or view_size.x <= 0.0:
			return
		if kind == "hp":
			HP.draw(self, view_size, value, max_value, font, base_value)
		else:
			ATK.draw(self, view_size, value, font, base_value)


## 外框下角徽记中心：ATK 左下、HP 右下（与普通棋子 ATK 左下 / HP 右下约定一致）。
## cell 为单格边长，inset 以单格为尺度，随九宫整体缩放。
static func badge_centers(box: Rect2, cell: float) -> Dictionary:
	# 底衬外径 0.153×cell（半径 0.10×1.42 + 描边半宽），inset 取 0.16×cell 整枚收在外框内。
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


## 放大后的徽记视图边长：整枚徽记（含血滴/圆盾/剑/数字）等比放大，默认脚本零改动。
static func badge_view_size(cell: float) -> Vector2:
	var s := cell * BADGE_SCALE
	return Vector2(s, s)


## 角标子节点 position：让其内部徽记中心落在 target_center。
## HP 内部中心 = hp_badge.badge_center(view_size)，ATK 内部中心 = atk_badge.atk_badge_center(view_size)。
static func corner_badge_position(kind: String, target_center: Vector2, view_size: Vector2) -> Vector2:
	var internal := (
		HpBadgeScript.badge_center(view_size) if kind == "hp"
		else AtkBadgeScript.atk_badge_center(view_size)
	)
	return target_center - internal


## 自下而上：徽记底衬/描边（原尺寸）→ HP/ATK 角标（专属子节点走默认脚本、等比 1.3×）
## → 状态印章（中心）→ 关键词（左上竖排）。
## base_hp/base_atk 用于加成绿字（法天象地基准传 -1、不显绿字）；status_keys/keywords 来自公开字段。
static func draw_center_badges(
	canvas: CanvasItem, hp_corner: Control, atk_corner: Control,
	box: Rect2, center_cell: Rect2, hp: int, max_hp: int, atk: int, font: Font,
	base_hp := -1, base_atk := -1,
	status_keys: Array = [], keywords: Dictionary = {}, pal: Dictionary = {}, sick := false
) -> void:
	var cell := minf(center_cell.size.x, center_cell.size.y)
	if cell <= 12.0 or font == null:
		return
	var centers := badge_centers(box, cell)
	var hp_center: Vector2 = centers["hp"]
	var atk_center: Vector2 = centers["atk"]
	# 底衬按 A 方案：不放大、不挪位，继续 rad = cell*0.10、外径 0.153 cell。
	var rad := cell * 0.10
	_draw_badge_plate(canvas, hp_center, rad)
	_draw_badge_plate(canvas, atk_center, rad)
	# 两枚角标画在专属子节点上，走默认徽记脚本（满血白 / 受伤红由 max_hp 决定）。
	setup_corners(
		hp_corner, atk_corner, box, center_cell, hp, max_hp, atk, font, base_hp, base_atk
	)
	# 状态印章容器（定/金）：用户明确保持中心不动；centers 以 (0,0) 为原点，平移到中心格。
	if not status_keys.is_empty():
		canvas.draw_set_transform(center_cell.position)
		STATUS_SEAL_VIEW.draw(canvas, center_cell.size, status_keys, font)
		canvas.draw_set_transform(Vector2.ZERO)
	# 关键词菱形印章：挪到 3×3 左上角，按固定顺序纵向等距堆叠。
	if not keywords.is_empty() and pal.has("ink") and pal.has("paper"):
		KEYWORD_STAMPS.draw_column(canvas, keyword_origin(box, cell), cell, keywords, pal)


## 同步两枚角标子画布的参数与 position（纯设置、不产生绘制指令，可安全在 _draw 之外调用）。
static func setup_corners(
	hp_corner: Control, atk_corner: Control,
	box: Rect2, center_cell: Rect2, hp: int, max_hp: int, atk: int, font: Font,
	base_hp := -1, base_atk := -1
) -> void:
	var cell := minf(center_cell.size.x, center_cell.size.y)
	if cell <= 12.0 or font == null:
		return
	var centers := badge_centers(box, cell)
	var view_size := badge_view_size(cell)
	_setup_corner(hp_corner, "hp", centers["hp"], view_size, hp, max_hp, font, base_hp)
	_setup_corner(atk_corner, "atk", centers["atk"], view_size, atk, -1, font, base_atk)


## 更新一枚角标子画布：position 用节点变换承担偏移（不会被默认脚本内部的 draw_set_transform 冲掉）。
static func _setup_corner(
	corner: Control, kind: String, target: Vector2, view_size: Vector2,
	value: int, max_value: int, font: Font, base_value: int
) -> void:
	if not is_instance_valid(corner):
		return
	var pos := corner_badge_position(kind, target, view_size)
	var changed: bool = (
		corner.kind != kind
		or corner.view_size != view_size
		or corner.value != value
		or corner.max_value != max_value
		or corner.font != font
		or corner.base_value != base_value
		or not corner.position.is_equal_approx(pos)
	)
	corner.kind = kind
	corner.view_size = view_size
	corner.value = value
	corner.max_value = max_value
	corner.font = font
	corner.base_value = base_value
	corner.position = pos
	if changed:
		corner.queue_redraw()


## 徽记暗墨底衬：外圈淡墨晕 + 内圈略深描边，压在法相大图上托住数字（不随角标放大）。
static func _draw_badge_plate(canvas: CanvasItem, center: Vector2, radius: float) -> void:
	var plate := Color(0.10, 0.07, 0.05, 0.62)
	canvas.draw_circle(center, radius * 1.42, Color(plate.r, plate.g, plate.b, plate.a * 0.55))
	canvas.draw_arc(center, radius * 1.42, 0.0, TAU, 28, plate, maxf(1.0, radius * 0.22), true)
