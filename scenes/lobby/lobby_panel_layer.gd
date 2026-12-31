extends Control

## 大厅二级面板层：压暗背景、打开/关闭宣纸面板。

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")

## 与 NetSession.Mode.NONE 对齐，避免在单测无 autoload 时引用全局单例。
const NET_MODE_NONE := 0

signal panel_closed

var _dim: ColorRect
var _panel_host: Control
var _panel: Control
var _closing_panel: Control
var _closing := false
var _tween: Tween
var _net: Node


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
	# 关闭淡出期间立刻点模式卡：中止旧淡出并释放旧面板，保证新面板必定打开。
	if _closing:
		_discard_closing_panel()
	if _panel != null:
		return
	_kill_tween()
	_panel = script.new()
	_panel.name = "ModePanel"
	_panel_host.add_child(_panel)
	_panel.back_requested.connect(close)
	visible = true
	_dim.color = Color(0.04, 0.05, 0.04, 0.0)
	_panel.modulate.a = 0.0
	_panel.scale = Vector2(0.985, 0.985)
	_panel.pivot_offset = size * 0.5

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
	if _panel == null or _closing:
		return
	_kill_tween()
	var panel := _panel
	_panel = null
	_closing = true
	_closing_panel = panel
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(_dim, "color:a", 0.0, 0.18) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.tween_property(panel, "modulate:a", 0.0, 0.16) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.tween_property(panel, "scale", Vector2(0.985, 0.985), 0.20) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.chain().tween_callback(_on_close_finished.bind(panel))


func _kill_tween() -> void:
	if is_instance_valid(_tween) and _tween.is_valid():
		_tween.kill()
	_tween = null


func _discard_closing_panel() -> void:
	_kill_tween()
	_closing = false
	if is_instance_valid(_closing_panel):
		_panel_host.remove_child(_closing_panel)
		_closing_panel.queue_free()
	_closing_panel = null
	visible = false
	_dim.color.a = 0.0


func _on_close_finished(panel: Control) -> void:
	if not _closing or _closing_panel != panel:
		return
	_closing = false
	_closing_panel = null
	if is_instance_valid(panel):
		panel.queue_free()
	visible = false
	_dim.color.a = 0.0
	panel_closed.emit()


func _on_dim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		# 房间中（会话未结束）点遮罩不关闭面板，避免误触 _before_close() 无声解散 / 离开房间。
		if _has_active_session():
			return
		close_current()


func _session_net() -> Node:
	if _net != null and is_instance_valid(_net):
		return _net
	return get_node_or_null("/root/NetSession")


func _has_active_session() -> bool:
	var net := _session_net()
	return net != null and int(net.mode) != NET_MODE_NONE
