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
var _footer: Label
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


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 1500
	_font = LobbyTheme.make_font()
	_build()
	layout_for(size)
	play_entrance()


func _build() -> void:
	if _built:
		return
	_built = true

	_panel = Panel.new()
	_panel.name = "ShopPanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_theme_stylebox_override("panel", ShopStyle.make_panel_style())
	add_child(_panel)

	_paper = LobbyTheme.make_paper_rect()
	_paper.name = "ShopPaper"
	var paper_material := _paper.material as ShaderMaterial
	if paper_material != null:
		paper_material.set_shader_parameter("paper_color", Color("#efe5cc"))
		paper_material.set_shader_parameter("paper_shadow", Color("#dbcca9"))
		paper_material.set_shader_parameter("wash_strength", 0.55)
	_panel.add_child(_paper)

	_inner = Panel.new()
	_inner.name = "GoldFrame"
	_inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_inner.add_theme_stylebox_override("panel", ShopStyle.make_inner_style())
	_panel.add_child(_inner)

	_header = HEADER_SCRIPT.new()
	_header.name = "Header"
	_header.setup(_font)
	_panel.add_child(_header)

	_build_controls()
	_build_slots()


func _build_controls() -> void:
	_upgrade_button = _make_shop_button("升 级 商 店")
	_upgrade_button.name = "UpgradeButton"
	_upgrade_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_upgrade_button.tooltip_text = "消耗金币提升商店星级"
	_upgrade_button.pressed.connect(_on_upgrade_pressed)
	_panel.add_child(_upgrade_button)

	_upgrade_cost = LobbyTheme.make_label(_font, "", 9, LobbyTheme.GOLD.darkened(0.20))
	_upgrade_cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_upgrade_cost.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_upgrade_button.add_child(_upgrade_cost)

	_level_caption = LobbyTheme.make_label(_font, "", 10, ShopStyle.ink(0.52))
	_level_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_level_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_panel.add_child(_level_caption)

	_level_value = LobbyTheme.make_label(_font, "", 10, ShopStyle.gold(0.86))
	_level_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_level_value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_panel.add_child(_level_value)

	for i in _max_stars:
		var pip := Panel.new()
		pip.name = "Star%d" % i
		pip.rotation = PI * 0.25
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pip.add_theme_stylebox_override("panel", ShopStyle.make_pip_style(false))
		_panel.add_child(pip)
		_level_pips.append(pip)

	_refresh_button = _make_shop_button("刷 新")
	_refresh_button.name = "RefreshButton"
	_refresh_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_refresh_button.tooltip_text = "刷新商店货位"
	_refresh_button.pressed.connect(_on_refresh_pressed)
	_panel.add_child(_refresh_button)

	_refresh_cost = LobbyTheme.make_label(_font, "", 9, LobbyTheme.GOLD.darkened(0.20))
	_refresh_cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_refresh_cost.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_refresh_button.add_child(_refresh_cost)

	_lock_button = _make_shop_button("锁 定")
	_lock_button.name = "LockButton"
	_lock_button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lock_button.tooltip_text = "锁定商店，防止被下回合开始自动刷新；手动刷新会清锁"
	_lock_button.pressed.connect(_on_lock_pressed)
	_panel.add_child(_lock_button)

	_footer = LobbyTheme.make_label(_font, "按 住 拖 到 友 方 区 域", 9, ShopStyle.ink(0.34))
	_footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_footer.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_panel.add_child(_footer)

	_update_level_visual()
	_update_lock_visual()
	_update_upgrade_visual()
	_update_refresh_visual()


func _build_slots() -> void:
	for i in ShopLayout.SLOT_COUNT:
		var slot := SLOT_SCRIPT.new()
		slot.name = "Slot%d" % i
		slot.setup(i, _font)
		slot.pressed.connect(func(index: int) -> void: slot_pressed.emit(index))
		slot.drag_started.connect(func(index: int) -> void: slot_drag_started.emit(index))
		slot.hovered.connect(func(index: int) -> void: slot_hovered.emit(index))
		slot.unhovered.connect(func(index: int) -> void: slot_unhovered.emit(index))
		_panel.add_child(slot)
		_slots.append(slot)


func _make_shop_button(text_value: String) -> Button:
	var button := LobbyTheme.make_flat_button(_font)
	button.text = text_value
	button.focus_mode = Control.FOCUS_NONE
	button.clip_text = true
	LobbyTheme.apply_action_style(button)
	return button


func layout_for(screen_size: Vector2, left_x := -1.0) -> void:
	if not _built:
		return
	var metrics := ShopLayout.metrics_for(screen_size, left_x)
	_ui = float(metrics["ui"])
	var panel_rect: Rect2 = metrics["panel"]
	_panel.position = panel_rect.position
	_panel.size = panel_rect.size
	_panel.pivot_offset = _panel.size * 0.5
	_layout_frame()
	_header.layout_for(_panel.size.x, _ui)
	_layout_controls()
	_layout_slots()


func panel_rect() -> Rect2:
	return Rect2(_panel.position, _panel.size)


## 某货位在屏幕上的矩形（介绍框定位用）。
func slot_global_rect(index: int) -> Rect2:
	if index < 0 or index >= _slots.size():
		return Rect2()
	var slot: Control = _slots[index]
	return slot.get_global_rect()


func _layout_frame() -> void:
	var inset := maxf(1.0, 1.0 * _ui)
	_paper.position = Vector2(inset, inset)
	_paper.size = _panel.size - Vector2(inset * 2.0, inset * 2.0)

	var inner_inset := 9.0 * _ui
	_inner.position = Vector2(inner_inset, inner_inset)
	_inner.size = _panel.size - Vector2(inner_inset * 2.0, inner_inset * 2.0)


func _layout_controls() -> void:
	var w := _panel.size.x
	var margin := 16.0 * _ui
	var avail := w - margin * 2.0
	var gap := 8.0 * _ui
	var row_h := 30.0 * _ui
	var row_y := 80.0 * _ui

	# 星级显示与升级按钮同一行：左侧「星级 + 菱形 + 一星」，右侧升级按钮。
	var caption_w := maxf(34.0 * _ui, 28.0)
	_level_caption.position = Vector2(margin, row_y)
	_level_caption.size = Vector2(caption_w, row_h)
	_level_caption.add_theme_font_size_override("font_size", maxi(10, int(round(10.0 * _ui))))

	var pip_size := 8.0 * _ui
	var pip_gap := 6.0 * _ui
	var pips_w := pip_size * _max_stars + pip_gap * (_max_stars - 1)
	var pip_x := margin + caption_w + 6.0 * _ui
	var pip_y := row_y + (row_h - pip_size) * 0.5
	for i in _level_pips.size():
		var pip: Panel = _level_pips[i]
		pip.position = Vector2(pip_x + i * (pip_size + pip_gap), pip_y)
		pip.size = Vector2(pip_size, pip_size)

	var value_x := pip_x + pips_w + 6.0 * _ui
	var value_w := maxf(34.0 * _ui, 30.0)
	_level_value.position = Vector2(value_x, row_y)
	_level_value.size = Vector2(value_w, row_h)
	_level_value.add_theme_font_size_override("font_size", maxi(10, int(round(10.0 * _ui))))

	var upgrade_x := value_x + value_w + gap
	_upgrade_button.position = Vector2(upgrade_x, row_y)
	_upgrade_button.size = Vector2(w - margin - upgrade_x, row_h)
	_upgrade_button.add_theme_font_size_override("font_size", maxi(11, int(round(13.0 * _ui))))
	_layout_button_cost(_upgrade_cost, _upgrade_button, row_h)

	var row2_y := row_y + row_h + gap
	var row2_h := 30.0 * _ui
	var refresh_w := avail * 0.55
	_refresh_button.position = Vector2(margin, row2_y)
	_refresh_button.size = Vector2(refresh_w, row2_h)
	_refresh_button.add_theme_font_size_override("font_size", maxi(11, int(round(13.0 * _ui))))
	_layout_button_cost(_refresh_cost, _refresh_button, row2_h)

	_lock_button.position = Vector2(margin + refresh_w + gap, row2_y)
	_lock_button.size = Vector2(avail - refresh_w - gap, row2_h)
	_lock_button.add_theme_font_size_override("font_size", maxi(11, int(round(13.0 * _ui))))


func _layout_button_cost(label: Label, button: Button, row_h: float) -> void:
	label.position = Vector2(button.size.x - 44.0 * _ui, 0.0)
	label.size = Vector2(34.0 * _ui, row_h)
	label.add_theme_font_size_override("font_size", maxi(10, int(round(10.0 * _ui))))


func _layout_slots() -> void:
	var w := _panel.size.x
	var h := _panel.size.y
	var margin := 16.0 * _ui
	var footer_h := 16.0 * _ui
	var footer_y := h - margin - footer_h
	var divider_y := 156.0 * _ui
	var slots_y := divider_y + 9.0 * _ui

	var avail_w := w - margin * 2.0
	var avail_h := maxf(1.0, footer_y - slots_y - 6.0 * _ui)
	var row_gap := 5.0 * _ui
	var row_h := maxf(1.0, (avail_h - row_gap * (ShopLayout.SLOT_COUNT - 1)) / float(ShopLayout.SLOT_COUNT))

	for i in _slots.size():
		var slot: Control = _slots[i]
		slot.position = Vector2(margin, slots_y + i * (row_h + row_gap))
		slot.layout_for(Vector2(avail_w, row_h), _ui)

	_footer.position = Vector2(0.0, footer_y)
	_footer.size = Vector2(w, footer_h)
	_footer.add_theme_font_size_override("font_size", maxi(9, int(round(10.0 * _ui))))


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
