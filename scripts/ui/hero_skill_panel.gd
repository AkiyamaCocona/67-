extends Panel

## 英雄技能菜单的面板本体：宣纸底 + 墨/金双框 + 朱印「技」+ 标题/页脚/技能行容器。
## 只负责自己的绘制、布局和面板级入场/退场；行与连接线由 HeroSkillMenu 管理。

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
var _footer: Label
var _rows_root: Control
var _panel_tween: Tween
var _chrome_tween: Tween


func setup(font: Font) -> void:
	_font = font
	if _paper != null:
		return
	name = "SkillPanel"
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	add_theme_stylebox_override("panel", LobbyTheme.make_paper_style())

	_paper = LobbyTheme.make_paper_rect()
	_paper.name = "SkillPaper"
	_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_paper)

	_inner = Panel.new()
	_inner.name = "SkillInnerFrame"
	_inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var inner_style := StyleBoxFlat.new()
	inner_style.bg_color = Color(0, 0, 0, 0)
	inner_style.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.46)
	inner_style.border_width_left = 1
	inner_style.border_width_top = 1
	inner_style.border_width_right = 1
	inner_style.border_width_bottom = 1
	inner_style.corner_radius_top_left = 1
	inner_style.corner_radius_top_right = 1
	inner_style.corner_radius_bottom_left = 1
	inner_style.corner_radius_bottom_right = 1
	_inner.add_theme_stylebox_override("panel", inner_style)
	add_child(_inner)

	_seal = Panel.new()
	_seal.name = "SkillSeal"
	_seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_seal.rotation = -0.055
	_seal.add_theme_stylebox_override("panel", ShopStyle.make_seal_style())
	add_child(_seal)

	_seal_label = LobbyTheme.make_label(_font, "技", 15, Color("#f0e4c8"))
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
	_rule.name = "SkillRule"
	_rule.color = Color(GOLD.r, GOLD.g, GOLD.b, 0.42)
	_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rule)

	_footer = LobbyTheme.make_label(_font, "右 键 关 闭", 10, ShopStyle.ink(0.42))
	_footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_footer.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_footer)

	_rows_root = Control.new()
	_rows_root.name = "SkillRows"
	_rows_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rows_root)


func apply_layout(metrics: Dictionary) -> void:
	var panel_rect: Rect2 = metrics["panel"]
	_ui = float(metrics["ui"])
	_home = panel_rect.position
	position = panel_rect.position
	size = panel_rect.size
	pivot_offset = Vector2(0.0, panel_rect.size.y * 0.5) \
		if str(metrics["side"]) == "right" else Vector2(panel_rect.size.x, panel_rect.size.y * 0.5)

	var paper_rect: Rect2 = metrics["paper"]
	_paper.position = paper_rect.position - panel_rect.position
	_paper.size = paper_rect.size
	var inner_rect: Rect2 = metrics["inner"]
	_inner.position = inner_rect.position - panel_rect.position
	_inner.size = inner_rect.size

	var seal_rect: Rect2 = metrics["seal"]
	_seal.position = seal_rect.position - panel_rect.position
	_seal.size = seal_rect.size
	_seal.pivot_offset = _seal.size * 0.5
	_seal_label.add_theme_font_size_override("font_size", maxi(9, int(round(15.0 * _ui))))

	var title_rect: Rect2 = metrics["title"]
	_title.position = title_rect.position - panel_rect.position
	_title.size = title_rect.size
	_title.add_theme_font_size_override("font_size", maxi(11, int(round(17.0 * _ui))))

	var rule_rect: Rect2 = metrics["rule"]
	_rule.position = rule_rect.position - panel_rect.position
	_rule.size = rule_rect.size

	var footer_rect: Rect2 = metrics["footer"]
	_footer.position = footer_rect.position - panel_rect.position
	_footer.size = footer_rect.size
	_footer.add_theme_font_size_override("font_size", maxi(8, int(round(10.0 * _ui))))

	var rows_rect: Rect2 = metrics["rows"]
	_rows_root.position = rows_rect.position - panel_rect.position
	_rows_root.size = rows_rect.size


func rows_root() -> Control:
	return _rows_root


func set_title(value: String) -> void:
	_title.text = value


func set_footer(value: String, can_act: bool) -> void:
	_footer.text = value
	_footer.add_theme_color_override(
		"font_color",
		ShopStyle.ink(0.42) if can_act else Color(SEAL_RED.r, SEAL_RED.g, SEAL_RED.b, 0.72)
	)


func footer_text() -> String:
	return _footer.text


func play_enter(side: String, ui: float) -> void:
	var dir := 1.0 if side == "right" else -1.0
	modulate.a = 0.0
	scale = Vector2(0.91, 0.95)
	position = _home + Vector2(dir * -12.0 * ui, 0.0)
	_title.modulate.a = 0.0
	_seal.modulate.a = 0.0
	_rule.modulate.a = 0.0
	_footer.modulate.a = 0.0
	_inner.modulate.a = 0.0

	_panel_tween = create_tween().set_parallel(true)
	_panel_tween.tween_property(self, "modulate:a", 1.0, 0.18) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_panel_tween.tween_property(self, "scale", Vector2.ONE, 0.30) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_panel_tween.tween_property(self, "position", _home, 0.26) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	_chrome_tween = create_tween().set_parallel(true)
	_chrome_tween.tween_property(_title, "modulate:a", 1.0, 0.18).set_delay(0.06)
	_chrome_tween.tween_property(_seal, "modulate:a", 1.0, 0.18).set_delay(0.04)
	_chrome_tween.tween_property(_rule, "modulate:a", 1.0, 0.18).set_delay(0.08)
	_chrome_tween.tween_property(_footer, "modulate:a", 1.0, 0.18).set_delay(0.12)
	_chrome_tween.tween_property(_inner, "modulate:a", 1.0, 0.20).set_delay(0.03)


func play_exit(side: String, ui: float, done: Callable) -> void:
	var dir := 1.0 if side == "right" else -1.0
	_panel_tween = create_tween().set_parallel(true)
	_panel_tween.tween_property(self, "modulate:a", 0.0, 0.13) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_panel_tween.tween_property(self, "scale", Vector2(0.94, 0.96), 0.14) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_panel_tween.tween_property(
		self, "position", _home + Vector2(dir * -8.0 * ui, 0.0), 0.14
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_panel_tween.finished.connect(done)


func kill_tweens() -> void:
	for tween in [_panel_tween, _chrome_tween]:
		if is_instance_valid(tween) and tween.is_valid():
			tween.kill()
