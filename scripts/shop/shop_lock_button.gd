extends Button

## 商店「锁定」按钮：自绘「文字 + 文字右侧金色小锁图标」整体居中。
## 命中区、禁用、防误触与 pressed 信号仍由 Button 负责；内置 Button 文字用透明字色隐藏，
## 避免与自绘文字重叠；text 属性保持原状态文案（锁 定 / 已 锁 定 / 不 可 锁 定）供外部读取。

const LockIcon := preload("res://scripts/art/shop_lock_icon.gd")

const BUILTIN_FONT_COLOR_STATES := [
	"font_color",
	"font_hover_color",
	"font_pressed_color",
	"font_focus_color",
	"font_hover_pressed_color",
	"font_disabled_color",
]

var _locked := false
var _hovered := false


func _ready() -> void:
	if not mouse_entered.is_connected(_on_mouse_entered):
		mouse_entered.connect(_on_mouse_entered)
	if not mouse_exited.is_connected(_on_mouse_exited):
		mouse_exited.connect(_on_mouse_exited)
	queue_redraw()


## 由 ShopViewBuild 在应用按钮样式后调用：把内置文字颜色设为透明，改由 _draw 绘制。
func hide_builtin_text() -> void:
	for state in BUILTIN_FONT_COLOR_STATES:
		add_theme_color_override(state, Color(0, 0, 0, 0))
	queue_redraw()


func set_locked_state(value: bool) -> void:
	_locked = value
	queue_redraw()


func is_icon_locked() -> bool:
	return _locked


## 当前「文字 + 锁图标」在按钮局部坐标内的布局几何；供布局检查与单测使用。
func lock_metrics() -> Dictionary:
	return LockIcon.group_metrics(
		Rect2(Vector2.ZERO, size),
		measured_text_width(),
		size.y
	)


func measured_text_width() -> float:
	var font := get_theme_font("font")
	if font == null:
		return 0.0
	return font.get_string_size(
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		_resolve_font_size()
	).x


func _resolve_font_size() -> int:
	var font_size := get_theme_font_size("font_size")
	return font_size if font_size > 0 else 13


func _on_mouse_entered() -> void:
	_hovered = true
	queue_redraw()


func _on_mouse_exited() -> void:
	_hovered = false
	queue_redraw()


func _draw() -> void:
	if size.x < 4.0 or size.y < 4.0:
		return
	var font := get_theme_font("font")
	if font == null:
		return
	var font_size := _resolve_font_size()
	var text_width := font.get_string_size(
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size
	).x
	var geo := LockIcon.group_metrics(Rect2(Vector2.ZERO, size), text_width, size.y)
	var text_rect: Rect2 = geo["text_rect"]
	var icon_rect: Rect2 = geo["icon_rect"]
	var mode := get_draw_mode()
	var is_disabled := disabled or mode == BaseButton.DRAW_DISABLED
	var hovered := (not is_disabled) and (
		_hovered
		or mode == BaseButton.DRAW_HOVER
		or mode == BaseButton.DRAW_HOVER_PRESSED
	)
	var text_color := LockIcon.text_color(_locked, is_disabled, hovered)
	var icon_color := LockIcon.icon_color(_locked, is_disabled, hovered)
	var text_height := font.get_height(font_size)
	var baseline := (
		text_rect.position.y
		+ (text_rect.size.y - text_height) * 0.5
		+ font.get_ascent(font_size)
	)
	draw_string(
		font,
		Vector2(text_rect.position.x, baseline),
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size,
		text_color
	)
	LockIcon.draw_icon(self, icon_rect, _locked, icon_color)
