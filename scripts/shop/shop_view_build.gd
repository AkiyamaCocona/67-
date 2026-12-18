extends RefCounted

## 商店面板的节点搭建：宣纸底、金框、页眉、升级/刷新/锁定按钮与 5 个货位。
## 由 shop_view.gd 的 _build() 调用；只建显示节点并接线信号，不处理规则。

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")
const SLOT_SCRIPT := preload("res://scripts/shop/shop_slot_view.gd")
const HEADER_SCRIPT := preload("res://scripts/shop/shop_header_view.gd")
const ShopStyle := preload("res://scripts/shop/shop_style.gd")
const ShopLayout := preload("res://scripts/shop/shop_layout.gd")
const LOCK_BUTTON_SCRIPT := preload("res://scripts/shop/shop_lock_button.gd")


## view 是 shop_view.gd 实例；面板与控件都挂在它身上。
static func build(view) -> void:
	if view._built:
		return
	view._built = true

	view._panel = Panel.new()
	view._panel.name = "ShopPanel"
	view._panel.mouse_filter = Control.MOUSE_FILTER_STOP
	view._panel.add_theme_stylebox_override("panel", ShopStyle.make_panel_style())
	view.add_child(view._panel)

	view._paper = LobbyTheme.make_paper_rect()
	view._paper.name = "ShopPaper"
	var paper_material := view._paper.material as ShaderMaterial
	if paper_material != null:
		paper_material.set_shader_parameter("paper_color", ShopStyle.PANEL_BG)
		paper_material.set_shader_parameter("paper_shadow", ShopStyle.PANEL_SHADOW)
		paper_material.set_shader_parameter("wash_strength", 0.55)
	view._panel.add_child(view._paper)

	view._inner = Panel.new()
	view._inner.name = "GoldFrame"
	view._inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view._inner.add_theme_stylebox_override("panel", ShopStyle.make_inner_style())
	view._panel.add_child(view._inner)

	# 商店区域统一仿宋 + 轻加粗：页眉、控件、标签都用同一件 FontVariation，
	# 货位宽卡在 ShopSlot 内部按同一加粗量自建 FontVariation。
	var bold_font: Font = LobbyTheme.make_emboldened_font(view._font)

	view._header = HEADER_SCRIPT.new()
	view._header.name = "Header"
	view._header.setup(bold_font)
	view._panel.add_child(view._header)

	_build_controls(view, bold_font)
	_build_slots(view)


static func _build_controls(view, font: Font) -> void:
	view._upgrade_button = _make_shop_button(view, font, "升 级 商 店")
	view._upgrade_button.name = "UpgradeButton"
	view._upgrade_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	view._upgrade_button.tooltip_text = "消耗金币提升商店星级"
	view._upgrade_button.pressed.connect(view._on_upgrade_pressed)
	view._panel.add_child(view._upgrade_button)

	view._upgrade_cost = LobbyTheme.make_label(font, "", 9, LobbyTheme.GOLD.darkened(0.20))
	view._upgrade_cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	view._upgrade_cost.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	view._upgrade_button.add_child(view._upgrade_cost)

	view._level_caption = LobbyTheme.make_label(font, "", 10, ShopStyle.ink(0.52))
	view._level_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	view._level_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	view._panel.add_child(view._level_caption)

	view._level_value = LobbyTheme.make_label(font, "", 10, ShopStyle.gold(0.86))
	view._level_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	view._level_value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	view._panel.add_child(view._level_value)

	for i in view._max_stars:
		var pip := Panel.new()
		pip.name = "Star%d" % i
		pip.rotation = PI * 0.25
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pip.add_theme_stylebox_override("panel", ShopStyle.make_pip_style(false))
		view._panel.add_child(pip)
		view._level_pips.append(pip)

	view._refresh_button = _make_shop_button(view, font, "刷 新")
	view._refresh_button.name = "RefreshButton"
	view._refresh_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	view._refresh_button.tooltip_text = "刷新商店货位"
	view._refresh_button.pressed.connect(view._on_refresh_pressed)
	view._panel.add_child(view._refresh_button)

	view._refresh_cost = LobbyTheme.make_label(font, "", 9, LobbyTheme.GOLD.darkened(0.20))
	view._refresh_cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	view._refresh_cost.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	view._refresh_button.add_child(view._refresh_cost)

	view._lock_button = _make_lock_button(view, font, "锁 定")
	view._lock_button.name = "LockButton"
	view._lock_button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	view._lock_button.tooltip_text = "锁定商店，防止被下回合开始自动刷新；手动刷新会清锁"
	view._lock_button.pressed.connect(view._on_lock_pressed)
	view._panel.add_child(view._lock_button)

	view._update_level_visual()
	view._update_lock_visual()
	view._update_upgrade_visual()
	view._update_refresh_visual()


## 按货位索引应用镜像规则（仅第 2/4 格 = 索引 1/3）；测试可直接调用校验接线。
static func apply_slot_mirror(slot, index: int) -> void:
	slot.set_banner_mirror(ShopLayout.is_mirrored_slot(index))


static func _build_slots(view) -> void:
	for i in ShopLayout.SLOT_COUNT:
		var slot := SLOT_SCRIPT.new()
		slot.name = "Slot%d" % i
		slot.setup(i, view._font)
		apply_slot_mirror(slot, i)
		slot.pressed.connect(func(index: int) -> void: view.slot_pressed.emit(index))
		slot.drag_started.connect(func(index: int) -> void: view.slot_drag_started.emit(index))
		slot.hovered.connect(func(index: int) -> void: view.slot_hovered.emit(index))
		slot.unhovered.connect(func(index: int) -> void: view.slot_unhovered.emit(index))
		view._panel.add_child(slot)
		view._slots.append(slot)


static func _make_shop_button(view, font: Font, text_value: String) -> Button:
	var button := LobbyTheme.make_flat_button(font)
	button.text = text_value
	button.focus_mode = Control.FOCUS_NONE
	button.clip_text = true
	LobbyTheme.apply_action_style(button)
	return button


## 锁定按钮：文案右侧追加金色小锁图标（自绘控件，文字 + 图标整体居中）。
static func _make_lock_button(view, font: Font, text_value: String) -> Button:
	var button := LOCK_BUTTON_SCRIPT.new()
	button.flat = true
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", font)
	button.text = text_value
	button.focus_mode = Control.FOCUS_NONE
	button.clip_text = true
	LobbyTheme.apply_action_style(button)
	button.hide_builtin_text()
	return button
