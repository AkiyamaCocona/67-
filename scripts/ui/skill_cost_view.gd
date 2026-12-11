extends Control

## 技能按钮右侧的金币价签：方孔钱 + 数字。
## 只做显示，不判断金币是否足够；main/menu 通过 set_state() 传入可用状态。

var _font: Font
var _amount := 0
var _ui := 1.0
var _affordable := true
var _muted := false


func setup(font: Font, amount: int, ui: float) -> void:
	_font = font
	_amount = maxi(0, amount)
	_ui = maxf(0.5, ui)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()


## affordable=false：金币不足，钱币与数字转朱砂色。
## muted=true：本回合已行动/按钮不可用，整体压暗。
func set_state(affordable: bool, muted: bool) -> void:
	if affordable == _affordable and muted == _muted:
		return
	_affordable = affordable
	_muted = muted
	queue_redraw()


func amount() -> int:
	return _amount


func _draw() -> void:
	if _font == null or size.x < 4.0 or size.y < 4.0:
		return

	var radius := minf(size.y * 0.22, 9.0 * _ui)
	var center := Vector2(radius + 2.0 * _ui, size.y * 0.5)
	var gold := Color("#c7a25c") if _affordable else Color("#a44f3e")
	if _muted:
		gold.a *= 0.64

	var hole := maxf(1.0, radius * 0.42)
	draw_circle(center, radius, gold)
	draw_circle(
		center - Vector2(radius * 0.20, radius * 0.22),
		radius * 0.44,
		Color(1.0, 0.93, 0.72, 0.34 if _affordable else 0.14)
	)
	draw_rect(
		Rect2(center - Vector2(hole, hole) * 0.5, Vector2(hole, hole)),
		Color(0.09, 0.11, 0.09, 0.96)
	)
	draw_rect(
		Rect2(center - Vector2(hole, hole) * 0.5, Vector2(hole, hole)),
		Color(0.28, 0.22, 0.10, 0.62),
		false,
		maxf(1.0, radius * 0.12)
	)
	draw_arc(center, radius, 0.0, TAU, 24, Color(0.35, 0.27, 0.12, 0.52), 1.0, true)

	var font_size := maxi(9, int(round(14.0 * _ui)))
	var text_color := Color("#f0d28a") if _affordable else Color("#e08a76")
	if _muted:
		text_color.a *= 0.64
	var text_y := size.y * 0.5 + float(font_size) * 0.36
	draw_string(
		_font,
		Vector2(center.x + radius + maxf(3.0, 5.0 * _ui), text_y),
		str(_amount),
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size,
		text_color
	)
