extends Control

## 大厅二级面板层：压暗背景、打开/关闭宣纸面板。

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")

signal panel_closed

var _dim: ColorRect
var _panel_host: Control
var _panel: Control
var _tween: Tween


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	z_index = 4000
	_build()


func _build() -> void:
	_dim = ColorRect.new()
	_dim.name = "Dim"
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.color = Color(0.04, 0.05, 0.04, 0.0)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.gui_input.connect(_on_dim_input)
	add_child(_dim)

	_panel_host = Control.new()
	_panel_host.name = "PanelHost"
	_panel_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel_host)


func is_open() -> bool:
	return _panel != null


func get_panel() -> Control:
	return _panel


func open(script: Script) -> void:
	if _panel != null:
		return
	_panel = script.new()
	_panel.name = "ModePanel"
	_panel_host.add_child(_panel)
	_panel.back_requested.connect(close)
	visible = true
	_dim.color = Color(0.04, 0.05, 0.04, 0.0)
	_panel.modulate.a = 0.0
	_panel.scale = Vector2(0.985, 0.985)
	_panel.pivot_offset = size * 0.5

	if is_instance_valid(_tween) and _tween.is_valid():
		_tween.kill()
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(_dim, "color:a", 0.46, 0.22) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_panel, "modulate:a", 1.0, 0.22) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_panel, "scale", Vector2.ONE, 0.30) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func close_current() -> void:
	if _panel != null:
		_panel.call("request_close")


func close() -> void:
	if _panel == null:
		return
	if is_instance_valid(_tween) and _tween.is_valid():
		_tween.kill()
	var panel := _panel
	_panel = null
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(_dim, "color:a", 0.0, 0.18) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.tween_property(panel, "modulate:a", 0.0, 0.16) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.tween_property(panel, "scale", Vector2(0.985, 0.985), 0.20) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.chain().tween_callback(func() -> void:
		if is_instance_valid(panel):
			panel.queue_free()
		visible = false
		panel_closed.emit()
	)


func _on_dim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		close_current()
