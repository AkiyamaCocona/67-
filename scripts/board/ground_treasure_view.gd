extends Control

## 地面宝器（定海神针亡语掉落）的 2D 立绘：只占一格。
## 白色圆角令牌框内是暖金云海 + 青绿海浪，主体为广角俯拍的金盖巨柱（参考图二构图）：
## 巨大金盖略越白框、柱身连续收窄（金铜 → 朱红 → 金足），祥云浪花环绕。
## 纯视图，不参与规则；全部绘制收在控件（一格）内。

const TOKEN_ART := preload("res://scripts/art/dinghai_token_art.gd")
const SHAFT_ART := preload("res://scripts/art/dinghai_token_shaft_art.gd")
const BACKDROP_ART := preload("res://scripts/art/dinghai_token_backdrop_art.gd")

const SKY_BASE := Color("#e3c78f")
const BORDER_WHITE := Color("#f4f0e3")
const GOLD_LIGHT := Color("#f2dda0")

## 牌面相对控件边长的几何（控件本身已限制在一格内，全部绘制也收在控件内）。
const PLAQUE_INSET_RATIO := 0.078
const BORDER_WIDTH_RATIO := 0.032
const CORNER_RADIUS_RATIO := 0.135

var treasure_id := ""
var enhancements: Array = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 硬保证：任何笔画/投影都不越出控件矩形（面板即一格内）。
	clip_contents = true


func setup(p_treasure_id: String, p_enhancements: Array = []) -> void:
	treasure_id = p_treasure_id
	set_enhancements(p_enhancements)
	queue_redraw()


func set_content(p_treasure_id: String, p_enhancements: Array = []) -> void:
	treasure_id = p_treasure_id
	set_enhancements(p_enhancements)
	queue_redraw()


func set_enhancements(values: Array) -> void:
	enhancements.clear()
	for value in values:
		var enhancement_id := str(value)
		if enhancement_id != "" and not enhancements.has(enhancement_id):
			enhancements.append(enhancement_id)


func _square_size() -> float:
	return minf(size.x, size.y)


func _origin() -> Vector2:
	var s := _square_size()
	return (size - Vector2(s, s)) * 0.5


func plaque_rect_local() -> Rect2:
	var s := _square_size()
	var inset := s * PLAQUE_INSET_RATIO
	return Rect2(_origin() + Vector2(inset, inset), Vector2(s - inset * 2.0, s - inset * 2.0))


## 棍子在本控件内的两端参考点（base 为金足中心、tip 为宝盖中心）；供绘制与测试共用。
func staff_base_local() -> Vector2:
	return _origin() + Vector2(_square_size() * SHAFT_ART.FOOT_CENTER.x, _square_size() * SHAFT_ART.FOOT_CENTER.y)


func staff_tip_local() -> Vector2:
	return _origin() + Vector2(_square_size() * TOKEN_ART.CAP_C.x, _square_size() * TOKEN_ART.CAP_C.y)


func staff_base_half_width() -> float:
	return _square_size() * SHAFT_ART.FOOT_W_TOP


func staff_tip_half_width() -> float:
	return _square_size() * TOKEN_ART.CAP_RX


func _draw() -> void:
	var s := _square_size()
	if s <= 6.0:
		return
	var origin := _origin()
	var plaque := plaque_rect_local()
	var radius := maxi(4, int(round(s * CORNER_RADIUS_RATIO)))
	var border := maxf(2.0, s * BORDER_WIDTH_RATIO)
	var inner := plaque.grow(-border)
	var inner_radius := maxi(2, radius - int(round(border)))

	# 1) 牌面投影（留在控件内）。
	for i in range(3, 0, -1):
		var grow := s * 0.008 * float(i)
		var shadow := Rect2(
			plaque.position + Vector2(grow * 0.35, s * 0.012 + grow * 0.25),
			plaque.size + Vector2(grow, grow)
		)
		draw_style_box(
			_box(Color(0.02, 0.015, 0.01, 0.17 - float(i) * 0.035), radius + i),
			shadow
		)

	# 2) 白色令牌边框 + 天空底色（内框圆角由 StyleBox 裁出）。
	draw_style_box(_box(SKY_BASE, radius, BORDER_WHITE, int(round(border))), plaque)
	draw_style_box(
		_box(Color(0, 0, 0, 0), radius, Color(0.12, 0.08, 0.05, 0.42), maxi(1, int(round(s * 0.010)))),
		plaque.grow(s * 0.012)
	)

	# 3) 牌面背景：暖金云海 + 青绿海浪 + 两侧云团。
	BACKDROP_ART.draw(self, origin, s, inner, inner_radius)

	# 4) 内框淡金细线（在主体之下，宝盖越框时压住它）。
	draw_style_box(
		_box(Color(0, 0, 0, 0), inner_radius, Color(GOLD_LIGHT, 0.46), maxi(1, int(round(s * 0.008)))),
		inner.grow(-s * 0.014)
	)

	# 5) 主视觉：金盖巨柱 + 祥云（宝盖略越白框，仍收在控件内）。
	TOKEN_ART.draw(self, origin, s)


func _box(bg: Color, radius: int, border_color := Color(0, 0, 0, 0), border_width := 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border_color
	box.set_border_width_all(border_width)
	box.set_corner_radius_all(maxi(0, radius))
	box.anti_aliasing = true
	return box
