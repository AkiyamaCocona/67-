extends RefCounted

## 出售铲子的纯几何：
## 1. 优先放在金币牌左侧、与金币牌同高（「净涂」盘面就是这块空档）；
## 2. 空档不够时放备战席右侧；
## 3. 再不够时放备战席上方 / 金币牌上方；
## 4. 最后兜底到屏幕右下，保证图标始终可见。
##
## 不依赖场景树，便于单测覆盖不同分辨率与盘面。

const MIN_SIZE := 24.0
const MAX_SIZE := 56.0


static func rect_for(
	gold_rect: Rect2,
	shop_rect: Rect2,
	bench_rect: Rect2,
	screen_size: Vector2,
	ui: float
) -> Rect2:
	if screen_size.x <= 8.0 or screen_size.y <= 8.0:
		return Rect2()

	var size := clampf(38.0 * ui, MIN_SIZE, MAX_SIZE)
	var gap := maxf(4.0, 8.0 * ui)

	var preferred := _left_of_gold(gold_rect, shop_rect, bench_rect, screen_size, size, gap)
	if preferred.size.x > 0.0:
		return preferred

	var notch := _notch_left(shop_rect, bench_rect, screen_size, size, gap, gold_rect)
	if notch.size.x > 0.0:
		return notch

	var right_of_bench := _right_of_bench(
		gold_rect, shop_rect, bench_rect, screen_size, size, gap
	)
	if right_of_bench.size.x > 0.0:
		return right_of_bench

	var above_gold := _above_gold(gold_rect, screen_size, size, gap)
	if above_gold.size.x > 0.0:
		return above_gold

	var above_bench := _above_bench(shop_rect, bench_rect, screen_size, size, gap)
	if above_bench.size.x > 0.0:
		return above_bench

	return _bottom_right(screen_size, size, gap)


## 金币牌左侧空档：图标与金币牌同高，且落在商店下沿与备战席上沿之间。
static func _left_of_gold(
	gold_rect: Rect2,
	shop_rect: Rect2,
	bench_rect: Rect2,
	screen_size: Vector2,
	size: float,
	gap: float
) -> Rect2:
	if gold_rect.size.x <= 0.0 or gold_rect.size.y <= 0.0:
		return Rect2()
	var icon_size := minf(size, gold_rect.size.y)
	if icon_size < MIN_SIZE:
		return Rect2()
	var x := gold_rect.position.x - gap - icon_size
	var y := gold_rect.position.y + (gold_rect.size.y - icon_size) * 0.5
	var left_bound := minf(shop_rect.position.x, bench_rect.position.x) + gap
	if x < left_bound:
		return Rect2()
	if y < shop_rect.end.y - 1.0:
		return Rect2()
	if bench_rect.size.y > 0.0 and y + icon_size > bench_rect.position.y + 1.0:
		return Rect2()
	if x + icon_size > screen_size.x - gap:
		return Rect2()
	return Rect2(Vector2(x, y), Vector2(icon_size, icon_size))


## 金币牌不在空档里时，尽量把铲子塞进商店下沿与备战席上沿的左侧。
static func _notch_left(
	shop_rect: Rect2,
	bench_rect: Rect2,
	screen_size: Vector2,
	size: float,
	gap: float,
	gold_rect: Rect2
) -> Rect2:
	var top := shop_rect.end.y
	var bottom := bench_rect.position.y if bench_rect.size.y > 0.0 else screen_size.y - gap
	var notch_h := bottom - top
	if notch_h <= 0.0:
		return Rect2()
	var icon_size := minf(size, notch_h - gap * 0.5)
	if icon_size < MIN_SIZE:
		return Rect2()
	var x := minf(shop_rect.position.x, bench_rect.position.x) + gap
	if x + icon_size > screen_size.x - gap:
		return Rect2()
	if gold_rect.size.x > 0.0 and _inside_notch(gold_rect, shop_rect, bench_rect):
		if x + icon_size > gold_rect.position.x - gap * 0.5:
			return Rect2()
	var y := top + (notch_h - icon_size) * 0.5
	return Rect2(Vector2(x, y), Vector2(icon_size, icon_size))


## 备战席右侧：多数带框盘面备战席会缩到商店下方，右边仍有空白。
static func _right_of_bench(
	gold_rect: Rect2,
	shop_rect: Rect2,
	bench_rect: Rect2,
	screen_size: Vector2,
	size: float,
	gap: float
) -> Rect2:
	if bench_rect.size.x <= 0.0:
		return Rect2()
	var x := bench_rect.end.x + gap
	if x + size > screen_size.x - gap:
		return Rect2()
	var y := maxf(shop_rect.end.y + gap, bench_rect.position.y + gap)
	y = clampf(y, gap, screen_size.y - size - gap)
	var rect := Rect2(Vector2(x, y), Vector2(size, size))
	if gold_rect.size.x > 0.0 and rect.intersects(gold_rect):
		return Rect2()
	if rect.intersects(shop_rect) or rect.intersects(bench_rect):
		return Rect2()
	return rect


## 金币牌正上方：金币牌已经退到商店右侧时的备用位。
static func _above_gold(
	gold_rect: Rect2,
	screen_size: Vector2,
	size: float,
	gap: float
) -> Rect2:
	if gold_rect.size.x <= 0.0:
		return Rect2()
	var x := gold_rect.position.x
	var y := gold_rect.position.y - size - gap
	if y < gap or x + size > screen_size.x - gap:
		return Rect2()
	return Rect2(Vector2(x, y), Vector2(size, size))


## 备战席左上/上方：宁可轻微压到商店阴影，也不挡住棋盘和备战席格子。
static func _above_bench(
	shop_rect: Rect2,
	bench_rect: Rect2,
	screen_size: Vector2,
	size: float,
	gap: float
) -> Rect2:
	if bench_rect.size.x <= 0.0:
		return Rect2()
	var x := minf(shop_rect.position.x, bench_rect.position.x) + gap
	var y := bench_rect.position.y - size - gap
	if y < gap:
		y = gap
	x = clampf(x, gap, screen_size.x - size - gap)
	if x + size > screen_size.x - gap:
		return Rect2()
	return Rect2(Vector2(x, y), Vector2(size, size))


static func _bottom_right(screen_size: Vector2, size: float, gap: float) -> Rect2:
	var x := maxf(gap, screen_size.x - size - gap)
	var y := maxf(gap, screen_size.y - size - gap)
	return Rect2(Vector2(x, y), Vector2(size, size))


static func _inside_notch(gold_rect: Rect2, shop_rect: Rect2, bench_rect: Rect2) -> bool:
	if gold_rect.position.y < shop_rect.end.y - 1.0:
		return false
	if bench_rect.size.y > 0.0 and gold_rect.end.y > bench_rect.position.y + 1.0:
		return false
	return true
