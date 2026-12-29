extends LineEdit

## 沙盒调整面板的内联数值输入框叶子：只收数字、最多 4 位；
## 回车 / 失焦回调提交（传过滤后的数字串，空串交给面板恢复原值）；ESC 回调取消。

signal committed(raw_digits: String)
signal cancelled

const STYLE := preload("res://scripts/sandbox/sandbox_stat_menu_style.gd")
const ShopStyle := preload("res://scripts/shop/shop_style.gd")
const StatRules := preload("res://core/rules/sandbox_stat_rules.gd")


func setup(font: Font) -> void:
	name = "ValueEdit"
	visible = false
	max_length = str(StatRules.STAT_MAX).length()
	context_menu_enabled = false
	alignment = HORIZONTAL_ALIGNMENT_CENTER
	select_all_on_focus = true
	add_theme_font_override("font", font)
	add_theme_color_override("font_color", ShopStyle.ink(0.95))
	add_theme_color_override("caret_color", STYLE.SEAL_RED)
	add_theme_stylebox_override("normal", STYLE.edit_style(false))
	add_theme_stylebox_override("focus", STYLE.edit_style(true))
	add_theme_stylebox_override("read_only", STYLE.edit_style(false))
	text_changed.connect(_on_text_changed)
	text_submitted.connect(_on_submitted)
	focus_exited.connect(_on_focus_exited)
	gui_input.connect(_on_gui_input)


func begin(value: int) -> void:
	text = str(maxi(0, value))
	visible = true
	if is_inside_tree():
		grab_focus()
	select_all()


func close_edit() -> void:
	visible = false
	if is_inside_tree():
		release_focus()


func sanitized() -> String:
	return sanitize_digits(text)


static func sanitize_digits(raw: String, max_digits := 0) -> String:
	var limit := max_digits if max_digits > 0 else str(StatRules.STAT_MAX).length()
	var out := ""
	for i in raw.length():
		var ch := raw.substr(i, 1)
		if ch >= "0" and ch <= "9":
			out += ch
			if out.length() >= limit:
				break
	return out


func _on_text_changed(new_text: String) -> void:
	var digits := sanitize_digits(new_text)
	if digits == new_text:
		return
	var caret := caret_column
	text = digits
	caret_column = mini(caret, digits.length())


func _on_submitted(_new_text: String) -> void:
	committed.emit(sanitized())


func _on_focus_exited() -> void:
	committed.emit(sanitized())


func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
			if is_inside_tree():
				accept_event()
			cancelled.emit()
