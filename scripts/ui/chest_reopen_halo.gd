extends Control

## 「打开」按钮的金色光环：呼吸圆环 + 三枚绕圈弧光。
## 只做表现，不拦截输入。

const GOLD := Color("#c9a45c")
const GOLD_LIGHT := Color("#f0d99a")

var _active := false
var _phase := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)
	visible = false


func set_active(value: bool) -> void:
	_active = value
	visible = value
	set_process(value)
	if value:
		_phase = 0.0
	queue_redraw()


func _process(delta: float) -> void:
	_phase += delta
	queue_redraw()


func _draw() -> void:
	if not _active or size.x < 8.0 or size.y < 8.0:
		return
	var center := size * 0.5
	var radius := maxf(size.x, size.y) * 0.42
	var pulse := 0.5 + 0.5 * sin(_phase * 3.2)
	# 外层呼吸光环
	draw_arc(
		center, radius + 5.0 + pulse * 4.0, 0.0, TAU, 56,
		Color(GOLD.r, GOLD.g, GOLD.b, 0.16 + pulse * 0.22),
		2.4, true
	)
	draw_arc(
		center, radius + 11.0 + pulse * 6.0, 0.0, TAU, 56,
		Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, 0.06 + pulse * 0.10),
		1.4, true
	)
	# 三枚缓慢绕圈的弧光
	for i in 3:
		var start := _phase * 0.85 + TAU * float(i) / 3.0
		draw_arc(
			center, radius + 2.0, start, start + 0.62, 18,
			Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, 0.28 + pulse * 0.34),
			2.2, true
		)
	# 四个方向的细小光点
	for i in 4:
		var angle := _phase * 0.5 + TAU * float(i) / 4.0
		var point := center + Vector2(cos(angle), sin(angle)) * (radius + 7.0 + pulse * 3.0)
		draw_circle(
			point, 1.4 + pulse * 0.8,
			Color(GOLD_LIGHT.r, GOLD_LIGHT.g, GOLD_LIGHT.b, 0.25 + pulse * 0.35)
		)
