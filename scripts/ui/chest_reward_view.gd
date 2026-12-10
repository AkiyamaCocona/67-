extends Control

## 宝箱浮层：先显示「打开」按钮，打开后显示 1–3 张候选。
## 关闭候选浮层后不真正隐藏：留下一个带光环的「打开」按钮；
## 浮层/挡板放行 hover，左右键由 main._input 统一拦截并显示红色提示。

signal open_pressed
signal choice_pressed(index: int)
signal close_pressed
signal reopen_pressed

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")
const ShopStyle := preload("res://scripts/shop/shop_style.gd")
const SHOP_SLOT := preload("res://scripts/shop/shop_slot_view.gd")
const REOPEN_HALO := preload("res://scripts/ui/chest_reopen_halo.gd")

const MAX_CARDS := 3

var _font: Font
var _ui := 1.0
var _dim: ColorRect
var _panel: Panel
var _paper: ColorRect
var _title: Label
var _subtitle: Label
var _hint: Label
var _open_button: Button
var _close_button: Button
var _blocker: Control
var _reopen_halo = null
var _reopen_button: Button
var _cards_root: Control
var _cards: Array = []
var _mode := ""
var _shown := false
var _tween: Tween
var _card_tween: Tween
var _reopen_pulse_tween: Tween


func setup(font: Font) -> void:
	_font = font
	_build()


func _build() -> void:
	if _panel != null:
		return
	mouse_filter = Control.MOUSE_FILTER_STOP
	# 高于出售铲子（3600），低于设置层（4000）；提示 toast 再高一层。
	z_index = 3700
	visible = false

	_dim = ColorRect.new()
	_dim.name = "ChestDim"
	_dim.color = Color(0.02, 0.025, 0.02, 0.58)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_dim)

	# 关闭候选后：透明挡板拦截所有操作，只留「打开」按钮。
	_blocker = Control.new()
	_blocker.name = "ChestBlocker"
	# 只作为状态标记；hover 必须放行，点击由 main._input 统一拦截。
	_blocker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blocker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_blocker.visible = false
	add_child(_blocker)

	_panel = Panel.new()
	_panel.name = "ChestPanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_theme_stylebox_override("panel", LobbyTheme.make_paper_style())
	add_child(_panel)

	_paper = LobbyTheme.make_paper_rect()
	_paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.add_child(_paper)

	_title = LobbyTheme.make_label(_font, "宝 箱", 30, LobbyTheme.INK)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_panel.add_child(_title)

	_subtitle = LobbyTheme.make_label(_font, "", 14, ShopStyle.ink(0.66))
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_panel.add_child(_subtitle)

	_hint = LobbyTheme.make_label(_font, "", 12, ShopStyle.ink(0.48))
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_panel.add_child(_hint)

	_cards_root = Control.new()
	_cards_root.name = "ChestCards"
	_cards_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_cards_root)

	for i in MAX_CARDS:
		var card = SHOP_SLOT.new()
		card.name = "ChestCard_%d" % i
		card.setup(i, _font)
		card.set_interactive(true)
		card.set_hit_tooltip("左键选取")
		card.pressed.connect(func(index: int) -> void: choice_pressed.emit(index))
		card.visible = false
		_cards_root.add_child(card)
		_cards.append(card)

	_open_button = Button.new()
	_open_button.name = "ChestOpen"
	_open_button.text = "打 开"
	_style_chest_button(_open_button, true)
	_open_button.pressed.connect(func() -> void: open_pressed.emit())
	_panel.add_child(_open_button)

	_close_button = Button.new()
	_close_button.name = "ChestClose"
	_close_button.text = "关 闭"
	_style_chest_button(_close_button, false)
	_close_button.pressed.connect(func() -> void: close_pressed.emit())
	_panel.add_child(_close_button)

	# 关闭候选后的常驻按钮与光环。
	_reopen_halo = REOPEN_HALO.new()
	_reopen_halo.name = "ChestReopenHalo"
	_reopen_halo.z_index = 1
	_reopen_halo.visible = false
	add_child(_reopen_halo)

	_reopen_button = Button.new()
	_reopen_button.name = "ChestReopen"
	_reopen_button.text = "打 开"
	_reopen_button.z_index = 2
	_style_chest_button(_reopen_button, true)
	_reopen_button.visible = false
	_reopen_button.pressed.connect(func() -> void: reopen_pressed.emit())
	add_child(_reopen_button)


func show_prompt(rarity: int) -> void:
	if _panel == null:
		return
	_mode = "prompt"
	_shown = true
	visible = true
	modulate.a = 1.0
	_set_panel_visible(true)
	_title.text = "宝 箱"
	_subtitle.text = "稀有度 %s" % _rarity_text(int(rarity))
	_hint.text = "打 开 后 必 须 选 择 一 项 奖 励"
	_open_button.visible = true
	_close_button.visible = true
	for card in _cards:
		card.visible = false
	_layout_local()
	_play_reveal(false)


func show_choices(rarity: int, choices: Array, pieces: Dictionary) -> void:
	if _panel == null:
		return
	_mode = "choices"
	_shown = true
	visible = true
	modulate.a = 1.0
	_set_panel_visible(true)
	_title.text = "宝 箱"
	_subtitle.text = "稀有度 %s · 选 择 一 枚" % _rarity_text(int(rarity))
	_hint.text = "点 击 一 张 牌 选 取"
	_open_button.visible = false
	_close_button.visible = true
	for i in _cards.size():
		var card = _cards[i]
		if i >= choices.size():
			card.visible = false
			continue
		var piece_id := str(choices[i])
		var piece: Dictionary = pieces.get(piece_id, {})
		card.visible = true
		card.set_piece_full(
			_piece_name(piece, piece_id),
			"稀有度 %s · 1 星" % _rarity_text(int(piece.get("rarity", rarity))),
			"取",
			"宝",
			piece,
			_faction_color(piece)
		)
	_layout_local()
	_play_reveal(true)


## 关闭候选浮层后：保留全屏挡板 + 带光环的「打开」按钮，提示必须先选奖励。
func show_reopen() -> void:
	if _panel == null:
		return
	_mode = "reopen"
	_shown = true
	visible = true
	# 放行鼠标移动，让棋盘/商店等 hover 继续工作；左右键由 main._input 拦截。
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate.a = 1.0
	_kill_tweens()
	_panel.visible = false
	_dim.visible = false
	_blocker.visible = true
	_reopen_button.visible = true
	_reopen_button.scale = Vector2.ONE
	_reopen_halo.set_active(true)
	_layout_local()
	if is_instance_valid(_reopen_button) and _reopen_button.is_inside_tree():
		_reopen_button.grab_focus()


func hide_overlay() -> void:
	_shown = false
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_kill_tweens()
	_dim.visible = false
	_panel.visible = false
	_blocker.visible = false
	_reopen_button.visible = false
	_reopen_halo.set_active(false)


func is_showing() -> bool:
	return _shown


func mode() -> String:
	return _mode


## 常驻「打开」按钮的全局矩形；main 用它判断点击是否放行给按钮。
func reopen_button_global_rect() -> Rect2:
	if is_instance_valid(_reopen_button) and _reopen_button.visible:
		return _reopen_button.get_global_rect()
	return Rect2()


## 玩家在挡板上点击（试图操作棋子/商店/结束回合等）时，让「打开」按钮再弹一下。
func pulse_reopen() -> void:
	if not _shown or _mode != "reopen" or not is_instance_valid(_reopen_button):
		return
	if is_instance_valid(_reopen_pulse_tween) and _reopen_pulse_tween.is_valid():
		_reopen_pulse_tween.kill()
	_reopen_button.pivot_offset = _reopen_button.size * 0.5
	_reopen_button.scale = Vector2.ONE
	_reopen_pulse_tween = create_tween()
	_reopen_pulse_tween.tween_property(_reopen_button, "scale", Vector2(1.07, 1.07), 0.11) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_reopen_pulse_tween.tween_property(_reopen_button, "scale", Vector2.ONE, 0.22) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## 选中的候选卡中心（全局坐标）；不可用时退回浮层面板中心。
func choice_global_center(index: int) -> Vector2:
	if index >= 0 and index < _cards.size() and _cards[index].visible:
		return _cards[index].get_global_rect().get_center()
	if is_instance_valid(_panel):
		return _panel.get_global_rect().get_center()
	return get_global_rect().get_center()


## 候选卡尺寸；不可用时给一个合理的默认值。
func choice_card_size(index: int) -> Vector2:
	if index >= 0 and index < _cards.size() and _cards[index].visible:
		return _cards[index].size
	return Vector2(320.0, 140.0)


func layout_for(screen_size: Vector2, ui: float) -> void:
	_ui = maxf(0.5, ui)
	size = screen_size
	_layout_local()


func _set_panel_visible(value: bool) -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP if value else Control.MOUSE_FILTER_IGNORE
	_dim.visible = value
	_panel.visible = value
	_blocker.visible = false
	_reopen_button.visible = false
	_reopen_halo.set_active(false)


func _kill_tweens() -> void:
	if is_instance_valid(_tween) and _tween.is_valid():
		_tween.kill()
	if is_instance_valid(_card_tween) and _card_tween.is_valid():
		_card_tween.kill()
	if is_instance_valid(_reopen_pulse_tween) and _reopen_pulse_tween.is_valid():
		_reopen_pulse_tween.kill()
	if is_instance_valid(_reopen_button):
		_reopen_button.scale = Vector2.ONE


func _layout_local() -> void:
	if _panel == null:
		return
	var screen := size
	if screen.x < 2.0 or screen.y < 2.0:
		return
	var ui := _ui
	var panel_w := minf(screen.x * 0.84, 1180.0 * ui)
	var panel_h := minf(screen.y * 0.64, 560.0 * ui)
	_panel.size = Vector2(panel_w, panel_h)
	_panel.position = (screen - _panel.size) * 0.5
	_panel.pivot_offset = _panel.size * 0.5

	var pad := clampf(26.0 * ui, 14.0, 42.0)
	_title.position = Vector2(pad, pad * 0.55)
	_title.size = Vector2(panel_w - pad * 2.0, 46.0 * ui)
	_subtitle.position = Vector2(pad, pad * 0.55 + 44.0 * ui)
	_subtitle.size = Vector2(panel_w - pad * 2.0, 24.0 * ui)

	_hint.position = Vector2(pad, panel_h - 56.0 * ui)
	_hint.size = Vector2(panel_w - pad * 2.0 - 170.0 * ui, 22.0 * ui)

	# 关闭/打开按钮放在面板右侧、垂直居中；右侧留一条按钮栏，避免压住候选卡。
	var control_gutter := 150.0 * ui
	_close_button.size = Vector2(126.0 * ui, 42.0 * ui)
	_close_button.position = Vector2(
		panel_w - _close_button.size.x - 16.0 * ui,
		(panel_h - _close_button.size.y) * 0.5
	)
	_close_button.add_theme_font_size_override("font_size", maxi(12, int(round(15.0 * ui))))

	_open_button.size = Vector2(240.0 * ui, 56.0 * ui)
	_open_button.position = (Vector2(panel_w, panel_h) - _open_button.size) * 0.5
	_open_button.add_theme_font_size_override("font_size", maxi(14, int(round(20.0 * ui))))

	# 常驻「打开」按钮：叠在关闭按钮中心，尺寸更大、带光环。
	var close_center := _panel.position \
		+ _close_button.position + _close_button.size * 0.5
	_reopen_button.size = Vector2(150.0 * ui, 50.0 * ui)
	_reopen_button.position = close_center - _reopen_button.size * 0.5
	_reopen_button.pivot_offset = _reopen_button.size * 0.5
	_reopen_button.add_theme_font_size_override("font_size", maxi(14, int(round(18.0 * ui))))

	var halo_extent := maxf(_reopen_button.size.x, _reopen_button.size.y) + 44.0 * ui
	_reopen_halo.size = Vector2(halo_extent, halo_extent)
	_reopen_halo.position = _reopen_button.position \
		+ _reopen_button.size * 0.5 - _reopen_halo.size * 0.5

	var area_x := pad
	var area_y := pad * 0.55 + 78.0 * ui
	var area_w := panel_w - pad * 2.0 - control_gutter
	var area_h := panel_h - area_y - 74.0 * ui
	var visible_cards: Array = []
	for card in _cards:
		if card.visible:
			visible_cards.append(card)
	if visible_cards.is_empty():
		return

	var count := visible_cards.size()
	var gap := 14.0 * ui
	var card_w := (area_w - gap * float(count - 1)) / float(count)
	if count == 1:
		card_w = minf(card_w * 0.58, 470.0 * ui)
	var card_h := minf(area_h, card_w / 2.35)
	card_w = card_h * 2.35
	var total_w := card_w * float(count) + gap * float(count - 1)
	var start_x := area_x + (area_w - total_w) * 0.5
	var start_y := area_y + (area_h - card_h) * 0.5
	for i in count:
		var card = visible_cards[i]
		card.position = Vector2(start_x + float(i) * (card_w + gap), start_y)
		card.size = Vector2(card_w, card_h)
		card.layout_for(Vector2(card_w, card_h), ui)


func _play_reveal(with_cards: bool) -> void:
	if is_instance_valid(_tween) and _tween.is_valid():
		_tween.kill()
	modulate.a = 0.0
	_panel.scale = Vector2(0.96, 0.96)
	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.tween_property(self, "modulate:a", 1.0, 0.16)
	_tween.tween_property(_panel, "scale", Vector2.ONE, 0.22) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if not with_cards:
		return
	if is_instance_valid(_card_tween) and _card_tween.is_valid():
		_card_tween.kill()
	var visible_cards: Array = []
	for card in _cards:
		if card.visible:
			visible_cards.append(card)
	for i in visible_cards.size():
		var card = visible_cards[i]
		card.modulate.a = 0.0
		card.scale = Vector2(0.92, 0.92)
		card.pivot_offset = card.size * 0.5
	_card_tween = create_tween()
	for i in visible_cards.size():
		_card_tween.tween_interval(0.07 if i > 0 else 0.0)
		var card = visible_cards[i]
		_card_tween.set_parallel(true)
		_card_tween.tween_property(card, "modulate:a", 1.0, 0.18)
		_card_tween.tween_property(card, "scale", Vector2.ONE, 0.22) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_card_tween.set_parallel(false)


func _style_chest_button(button: Button, prominent: bool) -> void:
	button.flat = false
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", _font)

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
	button.add_theme_color_override("font_disabled_color", Color(LobbyTheme.INK.r, LobbyTheme.INK.g, LobbyTheme.INK.b, 0.30))


func _piece_name(piece: Dictionary, fallback_id: String) -> String:
	var key := str(piece.get("name_key", ""))
	if key != "":
		var translated := tr(key)
		if translated != "" and translated != key:
			return translated
	return fallback_id


func _faction_color(piece: Dictionary) -> Color:
	var config = get_node_or_null("/root/ConfigDB") if is_inside_tree() else null
	var faction_id := str(piece.get("faction", ""))
	if config != null and config.factions.has(faction_id):
		var text := str(config.factions[faction_id].get("color", ""))
		if Color.html_is_valid(text):
			return Color(text)
	return Color("#3f493f")


func _rarity_text(rarity: int) -> String:
	return ["", "壹", "贰", "叁", "肆", "伍"][clampi(rarity, 1, 5)]
