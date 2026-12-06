extends Control

## 大厅二级面板统一外壳：宣纸卷轴、金线、朱印、返回按钮、状态行。

signal back_requested

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")

var _title_text := "联 机"
var _subtitle_text := ""
var _font: Font
var _ui := 1.0

var _panel: Panel
var _paper: ColorRect
var _inner: Panel
var _title: Label
var _subtitle: Label
var _rule: ColorRect
var _rule_dot: Panel
var _seal: Panel
var _seal_label: Label
var _content: Control
var _back_button: Button
var _status: Label
var _built := false


func setup(title_text: String, subtitle_text: String, font: Font) -> void:
	_title_text = title_text
	_subtitle_text = subtitle_text
	_font = font
	if _built:
		_refresh_text()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_shell()
	_build_content()
	resized.connect(_layout)
	_layout()
	_after_ready()


func _build_shell() -> void:
	_build_panel()
	_build_header()
	_build_body()
	_built = true


func _build_panel() -> void:
	_panel = Panel.new()
	_panel.name = "Scroll"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_theme_stylebox_override("panel", LobbyTheme.make_paper_style())
	add_child(_panel)

	_paper = LobbyTheme.make_paper_rect()
	_paper.name = "InkWashPaper"
	_panel.add_child(_paper)

	_inner = Panel.new()
	_inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_inner.add_theme_stylebox_override("panel", LobbyTheme.make_inner_style())
	_panel.add_child(_inner)


func _build_header() -> void:
	_title = LobbyTheme.make_label(_font, _title_text, 32, LobbyTheme.INK)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_panel.add_child(_title)

	_subtitle = LobbyTheme.make_label(_font, _subtitle_text, 13, Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.55))
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_panel.add_child(_subtitle)

	_rule = LobbyTheme.make_gold_rule()
	_rule.color = Color(LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, 0.52)
	_panel.add_child(_rule)

	_rule_dot = Panel.new()
	_rule_dot.rotation = PI * 0.25
	_rule_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_rule_dot)

	_seal = Panel.new()
	_seal.rotation = -0.05
	_seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_seal.add_theme_stylebox_override("panel", LobbyTheme.make_seal_style())
	_panel.add_child(_seal)

	_seal_label = LobbyTheme.make_label(_font, "联", 24, Color(0.955, 0.890, 0.770))
	_seal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_seal_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_seal_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_seal.add_child(_seal_label)


func _build_body() -> void:
	_content = Control.new()
	_content.name = "Content"
	_content.mouse_filter = Control.MOUSE_FILTER_PASS
	_panel.add_child(_content)

	_back_button = LobbyTheme.make_flat_button(_font)
	_back_button.text = "← 返 回 大 厅"
	_back_button.pressed.connect(request_close)
	_panel.add_child(_back_button)

	_status = LobbyTheme.make_label(_font, "", 13, Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.55))
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_panel.add_child(_status)


func _refresh_text() -> void:
	if is_instance_valid(_title):
		_title.text = _title_text
	if is_instance_valid(_subtitle):
		_subtitle.text = _subtitle_text


func _layout() -> void:
	if not _built:
		return
	var s := size
	if s.x < 2.0 or s.y < 2.0:
		return
	_ui = clampf(minf(s.x / 1600.0, s.y / 1000.0), 0.62, 2.2)
	var panel_w := clampf(780.0 * _ui, 600.0, maxf(600.0, s.x - 72.0))
	var panel_h := clampf(700.0 * _ui, 480.0, maxf(480.0, s.y - 64.0))
	_panel.size = Vector2(panel_w, panel_h)
	_panel.position = (s - _panel.size) * 0.5
	_panel.pivot_offset = _panel.size * 0.5
	_layout_frame()
	var content_top := _layout_header(panel_w)
	_layout_body(panel_w, panel_h, content_top)


func _layout_frame() -> void:
	_paper.position = Vector2(1, 1)
	_paper.size = _panel.size - Vector2(2, 2)
	var inner_pad := 11.0 * _ui
	_inner.position = Vector2(inner_pad, inner_pad)
	_inner.size = _panel.size - Vector2(inner_pad * 2.0, inner_pad * 2.0)


func _layout_header(panel_w: float) -> float:
	var margin := 38.0 * _ui
	var y := 24.0 * _ui
	_title.position = Vector2(0, y)
	_title.size = Vector2(panel_w, 40.0 * _ui)
	_title.add_theme_font_size_override("font_size", maxi(1, int(round(32.0 * _ui))))

	y += 38.0 * _ui
	_subtitle.position = Vector2(0, y)
	_subtitle.size = Vector2(panel_w, 22.0 * _ui)
	_subtitle.add_theme_font_size_override("font_size", maxi(1, int(round(13.0 * _ui))))

	y += 26.0 * _ui
	var rule_w := panel_w * 0.32
	_rule.position = Vector2((panel_w - rule_w) * 0.5, y)
	_rule.size = Vector2(rule_w, maxf(1.0, 1.1 * _ui))
	_rule_dot.position = Vector2((panel_w + rule_w) * 0.5 + 5.0 * _ui, y - 3.0 * _ui)
	_rule_dot.size = Vector2(7.0, 7.0) * _ui
	var dot_style := StyleBoxFlat.new()
	dot_style.bg_color = Color(LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, 0.72)
	_rule_dot.add_theme_stylebox_override("panel", dot_style)

	var seal_size := 46.0 * _ui
	_seal.size = Vector2(seal_size, seal_size)
	_seal.pivot_offset = _seal.size * 0.5
	_seal.position = Vector2(panel_w - margin - seal_size + 8.0 * _ui, 24.0 * _ui)
	_seal_label.add_theme_font_size_override("font_size", maxi(1, int(round(24.0 * _ui))))
	return y + 34.0 * _ui


func _layout_body(panel_w: float, panel_h: float, content_top: float) -> void:
	var margin := 38.0 * _ui
	_content.position = Vector2(margin, content_top)
	_content.size = Vector2(panel_w - margin * 2.0, panel_h - content_top - 88.0 * _ui)

	_back_button.position = Vector2(margin, panel_h - 68.0 * _ui)
	_back_button.size = Vector2(190.0 * _ui, 42.0 * _ui)
	_back_button.add_theme_font_size_override("font_size", maxi(1, int(round(15.0 * _ui))))

	_status.position = Vector2(margin + 210.0 * _ui, panel_h - 68.0 * _ui)
	_status.size = Vector2(panel_w - margin * 2.0 - 210.0 * _ui, 42.0 * _ui)
	_status.add_theme_font_size_override("font_size", maxi(1, int(round(13.0 * _ui))))


func set_status(text_value: String, is_error := false) -> void:
	if not is_instance_valid(_status):
		return
	_status.text = text_value
	_status.add_theme_color_override(
		"font_color",
		LobbyTheme.SEAL_RED if is_error else Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.55)
	)


func set_busy(busy: bool) -> void:
	if busy:
		set_status("处理中…", false)


func request_close() -> void:
	_before_close()
	back_requested.emit()


func _before_close() -> void:
	pass


func _build_content() -> void:
	pass


func _after_ready() -> void:
	pass
