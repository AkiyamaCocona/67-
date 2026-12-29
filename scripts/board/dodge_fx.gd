extends Control

## 关键词「闪避」一次性表现（纯程序绘制，无外部美术）：
## 闪避者格：淡青 `#cfe8ef` 墨描边「闪避」上升淡出 + 轻残影/白雾 0.5s；
## 不飘伤害数字、不红闪、不改 HP、不动语义边框、不晃屏、无音效。
## 挂在 board 的 TileEffects 层（沿用既有层级）；180° 由传入的格心屏幕坐标自动处理，不旋转文字。

const Stamps := preload("res://scripts/art/keyword_stamps.gd")

const DURATION := 0.5
const TEXT := "闪避"
const TEXT_COLOR := Color("#cfe8ef")
const OUTLINE_COLOR := Color(0.07, 0.11, 0.13, 0.92)
const MIST_COLOR := Color(0.91, 0.95, 0.96, 0.55)
const GHOST_COLOR := Color(0.84, 0.91, 0.94, 0.30)

var _center := Vector2.ZERO
var _cell := 64.0
var _time := 0.0
var _active := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 6
	set_process(false)


func play(_board, center_global: Vector2, cell_size: float) -> void:
	var inv: Transform2D = get_global_transform().affine_inverse()
	_center = inv * center_global
	_cell = maxf(24.0, cell_size)
	_time = 0.0
	_active = true
	name = "DodgeFX"
	set_process(true)
	queue_redraw()


func duration() -> float:
	return DURATION


func cancel_play() -> void:
	_active = false
	set_process(false)
	if is_inside_tree():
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
	var fade_in := clampf(t / 0.14, 0.0, 1.0)
	var fade_out := clampf((1.0 - t) / 0.28, 0.0, 1.0)
	var alpha := minf(fade_in, fade_out)
	_draw_mist(t, alpha)
	_draw_text(t, alpha)


## 白雾 + 轻残影：一圈扩散淡青雾环 + 左右两侧偏移的半透明残影弧（无红闪）。
func _draw_mist(t: float, alpha: float) -> void:
	var ease := 1.0 - pow(1.0 - t, 2.0)
	var radius := _cell * (0.20 + 0.28 * ease)
	draw_arc(_center, radius, 0.0, TAU, 28,
		Color(MIST_COLOR.r, MIST_COLOR.g, MIST_COLOR.b, 0.42 * alpha),
		maxf(1.0, _cell * 0.030), true)
	draw_arc(_center, radius * 0.72, 0.0, TAU, 24,
		Color(MIST_COLOR.r, MIST_COLOR.g, MIST_COLOR.b, 0.22 * alpha),
		maxf(1.0, _cell * 0.022), true)
	for side in [-1.0, 1.0]:
		var offset := Vector2(float(side) * _cell * (0.10 + 0.16 * t), 0.0)
		draw_arc(_center + offset, _cell * 0.30, PI * 0.25, PI * 0.75, 12,
			Color(GHOST_COLOR.r, GHOST_COLOR.g, GHOST_COLOR.b, 0.55 * alpha),
			maxf(1.0, _cell * 0.030), true)
	for i in range(3):
		var angle := -PI * 0.5 + float(i - 1) * 0.7
		var puff := _center + Vector2(cos(angle), sin(angle)) * _cell * (0.16 + 0.20 * t)
		draw_circle(puff, _cell * 0.055 * (1.0 - t * 0.4),
			Color(MIST_COLOR.r, MIST_COLOR.g, MIST_COLOR.b, 0.30 * alpha))


## 「闪避」淡青字 + 深墨描边，自棋子中心上方缓缓飘起并收束。
func _draw_text(t: float, alpha: float) -> void:
	var font: Font = Stamps.seal_font()
	var font_size := maxi(12, int(round(_cell * 0.34)))
	var pos := _center + Vector2(0.0, -_cell * (0.30 + 0.20 * t))
	var text_size := font.get_string_size(TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var baseline := pos + Vector2(
		-text_size.x * 0.5,
		(font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	)
	var outline_size := maxi(2, int(round(float(font_size) * 0.14)))
	draw_string_outline(
		font, baseline, TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
		outline_size, Color(OUTLINE_COLOR.r, OUTLINE_COLOR.g, OUTLINE_COLOR.b, OUTLINE_COLOR.a * alpha)
	)
	draw_string(
		font, baseline, TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
		Color(TEXT_COLOR.r, TEXT_COLOR.g, TEXT_COLOR.b, alpha)
	)
