extends Control

## 对局右侧商店面板（UI 框架）。
##
## 只做视图：顶部「升级 / 星级 / 刷新 / 锁定」与 5 个货位。
## 升级由主场景接 ShopRules（本地执行/联机房主执行）；刷新/购买/锁定仍只发信号。
## 锁定当前只切换视图状态。商店货位是私有信息（N3），联机时每方只应看到自己的货位。

signal upgrade_requested
signal refresh_requested
signal lock_toggled(locked: bool)
signal slot_pressed(index: int)
signal slot_drag_started(index: int)
## 指针进入/离开货位：介绍框等被动提示层用。
signal slot_hovered(index: int)
signal slot_unhovered(index: int)

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")
const SLOT_SCRIPT := preload("res://scripts/shop/shop_slot_view.gd")
const HEADER_SCRIPT := preload("res://scripts/shop/shop_header_view.gd")
const ShopStyle := preload("res://scripts/shop/shop_style.gd")
const ShopLayout := preload("res://scripts/shop/shop_layout.gd")
const UiLayers := preload("res://scripts/ui/ui_layers.gd")
const SHOP_BUILD := preload("res://scripts/shop/shop_view_build.gd")
const SHOP_LAYOUT := preload("res://scripts/shop/shop_view_layout.gd")

var _font: SystemFont
var _built := false
var _ui := 1.0

var _panel: Panel
var _paper: ColorRect
var _inner: Panel
var _header: Control

var _upgrade_button: Button
var _upgrade_cost: Label
var _level_caption: Label
var _level_value: Label
var _level_pips: Array[Panel] = []
var _refresh_button: Button
var _refresh_cost: Label
var _lock_button: Button
var _slots: Array = []

var _level := 1
var _max_stars := ShopLayout.MAX_STARS
var _refresh_cost_value := 0
var _upgrade_cost_value := 0
var _upgrade_maxed := false
var _upgrade_locked := false
var _upgrade_lock_generation := 0
var _refresh_locked := false
var _refresh_lock_generation := 0
var _locked := false
var _lock_enabled := true
var _interactive := true
var _entrance_tween: Tween
var _layout = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = UiLayers.SHOP
	_font = LobbyTheme.make_font()
	_build()
	_layout = SHOP_LAYOUT.new()
	_layout.setup(self)
	layout_for(size)
	play_entrance()


func _build() -> void:
	SHOP_BUILD.build(self)


func layout_for(screen_size: Vector2, left_x := -1.0, button_left := -1.0) -> void:
	_layout.layout_for(screen_size, left_x, button_left)


func panel_rect() -> Rect2:
	return Rect2(_panel.position, _panel.size)


## 某货位在屏幕上的矩形（介绍框定位用）。
func slot_global_rect(index: int) -> Rect2:
	if index < 0 or index >= _slots.size():
		return Rect2()
	var slot: Control = _slots[index]
	return slot.get_global_rect()


# ---------------------------------------------------------------------------
# View state
# ---------------------------------------------------------------------------

func set_level(level: int) -> void:
	_level = ShopLayout.star_count(level, _max_stars)
	_update_level_visual()


## 用主场景准备好的显示数据刷新 5 个货位。
## entry: {empty: bool, name, subtitle, cost, disc}；空数组表示尚未开刷。
func set_slots(entries: Array) -> void:
	for i in _slots.size():
		var slot: Control = _slots[i]
		if i >= entries.size():
			slot.set_empty()
			continue
		var entry = entries[i]
		if typeof(entry) != TYPE_DICTIONARY or bool(entry.get("empty", false)):
			slot.set_sold_out()
			continue
		slot.set_piece_full(
			str(entry.get("name", "")),
			str(entry.get("subtitle", "")),
			str(entry.get("cost", "")),
			str(entry.get("disc", "货")),
			entry.get("piece", {}),
			entry.get("color", Color("#3f493f"))
		)


func set_refresh_cost(cost: int) -> void:
	_refresh_cost_value = maxi(0, cost)
	_refresh_cost.text = ShopStyle.cost_text(_refresh_cost_value)


func set_upgrade_cost(cost: int, maxed := false) -> void:
	_upgrade_cost_value = maxi(0, cost)
	_upgrade_maxed = maxed
	_update_upgrade_visual()


## 升级成功后短暂失效，防止连点重复升级；由主场景在请求被接受后调用。
func lock_upgrade(seconds := 1.0) -> void:
	_upgrade_lock_generation += 1
	var generation := _upgrade_lock_generation
	_upgrade_locked = true
	_update_upgrade_visual()
	await get_tree().create_timer(maxf(0.0, seconds)).timeout
	if generation != _upgrade_lock_generation:
		return
	_upgrade_locked = false
	if is_inside_tree():
		_update_upgrade_visual()


## 刷新成功后短暂失效 0.5 秒，防止误触连点；由主场景在请求被接受后调用。
func lock_refresh(seconds := 0.5) -> void:
	_refresh_lock_generation += 1
	var generation := _refresh_lock_generation
	_refresh_locked = true
	_update_refresh_visual()
	await get_tree().create_timer(maxf(0.0, seconds)).timeout
	if generation != _refresh_lock_generation:
		return
	_refresh_locked = false
	if is_inside_tree():
		_update_refresh_visual()


func set_lock_enabled(enabled: bool) -> void:
	_lock_enabled = enabled
	_lock_button.disabled = not enabled or not _interactive
	if not enabled:
		_lock_button.text = "不 可 锁 定"
	else:
		_update_lock_visual()


func set_locked(locked: bool) -> void:
	_locked = locked
	_update_lock_visual()


func set_interactive(value: bool) -> void:
	_interactive = value
	_lock_button.disabled = not value or not _lock_enabled
	for slot in _slots:
		slot.set_interactive(value)
	_update_upgrade_visual()
	_update_refresh_visual()


## 宝箱强制选择期间：货位保留 hover 金光与锁定提示，但不可拖拽/购买。
func set_slots_hover_only(value: bool) -> void:
	for slot in _slots:
		slot.set_hover_only(value)


func play_entrance() -> void:
	if not _built:
		return
	_panel.modulate.a = 0.0
	_panel.scale = Vector2(0.985, 0.985)
	if is_instance_valid(_entrance_tween) and _entrance_tween.is_valid():
		_entrance_tween.kill()
	_entrance_tween = create_tween().set_parallel(true)
	_entrance_tween.tween_property(_panel, "modulate:a", 1.0, 0.42) \
		.set_delay(0.34).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_entrance_tween.tween_property(_panel, "scale", Vector2.ONE, 0.55) \
		.set_delay(0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func finish_entrance() -> void:
	if is_instance_valid(_entrance_tween) and _entrance_tween.is_valid():
		_entrance_tween.kill()
	if is_instance_valid(_panel):
		_panel.modulate.a = 1.0
		_panel.scale = Vector2.ONE


func _on_upgrade_pressed() -> void:
	if not _interactive or _upgrade_locked or _upgrade_maxed:
		return
	upgrade_requested.emit()


func _on_refresh_pressed() -> void:
	if not _interactive or _refresh_locked:
		return
	refresh_requested.emit()


func _on_lock_pressed() -> void:
	if not _lock_enabled or not _interactive:
		return
	_locked = not _locked
	_update_lock_visual()
	lock_toggled.emit(_locked)


func _update_level_visual() -> void:
	if not is_instance_valid(_level_caption):
		return
	_level_caption.text = "星 级"
	_level_value.text = ShopLayout.level_char_for(_level) + " 星"
	for i in _level_pips.size():
		var pip: Panel = _level_pips[i]
		pip.add_theme_stylebox_override("panel", ShopStyle.make_pip_style(i < _level))


func _update_upgrade_visual() -> void:
	if not is_instance_valid(_upgrade_button):
		return
	if _upgrade_maxed:
		_upgrade_button.text = "已 满 级"
		_upgrade_cost.text = "满 级"
		_upgrade_button.disabled = true
		_upgrade_button.tooltip_text = "商店星级已满"
		return
	_upgrade_button.text = "升 级 商 店"
	_upgrade_cost.text = ShopStyle.cost_text(_upgrade_cost_value)
	_upgrade_button.disabled = not _interactive or _upgrade_locked
	_upgrade_button.tooltip_text = "升级商店星级（当前 %d 金）· 星级越高，能刷出的稀有度越高" % _upgrade_cost_value


func _update_refresh_visual() -> void:
	if not is_instance_valid(_refresh_button):
		return
	_refresh_button.disabled = not _interactive or _refresh_locked


func _update_lock_visual() -> void:
	if not is_instance_valid(_lock_button):
		return
	_lock_button.text = "已 锁 定" if _locked else "锁 定"
	var color := LobbyTheme.SEAL_RED if _locked else LobbyTheme.INK
	_lock_button.add_theme_color_override("font_color", color)
	_lock_button.add_theme_color_override(
		"font_hover_color",
		LobbyTheme.SEAL_RED if _locked else LobbyTheme.GOLD.darkened(0.15)
	)
	_lock_button.add_theme_color_override("font_pressed_color", color)
