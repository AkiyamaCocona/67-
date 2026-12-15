extends Panel

## 宝器栏面板本体：宣纸底 + 金框 + 朱印「宝」+ 宝器小图 / 名称 / 状态 / 描述。
## 只负责自身绘制、布局与入退场动画；开关与布局计算由 treasure_menu.gd 管理。

const TREASURE_ART := preload("res://scripts/art/treasure_art.gd")
const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")
const ShopStyle := preload("res://scripts/shop/shop_style.gd")

const GOLD := Color("#b8975d")
const SEAL_RED := Color("#a64230")

var _font: Font
var _ui := 1.0
var _home := Vector2.ZERO
var _paper: ColorRect
var _inner: Panel
var _seal: Panel
var _seal_label: Label
var _title: Label
var _rule: ColorRect
var _art: Control
var _status: Label
var _desc: Label
var _footer: Label
var _tween: Tween


func setup(font: Font) -> void:
	_font = font
	if _paper != null:
		return
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	add_theme_stylebox_override("panel", LobbyTheme.make_paper_style())

	_paper = LobbyTheme.make_paper_rect()
	_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_paper)

	_inner = Panel.new()
	_inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var inner_style := StyleBoxFlat.new()
	inner_style.bg_color = Color(0, 0, 0, 0)
	inner_style.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.46)
	for side in ["left", "top", "right", "bottom"]:
		inner_style.set("border_width_" + side, 1)
	inner_style.corner_radius_top_left = 1
	inner_style.corner_radius_top_right = 1
	inner_style.corner_radius_bottom_left = 1
	inner_style.corner_radius_bottom_right = 1
	_inner.add_theme_stylebox_override("panel", inner_style)
	add_child(_inner)

	_seal = Panel.new()
	_seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_seal.rotation = -0.055
	_seal.add_theme_stylebox_override("panel", ShopStyle.make_seal_style())
	add_child(_seal)
	_seal_label = LobbyTheme.make_label(_font, "宝", 15, Color("#f0e4c8"))
	_seal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_seal_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_seal_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_seal.add_child(_seal_label)

	_title = LobbyTheme.make_label(_font, "", 17, LobbyTheme.INK)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.clip_text = true
	add_child(_title)

	_rule = ColorRect.new()
	_rule.color = Color(GOLD.r, GOLD.g, GOLD.b, 0.42)
	_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rule)

	_art = TREASURE_ART.new()
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_art)

	_status = LobbyTheme.make_label(_font, "", 12, ShopStyle.ink(0.72))
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_status)

	_desc = LobbyTheme.make_label(_font, "", 12, ShopStyle.ink(0.82))
	_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_desc.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_desc)

	_footer = LobbyTheme.make_label(_font, "右 键 关 闭", 10, ShopStyle.ink(0.42))
	_footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_footer.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_footer)


func apply_layout(metrics: Dictionary) -> void:
	var panel_rect: Rect2 = metrics["panel"]
	_ui = float(metrics["ui"])
	_home = panel_rect.position
	position = panel_rect.position
	size = panel_rect.size
	pivot_offset = Vector2(panel_rect.size.x, panel_rect.size.y * 0.5) \
		if str(metrics["side"]) == "left" else Vector2(panel_rect.size.x * 0.5, panel_rect.size.y * 0.5)

	_place(_paper, metrics["paper"], panel_rect)
	var inner_rect: Rect2 = metrics["inner"]
	_place(_inner, inner_rect, panel_rect)
	_place(_seal, metrics["seal"], panel_rect)
	_seal.pivot_offset = _seal.size * 0.5
	_seal_label.add_theme_font_size_override("font_size", maxi(9, int(round(15.0 * _ui))))
	_place(_title, metrics["title"], panel_rect)
	_title.add_theme_font_size_override("font_size", maxi(11, int(round(17.0 * _ui))))
	_place(_rule, metrics["rule"], panel_rect)
	_place(_art, metrics["art"], panel_rect)
	_art.set_ui(_ui)
	_place(_status, metrics["status"], panel_rect)
	_status.add_theme_font_size_override("font_size", maxi(9, int(round(12.0 * _ui))))
	_place(_desc, metrics["desc"], panel_rect)
	_desc.add_theme_font_size_override("font_size", maxi(9, int(round(12.0 * _ui))))
	_place(_footer, metrics["footer"], panel_rect)
	_footer.add_theme_font_size_override("font_size", maxi(8, int(round(10.0 * _ui))))


func _place(node: Control, rect: Rect2, panel_rect: Rect2) -> void:
	node.position = rect.position - panel_rect.position
	node.size = rect.size


func set_content(treasure: Dictionary) -> void:
	_title.text = str(treasure.get("name", ""))
	_desc.text = str(treasure.get("desc", ""))
	var suspended := bool(treasure.get("suspended", false))
	_status.text = str(treasure.get("status", "已装备"))
	var ink := GOLD.darkened(0.22)
	_status.add_theme_color_override(
		"font_color",
		Color(SEAL_RED.r, SEAL_RED.g, SEAL_RED.b, 0.86) if suspended
		else Color(ink.r, ink.g, ink.b, 0.95)
	)


func name_text() -> String:
	return _title.text


func desc_text() -> String:
	return _desc.text


func status_text() -> String:
	return _status.text


func play_enter(side: String, ui: float) -> void:
	var dir := -1.0 if side == "left" else 1.0
	modulate.a = 0.0
	scale = Vector2(0.92, 0.95)
	position = _home + Vector2(dir * -10.0 * ui, 0.0)
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(self, "modulate:a", 1.0, 0.18) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "scale", Vector2.ONE, 0.26) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "position", _home, 0.24) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func play_exit(ui: float, done: Callable) -> void:
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(self, "modulate:a", 0.0, 0.13) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.tween_property(self, "scale", Vector2(0.94, 0.96), 0.14) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.tween_property(self, "position", _home + Vector2(-8.0 * ui, 0.0), 0.14) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.finished.connect(done)


func kill_tweens() -> void:
	if is_instance_valid(_tween) and _tween.is_valid():
		_tween.kill()
