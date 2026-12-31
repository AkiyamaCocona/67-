extends Control

## 峰哥「援盾」友方获得圣盾时的轻金色盾纹（纯程序绘制，无外部美术 / 无新 shader）：
## 复用圣盾「盾」朱砂小印出现 + 一圈轻金盾纹与 4 枚金色光点；
## 不额外锁输入、不进入既有战斗表现队列、不晃屏、不闪白、无音效；
## 挂在 board 的 TileEffects 层（z 1000 内 z_index = 7，高于治疗光环 z 6）；
## 180° 由传入的格心屏幕坐标自动处理（只翻格位，不旋转「盾」字 / 盾纹）。

const KeywordStamps := preload("res://scripts/art/keyword_stamps.gd")

const DURATION := 0.45
const Z_INDEX := 7
const GOLD := Color("#c9a45f")
const GOLD_BRIGHT := Color("#f0d9a0")
const SEAL := Color("#a64230")
const PAPER := Color("#f3ecd7")
const MOTES := 4

var _center := Vector2.ZERO
var _cell := 64.0
var _time := 0.0
var _active := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = Z_INDEX
	set_process(false)


func play(board, center_global: Vector2, cell_size: float) -> void:
	if board != null and is_inside_tree():
		_center = get_global_transform().affine_inverse() * center_global
	else:
		_center = center_global
	_cell = maxf(24.0, cell_size)
	_time = 0.0
	_active = true
	name = "DivineShieldEchoFX"
	if is_inside_tree():
		set_process(true)
		queue_redraw()


func duration() -> float:
	return DURATION


func cancel_play() -> void:
	_active = false
	if is_inside_tree():
		set_process(false)
		queue_free()


func _process(delta: float) -> void:
	if not _active:
		return
	_time += delta
	if _time >= DURATION:
		_active = false
		set_process(false)
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	if not _active:
		return
	var t := clampf(_time / DURATION, 0.0, 1.0)
	var alpha := minf(clampf(t / 0.12, 0.0, 1.0), clampf((1.0 - t) / 0.35, 0.0, 1.0))
	if alpha <= 0.0:
		return
	var ease := 1.0 - pow(1.0 - t, 2.0)
	var scale := _cell * (0.24 + 0.09 * ease)
	draw_circle(_center, scale * 1.18, Color(GOLD.r, GOLD.g, GOLD.b, 0.10 * alpha))
	var shield := shield_points(_center, scale)
	_draw_closed(shield, Color(GOLD.r, GOLD.g, GOLD.b, 0.86 * alpha), maxf(1.0, _cell * 0.030))
	_draw_closed(
		shield_points(_center, scale * 0.78),
		Color(GOLD_BRIGHT.r, GOLD_BRIGHT.g, GOLD_BRIGHT.b, 0.62 * alpha),
		maxf(1.0, _cell * 0.018)
	)
	_draw_motes(_center, scale, t, alpha)
	_draw_seal(_center, scale, alpha)


## 盾形轮廓（上沿微拱、两侧收至盾尖），正立不旋转。
static func shield_points(center: Vector2, scale: float) -> PackedVector2Array:
	return PackedVector2Array([
		center + Vector2(-scale * 0.92, -scale * 0.72),
		center + Vector2(0.0, -scale * 0.86),
		center + Vector2(scale * 0.92, -scale * 0.72),
		center + Vector2(scale * 0.86, scale * 0.08),
		center + Vector2(scale * 0.46, scale * 0.66),
		center + Vector2(0.0, scale * 1.02),
		center + Vector2(-scale * 0.46, scale * 0.66),
		center + Vector2(-scale * 0.86, scale * 0.08),
	])


func _draw_closed(points: PackedVector2Array, color: Color, width: float) -> void:
	var outline := PackedVector2Array(points)
	outline.append(points[0])
	draw_polyline(outline, color, width, true)


func _draw_motes(center: Vector2, scale: float, t: float, alpha: float) -> void:
	for i in MOTES:
		var angle := -PI * 0.5 + (float(i) - 1.5) * 0.70
		var dir := Vector2(cos(angle), sin(angle))
		var pos := center + dir * scale * (1.08 + 0.18 * t)
		var radius := _cell * 0.024 * (1.0 - 0.25 * t)
		draw_circle(pos, radius, Color(GOLD_BRIGHT.r, GOLD_BRIGHT.g, GOLD_BRIGHT.b, 0.82 * alpha))
		draw_arc(pos, radius, 0.0, TAU, 10,
			Color(GOLD.r, GOLD.g, GOLD.b, 0.60 * alpha), maxf(1.0, _cell * 0.012), true)


## 右上角朱砂小「盾」印：复用 keyword_stamps 的中文字体，出现后随盾纹淡出。
func _draw_seal(center: Vector2, scale: float, alpha: float) -> void:
	var side := _cell * 0.20
	var pos := center + Vector2(scale * 0.92, -scale * 0.86)
	var rect := Rect2(pos - Vector2(side * 0.5, side * 0.5), Vector2(side, side))
	draw_rect(rect, Color(SEAL.r, SEAL.g, SEAL.b, 0.86 * alpha))
	draw_rect(rect.grow(-side * 0.08), Color(PAPER.r, PAPER.g, PAPER.b, 0.55 * alpha))
	var font := KeywordStamps.seal_font()
	var text := "盾"
	var size := side * 0.74
	var text_pos := pos - Vector2(text.length() * size * 0.5, size * 0.52)
	draw_string(font, text_pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size,
		Color(PAPER.r, PAPER.g, PAPER.b, 0.96 * alpha))
