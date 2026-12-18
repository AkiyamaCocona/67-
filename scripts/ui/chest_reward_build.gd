extends RefCounted

## 宝箱浮层的节点搭建：遮罩、挡板、面板、候选卡、打开/关闭与常驻按钮。
## 由 chest_reward_view.gd 的 _build() 调用；只建显示节点并接线信号。

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")
const ShopStyle := preload("res://scripts/shop/shop_style.gd")
const SHOP_SLOT := preload("res://scripts/shop/shop_slot_view.gd")
const REOPEN_HALO := preload("res://scripts/ui/chest_reopen_halo.gd")
const UiLayers := preload("res://scripts/ui/ui_layers.gd")

const MAX_CARDS := 3


## view 是 chest_reward_view.gd 实例；所有节点都挂在它身上。
static func build(view) -> void:
	if view._panel != null:
		return
	view.mouse_filter = Control.MOUSE_FILTER_STOP
	# 高于出售铲子，低于设置层；提示 toast 再高一层。
	view.z_index = UiLayers.CHEST_OVERLAY
	view.visible = false

	view._dim = ColorRect.new()
	view._dim.name = "ChestDim"
	view._dim.color = Color(0.02, 0.025, 0.02, 0.58)
	view._dim.mouse_filter = Control.MOUSE_FILTER_STOP
	view._dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.add_child(view._dim)

	# 关闭候选后：透明挡板拦截所有操作，只留「打开」按钮。
	view._blocker = Control.new()
	view._blocker.name = "ChestBlocker"
	# 只作为状态标记；hover 必须放行，点击由 main._input 统一拦截。
	view._blocker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view._blocker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view._blocker.visible = false
	view.add_child(view._blocker)

	view._panel = Panel.new()
	view._panel.name = "ChestPanel"
	view._panel.mouse_filter = Control.MOUSE_FILTER_STOP
	view._panel.add_theme_stylebox_override("panel", LobbyTheme.make_paper_style())
	view.add_child(view._panel)

	view._paper = LobbyTheme.make_paper_rect()
	view._paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view._panel.add_child(view._paper)

	view._title = LobbyTheme.make_label(view._font, "宝 箱", 30, LobbyTheme.INK)
	view._title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	view._panel.add_child(view._title)

	view._subtitle = LobbyTheme.make_label(view._font, "", 14, ShopStyle.ink(0.66))
	view._subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	view._panel.add_child(view._subtitle)

	view._hint = LobbyTheme.make_label(view._font, "", 12, ShopStyle.ink(0.48))
	view._hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	view._panel.add_child(view._hint)

	view._cards_root = Control.new()
	view._cards_root.name = "ChestCards"
	view._cards_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view._panel.add_child(view._cards_root)

	# 候选卡复用商店货位宽卡：字体跟随商店区域用仿宋 + 轻加粗，
	# 浮层标题/按钮仍沿用传入的 view._font（不改 main._kai_font 扩散到其他界面）。
	var card_font: Font = LobbyTheme.make_fang_song_font()
	for i in MAX_CARDS:
		var card = SHOP_SLOT.new()
		card.name = "ChestCard_%d" % i
		card.setup(i, card_font)
		card.set_interactive(true)
		card.set_hit_tooltip("左键选取")
		card.pressed.connect(func(index: int) -> void: view.choice_pressed.emit(index))
		card.visible = false
		view._cards_root.add_child(card)
		view._cards.append(card)

	view._open_button = Button.new()
	view._open_button.name = "ChestOpen"
	view._open_button.text = "打 开"
	_style_chest_button(view, view._open_button, true)
	view._open_button.pressed.connect(func() -> void: view.open_pressed.emit())
	view._panel.add_child(view._open_button)

	view._close_button = Button.new()
	view._close_button.name = "ChestClose"
	view._close_button.text = "关 闭"
	_style_chest_button(view, view._close_button, false)
	view._close_button.pressed.connect(func() -> void: view.close_pressed.emit())
	view._panel.add_child(view._close_button)

	# 关闭候选后的常驻按钮与光环。
	view._reopen_halo = REOPEN_HALO.new()
	view._reopen_halo.name = "ChestReopenHalo"
	view._reopen_halo.z_index = 1
	view._reopen_halo.visible = false
	view.add_child(view._reopen_halo)

	view._reopen_button = Button.new()
	view._reopen_button.name = "ChestReopen"
	view._reopen_button.text = "打 开"
	view._reopen_button.z_index = 2
	_style_chest_button(view, view._reopen_button, true)
	view._reopen_button.visible = false
	view._reopen_button.pressed.connect(func() -> void: view.reopen_pressed.emit())
	view.add_child(view._reopen_button)


static func _style_chest_button(view, button: Button, prominent: bool) -> void:
	button.flat = false
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", view._font)

	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(LobbyTheme.PAPER.r, LobbyTheme.PAPER.g, LobbyTheme.PAPER.b, 0.94)
	normal.border_color = Color(
		LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b,
		0.92 if prominent else 0.64
	)
	normal.set_border_width_all(2 if prominent else 1)
	normal.set_corner_radius_all(6)
	normal.shadow_color = Color(
		LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b,
		0.20 if prominent else 0.12
	)
	normal.shadow_size = 8 if prominent else 4
	normal.shadow_offset = Vector2(0, 2)
	normal.content_margin_left = 14
	normal.content_margin_right = 14
	normal.content_margin_top = 6
	normal.content_margin_bottom = 6

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(1.0, 0.975, 0.90, 0.98)
	hover.border_color = Color(LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, 1.0)
	hover.shadow_size = 12 if prominent else 7

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, 0.20)
	pressed.border_color = Color(LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, 0.94)

	var focus := normal.duplicate() as StyleBoxFlat
	focus.bg_color = Color(LobbyTheme.PAPER.r, LobbyTheme.PAPER.g, LobbyTheme.PAPER.b, 0.98)
	focus.border_color = Color(LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, 1.0)
	focus.shadow_size = 12 if prominent else 7

	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(LobbyTheme.PAPER.r, LobbyTheme.PAPER.g, LobbyTheme.PAPER.b, 0.36)
	disabled.border_color = Color(LobbyTheme.GOLD.r, LobbyTheme.GOLD.g, LobbyTheme.GOLD.b, 0.22)

	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", focus)
	button.add_theme_stylebox_override("disabled", disabled)
	button.add_theme_color_override("font_color", LobbyTheme.INK)
	button.add_theme_color_override("font_hover_color", LobbyTheme.GOLD.darkened(0.18))
	button.add_theme_color_override("font_pressed_color", LobbyTheme.INK)
	button.add_theme_color_override("font_focus_color", LobbyTheme.INK)
	button.add_theme_color_override(
		"font_disabled_color",
		Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.30)
	)
