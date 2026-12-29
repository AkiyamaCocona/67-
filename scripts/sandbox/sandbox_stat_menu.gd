extends Control

## 沙盒调整面板（纯视图）：右键单机沙盒棋盘棋子 / 英雄弹出，点击增减 / 输入 / 重置立即生效。
## 只显示数值与发出请求；合法性、clamp 与执行由 main_sandbox_adjust
## → LocalTurnFlow → 核心 SandboxStatRules 负责。层级复用 UiLayers.SKILL_MENU。

signal adjust_requested(stat: String, delta: int)
signal value_chosen(stat: String, target: int)
signal reset_requested

const LAYOUT := preload("res://scripts/sandbox/sandbox_stat_menu_layout.gd")
const PANEL := preload("res://scripts/sandbox/sandbox_stat_menu_panel.gd")
const UiLayers := preload("res://scripts/ui/ui_layers.gd")

const TITLE_PREFIX := "沙 盒 调 整"

var _panel: Panel
var _shown := false
var _anchor := Rect2()
var _column_rect := Rect2()
var _has_column := false
var _screen := Vector2(1600.0, 1000.0)
var _ui := 1.0
var _title := ""
var _atk := 0
var _hp := 0
var _max_hp := 0
var _panel_side := "right"
var _panel_home := Vector2.ZERO
var _panel_tween: Tween


func setup(font: Font) -> void:
	_build(font)


func _build(font: Font) -> void:
	if _panel != null:
		return
	name = "SandboxStatMenu"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = UiLayers.SKILL_MENU
	visible = false
	_panel = PANEL.new()
	_panel.name = "SandboxStatPanel"
	add_child(_panel)
	_panel.setup(font)
	_panel.step_pressed.connect(_on_step_pressed)
	_panel.value_submitted.connect(_on_value_submitted)
	_panel.reset_pressed.connect(_on_reset_pressed)


## 打开 / 刷新沙盒调整面板。column_rect / has_column 为同开的技能栏或宝器栏矩形。
func show_for(
	anchor: Rect2,
	column_rect: Rect2,
	has_column: bool,
	title: String,
	atk: int,
	hp: int,
	max_hp: int,
	screen_size: Vector2,
	ui: float
) -> void:
	if _panel == null:
		return
	var was_showing := _shown
	_anchor = anchor
	_column_rect = column_rect
	_has_column = has_column
	_screen = screen_size
	_ui = clampf(ui, 0.72, 2.6)
	_title = title
	_atk = atk
	_hp = hp
	_max_hp = max_hp
	_shown = true
	visible = true
	_panel.visible = true
	position = Vector2.ZERO
	size = _screen
	_apply_layout()
	_panel.set_content(_title_text(), _atk, _hp, _max_hp)
	_kill_tweens()
	if not was_showing:
		_play_enter()


## 移动 / 窗口缩放 / 同开面板变化后重新定位；不重播入场动画、不重置编辑中的控件。
func reposition(
	anchor: Rect2,
	column_rect: Rect2,
	has_column: bool,
	screen_size: Vector2,
	ui: float
) -> void:
	_anchor = anchor
	_column_rect = column_rect
	_has_column = has_column
	_screen = screen_size
	_ui = clampf(ui, 0.72, 2.6)
	if not _shown:
		return
	_kill_tweens()
	_panel.scale = Vector2.ONE
	_panel.modulate.a = 1.0
	position = Vector2.ZERO
	size = _screen
	_apply_layout()


## 每次状态同步后刷新当前值；正在内联编辑时不冲掉输入框内容。
func sync_values(atk: int, hp: int, max_hp: int) -> void:
	_atk = atk
	_hp = hp
	_max_hp = max_hp
	if is_instance_valid(_panel):
		_panel.sync_values(atk, hp, max_hp)


func hide_menu(animate := true) -> void:
	if not _shown:
		return
	_shown = false
	if is_instance_valid(_panel):
		_panel.cancel_edit()
	_kill_tweens()
	if not animate:
		_visible_off()
		return
	_play_exit()


func is_showing() -> bool:
	return _shown


func contains_global_point(point: Vector2) -> bool:
	if not _shown or not is_instance_valid(_panel):
		return false
	return _panel.get_global_rect().has_point(point)


func panel_global_rect() -> Rect2:
	if not is_instance_valid(_panel):
		return Rect2()
	return _panel.get_global_rect()


func panel_side() -> String:
	return _panel_side


func _apply_layout() -> void:
	var metrics: Dictionary = LAYOUT.metrics(
		_anchor, _screen, _ui, _column_rect, _has_column
	)
	_panel_side = str(metrics["side"])
	_panel_home = (metrics["panel"] as Rect2).position
	_panel.apply_layout(metrics)


func _play_enter() -> void:
	var dir := -1.0 if _panel_side in ["left", "above"] else 1.0
	_panel.modulate.a = 0.0
	_panel.scale = Vector2(0.92, 0.95)
	var offset := Vector2(dir * -10.0 * _ui, 0.0) \
		if _panel_side in ["left", "right"] else Vector2(0.0, dir * -8.0 * _ui)
	_panel.position = _panel_home + offset
	_panel_tween = create_tween().set_parallel(true)
	_panel_tween.tween_property(_panel, "modulate:a", 1.0, 0.18) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_panel_tween.tween_property(_panel, "scale", Vector2.ONE, 0.26) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_panel_tween.tween_property(_panel, "position", _panel_home, 0.24) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _play_exit() -> void:
	_panel_tween = create_tween().set_parallel(true)
	_panel_tween.tween_property(_panel, "modulate:a", 0.0, 0.13) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_panel_tween.tween_property(_panel, "scale", Vector2(0.94, 0.96), 0.14) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_panel_tween.tween_property(_panel, "position", _panel_home + Vector2(-8.0 * _ui, 0.0), 0.14) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_panel_tween.finished.connect(_visible_off)


func _kill_tweens() -> void:
	if is_instance_valid(_panel_tween) and _panel_tween.is_valid():
		_panel_tween.kill()


func _title_text() -> String:
	if _title == "":
		return TITLE_PREFIX
	return "%s · %s" % [TITLE_PREFIX, _title]


func _visible_off() -> void:
	if _shown:
		return
	if is_instance_valid(_panel):
		_panel.visible = false
	visible = false


func _on_step_pressed(stat: String, delta: int) -> void:
	adjust_requested.emit(stat, delta)


func _on_value_submitted(stat: String, target: int) -> void:
	value_chosen.emit(stat, target)


func _on_reset_pressed() -> void:
	reset_requested.emit()


# ---------------------------------------------------------------------------
# Accessors / test helpers
# ---------------------------------------------------------------------------

func press_step(stat: String, delta: int) -> void:
	_panel._on_step_pressed(stat, delta)


func press_reset() -> void:
	_panel._on_reset_pressed()


func begin_edit(stat: String) -> void:
	_panel.begin_edit(stat)


func commit_edit() -> bool:
	return _panel.commit_edit()


func cancel_edit() -> void:
	_panel.cancel_edit()


func is_editing() -> bool:
	return _panel.is_editing()


func editing_stat() -> String:
	return _panel.editing_stat()


func line_edit() -> LineEdit:
	return _panel.line_edit()


func value_button(stat: String) -> Button:
	return _panel.value_button(stat)


func step_button(stat: String, delta: int) -> Button:
	return _panel.step_button(stat, delta)


func reset_button() -> Button:
	return _panel.reset_button()


func value_text(stat: String) -> String:
	return _panel.value_text(stat)


func title_text() -> String:
	return _panel.title_text()
