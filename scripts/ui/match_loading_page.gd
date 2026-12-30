extends Control

## 对局加载页画面（纯程序绘制，不新增外部美术 / 不新增 shader）：
## 宣纸底 + 金线框 + 大字「弈」+「墨 玉 棋 局」+ 朱印 + 墨线 / 墨滴进度条。
## 纯表现层；进度值由 MatchLoadingOverlay 用真实阶段完成度驱动。

const LOGIC := preload("res://scripts/ui/match_loading_logic.gd")
const LAYOUT := preload("res://scripts/ui/match_loading_layout.gd")
const LOBBY_THEME := preload("res://scenes/lobby/lobby_theme.gd")

const TITLE_TEXT := "墨 玉 棋 局"
const SUBTITLE_TEXT := "一 局 山 河"
const EMBLEM_TEXT := "弈"
const SEAL_TEXT := "弈"
const CAPTION_FORMAT := "布 局 中  ·  %d%%"

var _progress := 0.0
var _font: Font = null
var _anim_time := 0.0


func _ready() -> void:
	setup()


## 初始化（可在未入树时调用，便于单测）。
func setup() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _font == null:
		_font = LOBBY_THEME.make_font()
	set_process(true)


## 页面可见期间持续推进动效时间并重绘：进度不变（等待 / 预载 / 预热）时画面也一直在动。
func _process(delta: float) -> void:
	if not visible:
		return
	_anim_time += maxf(delta, 0.0)
	queue_redraw()


func anim_time() -> float:
	return _anim_time


func set_progress(value: float) -> void:
	var clamped := clampf(value, 0.0, 1.0)
	if is_equal_approx(clamped, _progress):
		return
	_progress = clamped
	queue_redraw()


func progress() -> float:
	return _progress


func percent() -> int:
	return LOGIC.percent_for(_progress)


func _draw() -> void:
	var s := size
	if s.x < 2.0 or s.y < 2.0:
		return
	var m: Dictionary = LAYOUT.metrics(s)
	_draw_paper(s)
	_draw_frame(m)
	_draw_emblem(m)
	_draw_title_and_seal(m)
	_draw_progress(m)


func _draw_paper(s: Vector2) -> void:
	draw_rect(Rect2(Vector2.ZERO, s), LOBBY_THEME.PAPER)
	var edge := s.y * 0.16
	draw_rect(Rect2(0.0, 0.0, s.x, edge), Color(LOBBY_THEME.PAPER_DEEP, 0.30))
	draw_rect(Rect2(0.0, s.y - edge, s.x, edge), Color(LOBBY_THEME.PAPER_DEEP, 0.24))
	var wash := Color(LOBBY_THEME.INK, 0.042 + 0.010 * (0.5 + 0.5 * sin(_anim_time * 1.5)))
	draw_circle(Vector2(-s.x * 0.03, s.y * 0.78), s.y * 0.26, wash)
	draw_circle(Vector2(s.x * 1.02, s.y * 0.12), s.y * 0.22, wash)


func _draw_frame(m: Dictionary) -> void:
	var frame: Rect2 = m["frame"]
	var ui: float = float(m["ui"])
	draw_rect(frame, Color(LOBBY_THEME.GOLD, 0.58), false, maxf(1.5, 2.0 * ui))
	var inset: float = float(m["frame_inset"])
	draw_rect(
		frame.grow(-inset), Color(LOBBY_THEME.GOLD, 0.28), false, maxf(1.0, 1.0 * ui)
	)


func _draw_emblem(m: Dictionary) -> void:
	var center: Vector2 = m["emblem_center"]
	var radius: float = float(m["emblem_radius"])
	var ui: float = float(m["ui"])
	draw_arc(
		center, radius, 0.0, TAU, 72, Color(LOBBY_THEME.GOLD, 0.22),
		maxf(1.0, 2.0 * ui), true
	)
	_draw_centered(EMBLEM_TEXT, center, int(m["emblem_font_size"]), Color(LOBBY_THEME.INK, 0.90))


func _draw_title_and_seal(m: Dictionary) -> void:
	_draw_centered(
		TITLE_TEXT, m["title_center"], int(m["title_font_size"]), Color(LOBBY_THEME.INK, 0.92)
	)
	_draw_centered(
		SUBTITLE_TEXT, m["subtitle_center"], int(m["subtitle_font_size"]),
		Color(LOBBY_THEME.INK_SOFT, 0.55)
	)
	var seal: Rect2 = m["seal_rect"]
	draw_rect(seal, LOBBY_THEME.SEAL_RED)
	var border := maxf(1.0, seal.size.x * 0.05)
	draw_rect(
		seal.grow(-border * 1.6), Color(LOBBY_THEME.PAPER, 0.72), false,
		maxf(1.0, border * 0.6)
	)
	_draw_centered(
		SEAL_TEXT, seal.get_center(), int(m["seal_font_size"]), Color(LOBBY_THEME.PAPER, 0.95)
	)


func _draw_progress(m: Dictionary) -> void:
	var bar: Rect2 = m["bar_rect"]
	var cy := bar.get_center().y
	var start := Vector2(bar.position.x, cy)
	var ink := Color(LOBBY_THEME.INK, 0.90)
	draw_line(
		start, Vector2(bar.end.x, cy), Color(LOBBY_THEME.INK, 0.16), bar.size.y, true
	)
	var drop := LAYOUT.drop_center(bar, _progress)
	if _progress > 0.0:
		draw_line(start, drop, ink, bar.size.y, true)
		draw_line(
			start, drop, Color(LOBBY_THEME.GOLD_LIGHT, 0.42),
			maxf(1.0, bar.size.y * 0.22), true
		)
	_draw_bar_shimmer(bar)
	_draw_drop_activity(drop, float(m["bar_fill_radius"]), ink)
	_draw_caption(m)


## 进度线上流动的金色微光（与进度值无关，等待/预热期间也持续移动）。
func _draw_bar_shimmer(bar: Rect2) -> void:
	var phase := fposmod(_anim_time / 1.8, 1.0)
	var x := lerpf(bar.position.x, bar.end.x, phase)
	var y := bar.get_center().y
	draw_circle(Vector2(x, y), maxf(1.2, bar.size.y * 0.45), Color(LOBBY_THEME.GOLD_LIGHT, 0.30))


## 墨滴呼吸 / 辉光与涟漪：进度停住时持续微动，提示正在加载。
func _draw_drop_activity(drop: Vector2, base_radius: float, ink: Color) -> void:
	var pulse := 0.5 + 0.5 * sin(_anim_time * 3.2)
	var radius := base_radius * (1.0 + 0.10 * sin(_anim_time * 3.2))
	draw_circle(drop, radius * 1.9, Color(LOBBY_THEME.GOLD_LIGHT, 0.08 + 0.10 * pulse))
	for i in 2:
		var tau := fposmod(_anim_time / 1.4 + float(i) * 0.5, 1.0)
		var ring := base_radius * (1.2 + 1.9 * tau)
		draw_arc(
			drop, ring, 0.0, TAU, 28, Color(LOBBY_THEME.INK, 0.22 * (1.0 - tau)),
			maxf(1.0, base_radius * 0.16), true
		)
	draw_circle(drop, radius, ink)
	draw_circle(
		drop - Vector2(radius * 0.28, radius * 0.28), radius * 0.30,
		Color(LOBBY_THEME.GOLD_LIGHT, 0.60)
	)


func _draw_caption(m: Dictionary) -> void:
	var caption := CAPTION_FORMAT % LOGIC.percent_for(_progress)
	var pos: Vector2 = m["caption_position"]
	var font_size: int = int(m["caption_font_size"])
	_draw_centered(caption, pos, font_size, Color(LOBBY_THEME.INK_SOFT, 0.72))
	var ui: float = float(m["ui"])
	var spacing := maxf(8.0, 10.0 * ui)
	var dots_y := pos.y + float(font_size) * 1.35
	var base_x := pos.x - spacing
	for i in 3:
		var phase := fposmod(_anim_time * 1.6 - float(i) * 0.22, 1.0)
		var alpha := 0.18 + 0.55 * maxf(0.0, sin(phase * TAU))
		draw_circle(
			Vector2(base_x + float(i) * spacing, dots_y), maxf(1.5, 2.2 * ui),
			Color(LOBBY_THEME.INK_SOFT, alpha)
		)


func _draw_centered(text: String, center: Vector2, font_size: int, color: Color) -> void:
	if _font == null or text == "":
		return
	var width := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var ascent := _font.get_ascent(font_size)
	var descent := _font.get_descent(font_size)
	var pos := Vector2(center.x - width * 0.5, center.y + (ascent - descent) * 0.5)
	draw_string(_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
