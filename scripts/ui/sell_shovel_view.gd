extends Control

## 出售铲子拖拽层（纯视图）。
##
## 平时在商店下沿/金币牌左侧显示一枚小铲；按住左键拖动，松手时把坐标交给
## main 判定目标。是否合法、扣金币、返池都由 SellRules 负责，本层不碰规则。
## 只在拖动期间消费输入；平时只有铲子图标本身响应按下。

signal drag_started
signal drag_moved(position: Vector2)
signal dropped(position: Vector2)
signal cancelled

const SELL_SHOVEL_ART := preload("res://scripts/art/sell_shovel_art.gd")
const UiLayers := preload("res://scripts/ui/ui_layers.gd")
const GOLD := Color("#b8975d")
const PAPER := Color("#efe5cc")

var _idle_rect := Rect2()
var _enabled := false
var _overlay_hidden := false
var _dragging := false
var _hovering_icon := false
var _pos := Vector2.ZERO
var _sellable: Array = []
var _target: Dictionary = {}
var _bursts: Array = []

var _font: SystemFont
var _hint: Label
var _idle_box: StyleBoxFlat
var _idle_box_hover: StyleBoxFlat


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = UiLayers.SELL_SHOVEL
	_build_font()
	_build_hint()
	_build_boxes()
	set_process(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _dragging:
		cancel()


func _build_font() -> void:
	_font = SystemFont.new()
	_font.font_names = PackedStringArray([
		"KaiTi", "STKaiti", "楷体", "Microsoft YaHei UI", "Microsoft YaHei"
	])
	_font.font_weight = 500
	_font.allow_system_fallback = true


func _build_hint() -> void:
	_hint = Label.new()
	_hint.name = "SellHint"
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.add_theme_font_override("font", _font)
	_hint.add_theme_font_size_override("font_size", 14)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hint.add_theme_color_override("font_color", Color(0.96, 0.90, 0.77, 0.97))
	_hint.add_theme_color_override("font_shadow_color", Color(0.02, 0.03, 0.02, 0.88))
	_hint.add_theme_constant_override("shadow_offset_x", 1)
	_hint.add_theme_constant_override("shadow_offset_y", 1)
	_hint.visible = false
	add_child(_hint)


func _build_boxes() -> void:
	_idle_box = StyleBoxFlat.new()
	_idle_box.bg_color = Color(PAPER.r, PAPER.g, PAPER.b, 0.93)
	_idle_box.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.58)
	_idle_box.set_border_width_all(1)
	_idle_box.set_corner_radius_all(4)
	_idle_box.shadow_color = Color(0.02, 0.03, 0.02, 0.30)
	_idle_box.shadow_size = 7
	_idle_box.shadow_offset = Vector2(0, 3)

	_idle_box_hover = _idle_box.duplicate() as StyleBoxFlat
	_idle_box_hover.bg_color = Color(0.97, 0.93, 0.82, 0.98)
	_idle_box_hover.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.96)
	_idle_box_hover.shadow_size = 10


func set_idle_rect(rect: Rect2) -> void:
	_idle_rect = rect
	queue_redraw()


## 宝箱等全屏浮层打开时隐藏铲子，并取消正在进行的拖拽。
func set_overlay_hidden(value: bool) -> void:
	_overlay_hidden = value
	if _overlay_hidden and _dragging:
		cancel()
	visible = not _overlay_hidden \
		and _idle_rect.size.x > 0.0 and _idle_rect.size.y > 0.0
	if _overlay_hidden:
		set_enabled(false)
	queue_redraw()


func set_enabled(value: bool) -> void:
	if _enabled == value:
		return
	_enabled = value
	if not _enabled and _dragging:
		cancel()
	queue_redraw()


func is_dragging() -> bool:
	return _dragging


func set_sellable_targets(targets: Array) -> void:
	_sellable = targets.duplicate(true)
	queue_redraw()


func set_target(target: Dictionary) -> void:
	_target = target.duplicate(true)
	if is_instance_valid(_hint):
		var hint_text := str(_target.get("hint", ""))
		_hint.text = hint_text
		_hint.visible = _dragging and hint_text != ""
		_hint.add_theme_color_override(
			"font_color",
			Color(0.96, 0.90, 0.77, 0.97) if bool(_target.get("valid", false)) \
				else Color(0.96, 0.70, 0.60, 0.97)
		)
		_layout_hint()
	queue_redraw()


func cancel() -> void:
	if not _dragging:
		return
	_end_drag()
	cancelled.emit()


## 出售成功后的朱砂爆闪 + 金币飘字；只做表现，不参与规则。
func play_sell_burst(center: Vector2, radius: float, text: String) -> void:
	_bursts.append({
		"center": center,
		"radius": maxf(10.0, radius),
		"time": 0.0,
	})
	set_process(true)
	queue_redraw()

	if text == "" or not is_instance_valid(_font):
		return
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", _font)
	label.add_theme_font_size_override("font_size", 17)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", Color(0.98, 0.86, 0.55, 1.0))
	label.add_theme_color_override("font_shadow_color", Color(0.10, 0.04, 0.02, 0.92))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.size = Vector2(150.0, 28.0)
	label.position = center + Vector2(-75.0, -34.0)
	add_child(label)

	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position:y", label.position.y - 42.0, 0.72) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, 0.72) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tween.set_parallel(false)
	tween.tween_callback(label.queue_free)


func _process(delta: float) -> void:
	if _bursts.is_empty():
		set_process(false)
		return
	var alive: Array = []
	for burst in _bursts:
		burst["time"] = float(burst.get("time", 0.0)) + delta
		if float(burst["time"]) < 0.55:
			alive.append(burst)
	_bursts = alive
	if _bursts.is_empty():
		set_process(false)
	queue_redraw()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if _dragging:
			_pos = motion.position
			_layout_hint()
			drag_moved.emit(_pos)
			queue_redraw()
			get_viewport().set_input_as_handled()
			return
		var hovering := _enabled and _idle_rect.has_point(motion.position)
		if hovering != _hovering_icon:
			_hovering_icon = hovering
			queue_redraw()
		return

	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT:
			if button.pressed:
				if not _dragging and _enabled and _idle_rect.has_point(button.position):
					_begin_drag(button.position)
					get_viewport().set_input_as_handled()
			elif _dragging:
				_pos = button.position
				_layout_hint()
				_end_drag()
				dropped.emit(_pos)
				get_viewport().set_input_as_handled()
			return
		if button.button_index == MOUSE_BUTTON_RIGHT and button.pressed and _dragging:
			cancel()
			get_viewport().set_input_as_handled()
		return

	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and key.keycode == KEY_ESCAPE and _dragging:
			cancel()
			get_viewport().set_input_as_handled()


func _begin_drag(pos: Vector2) -> void:
	_dragging = true
	_pos = pos
	_hovering_icon = false
	_hint.visible = false
	_sellable = []
	_target = {}
	queue_redraw()
	drag_started.emit()
	if _dragging:
		_layout_hint()


func _end_drag() -> void:
	_dragging = false
	_hint.visible = false
	_target = {}
	_sellable = []
	queue_redraw()


func _layout_hint() -> void:
	if not is_instance_valid(_hint):
		return
	var icon_size := maxf(28.0, _idle_rect.size.x)
	var width := maxf(180.0, icon_size * 3.2)
	_hint.size = Vector2(width, 22.0)
	_hint.position = _pos + Vector2(-width * 0.5, icon_size * 0.62)


func _draw() -> void:
	if _dragging:
		SELL_SHOVEL_ART.draw_sellable_rings(self, _sellable)
		SELL_SHOVEL_ART.draw_target(self, _target)
		_draw_ghost()
	else:
		_draw_idle_icon()
	SELL_SHOVEL_ART.draw_bursts(self, _bursts)


func _draw_idle_icon() -> void:
	if _idle_rect.size.x <= 1.0 or _idle_rect.size.y <= 1.0:
		return
	var box := _idle_box_hover if (_enabled and _hovering_icon) else _idle_box
	if not _enabled:
		box = _idle_box
	draw_style_box(box, _idle_rect)
	var icon_size := minf(_idle_rect.size.x, _idle_rect.size.y) * 0.72
	SELL_SHOVEL_ART.draw_shovel(self, _idle_rect.get_center(), icon_size, 1.0, not _enabled)


func _draw_ghost() -> void:
	var icon_size := maxf(28.0, _idle_rect.size.x) * 0.92
	var center := _pos + Vector2(icon_size * 0.20, icon_size * 0.25)
	SELL_SHOVEL_ART.draw_ghost_shadow(self, center, icon_size)
	SELL_SHOVEL_ART.draw_shovel(self, center, icon_size, 0.94, false)
