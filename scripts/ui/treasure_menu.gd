extends Control

## 宝器栏（纯视图）：右键已装备宝器的本方棋子时，在棋子左侧弹出。
## 只负责显示、定位与入场/退场；内容与数据由 main 组装，开关由 main_skill_menu 管理。
## 左侧放不下时由 treasure_menu_layout 放到技能栏上面或下面。

const LAYOUT := preload("res://scripts/ui/treasure_menu_layout.gd")
const PANEL := preload("res://scripts/ui/treasure_menu_panel.gd")
const UiLayers := preload("res://scripts/ui/ui_layers.gd")

var _font: Font
var _ui := 1.0
var _screen := Vector2(1600.0, 1000.0)
var _anchor := Rect2()
var _skill_rect := Rect2()
var _has_skill := false
var _panel_side := "left"
var _treasure: Dictionary = {}
var _shown := false
var _panel: Panel


func setup(font: Font) -> void:
	_font = font
	_build()


func _build() -> void:
	if _panel != null:
		return
	name = "TreasureMenu"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = UiLayers.SKILL_MENU
	visible = false
	_panel = PANEL.new()
	_panel.name = "TreasurePanel"
	add_child(_panel)
	_panel.setup(_font)


## 打开/刷新宝器栏。treasure: {id, name, desc, status, suspended}。
func show_for(
	treasure: Dictionary,
	anchor: Rect2,
	skill_rect: Rect2,
	has_skill: bool,
	screen_size: Vector2,
	ui: float
) -> void:
	if _panel == null or treasure.is_empty():
		return
	var was_showing := _shown
	_store_context(treasure, anchor, skill_rect, has_skill, screen_size, ui)
	_shown = true
	visible = true
	_panel.visible = true
	position = Vector2.ZERO
	size = _screen
	_apply_layout()
	_panel.set_content(_treasure)
	_panel.kill_tweens()
	if not was_showing:
		_panel.play_enter(_panel_side, _ui)


## 移动/窗口缩放/技能栏变化后重新定位并刷新内容。
func reposition(
	treasure: Dictionary,
	anchor: Rect2,
	skill_rect: Rect2,
	has_skill: bool,
	screen_size: Vector2,
	ui: float
) -> void:
	_store_context(treasure, anchor, skill_rect, has_skill, screen_size, ui)
	if not _shown:
		return
	position = Vector2.ZERO
	size = _screen
	_apply_layout()
	_panel.set_content(_treasure)


func _store_context(
	treasure: Dictionary,
	anchor: Rect2,
	skill_rect: Rect2,
	has_skill: bool,
	screen_size: Vector2,
	ui: float
) -> void:
	_treasure = treasure.duplicate(true)
	_anchor = anchor
	_skill_rect = skill_rect
	_has_skill = has_skill
	_screen = screen_size
	_ui = clampf(ui, 0.72, 2.6)


func _apply_layout() -> void:
	var metrics: Dictionary = LAYOUT.metrics(
		_anchor, _screen, _ui, _skill_rect, _has_skill
	)
	_panel_side = str(metrics["side"])
	_panel.apply_layout(metrics)


func hide_menu(animate := true) -> void:
	if not _shown:
		return
	_shown = false
	_panel.kill_tweens()
	if not animate:
		_visible_off()
		return
	_panel.play_exit(_ui, _visible_off)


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


func side() -> String:
	return _panel_side


func treasure_name_text() -> String:
	return _panel.name_text() if is_instance_valid(_panel) else ""


func desc_text() -> String:
	return _panel.desc_text() if is_instance_valid(_panel) else ""


func status_text() -> String:
	return _panel.status_text() if is_instance_valid(_panel) else ""


func _visible_off() -> void:
	if is_instance_valid(_panel):
		_panel.visible = false
	visible = false
