extends Control

## 技能描述框（纯视图、被动提示层）。
##
## 悬停技能按钮时在按钮外侧展开：宣纸底 + 墨/金双框 + 朱印「述」+ 技能名 + 描述。
## 指针离开技能按钮和描述框（含两者之间的空隙）后自动收起。
## 永远 MOUSE_FILTER_IGNORE：不拦截点击、不参与技能栏的开关判断。

const LAYOUT := preload("res://scripts/ui/skill_desc_tooltip_layout.gd")
const ART := preload("res://scripts/ui/skill_desc_tooltip_art.gd")

const DEFAULT_DESC := "暂无"

## 测试/截图脚本可关闭指针轮询（无鼠标的 headless 环境没有悬停）。
var auto_hide := true

var _font: Font
var _ui := 1.0
var _title := ""
var _text := DEFAULT_DESC
var _box := Rect2()
var _anchor := Rect2()
var _side := "right"
var _tail_y := 0.0
var _reveal := 0.0
var _shown := false
var _poll := 0.0
var _show_tween: Tween
var _hide_tween: Tween


func setup(font: Font) -> void:
	_font = font
	name = "SkillDescTooltip"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	z_index = 20
	set_process(false)


## 显示/切换描述。anchor 是技能行的全局矩形；prefer 是希望出现的一侧。
func show_for(
	skill_name: String,
	desc: String,
	anchor: Rect2,
	screen: Vector2,
	ui: float,
	prefer: String
) -> void:
	if _font == null:
		return
	var was_shown := _shown
	_ui = clampf(ui, 0.72, 2.6)
	_title = skill_name.strip_edges()
	var text := desc.strip_edges()
	_text = text if text != "" else DEFAULT_DESC
	_anchor = anchor
	var box_size: Vector2 = LAYOUT.box_size(_font, _text, _ui)
	var placement: Dictionary = LAYOUT.rect_for(anchor, box_size, screen, _ui, prefer)
	_box = placement["rect"]
	_side = str(placement["side"])
	_tail_y = float(placement["tail_y"])

	_shown = true
	_poll = 0.0
	visible = true
	set_process(auto_hide)
	_kill_tweens()
	size = _box.size
	pivot_offset = Vector2(
		0.0 if _side == "right" else _box.size.x,
		clampf(_tail_y, 0.0, _box.size.y)
	)
	if was_shown:
		_refresh_move()
	else:
		_play_show()
	queue_redraw()


func hide_tip(animate := true) -> void:
	if not _shown:
		return
	_shown = false
	set_process(false)
	_kill_tweens()
	if not animate:
		_visible_off()
		return
	var dir := 1.0 if _side == "right" else -1.0
	_hide_tween = create_tween().set_parallel(true)
	_hide_tween.tween_property(self, "modulate:a", 0.0, 0.11) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_hide_tween.tween_property(
		self, "position", _box.position + Vector2(dir * -5.0 * _ui, 0.0), 0.11
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_hide_tween.tween_property(self, "scale", Vector2(0.97, 0.96), 0.11) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_hide_tween.tween_method(_set_reveal, _reveal, 0.0, 0.09)
	_hide_tween.finished.connect(_visible_off)


func is_tip_showing() -> bool:
	return _shown


func tip_text() -> String:
	return _text


func tip_title() -> String:
	return _title


func tip_rect() -> Rect2:
	return Rect2(position, size)


# ---------------------------------------------------------------------------
# Animation
# ---------------------------------------------------------------------------

func _play_show() -> void:
	var dir := 1.0 if _side == "right" else -1.0
	modulate.a = 0.0
	scale = Vector2(0.96, 0.94)
	position = _box.position + Vector2(dir * -7.0 * _ui, 0.0)
	_reveal = 0.0
	_show_tween = create_tween().set_parallel(true)
	_show_tween.tween_property(self, "modulate:a", 1.0, 0.16) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_show_tween.tween_property(self, "position", _box.position, 0.22) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_show_tween.tween_property(self, "scale", Vector2.ONE, 0.26) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_show_tween.tween_method(_set_reveal, 0.0, 1.0, 0.20) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## 从一行移到另一行：不重新淡入，只轻轻滑到新位置并补一下金线。
func _refresh_move() -> void:
	modulate.a = 1.0
	scale = Vector2(0.985, 0.985)
	_show_tween = create_tween().set_parallel(true)
	_show_tween.tween_property(self, "position", _box.position, 0.12) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_show_tween.tween_property(self, "scale", Vector2.ONE, 0.16) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_show_tween.tween_method(_set_reveal, 0.55, 1.0, 0.14) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _set_reveal(value: float) -> void:
	_reveal = value
	queue_redraw()


func _visible_off() -> void:
	if _shown:
		return
	visible = false
	modulate.a = 1.0
	scale = Vector2.ONE
	_reveal = 0.0
	queue_redraw()


func _kill_tweens() -> void:
	for tween in [_show_tween, _hide_tween]:
		if is_instance_valid(tween) and tween.is_valid():
			tween.kill()


# ---------------------------------------------------------------------------
# Pointer polling
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not _shown or not auto_hide:
		return
	_poll += delta
	if _poll < 0.08:
		return
	var own := get_global_rect()
	var keep := own.grow(5.0 * _ui).merge(_anchor.grow(3.0 * _ui))
	if not keep.has_point(get_global_mouse_position()):
		hide_tip()


# ---------------------------------------------------------------------------
# Drawing
# ---------------------------------------------------------------------------

func _draw() -> void:
	if _font == null or size.x < 8.0 or size.y < 8.0:
		return
	ART.draw(
		self, _font, Rect2(Vector2.ZERO, size), _title, _text,
		_text == DEFAULT_DESC, _side, _tail_y, _reveal, _ui
	)
