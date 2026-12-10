extends Node2D

## 英雄阵亡的简单水墨表现：墨晕扩散 + 朱砂环 + 墨滴 + 一个向上飘散的「陨」字。
## 纯表现，不参与规则；由 Board 在英雄位置生成，duration 后自动释放。

const INK := Color(0.055, 0.070, 0.058)
const SEAL := Color(0.66, 0.20, 0.13)

var _duration := 0.72
var _base := 72.0
var _t := 0.0
var _label: Label


func setup(duration: float, base_size: float) -> void:
	_duration = maxf(0.15, duration)
	_base = maxf(24.0, base_size)
	z_index = 20
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["KaiTi", "STKaiti", "Microsoft YaHei", "SimSun"])
	font.font_weight = 600
	_label = Label.new()
	_label.text = "陨"
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.add_theme_font_override("font", font)
	_label.add_theme_font_size_override("font_size", maxi(16, int(round(_base * 0.48))))
	_label.add_theme_color_override("font_color", Color(SEAL.r, SEAL.g, SEAL.b, 0.94))
	_label.add_theme_color_override("font_shadow_color", Color(0.02, 0.02, 0.02, 0.35))
	_label.add_theme_constant_override("shadow_offset_x", 1)
	_label.add_theme_constant_override("shadow_offset_y", 2)
	_label.size = Vector2(_base * 1.2, _base * 0.7)
	_label.position = -_label.size * 0.5
	add_child(_label)


func _process(delta: float) -> void:
	_t += delta
	var p := clampf(_t / _duration, 0.0, 1.0)
	if is_instance_valid(_label):
		_label.position.y = -_base * 0.10 - _base * 0.52 * p
		_label.modulate.a = 1.0 - _smooth(0.25, 0.95, p)
	queue_redraw()
	if p >= 1.0:
		queue_free()


func _draw() -> void:
	var p := clampf(_t / _duration, 0.0, 1.0)
	var fade := 1.0 - p
	var radius := _base * (0.20 + 0.58 * p)

	# 墨晕与干涸边缘
	draw_circle(Vector2.ZERO, radius, Color(INK.r, INK.g, INK.b, 0.24 * fade))
	draw_circle(Vector2.ZERO, radius * 0.68, Color(0.02, 0.03, 0.02, 0.20 * fade))
	draw_arc(
		Vector2.ZERO,
		radius * 1.04,
		0.0,
		TAU,
		40,
		Color(SEAL.r, SEAL.g, SEAL.b, 0.55 * fade),
		maxf(1.0, _base * 0.024),
		true
	)
	draw_arc(
		Vector2.ZERO,
		radius * 0.80,
		0.0,
		TAU,
		32,
		Color(SEAL.r, SEAL.g, SEAL.b, 0.24 * fade),
		maxf(1.0, _base * 0.014),
		true
	)

	# 八枚墨滴向外飞散，角度固定，避免每帧随机跳动
	var angles := [
		-2.55, -1.85, -1.10, -0.45,
		0.35, 1.05, 1.85, 2.55,
	]
	for i in angles.size():
		var angle: float = angles[i]
		var distance := _base * (0.16 + 0.62 * p)
		var dot := Vector2(cos(angle), sin(angle)) * distance
		var dot_radius := _base * (0.030 + 0.020 * (1.0 - p))
		draw_circle(dot, dot_radius, Color(INK.r, INK.g, INK.b, 0.52 * fade))

	# 一道横向朱砂裂痕 + 交叉封印
	var slash := _base * (0.30 + 0.36 * p)
	var slash_color := Color(SEAL.r, SEAL.g, SEAL.b, 0.44 * fade)
	var slash_width := maxf(1.0, _base * 0.028)
	draw_line(Vector2(-slash, 0.0), Vector2(slash, 0.0), slash_color, slash_width, true)
	var cross := _base * (0.18 + 0.10 * p)
	var cross_color := Color(SEAL.r, SEAL.g, SEAL.b, 0.58 * fade)
	draw_line(Vector2(-cross, -cross), Vector2(cross, cross), cross_color, slash_width, true)
	draw_line(Vector2(-cross, cross), Vector2(cross, -cross), cross_color, slash_width, true)


static func _smooth(edge0: float, edge1: float, value: float) -> float:
	var t := clampf((value - edge0) / maxf(0.0001, edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
