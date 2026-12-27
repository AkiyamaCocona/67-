extends RefCounted

## 沙盒仓库的一行选择按钮（星级/阵营/稀有度）的创建、布局与选中样式。
## 只操作 Button 节点；不持有规则，不参与生成/筛选判定。

const LobbyTheme := preload("res://scenes/lobby/lobby_theme.gd")
const CHOICE_STYLE := preload("res://scripts/sandbox/sandbox_choice_style.gd")


static func make_button(
	parent: Control,
	font: Font,
	text: String,
	font_size: int = 12
) -> Button:
	var button: Button = LobbyTheme.make_flat_button(font)
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", font_size)
	parent.add_child(button)
	return button


static func build(
	parent: Control,
	font: Font,
	labels: Array,
	values: Array,
	handler: Callable
) -> Array:
	var buttons: Array = []
	for i in labels.size():
		var button := make_button(parent, font, String(labels[i]))
		button.pressed.connect(handler.bind(values[i]))
		buttons.append(button)
	return buttons


static func place(buttons: Array, rects: Array, font_size: int) -> void:
	for i in mini(buttons.size(), rects.size()):
		var button = buttons[i]
		if not is_instance_valid(button):
			continue
		var rect: Rect2 = rects[i]
		button.position = rect.position
		button.size = rect.size
		button.add_theme_font_size_override("font_size", font_size)


static func refresh(buttons: Array, active_index: int) -> void:
	for i in buttons.size():
		CHOICE_STYLE.apply(buttons[i], i == active_index)
