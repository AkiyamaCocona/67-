extends Control

## 宝器小图：定海神针（如意金箍棒）——乌铁棍身 + 两端金箍。
## 纯展示，不参与规则；在宝器栏内居中绘制，随 ui 缩放。

const IRON := Color("#333a35")
const IRON_DARK := Color("#1d221e")
const IRON_LIGHT := Color("#5a6259")
const GOLD := Color("#c7a25c")
const GOLD_LIGHT := Color("#f2dda0")
const GOLD_DARK := Color("#7c602f")
const INK_SHADOW := Color(0.10, 0.12, 0.10, 0.22)

var _ui := 1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_ui(value: float) -> void:
	_ui = maxf(0.5, value)
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 2.0 or h <= 2.0:
		return
	var center := Vector2(w * 0.5, h * 0.5)
	var rod_len := w * 0.86
	var rod_h := maxf(5.0, minf(h * 0.22, 11.0 * _ui))
	var cap_len := maxf(12.0, rod_len * 0.16)
	var cap_h := rod_h * 1.55
	var x0 := center.x - rod_len * 0.5
	var x1 := center.x + rod_len * 0.5
	var cap_w := maxf(1.5, 1.2 * _ui)

	# 底部淡墨投影。
	draw_rect(
		Rect2(Vector2(x0 + 3.0 * _ui, center.y - rod_h * 0.5 + 4.0 * _ui),
			Vector2(rod_len - 6.0 * _ui, rod_h * 1.45)),
		INK_SHADOW, true
	)
	# 两端金箍外发光。
	for cap_x in [x0, x1 - cap_len]:
		draw_rect(
			Rect2(Vector2(cap_x - 1.5 * _ui, center.y - cap_h * 0.5 - 1.5 * _ui),
				Vector2(cap_len + 3.0 * _ui, cap_h + 3.0 * _ui)),
			Color(GOLD.r, GOLD.g, GOLD.b, 0.16), true
		)

	# 乌铁棍身（上亮下暗的简单层次）。
	var body_rect := Rect2(
		Vector2(x0 + cap_len * 0.6, center.y - rod_h * 0.5),
		Vector2(rod_len - cap_len * 1.2, rod_h)
	)
	draw_rect(body_rect, IRON_DARK, true)
	draw_rect(
		Rect2(body_rect.position + Vector2(0.0, rod_h * 0.16),
			Vector2(body_rect.size.x, rod_h * 0.34)),
		IRON, true
	)
	draw_rect(
		Rect2(Vector2(body_rect.position.x, body_rect.position.y + rod_h * 0.46),
			Vector2(body_rect.size.x, maxf(1.0, rod_h * 0.14))),
		IRON_LIGHT, true
	)
	# 棍身中央细金线刻痕。
	draw_rect(
		Rect2(Vector2(center.x - rod_len * 0.16, center.y - maxf(0.8, 0.7 * _ui)),
			Vector2(rod_len * 0.32, maxf(1.2, 1.2 * _ui))),
		Color(GOLD.r, GOLD.g, GOLD.b, 0.40), true
	)

	# 两端金箍。
	for cap_x in [x0, x1 - cap_len]:
		var cap_rect := Rect2(
			Vector2(cap_x, center.y - cap_h * 0.5), Vector2(cap_len, cap_h)
		)
		draw_rect(cap_rect, GOLD_DARK, true)
		draw_rect(cap_rect.grow(-cap_w), GOLD, true)
		draw_rect(
			Rect2(cap_rect.position + Vector2(cap_w, cap_w * 0.8),
				Vector2(cap_rect.size.x - cap_w * 2.0, maxf(1.0, cap_h * 0.20))),
			GOLD_LIGHT, true
		)
		# 金箍上的云纹刻点。
		for i in range(3):
			var dot_x: float = float(cap_x) + cap_len * (0.22 + 0.28 * float(i))
			draw_circle(
				Vector2(dot_x, center.y + cap_h * 0.14), maxf(0.8, 1.0 * _ui),
				Color(0.35, 0.24, 0.10, 0.55)
			)
