extends Control

## 设置浮层：ESC 打开的水墨对话框，含盘面样式切换、返回大厅与退出。
## 由 main.gd 实例化并加入场景树；显示/交互在此，业务动作通过信号交回 main。

signal style_selected(index: int)
signal lobby_requested
signal quit_requested
## 关闭动画开始时通知 main（恢复铲子等联动显示）。
signal closed

const UiLayers := preload("res://scripts/ui/ui_layers.gd")
const SETTINGS_BUILD := preload("res://scripts/ui/settings_overlay_build.gd")

var _font: SystemFont
var _styles: Array = []
var _ink := Color.BLACK
var _gold := Color.GOLD
var _seal_red := Color.RED

var _open := false
var _tween: Tween

var _dim: ColorRect
var _panel: Panel
var _paper: ColorRect
var _inner: Panel
var _title: Label
var _subtitle: Label
var _rule: ColorRect
var _rule_dot: Panel
var _seal: Panel
var _seal_label: Label
var _section: Label
var _footer: Label
var _lobby_button: Button
var _quit_button: Button
var _style_items: Array = []


## main 传入字体、盘面样式表与主场景调色板；构建一次后复用。
func setup(
	font: SystemFont,
	styles: Array,
	ink: Color,
	gold: Color,
	seal_red: Color
) -> void:
	_font = font
	_styles = styles
	_ink = ink
	_gold = gold
	_seal_red = seal_red
	name = "SettingsOverlay"
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	z_index = UiLayers.SETTINGS
	_build()


func is_open() -> bool:
	return _open


## 联机时把「返回大厅」改成「离开对局」。
func set_lobby_button_text(value: String) -> void:
	if is_instance_valid(_lobby_button):
		_lobby_button.text = value


func set_lobby_button_disabled(value: bool) -> void:
	if is_instance_valid(_lobby_button):
		_lobby_button.disabled = value


func open() -> void:
	if _open:
		return
	_open = true
	layout_for(get_viewport_rect().size if is_inside_tree() else size)
	visible = true
	_dim.color = Color(0.040, 0.050, 0.040, 0.0)
	_panel.modulate = Color(1, 1, 1, 0)
	_panel.scale = Vector2(0.965, 0.965)
	_panel.pivot_offset = _panel.size * 0.5

	if is_instance_valid(_tween) and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_panel, "modulate:a", 1.0, 0.20) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.parallel().tween_property(_dim, "color:a", 0.46, 0.22) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.parallel().tween_property(_panel, "scale", Vector2.ONE, 0.30) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func close() -> void:
	if not _open:
		return
	_open = false
	closed.emit()
	if is_instance_valid(_tween) and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_panel, "modulate:a", 0.0, 0.16) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.parallel().tween_property(_dim, "color:a", 0.0, 0.18) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.parallel().tween_property(_panel, "scale", Vector2(0.97, 0.97), 0.20) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.tween_callback(_hide)


func _hide() -> void:
	visible = false


func layout_for(screen_size: Vector2) -> void:
	if not is_instance_valid(_panel):
		return
	var s := screen_size
	if s.x < 2.0 or s.y < 2.0:
		return

	var ui := clampf(minf(s.x / 1600.0, s.y / 1000.0), 0.62, 2.2)
	var panel_w := clampf(470.0 * ui, 320.0, maxf(320.0, s.x - 36.0))
	var panel_h := clampf(600.0 * ui, 380.0, maxf(380.0, s.y - 36.0))
	_panel.size = Vector2(panel_w, panel_h)
	_panel.position = (s - _panel.size) * 0.5
	_panel.pivot_offset = _panel.size * 0.5

	var paper_inset := maxf(1.0, 1.0 * ui)
	_paper.position = Vector2(paper_inset, paper_inset)
	_paper.size = _panel.size - Vector2(paper_inset * 2.0, paper_inset * 2.0)

	var margin := 34.0 * ui
	var inner_pad := 11.0 * ui
	_inner.position = Vector2(inner_pad, inner_pad)
	_inner.size = _panel.size - Vector2(inner_pad * 2.0, inner_pad * 2.0)

	var title_h := 44.0 * ui
	var sub_h := 22.0 * ui
	var y := 28.0 * ui

	_title.position = Vector2(0.0, y)
	_title.size = Vector2(panel_w, title_h)
	_set_label_size(_title, 34, ui)

	y += title_h - 2.0 * ui
	_subtitle.position = Vector2(0.0, y)
	_subtitle.size = Vector2(panel_w, sub_h)
	_set_label_size(_subtitle, 13, ui)

	y += sub_h + 12.0 * ui
	var rule_w := panel_w * 0.34
	_rule.position = Vector2((panel_w - rule_w) * 0.5, y)
	_rule.size = Vector2(rule_w, maxf(1.0, 1.1 * ui))
	_rule_dot.position = Vector2((panel_w + rule_w) * 0.5 + 5.0 * ui, y - 3.0 * ui)
	_rule_dot.size = Vector2(7.0, 7.0) * ui

	var seal_size := 44.0 * ui
	_seal.size = Vector2(seal_size, seal_size)
	_seal.pivot_offset = _seal.size * 0.5
	_seal.position = Vector2(panel_w - margin - seal_size + 8.0 * ui, 26.0 * ui)
	_set_label_size(_seal_label, 25, ui)

	y += 26.0 * ui
	_section.position = Vector2(margin, y)
	_section.size = Vector2(panel_w - margin * 2.0, 22.0 * ui)
	_set_label_size(_section, 13, ui)

	y += 22.0 * ui + 8.0 * ui
	var row_h := 40.0 * ui
	var row_gap := 5.0 * ui
	var row_x := margin
	var row_w := panel_w - margin * 2.0
	for i in _style_items.size():
		var button: Button = _style_items[i][0]
		var underline: ColorRect = _style_items[i][1]
		var top := y + i * (row_h + row_gap)
		button.position = Vector2(row_x, top)
		button.size = Vector2(row_w, row_h)
		button.add_theme_font_size_override("font_size", maxi(1, int(round(18.0 * ui))))
		var line_h := maxf(1.0, 1.4 * ui)
		underline.position = Vector2(row_x + row_w * 0.30, top + row_h - line_h - 2.0 * ui)
		underline.size = Vector2(row_w * 0.40, line_h)

	var footer_h := 20.0 * ui
	_footer.position = Vector2(0.0, panel_h - margin - footer_h + 2.0 * ui)
	_footer.size = Vector2(panel_w, footer_h)
	_set_label_size(_footer, 11, ui)

	var quit_h := 34.0 * ui
	var quit_w := minf(row_w, 220.0 * ui)
	_quit_button.position = Vector2(
		(panel_w - quit_w) * 0.5, _footer.position.y - quit_h - 10.0 * ui
	)
	_quit_button.size = Vector2(quit_w, quit_h)
	_quit_button.add_theme_font_size_override(
		"font_size", maxi(1, int(round(15.0 * ui)))
	)

	_lobby_button.position = Vector2(
		(panel_w - quit_w) * 0.5, _quit_button.position.y - quit_h - 8.0 * ui
	)
	_lobby_button.size = Vector2(quit_w, quit_h)
	_lobby_button.add_theme_font_size_override(
		"font_size", maxi(1, int(round(15.0 * ui)))
	)


## 当前商店星级对应的样式按钮高亮。
func update_style_buttons(style_index: int) -> void:
	for i in _style_items.size():
		var button: Button = _style_items[i][0]
		var underline: ColorRect = _style_items[i][1]
		var active := i == style_index
		var ink_alpha := 0.92 if active else 0.54
		button.add_theme_color_override(
			"font_color", Color(_ink.r, _ink.g, _ink.b, ink_alpha)
		)
		button.add_theme_color_override(
			"font_hover_color", Color(_gold.darkened(0.24), 1.0)
		)
		button.add_theme_color_override(
			"font_pressed_color", Color(_ink.r, _ink.g, _ink.b, 1.0)
		)
		button.add_theme_color_override(
			"font_focus_color", Color(_ink.r, _ink.g, _ink.b, ink_alpha)
		)
		underline.visible = active


func _build() -> void:
	SETTINGS_BUILD.build(self)


func _set_label_size(label: Label, base_size: float, ui: float) -> void:
	label.add_theme_font_size_override("font_size", maxi(1, int(round(base_size * ui))))


func _on_dim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton \
		and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		close()
