extends Control

## 3★ 限定技「雪中迷途」一次性表现（纯程序绘制，无外部美术）：
## - cast（0.6s）：施法者格雪雾旋转 + 「雪中迷途」飘字，敌方英雄处「迷途」飘字；
## - redirect（0.6s）：短准星从 chosen_cell 跳到 actual_cell + 小字「目标错乱」；
## - expire（0.3s）：迷途方英雄令牌旁「迷」印淡出。
## 全部用屏幕坐标（board.*_global_center / hero 格矩形，180° 自动翻格位），不旋转文字/贴图、
## 不晃屏、无音效；挂在 board 的 TileEffects 层；reset()/cancel_play 清除。

const Stamps := preload("res://scripts/art/keyword_stamps.gd")

const CAST_DURATION := 0.6
const REDIRECT_DURATION := 0.6
const EXPIRE_DURATION := 0.3

const SNOW := Color("#cfe8ef")
const SNOW_BRIGHT := Color("#eef7fa")
const INK_OUTLINE := Color(0.07, 0.11, 0.13, 0.92)
const RED := Color("#d2452f")
const RED_SHADOW := Color(0.11, 0.05, 0.04, 0.62)
const SEAL := Color("#a64230")
const PAPER := Color("#f3ecd7")

var _mode := "cast"
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _cell := 64.0
var _time := 0.0
var _active := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 7
	set_process(false)


func play_cast(_board, caster_global: Vector2, hero_global: Vector2, cell_size: float) -> void:
	var inv: Transform2D = get_global_transform().affine_inverse()
	_from = inv * caster_global
	_to = inv * hero_global
	_cell = maxf(24.0, cell_size)
	_mode = "cast"
	_time = 0.0
	_active = true
	name = "ConfusionCastFX"
	set_process(true)
	queue_redraw()


func play_redirect(_board, chosen_global: Vector2, actual_global: Vector2, cell_size: float) -> void:
	var inv: Transform2D = get_global_transform().affine_inverse()
	_from = inv * chosen_global
	_to = inv * actual_global
	_cell = maxf(24.0, cell_size)
	_mode = "redirect"
	_time = 0.0
	_active = true
	name = "ConfusionRedirectFX"
	set_process(true)
	queue_redraw()


func play_expire(_board, mark_global: Vector2, cell_size: float) -> void:
	var inv: Transform2D = get_global_transform().affine_inverse()
	_from = inv * mark_global
	_cell = maxf(24.0, cell_size)
	_mode = "expire"
	_time = 0.0
	_active = true
	name = "ConfusionExpireFX"
	set_process(true)
	queue_redraw()


func duration() -> float:
	match _mode:
		"redirect":
			return REDIRECT_DURATION
		"expire":
			return EXPIRE_DURATION
		_:
			return CAST_DURATION


func cancel_play() -> void:
	_active = false
	set_process(false)
	if is_inside_tree():
		queue_free()


func _process(delta: float) -> void:
	if not _active:
		return
	_time += delta
	if _time >= duration():
		_active = false
		set_process(false)
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	if not _active:
		return
	var t := clampf(_time / duration(), 0.0, 1.0)
	match _mode:
		"redirect":
			_draw_redirect(t)
		"expire":
			_draw_expire(t)
		_:
			_draw_cast(t)


## 施放：施法者处雪雾旋涡 +「雪中迷途」，敌方英雄处「迷途」飘字。
func _draw_cast(t: float) -> void:
	var alpha := minf(clampf(t / 0.12, 0.0, 1.0), clampf((1.0 - t) / 0.30, 0.0, 1.0))
	_draw_snow_swirl(_from, _cell, t, alpha)
	_draw_floating_text("雪中迷途", _from + Vector2(0.0, -_cell * (0.40 + 0.16 * t)),
		maxi(11, int(round(_cell * 0.22))), SNOW_BRIGHT, alpha)
	_draw_snow_swirl(_to, _cell * 0.78, 1.0 - t, alpha)
	_draw_floating_text("迷途", _to + Vector2(0.0, -_cell * (0.44 + 0.16 * t)),
		maxi(11, int(round(_cell * 0.24))), Color("#f6d3c8"), alpha)


func _draw_snow_swirl(center: Vector2, cell: float, t: float, alpha: float) -> void:
	if alpha <= 0.0:
		return
	for ring in range(2):
		var radius := cell * (0.18 + 0.16 * t + float(ring) * 0.10)
		var start := t * 5.0 + float(ring) * 1.7
		draw_arc(center, radius, start, start + PI * 1.35, 18,
			Color(SNOW.r, SNOW.g, SNOW.b, (0.55 - 0.22 * float(ring)) * alpha),
			maxf(1.0, cell * 0.028), true)
	for i in range(4):
		var angle := t * 4.2 + float(i) * TAU / 4.0
		var dist := cell * (0.12 + 0.22 * t)
		draw_circle(center + Vector2(cos(angle), sin(angle)) * dist,
			cell * 0.035, Color(SNOW_BRIGHT.r, SNOW_BRIGHT.g, SNOW_BRIGHT.b, 0.70 * alpha))


## 重定向：短准星 chosen → actual（0.16–0.36s 跳转）+ 小字「目标错乱」。
func _draw_redirect(t: float) -> void:
	var alpha := minf(clampf(t / 0.08, 0.0, 1.0), clampf((1.0 - t) / 0.16, 0.0, 1.0))
	var pos := _from
	var bright := false
	if t < 0.16:
		pos = _from
	elif t < 0.36:
		var p := (t - 0.16) / 0.20
		var ease := 1.0 - pow(1.0 - p, 2.0)
		pos = _from.lerp(_to, ease)
	else:
		pos = _to
		bright = t > 0.46
	_draw_short_crosshair(pos, _cell, alpha, bright)
	var mid := _from.lerp(_to, 0.5)
	_draw_floating_text("目标错乱", mid + Vector2(0.0, -_cell * 0.46),
		maxi(10, int(round(_cell * 0.21))), PAPER, alpha)


func _draw_short_crosshair(center: Vector2, cell: float, alpha: float, bright: bool) -> void:
	if alpha <= 0.0:
		return
	var radius := maxf(12.0, cell * 0.28)
	var color := Color("#f0d9a0") if bright else RED
	var a := clampf(alpha, 0.0, 1.0)
	draw_arc(center, radius, 0.0, TAU, 28, Color(RED_SHADOW.r, RED_SHADOW.g, RED_SHADOW.b, 0.8 * a),
		3.6, true)
	draw_arc(center, radius, 0.0, TAU, 28, Color(color.r, color.g, color.b, a), 1.8, true)
	for i in range(4):
		var angle := float(i) * TAU / 4.0
		var dir := Vector2(cos(angle), sin(angle))
		draw_line(center + dir * radius * 0.72, center + dir * radius * 1.32,
			Color(color.r, color.g, color.b, a), 2.0, true)
	draw_circle(center, maxf(2.0, cell * 0.030), Color(color.r, color.g, color.b, a))


## 到期：英雄令牌旁「迷」印 0.3s 淡出（与持续标识同款样式）。
func _draw_expire(t: float) -> void:
	var alpha := clampf(1.0 - t, 0.0, 1.0)
	var radius := _cell * 0.135
	draw_circle(_from, radius, Color(SEAL.r, SEAL.g, SEAL.b, 0.94 * alpha))
	draw_arc(_from, radius * 0.78, 0.0, TAU, 20, Color("#ead39a", 0.80 * alpha),
		maxf(1.0, radius * 0.10), true)
	var font: Font = Stamps.seal_font()
	var font_size := maxi(8, int(round(radius * 1.30)))
	var text_size := font.get_string_size("迷", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var baseline := _from + Vector2(
		-text_size.x * 0.5,
		(font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	)
	draw_string(font, baseline, "迷", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
		Color(PAPER, 0.98 * alpha))


func _draw_floating_text(
	text: String, center: Vector2, font_size: int, color: Color, alpha: float
) -> void:
	if alpha <= 0.0 or text == "":
		return
	var font: Font = Stamps.seal_font()
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var baseline := center + Vector2(
		-text_size.x * 0.5,
		(font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	)
	var outline_size := maxi(2, int(round(float(font_size) * 0.14)))
	draw_string_outline(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
		outline_size, Color(INK_OUTLINE.r, INK_OUTLINE.g, INK_OUTLINE.b, INK_OUTLINE.a * alpha))
	draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
		Color(color.r, color.g, color.b, alpha))
