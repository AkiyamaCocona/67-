extends RefCounted

## 金币牌的绘制细节：方孔钱、进度金线。由 gold_purse_view.gd 调用。
## 只画，不读对局状态、不碰规则。

const ShopStyle := preload("res://scripts/shop/shop_style.gd")
const GoldPurseLayout := preload("res://scripts/shop/gold_purse_layout.gd")

## 方孔钱中央的方孔透出纸色，与整块宣纸底保持一致。
const PAPER_TINT := Color("#efe5cc")


static func draw_pips(
	canvas: CanvasItem,
	view_size: Vector2,
	current: int,
	cap: int,
	pip_box: Rect2,
	diameter: float,
	gap: float
) -> void:
	var n := mini(cap, GoldPurseLayout.MAX_PIPS)
	var radius := diameter * 0.5
	var center_y := view_size.y * 0.5
	var x := pip_box.position.x
	for i in n:
		var center := Vector2(x + radius, center_y)
		_draw_coin(canvas, center, radius, i < mini(current, n))
		x += diameter + gap


## 方孔钱：外圆 + 内方孔。未获得的金币只描淡金色圆环。
static func _draw_coin(canvas: CanvasItem, center: Vector2, radius: float, filled: bool) -> void:
	var hole := maxf(1.0, radius * 0.42)
	var hole_rect := Rect2(center - Vector2(hole, hole) * 0.5, Vector2(hole, hole))
	if filled:
		canvas.draw_circle(center, radius, Color("#c7a25c"))
		canvas.draw_circle(center - Vector2(radius * 0.20, radius * 0.22), radius * 0.48, Color(0.96, 0.88, 0.66, 0.42))
		canvas.draw_rect(hole_rect, PAPER_TINT)
		canvas.draw_rect(hole_rect, Color(0.38, 0.30, 0.14, 0.55), false, maxf(1.0, radius * 0.14))
		canvas.draw_arc(center, radius, 0.0, TAU, 20, Color(0.41, 0.32, 0.14, 0.58), 1.0, true)
	else:
		canvas.draw_arc(center, radius, 0.0, TAU, 20, ShopStyle.gold(0.34), 1.0, true)
		canvas.draw_rect(hole_rect, ShopStyle.gold(0.24), false, 1.0)


## 上限过大时（例如测试模式 100 金）用一条进度金线代替几十枚钱币。
static func draw_bar(canvas: CanvasItem, current: int, cap: int, track: Rect2) -> void:
	var center_y := track.position.y + track.size.y * 0.5
	canvas.draw_line(
		Vector2(track.position.x, center_y),
		Vector2(track.end.x, center_y),
		ShopStyle.ink(0.14),
		track.size.y,
		true
	)
	if cap <= 0:
		return
	var ratio := clampf(float(current) / float(cap), 0.0, 1.0)
	if ratio <= 0.0:
		return
	var fill_end := track.position.x + maxf(1.0, track.size.x * ratio)
	canvas.draw_line(
		Vector2(track.position.x, center_y),
		Vector2(fill_end, center_y),
		ShopStyle.gold(0.88),
		track.size.y,
		true
	)
