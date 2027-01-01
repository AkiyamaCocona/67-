extends RefCounted

## 三分球统一篮架程序绘制（纯表现层，无外部图 / shader / 音效 / 晃屏）：
## 篮板 + 支架 + 篮筐 + 垂网，命中「空心入网」与打铁共用同一套篮架几何；
## 全部按屏幕竖直正立绘制，180° 只翻显示格位坐标，不旋转篮板 / 网 / 印章。

const PAPER := Color("#f3e8cd")
const INK := Color("#2b2b2b")
const GOLD := Color("#c9a45f")
const SEAL := Color("#a64230")
const NET_CORDS := 6
const NET_WEAVES := [0.34, 0.68]


static func rim_center(to: Vector2, cell: float) -> Vector2:
	return to + Vector2(0.0, -cell * 0.34)


static func rim_radius(cell: float) -> Vector2:
	return Vector2(cell * 0.28, cell * 0.085)


static func backboard_rect(to: Vector2, cell: float) -> Rect2:
	var rim := rim_center(to, cell)
	var w := cell * 0.86
	var h := cell * 0.40
	return Rect2(rim.x - w * 0.5, rim.y - cell * 0.19 - h, w, h)


## 起势立架：0..RAISE_END 从下方抬升并淡入；所有几何保持正立。
static func raise_offset(progress: float, cell: float) -> float:
	var p := clampf(progress, 0.0, 1.0)
	var eased := 1.0 - pow(1.0 - p, 3.0)
	return cell * 0.22 * (1.0 - eased)


static func rim_bounce(progress: float, cell: float) -> float:
	var p := clampf(progress, 0.0, 1.0)
	return sin(p * TAU * 2.0) * exp(-p * 4.0) * cell * 0.025


## 网绳外扩（单位：格宽比例）：入网时带开 ±0.12 格，其后阻尼回弹 2 周期。
static func net_spread(through_progress: float, rebound_progress: float) -> float:
	if through_progress >= 0.0 and through_progress <= 1.0:
		return sin(through_progress * PI) * 0.12
	if rebound_progress >= 0.0 and rebound_progress <= 1.0:
		return sin(rebound_progress * TAU * 2.0) * exp(-rebound_progress * 3.0) * 0.12
	return 0.0


## 后层：宣纸篮板（墨边 + 金线 + 朱砂内框）+ 支架 + 篮筐后半 + 网后段。
static func draw_back(
	canvas, to: Vector2, cell: float, alpha: float,
	offset_y: float, spread: float, bounce_y: float
) -> void:
	if alpha <= 0.01:
		return
	var rim := rim_center(to, cell) + Vector2(0.0, offset_y + bounce_y)
	var board := backboard_rect(to, cell)
	board.position.y += offset_y
	board.position.x += bounce_y * 0.25
	_canvas_backboard(canvas, board, alpha, cell)
	var pole_from := Vector2(board.position.x + board.size.x * 0.82, board.position.y + board.size.y)
	var pole_to := rim + Vector2(rim_radius(cell).x * 0.92, -rim_radius(cell).y * 0.3)
	canvas.draw_line(pole_from, pole_to, Color(GOLD.r, GOLD.g, GOLD.b, alpha * 0.85),
		maxf(1.5, cell * 0.03))
	canvas.draw_polyline(_rim_arc(rim, cell, false),
		Color(INK.r, INK.g, INK.b, alpha * 0.75), maxf(1.5, cell * 0.03), false)


static func _canvas_backboard(canvas, board: Rect2, alpha: float, cell: float) -> void:
	canvas.draw_rect(board, Color(PAPER.r, PAPER.g, PAPER.b, alpha * 0.74))
	canvas.draw_rect(board, Color(INK.r, INK.g, INK.b, alpha * 0.72),
		false, maxf(1.2, cell * 0.022))
	var inset := board.grow(-cell * 0.045)
	canvas.draw_rect(inset, Color(GOLD.r, GOLD.g, GOLD.b, alpha * 0.80),
		false, maxf(1.0, cell * 0.014))
	var target := Rect2(board.position.x + board.size.x * 0.36,
		board.position.y + board.size.y * 0.56,
		board.size.x * 0.28, board.size.y * 0.28)
	canvas.draw_rect(target, Color(SEAL.r, SEAL.g, SEAL.b, alpha * 0.72),
		false, maxf(1.2, cell * 0.022))


## 前层：篮筐前半 + 垂网（纸白 / 淡金 + 墨细线）+ 2 道横编线；盖在球前形成穿网层次。
static func draw_front(
	canvas, to: Vector2, cell: float, alpha: float,
	offset_y: float, spread: float, bounce_y: float
) -> void:
	if alpha <= 0.01:
		return
	var rim := rim_center(to, cell) + Vector2(0.0, offset_y + bounce_y)
	var cords := _net_cords(rim, cell, spread * cell)
	for cord in cords:
		canvas.draw_polyline(cord, Color(INK.r, INK.g, INK.b, alpha * 0.35),
			maxf(1.6, cell * 0.022), false)
		canvas.draw_polyline(cord, Color(PAPER.r, PAPER.g, PAPER.b, alpha * 0.78),
			maxf(1.0, cell * 0.014), false)
	for t in NET_WEAVES:
		var line := PackedVector2Array()
		for cord in cords:
			line.append(cord[mini(int(round(t * (cord.size() - 1))), cord.size() - 1)])
		canvas.draw_polyline(line, Color(GOLD.r, GOLD.g, GOLD.b, alpha * 0.72),
			maxf(1.0, cell * 0.014), false)
	canvas.draw_polyline(_rim_arc(rim, cell, true),
		Color(GOLD.r, GOLD.g, GOLD.b, alpha), maxf(2.0, cell * 0.042), false)
	canvas.draw_polyline(_rim_arc(rim, cell, true),
		Color(INK.r, INK.g, INK.b, alpha * 0.55), maxf(1.0, cell * 0.016), false)


static func _rim_arc(rim: Vector2, cell: float, front: bool) -> PackedVector2Array:
	var r := rim_radius(cell)
	var pts := PackedVector2Array()
	var from := 0.0 if front else PI
	for i in 17:
		var a := from + PI * float(i) / 16.0
		pts.append(rim + Vector2(cos(a) * r.x, sin(a) * r.y))
	return pts


static func _net_cords(rim: Vector2, cell: float, spread: float) -> Array:
	var r := rim_radius(cell)
	var out: Array = []
	for i in NET_CORDS:
		var u := -1.0 + 2.0 * float(i) / float(NET_CORDS - 1)
		var top := rim + Vector2(u * r.x * 0.90, 0.0)
		var bottom := rim + Vector2(u * r.x * 0.56, cell * 0.26)
		var mid := top.lerp(bottom, 0.5) + Vector2((1.0 if u >= 0.0 else -1.0) * spread, 0.0)
		var pts := PackedVector2Array()
		for j in 5:
			var t := float(j) / 4.0
			var inv := 1.0 - t
			pts.append(top * (inv * inv) + mid * (2.0 * inv * t) + bottom * (t * t))
		out.append(pts)
	return out


## 空心入网「唰」速线 + 金色涟漪 + 筐上方朱砂空心圆印（不加文字）。
static func draw_swish_accents(
	canvas, to: Vector2, cell: float, entry: float, ripple: float, alpha: float
) -> void:
	if alpha <= 0.01:
		return
	var rim := rim_center(to, cell)
	if entry >= 0.0 and entry <= 1.0:
		var fade := sin(entry * PI)
		for side: float in [-1.0, 1.0]:
			for k in 3:
				var x: float = rim.x + side * cell * (0.30 + float(k) * 0.055)
				var y := rim.y + cell * (0.04 + entry * 0.22 + float(k) * 0.035)
				var color := PAPER if k % 2 == 0 else GOLD
				canvas.draw_line(Vector2(x, y), Vector2(x + side * cell * 0.02, y + cell * 0.10),
					Color(color.r, color.g, color.b, alpha * fade * 0.85),
					maxf(1.0, cell * 0.016))
	if ripple >= 0.0 and ripple <= 1.0:
		var gold_alpha := (1.0 - ripple) * alpha
		canvas.draw_arc(rim, cell * (0.30 + 0.22 * ripple), 0.0, TAU, 28,
			Color(GOLD.r, GOLD.g, GOLD.b, gold_alpha), maxf(1.5, cell * 0.035))
		var seal_pos := rim + Vector2(0.0, -cell * 0.56)
		var seal_alpha := sin(clampf(ripple * 3.0, 0.0, 1.0) * PI * 0.5) * alpha * (1.0 - ripple * 0.4)
		canvas.draw_arc(seal_pos, cell * 0.085, 0.0, TAU, 20,
			Color(SEAL.r, SEAL.g, SEAL.b, seal_alpha), maxf(1.6, cell * 0.030))
		canvas.draw_arc(seal_pos, cell * 0.040, 0.0, TAU, 16,
			Color(SEAL.r, SEAL.g, SEAL.b, seal_alpha * 0.72), maxf(1.0, cell * 0.018))


## 打铁弹框墨涟漪（位于篮筐周围，不盖「打 铁」字）。
static func draw_miss_ripple(canvas, to: Vector2, cell: float, progress: float, alpha: float) -> void:
	if progress < 0.0 or progress > 1.0 or alpha <= 0.01:
		return
	var rim := rim_center(to, cell)
	var fade := (1.0 - progress) * alpha
	canvas.draw_arc(rim, cell * (0.26 + 0.14 * progress), 0.0, TAU, 24,
		Color(INK.r, INK.g, INK.b, fade * 0.7), maxf(1.5, cell * 0.035))
