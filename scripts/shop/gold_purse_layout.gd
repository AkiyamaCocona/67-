extends RefCounted

## 金币牌纯几何：优先放进商店下沿与备战席上沿之间的空档；
## 空档不够时（墨框/敦煌等盘面备战席会顶到商店），改放到商店右下方、
## 与商店下沿齐平的空白处。两种位置都不压商店或备战席。
## 不依赖场景树，便于单测覆盖不同分辨率。

## 上限不超过这个数时逐枚画方孔钱；更大的经济模式（如测试模式 100 金）改用进度金线。
const MAX_PIPS := 12


## shop_rect / bench_rect 均为屏幕坐标；bench_rect 已计入等比缩放。
## 放不下时返回空 Rect2，由视图隐藏自己。
static func rect_for(
	shop_rect: Rect2,
	bench_rect: Rect2,
	screen_size: Vector2,
	ui: float
) -> Rect2:
	var height := clampf(38.0 * ui, 22.0, 52.0 * ui)
	var notch_top := shop_rect.end.y
	var notch_h := bench_rect.position.y - notch_top
	var min_gap := maxf(22.0, 26.0 * ui)

	if notch_h >= min_gap:
		var width := minf(320.0 * ui, bench_rect.size.x * 0.82)
		var x := maxf(0.0, bench_rect.end.x - 8.0 * ui - width)
		if x + width > screen_size.x:
			x = maxf(0.0, screen_size.x - width)
		var y := notch_top + (notch_h - height) * 0.5
		return Rect2(Vector2(x, y), Vector2(width, height))

	# 后备位置：商店右下方，牌底与商店下沿留一点缝。
	# 商店面板加宽到「结束回合」按钮左侧后，右侧只剩约 180–200ui 的窄条；
	# 金币牌缩到可用到位宽继续可见（不再要求 190ui 固定宽），过窄才隐藏。
	var gap := 8.0 * ui
	var right := screen_size.x - gap
	var x2 := shop_rect.end.x + gap
	var width2 := minf(320.0 * ui, right - x2)
	if width2 < 140.0 * ui:
		return Rect2()
	var y2 := shop_rect.end.y - height - gap
	return Rect2(Vector2(x2, y2), Vector2(width2, height))


static func uses_pips(cap: int) -> bool:
	return cap > 0 and cap <= MAX_PIPS
